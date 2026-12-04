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
  });

  final int routerProfiles;
  final int availableVouchers;
  final int openOperations;
  final int auditEvents;
  final List<AuditEvent> recentActivity;
}

class DashboardSummaryRepository {
  DashboardSummaryRepository(this._database);

  final AppDatabase _database;

  Future<DashboardSummary> load() async {
    final db = await _database.database;

    final routerCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM router_profiles WHERE is_active = 1'),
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
    );
  }
}
