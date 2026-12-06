import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'app_database.dart';

/// Exports and clears operational history without touching router profiles,
/// voucher inventory, generated drafts, settings, or stored credentials.
class DataManagementService {
  DataManagementService(this._database);

  final AppDatabase _database;

  Future<int> clearHistory() async {
    final db = await _database.database;
    return db.transaction((txn) async {
      final activeOperations = await txn.query(
        'admin_operations',
        columns: ['id'],
        where: "status IN ('queued', 'running')",
        limit: 1,
      );
      final activeVerification = await txn.query(
        'verification_sessions',
        columns: ['id'],
        where: "status = 'running'",
        limit: 1,
      );
      final activeLegacy = await txn.query(
        'legacy_test_sessions',
        columns: ['id'],
        where: "status IN ('queued', 'running', 'paused', 'waiting_wifi', 'cancelling')",
        limit: 1,
      );
      if (activeOperations.isNotEmpty ||
          activeVerification.isNotEmpty ||
          activeLegacy.isNotEmpty) {
        throw StateError('Stop active work before clearing history.');
      }

      var removed = 0;
      removed += await txn.delete('legacy_test_results');
      removed += await txn.delete('verification_session_items');
      removed += await txn.delete('operation_events');
      removed += await txn.delete('legacy_test_sessions');
      removed += await txn.delete('verification_sessions');
      removed += await txn.delete('admin_operations');
      removed += await txn.delete('audit_events');
      return removed;
    });
  }

  Future<String> exportHistoryJson() async {
    final db = await _database.database;
    final legacySessions = await db.query(
      'legacy_test_sessions',
      columns: [
        'id', 'router_name_snapshot', 'status', 'requested_count',
        'completed_count', 'success_count', 'failure_count', 'technical_count',
        'message', 'created_at', 'started_at', 'finished_at',
      ],
      orderBy: 'created_at DESC',
      limit: 10000,
    );
    final legacyResults = await db.query(
      'legacy_test_results',
      columns: [
        'session_id', 'state', 'category', 'sub_reason', 'message',
        'duration_ms', 'success_reason', 'tested_at',
      ],
      orderBy: 'tested_at DESC',
      limit: 50000,
    );
    final verificationSessions = await db.query(
      'verification_sessions',
      columns: [
        'id', 'verifier_id', 'status', 'requested_count', 'valid_count',
        'invalid_count', 'suspended_count', 'unknown_count', 'created_at',
        'started_at', 'finished_at',
      ],
      orderBy: 'created_at DESC',
      limit: 10000,
    );
    final verificationItems = await db.rawQuery(
      'SELECT si.session_id, v.code_hint AS masked_code, si.result_status, '
      'si.safe_message, si.verified_at '
      'FROM verification_session_items si '
      'INNER JOIN vouchers v ON v.id = si.voucher_id '
      'ORDER BY si.verified_at DESC LIMIT 50000',
    );
    final operations = await db.query(
      'admin_operations',
      columns: [
        'id', 'operation_type', 'title', 'status', 'source_label',
        'router_name_snapshot', 'completed_items', 'total_items',
        'result_summary', 'created_at', 'started_at', 'finished_at',
      ],
      orderBy: 'created_at DESC',
      limit: 10000,
    );
    final operationEvents = await db.query(
      'operation_events',
      columns: ['operation_id', 'level', 'event_code', 'message', 'created_at'],
      orderBy: 'created_at DESC',
      limit: 50000,
    );
    final auditEvents = await db.query(
      'audit_events',
      columns: ['entity_type', 'action', 'summary', 'created_at'],
      orderBy: 'created_at DESC',
      limit: 50000,
    );

    return const JsonEncoder.withIndent('  ').convert({
      'format': 'WIFI_CARD_HISTORY_EXPORT',
      'version': 1,
      'exported_at': DateTime.now().toUtc().toIso8601String(),
      'privacy': {
        'full_voucher_codes_included': false,
        'router_credentials_included': false,
        'device_lock_material_included': false,
        'router_profiles_or_voucher_inventory_included': false,
      },
      'history': {
        'legacy_test_sessions': legacySessions,
        'legacy_test_results': legacyResults,
        'verification_sessions': verificationSessions,
        'verification_session_items': verificationItems,
        'administrative_operations': operations,
        'operation_events': operationEvents,
        'audit_events': auditEvents,
      },
    });
  }
}
