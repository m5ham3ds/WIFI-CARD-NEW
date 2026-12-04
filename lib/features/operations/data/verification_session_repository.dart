import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/sensitive_data_redactor.dart';
import '../../../core/storage/app_database.dart';
import '../../history/data/audit_repository.dart';
import '../../integrations/domain/router_voucher_verifier.dart';
import '../domain/verification_session.dart';

class VerificationSessionRepository {
  VerificationSessionRepository(
    this._database, {
    required AuditRepository auditRepository,
  }) : _auditRepository = auditRepository;

  final AppDatabase _database;
  final AuditRepository _auditRepository;

  Future<VerificationSession> create({
    required String routerProfileId,
    required String verifierId,
    required int requestedCount,
  }) async {
    if (requestedCount < 1 || requestedCount > 500) {
      throw RangeError.range(requestedCount, 1, 500, 'requestedCount');
    }
    final db = await _database.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final session = VerificationSession(
      id: const Uuid().v4(),
      routerProfileId: routerProfileId,
      verifierId: SensitiveDataRedactor.redact(verifierId),
      status: VerificationSessionStatus.running,
      requestedCount: requestedCount,
      validCount: 0,
      invalidCount: 0,
      suspendedCount: 0,
      unknownCount: 0,
      createdAt: DateTime.fromMillisecondsSinceEpoch(now),
      startedAt: DateTime.fromMillisecondsSinceEpoch(now),
    );
    await db.transaction((txn) async {
      await txn.insert('verification_sessions', {
        'id': session.id,
        'router_profile_id': session.routerProfileId,
        'verifier_id': session.verifierId,
        'status': session.status.name,
        'requested_count': requestedCount,
        'valid_count': 0,
        'invalid_count': 0,
        'suspended_count': 0,
        'unknown_count': 0,
        'created_at': now,
        'started_at': now,
        'finished_at': null,
      });
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'verification_session',
        entityId: session.id,
        action: 'created',
        summary: 'Authorized verification session created',
        safeMetadata: {
          'router_profile_id': routerProfileId,
          'verifier': session.verifierId,
          'requested_count': requestedCount,
        },
      );
    });
    return session;
  }

  Future<void> complete({
    required String sessionId,
    required VerificationSessionStatus status,
    required List<RouterVoucherVerificationItemResult> items,
  }) async {
    if (status != VerificationSessionStatus.completed &&
        status != VerificationSessionStatus.partial) {
      throw ArgumentError.value(status, 'status');
    }
    final db = await _database.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'verification_sessions',
        columns: ['requested_count', 'status', 'verifier_id', 'router_profile_id'],
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (rows.isEmpty || rows.single['status'] != 'running') {
        throw StateError('Verification session is not running.');
      }
      final requested = rows.single['requested_count']! as int;
      if (items.length != requested ||
          items.map((item) => item.voucherId).toSet().length != requested) {
        throw const FormatException('Verification response is incomplete or duplicated.');
      }

      final routerProfileId = rows.single['router_profile_id']! as String;
      final ids = items.map((item) => item.voucherId).toList(growable: false);
      final placeholders = List.filled(ids.length, '?').join(',');
      final eligible = await txn.rawQuery(
        'SELECT id FROM vouchers WHERE id IN ($placeholders) '
        'AND issuance_confirmed = 1 AND router_profile_id = ?',
        [...ids, routerProfileId],
      );
      if (eligible.length != requested) {
        throw StateError('Session contains a voucher not confirmed for this router.');
      }

      var valid = 0;
      var invalid = 0;
      var suspended = 0;
      var unknown = 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      final verifierId = rows.single['verifier_id']! as String;

      for (final item in items) {
        switch (item.status) {
          case VoucherVerificationItemStatus.valid:
            valid++;
            break;
          case VoucherVerificationItemStatus.invalid:
            invalid++;
            break;
          case VoucherVerificationItemStatus.suspended:
            suspended++;
            break;
          case VoucherVerificationItemStatus.unknown:
            unknown++;
            break;
        }
        await txn.update(
          'vouchers',
          {
            'verification_status': item.status.name,
            'verification_source': verifierId,
            'verified_at': now,
            'updated_at': now,
          },
          where: 'id = ? AND issuance_confirmed = 1 AND router_profile_id = ?',
          whereArgs: [item.voucherId, routerProfileId],
        );
        await txn.insert('verification_session_items', {
          'id': const Uuid().v4(),
          'session_id': sessionId,
          'voucher_id': item.voucherId,
          'result_status': item.status.name,
          'safe_message': SensitiveDataRedactor.redact(item.safeMessage),
          'provider_reference': item.providerReference == null
              ? null
              : SensitiveDataRedactor.redact(item.providerReference!),
          'verified_at': now,
        });
      }

      await txn.update(
        'verification_sessions',
        {
          'status': status.name,
          'valid_count': valid,
          'invalid_count': invalid,
          'suspended_count': suspended,
          'unknown_count': unknown,
          'finished_at': now,
        },
        where: 'id = ?',
        whereArgs: [sessionId],
      );
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'verification_session',
        entityId: sessionId,
        action: 'completed',
        summary: 'Authorized verification session completed',
        safeMetadata: {
          'status': status.name,
          'valid': valid,
          'invalid': invalid,
          'suspended': suspended,
          'unknown': unknown,
        },
      );
    });
  }

  Future<void> markUncertain({
    required String sessionId,
    required VerificationSessionStatus status,
  }) async {
    if (status != VerificationSessionStatus.indeterminate &&
        status != VerificationSessionStatus.failed) {
      throw ArgumentError.value(status, 'status');
    }
    final db = await _database.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'verification_sessions',
        {'status': status.name, 'finished_at': now},
        where: "id = ? AND status = 'running'",
        whereArgs: [sessionId],
      );
      if (changed != 1) throw StateError('Verification session is not running.');
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'verification_session',
        entityId: sessionId,
        action: status.name,
        summary: 'Verification ended without per-voucher evidence',
        safeMetadata: {'status': status.name},
      );
    });
  }

  Future<List<VerificationSession>> getRecent({int limit = 100}) async {
    final db = await _database.database;
    final rows = await db.query(
      'verification_sessions',
      orderBy: 'created_at DESC',
      limit: limit.clamp(1, 500).toInt(),
    );
    return rows.map(VerificationSession.fromDatabaseMap).toList(growable: false);
  }
}
