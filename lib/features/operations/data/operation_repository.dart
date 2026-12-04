import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/sensitive_data_redactor.dart';
import '../../../core/storage/app_database.dart';
import '../domain/admin_operation.dart';

abstract interface class OperationRepository {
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
      routerNameSnapshot: routerNameSnapshot,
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
        'router_name_snapshot': routerNameSnapshot,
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
        message: 'Administrative operation created',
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
      final existing = await txn.query(
        'admin_operations',
        columns: ['status', 'started_at'],
        where: 'id = ?',
        whereArgs: [operationId],
        limit: 1,
      );
      if (existing.isEmpty) throw StateError('Administrative operation not found.');

      final oldStatus = AdminOperationStatus.fromDatabase(
        existing.single['status']! as String,
      );
      if (_isTerminal(oldStatus)) {
        throw StateError('A completed operation cannot be changed.');
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      final values = <String, Object?>{
        'status': status.name,
        'completed_items': completedItems,
        'total_items': totalItems,
        if (resultSummary != null)
          'result_summary': SensitiveDataRedactor.redact(resultSummary),
        if (status == AdminOperationStatus.running &&
            existing.single['started_at'] == null)
          'started_at': now,
        if (_isTerminal(status)) 'finished_at': now,
      };

      await txn.update(
        'admin_operations',
        values,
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
      'event_code': eventCode,
      'message': SensitiveDataRedactor.redact(message),
      'metadata_json': safeMetadata == null
          ? null
          : SensitiveDataRedactor.redact(jsonEncode(safeMetadata)),
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  bool _isTerminal(AdminOperationStatus status) =>
      status == AdminOperationStatus.completed ||
      status == AdminOperationStatus.failed ||
      status == AdminOperationStatus.cancelled;
}
