import 'package:sqflite/sqflite.dart';

import '../../../core/storage/app_database.dart';
import '../../history/domain/audit_event.dart';

class DashboardSummary {
  const DashboardSummary({
    required this.routerProfiles,
    required this.availableVouchers,
    required this.openOperations,
    required this.auditEvents,
    required this.recentActivity,
    required this.totalVerificationCount,
    required this.validVerificationCount,
    required this.invalidVerificationCount,
    required this.suspendedVerificationCount,
    required this.unknownVerificationCount,
    required this.draftCodeCount,
  });

  final int routerProfiles;
  final int availableVouchers;
  final int openOperations;
  final int auditEvents;
  final List<AuditEvent> recentActivity;
  final int totalVerificationCount;
  final int validVerificationCount;
  final int invalidVerificationCount;
  final int suspendedVerificationCount;
  final int unknownVerificationCount;
  final int draftCodeCount;
}

class DashboardSummaryRepository {
  DashboardSummaryRepository(this._database);

  final AppDatabase _database;

  Future<DashboardSummary> load() async {
    final db = await _database.database;

    final routerCount = Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM router_profiles WHERE is_active = 1',
          ),
        ) ??
        0;
    final voucherCount = Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM vouchers WHERE local_state = 'available'",
          ),
        ) ??
        0;
    final operationCount = Sqflite.firstIntValue(
          await db.rawQuery(
            "SELECT COUNT(*) FROM admin_operations WHERE status IN ('queued', 'running')",
          ),
        ) ??
        0;
    final auditCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM audit_events'),
        ) ??
        0;
    final draftCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM voucher_drafts'),
        ) ??
        0;

    final verificationRows = await db.rawQuery(
      'SELECT '
      'COALESCE(SUM(valid_count), 0) AS valid_count, '
      'COALESCE(SUM(invalid_count), 0) AS invalid_count, '
      'COALESCE(SUM(suspended_count), 0) AS suspended_count, '
      'COALESCE(SUM(unknown_count), 0) AS unknown_count '
      'FROM verification_sessions',
    );
    final verification = verificationRows.single;
    final valid = verification['valid_count']! as int;
    final invalid = verification['invalid_count']! as int;
    final suspended = verification['suspended_count']! as int;
    final unknown = verification['unknown_count']! as int;

    final recentRows = await db.query(
      'audit_events',
      orderBy: 'created_at DESC',
      limit: 5,
    );
    final recentActivity = recentRows.map((row) {
      return AuditEvent(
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
    }).toList(growable: false);

    return DashboardSummary(
      routerProfiles: routerCount,
      availableVouchers: voucherCount,
      openOperations: operationCount,
      auditEvents: auditCount,
      recentActivity: recentActivity,
      totalVerificationCount: valid + invalid + suspended + unknown,
      validVerificationCount: valid,
      invalidVerificationCount: invalid,
      suspendedVerificationCount: suspended,
      unknownVerificationCount: unknown,
      draftCodeCount: draftCount,
    );
  }
}
