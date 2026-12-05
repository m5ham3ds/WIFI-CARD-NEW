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

  /// Persists one response immediately so later interruption cannot erase it.
  /// Only provider-confirmed vouchers belonging to this router are eligible.
  Future<void> recordItemResult({
    required String sessionId,
    required RouterVoucherVerificationItemResult item,
  }) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final sessions = await txn.query(
        'verification_sessions',
        columns: ['status', 'router_profile_id', 'verifier_id'],
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (sessions.isEmpty || sessions.single['status'] != 'running') {
        throw StateError('Verification session is not running.');
      }

      final routerProfileId =
          sessions.single['router_profile_id']! as String;
      final eligible = await txn.query(
        'vouchers',
        columns: ['id'],
        where: 'id = ? AND issuance_confirmed = 1 AND router_profile_id = ?',
        whereArgs: [item.voucherId, routerProfileId],
        limit: 1,
      );
      if (eligible.isEmpty) {
        throw StateError(
          'Result does not belong to a provider-confirmed voucher for this router.',
        );
      }

      final now = DateTime.now().millisecondsSinceEpoch;
      final verifierId = sessions.single['verifier_id']! as String;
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

      final counter = switch (item.status) {
        VoucherVerificationItemStatus.valid => 'valid_count',
        VoucherVerificationItemStatus.invalid => 'invalid_count',
        VoucherVerificationItemStatus.suspended => 'suspended_count',
        VoucherVerificationItemStatus.unknown => 'unknown_count',
      };
      final changed = await txn.rawUpdate(
        'UPDATE verification_sessions SET $counter = $counter + 1 '
        "WHERE id = ? AND status = 'running'",
        [sessionId],
      );
      if (changed != 1) {
        throw StateError('Verification session changed while recording a result.');
      }
    });
  }

  /// Completes only after each requested voucher has one persisted result.
  Future<VerificationSessionStatus> finishRecorded({
    required String sessionId,
  }) async {
    final db = await _database.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'verification_sessions',
        columns: [
          'status',
          'requested_count',
          'valid_count',
          'invalid_count',
          'suspended_count',
          'unknown_count',
        ],
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (rows.isEmpty || rows.single['status'] != 'running') {
        throw StateError('Verification session is not running.');
      }

      final row = rows.single;
      final requested = row['requested_count']! as int;
      final itemRows = await txn.rawQuery(
        'SELECT COUNT(*) AS item_count FROM verification_session_items '
        'WHERE session_id = ?',
        [sessionId],
      );
      final itemCount = itemRows.single['item_count']! as int;
      if (itemCount != requested) {
        throw const FormatException(
          'A session cannot finish until every requested voucher has a stored result.',
        );
      }

      final unknown = row['unknown_count']! as int;
      final finalStatus = unknown == 0
          ? VerificationSessionStatus.completed
          : VerificationSessionStatus.partial;
      final now = DateTime.now().millisecondsSinceEpoch;
      await txn.update(
        'verification_sessions',
        {
          'status': finalStatus.name,
          'finished_at': now,
        },
        where: "id = ? AND status = 'running'",
        whereArgs: [sessionId],
      );
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'verification_session',
        entityId: sessionId,
        action: finalStatus.name,
        summary: 'Authorized verification session finalized',
        safeMetadata: {
          'valid': row['valid_count'],
          'invalid': row['invalid_count'],
          'suspended': row['suspended_count'],
          'unknown': unknown,
          'processed': itemCount,
        },
      );
      return finalStatus;
    });
  }

  /// Finalizes fully recorded sessions after process death; incomplete ones
  /// become indeterminate and are never sent again automatically.
  Future<int> recoverInterruptedSessions() async {
    final db = await _database.database;
    return db.transaction((txn) async {
      final rows = await txn.query(
        'verification_sessions',
        where: "status = 'running'",
      );
      final now = DateTime.now().millisecondsSinceEpoch;
      for (final row in rows) {
        final id = row['id']! as String;
        final requested = row['requested_count']! as int;
        final itemRows = await txn.rawQuery(
          'SELECT COUNT(*) AS item_count FROM verification_session_items '
          'WHERE session_id = ?',
          [id],
        );
        final itemCount = itemRows.single['item_count']! as int;
        final unknown = row['unknown_count']! as int;
        final recoveredStatus = itemCount == requested
            ? unknown == 0
                ? VerificationSessionStatus.completed
                : VerificationSessionStatus.partial
            : VerificationSessionStatus.indeterminate;

        await txn.update(
          'verification_sessions',
          {
            'status': recoveredStatus.name,
            'finished_at': now,
          },
          where: "id = ? AND status = 'running'",
          whereArgs: [id],
        );
        await _auditRepository.insertInTransaction(
          txn,
          entityType: 'verification_session',
          entityId: id,
          action: 'recovered_session',
          summary: itemCount == requested
              ? 'Interrupted session had all item results persisted and was finalized.'
              : 'Interrupted session was marked indeterminate; no remote request was repeated.',
          safeMetadata: {
            'requested': requested,
            'processed': itemCount,
            'status': recoveredStatus.name,
          },
        );
      }
      return rows.length;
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


  Future<List<VerificationSessionItem>> getItemsForSession(String sessionId) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT si.id AS id, si.voucher_id AS voucher_id, '
      'v.code_hint AS masked_code, si.result_status AS result_status, '
      'si.safe_message AS safe_message, si.provider_reference AS provider_reference, '
      'si.verified_at AS verified_at '
      'FROM verification_session_items si '
      'INNER JOIN vouchers v ON v.id = si.voucher_id '
      'WHERE si.session_id = ? ORDER BY si.verified_at ASC LIMIT 5000',
      [sessionId],
    );
    return rows.map(VerificationSessionItem.fromDatabaseMap).toList(growable: false);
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
