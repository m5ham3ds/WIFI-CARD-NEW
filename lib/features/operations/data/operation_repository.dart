import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/sensitive_data_redactor.dart';
import '../../../core/storage/app_database.dart';
import '../domain/admin_operation.dart';

abstract interface class OperationRepository {
  Future<List<AdminOperation>> getAll({
    AdminOperationStatus? status,
    int limit = 200,
  });
  Future<AdminOperation?> getById(String id);
  Future<List<OperationEvent>> getEvents(String operationId, {int limit = 200});
  Future<AdminOperation> create({
    required AdminOperationType type,
    required String title,
    String sourceLabel = '',
    String? routerProfileId,
    String? routerNameSnapshot,
    int totalItems = 0,
  });
  Future<void> appendEvent({
    required String operationId,
    required OperationEventLevel level,
    required String eventCode,
    required String message,
    Map<String, Object?>? safeMetadata,
  });
  Future<void> updateProgress({
    required String operationId,
    required AdminOperationStatus status,
    required int completedItems,
    required int totalItems,
    String? resultSummary,
  });
}

class SqliteOperationRepository implements OperationRepository {
  SqliteOperationRepository(this._database);

  final AppDatabase _database;

  @override
  Future<List<AdminOperation>> getAll({
    AdminOperationStatus? status,
    int limit = 200,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      'admin_operations',
      where: status == null ? null : 'status = ?',
      whereArgs: status == null ? null : [status.name],
      orderBy: 'created_at DESC',
      limit: limit.clamp(1, 1000).toInt(),
    );
    return rows.map(_operationFromRow).toList(growable: false);
  }

  @override
  Future<AdminOperation?> getById(String id) async {
    final db = await _database.database;
    final rows = await db.query(
      'admin_operations',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    return rows.isEmpty ? null : _operationFromRow(rows.single);
  }

  @override
  Future<List<OperationEvent>> getEvents(String operationId, {int limit = 200}) async {
    final db = await _database.database;
    final rows = await db.query(
      'operation_events',
      where: 'operation_id = ?',
      whereArgs: [operationId],
      orderBy: 'created_at ASC',
      limit: limit.clamp(1, 1000).toInt(),
    );
    return rows.map(_eventFromRow).toList(growable: false);
  }

  @override
  Future<AdminOperation> create({
    required AdminOperationType type,
    required String title,
    String sourceLabel = '',
    String? routerProfileId,
    String? routerNameSnapshot,
    int totalItems = 0,
  }) async {
    if (title.trim().isEmpty) {
      throw ArgumentError.value(title, 'title', 'An operation title is required.');
    }
    if (totalItems < 0) throw RangeError.value(totalItems, 'totalItems');

    final db = await _database.database;
    final now = DateTime.now();
    final operation = AdminOperation(
      id: const Uuid().v4(),
      type: type,
      title: SensitiveDataRedactor.redact(title.trim()),
      status: AdminOperationStatus.queued,
      sourceLabel: SensitiveDataRedactor.redact(sourceLabel.trim()),
      routerProfileId: routerProfileId,
      routerNameSnapshot: routerNameSnapshot == null
          ? null
          : SensitiveDataRedactor.redact(routerNameSnapshot),
      completedItems: 0,
      totalItems: totalItems,
      resultSummary: '',
      createdAt: now,
    );

    await db.transaction((txn) async {
      await txn.insert('admin_operations', {
        'id': operation.id,
        'operation_type': type.databaseValue,
        'title': operation.title,
        'status': operation.status.name,
        'source_label': operation.sourceLabel,
        'router_profile_id': routerProfileId,
        'router_name_snapshot': operation.routerNameSnapshot,
        'completed_items': 0,
        'total_items': totalItems,
        'result_summary': '',
        'created_at': now.millisecondsSinceEpoch,
        'started_at': null,
        'finished_at': null,
      });
      await _insertEvent(
        txn,
        operationId: operation.id,
        level: OperationEventLevel.info,
        eventCode: 'operation.created',
        message: 'Administrative operation record created',
        safeMetadata: {
          'type': type.databaseValue,
          'total_items': totalItems,
        },
      );
    });
    return operation;
  }

  @override
  Future<void> appendEvent({
    required String operationId,
    required OperationEventLevel level,
    required String eventCode,
    required String message,
    Map<String, Object?>? safeMetadata,
  }) async {
    if (eventCode.trim().isEmpty) {
      throw ArgumentError.value(eventCode, 'eventCode');
    }
    if (message.trim().isEmpty) {
      throw ArgumentError.value(message, 'message');
    }
    final db = await _database.database;
    await db.transaction((txn) async {
      final exists = await txn.query(
        'admin_operations',
        columns: ['id'],
        where: 'id = ?',
        whereArgs: [operationId],
        limit: 1,
      );
      if (exists.isEmpty) throw StateError('Administrative operation not found.');
      await _insertEvent(
        txn,
        operationId: operationId,
        level: level,
        eventCode: eventCode,
        message: message,
        safeMetadata: safeMetadata,
      );
    });
  }

  @override
  Future<void> updateProgress({
    required String operationId,
    required AdminOperationStatus status,
    required int completedItems,
    required int totalItems,
    String? resultSummary,
  }) async {
    if (completedItems < 0 || totalItems < 0 || completedItems > totalItems) {
      throw const FormatException('Operation progress counters are invalid.');
    }

    final db = await _database.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'admin_operations',
        columns: ['status', 'started_at'],
        where: 'id = ?',
        whereArgs: [operationId],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Administrative operation not found.');

      final oldStatus =
          AdminOperationStatus.fromDatabase(rows.single['status']! as String);
      if (_isTerminal(oldStatus)) {
        throw StateError('A completed operation cannot be changed.');
      }

      final validTransition = switch (oldStatus) {
        AdminOperationStatus.queued => {
            AdminOperationStatus.running,
            AdminOperationStatus.failed,
            AdminOperationStatus.cancelled,
          }.contains(status),
        AdminOperationStatus.running => {
            AdminOperationStatus.running,
            AdminOperationStatus.completed,
            AdminOperationStatus.failed,
            AdminOperationStatus.cancelled,
          }.contains(status),
        _ => false,
      };
      if (!validTransition) {
        throw StateError(
          'Invalid operation transition from ${oldStatus.name} to ${status.name}.',
        );
      }
      if (status == AdminOperationStatus.completed &&
          completedItems != totalItems) {
        throw const FormatException(
          'All operation items must be accounted for before completion.',
        );
      }
      if (oldStatus == AdminOperationStatus.queued &&
          status == AdminOperationStatus.running &&
          completedItems != 0) {
        throw const FormatException(
          'A queued operation must begin with zero completed items.',
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update(
        'admin_operations',
        {
          'status': status.name,
          'completed_items': completedItems,
          'total_items': totalItems,
          if (resultSummary != null)
            'result_summary': SensitiveDataRedactor.redact(resultSummary),
          if (status == AdminOperationStatus.running &&
              rows.single['started_at'] == null)
            'started_at': now,
          if (_isTerminal(status)) 'finished_at': now,
        },
        where: 'id = ?',
        whereArgs: [operationId],
      );

      await _insertEvent(
        txn,
        operationId: operationId,
        level: switch (status) {
          AdminOperationStatus.completed => OperationEventLevel.success,
          AdminOperationStatus.failed => OperationEventLevel.error,
          AdminOperationStatus.cancelled => OperationEventLevel.warning,
          _ => OperationEventLevel.info,
        },
        eventCode: 'operation.status_changed',
        message: 'Administrative operation status changed to ${status.name}',
        safeMetadata: {
          'previous_status': oldStatus.name,
          'status': status.name,
          'completed_items': completedItems,
          'total_items': totalItems,
        },
      );
    });
  }

  Future<void> _insertEvent(
    DatabaseExecutor executor, {
    required String operationId,
    required OperationEventLevel level,
    required String eventCode,
    required String message,
    Map<String, Object?>? safeMetadata,
  }) async {
    await executor.insert('operation_events', {
      'id': const Uuid().v4(),
      'operation_id': operationId,
      'level': level.name,
      'event_code': SensitiveDataRedactor.redact(eventCode),
      'message': SensitiveDataRedactor.redact(message),
      'metadata_json': safeMetadata == null
          ? null
          : SensitiveDataRedactor.redact(jsonEncode(safeMetadata)),
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  AdminOperation _operationFromRow(Map<String, Object?> row) {
    final started = row['started_at'] as int?;
    final finished = row['finished_at'] as int?;
    return AdminOperation(
      id: row['id']! as String,
      type: AdminOperationType.fromDatabase(row['operation_type']! as String),
      title: row['title']! as String,
      status: AdminOperationStatus.fromDatabase(row['status']! as String),
      sourceLabel: row['source_label']! as String,
      routerProfileId: row['router_profile_id'] as String?,
      routerNameSnapshot: row['router_name_snapshot'] as String?,
      completedItems: row['completed_items']! as int,
      totalItems: row['total_items']! as int,
      resultSummary: row['result_summary']! as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      startedAt: started == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(started),
      finishedAt: finished == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(finished),
    );
  }

  OperationEvent _eventFromRow(Map<String, Object?> row) => OperationEvent(
        id: row['id']! as String,
        operationId: row['operation_id']! as String,
        level: OperationEventLevel.values.firstWhere(
          (value) => value.name == row['level'],
          orElse: () => OperationEventLevel.info,
        ),
        eventCode: row['event_code']! as String,
        message: row['message']! as String,
        metadataJson: row['metadata_json'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      );

  bool _isTerminal(AdminOperationStatus status) =>
      status == AdminOperationStatus.completed ||
      status == AdminOperationStatus.failed ||
      status == AdminOperationStatus.cancelled;
}
