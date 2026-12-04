import 'dart:convert';

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/sensitive_data_redactor.dart';
import '../../../core/storage/app_database.dart';
import '../domain/audit_event.dart';

class AuditRepository {
  AuditRepository(this._database);

  final AppDatabase _database;

  Future<void> record({
    required String entityType,
    required String entityId,
    required String action,
    required String summary,
    Map<String, Object?>? safeMetadata,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) => insertInTransaction(
          txn,
          entityType: entityType,
          entityId: entityId,
          action: action,
          summary: SensitiveDataRedactor.redact(summary),
          safeMetadata: safeMetadata,
        ));
  }

  Future<void> insertInTransaction(
    DatabaseExecutor executor, {
    required String entityType,
    required String entityId,
    required String action,
    required String summary,
    Map<String, Object?>? safeMetadata,
  }) async {
    final event = AuditEvent(
      id: const Uuid().v4(),
      entityType: entityType,
      entityId: entityId,
      action: action,
      summary: summary,
      metadataJson: safeMetadata == null
          ? null
          : SensitiveDataRedactor.redact(jsonEncode(safeMetadata)),
      createdAt: DateTime.now(),
    );

    await executor.insert('audit_events', {
      'id': event.id,
      'entity_type': event.entityType,
      'entity_id': event.entityId,
      'action': event.action,
      'summary': event.summary,
      'metadata_json': event.metadataJson,
      'created_at': event.createdAt.millisecondsSinceEpoch,
    });
  }

  Future<List<AuditEvent>> latest({int limit = 50}) async {
    final db = await _database.database;
    final rows = await db.query(
      'audit_events',
      orderBy: 'created_at DESC',
      limit: limit.clamp(1, 500).toInt(),
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  AuditEvent _fromRow(Map<String, Object?> row) => AuditEvent(
        id: row['id']! as String,
        entityType: row['entity_type']! as String,
        entityId: row['entity_id']! as String,
        action: row['action']! as String,
        summary: row['summary']! as String,
        metadataJson: row['metadata_json'] as String?,
        createdAt: DateTime.fromMillisecondsSinceEpoch(
          row['created_at']! as int,
        ),
      );
}
