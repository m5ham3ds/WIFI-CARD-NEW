import 'package:sqflite/sqflite.dart';

import 'app_database.dart';
import 'app_settings_repository.dart';

class RetentionResult {
  const RetentionResult({
    required this.deletedAuditEvents,
    required this.deletedOperations,
    required this.deletedVerificationSessions,
  });

  final int deletedAuditEvents;
  final int deletedOperations;
  final int deletedVerificationSessions;
}

/// Opt-in retention. A value of zero means retain indefinitely.
/// Voucher inventory and generation drafts are never removed by this service.
class RetentionService {
  RetentionService({
    required AppDatabase database,
    required AppSettingsRepository settings,
  })  : _database = database,
        _settings = settings;

  final AppDatabase _database;
  final AppSettingsRepository _settings;

  Future<RetentionResult> applyConfiguredRetention({DateTime? now}) async {
    final values = await _settings.loadAll();
    final auditDays = _days(values['audit_retention_days']);
    final operationDays = _days(values['operation_retention_days']);
    if (auditDays == 0 && operationDays == 0) {
      return const RetentionResult(
        deletedAuditEvents: 0,
        deletedOperations: 0,
        deletedVerificationSessions: 0,
      );
    }

    final timestamp = (now ?? DateTime.now()).millisecondsSinceEpoch;
    int cutoffFor(int days) =>
        timestamp - Duration(days: days).inMilliseconds;

    final db = await _database.database;
    return db.transaction((txn) async {
      var deletedAuditEvents = 0;
      var deletedOperations = 0;
      var deletedVerificationSessions = 0;

      if (operationDays > 0) {
        final cutoff = cutoffFor(operationDays);
        deletedVerificationSessions = await txn.delete(
          'verification_sessions',
          where: "status IN ('completed', 'partial', 'indeterminate', 'failed') AND created_at < ?",
          whereArgs: [cutoff],
        );
        // Running and queued work is always retained.
        deletedOperations = await txn.delete(
          'admin_operations',
          where: "status IN ('completed', 'failed', 'cancelled') AND created_at < ?",
          whereArgs: [cutoff],
        );
      }

      if (auditDays > 0) {
        deletedAuditEvents = await txn.delete(
          'audit_events',
          where: 'created_at < ?',
          whereArgs: [cutoffFor(auditDays)],
        );
      }

      return RetentionResult(
        deletedAuditEvents: deletedAuditEvents,
        deletedOperations: deletedOperations,
        deletedVerificationSessions: deletedVerificationSessions,
      );
    });
  }

  int _days(String? raw) {
    final value = int.tryParse(raw ?? '') ?? 0;
    if (value <= 0) return 0;
    // Bound corrupted or manually edited settings to a reasonable maximum.
    return value.clamp(1, 3650).toInt();
  }
}
