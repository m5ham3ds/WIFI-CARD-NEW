import 'package:sqflite/sqflite.dart';

import '../../../core/storage/app_database.dart';
import '../domain/history_entry.dart';

abstract interface class HistoryRepository {
  Future<List<HistoryEntry>> getRecent({int limit = 300});
}

class SqliteHistoryRepository implements HistoryRepository {
  SqliteHistoryRepository(this._database);

  final AppDatabase _database;

  @override
  Future<List<HistoryEntry>> getRecent({int limit = 300}) async {
    final db = await _database.database;
    final safeLimit = limit.clamp(1, 1000).toInt();

    final auditRows = await db.query(
      'audit_events',
      orderBy: 'created_at DESC',
      limit: safeLimit,
    );

    final operationRows = await db.rawQuery(
      'SELECT '
      'oe.id AS event_id, '
      'oe.operation_id AS operation_id, '
      'oe.level AS level, '
      'oe.event_code AS event_code, '
      'oe.message AS message, '
      'oe.metadata_json AS metadata_json, '
      'oe.created_at AS created_at, '
      'ao.title AS operation_title, '
      'ao.operation_type AS operation_type, '
      'ao.status AS operation_status '
      'FROM operation_events oe '
      'LEFT JOIN admin_operations ao ON ao.id = oe.operation_id '
      'ORDER BY oe.created_at DESC '
      'LIMIT ?',
      [safeLimit],
    );

    final merged = <HistoryEntry>[
      ...auditRows.map(_auditEntry),
      ...operationRows.map(_operationEntry),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return merged.take(safeLimit).toList(growable: false);
  }

  HistoryEntry _auditEntry(Map<String, Object?> row) {
    final action = row['action']! as String;
    final entityType = row['entity_type']! as String;
    return HistoryEntry(
      id: 'audit:${row['id']}',
      source: HistoryEntrySource.audit,
      title: entityType,
      summary: row['summary']! as String,
      entityType: entityType,
      entityId: row['entity_id']! as String,
      action: action,
      metadataJson: row['metadata_json'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      level: _auditLevel(action),
    );
  }

  HistoryEntry _operationEntry(Map<String, Object?> row) {
    final levelName = row['level'] as String? ?? 'info';
    final level = HistoryEntryLevel.values.firstWhere(
      (value) => value.name == levelName,
      orElse: () => HistoryEntryLevel.info,
    );

    return HistoryEntry(
      id: 'operation:${row['event_id']}',
      source: HistoryEntrySource.operation,
      title: row['operation_title'] as String? ?? 'Administrative operation',
      summary: row['message']! as String,
      entityType: row['operation_type'] as String? ?? 'operation',
      entityId: row['operation_id']! as String,
      action: row['event_code']! as String,
      metadataJson: row['metadata_json'] as String?,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      level: level,
      operationStatus: row['operation_status'] as String?,
    );
  }

  HistoryEntryLevel _auditLevel(String action) {
    final value = action.toLowerCase();
    if (value.contains('delete') || value.contains('failed')) {
      return HistoryEntryLevel.warning;
    }
    return HistoryEntryLevel.info;
  }
}
