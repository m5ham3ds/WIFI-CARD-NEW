import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/storage/app_database.dart';
import '../../../core/security/sensitive_data_redactor.dart';
import '../../../core/security/voucher_code_protector.dart';

class LegacyTestSessionRecord {
  const LegacyTestSessionRecord({
    required this.id,
    required this.routerProfileId,
    required this.routerName,
    required this.batchId,
    required this.status,
    required this.requestedCount,
    required this.completedCount,
    required this.successCount,
    required this.failureCount,
    required this.technicalCount,
    required this.twoDevicesCount,
    required this.batchPrefix,
    required this.batchCodeLength,
    required this.batchCharset,
    required this.message,
    required this.createdAt,
    required this.startedAt,
    required this.finishedAt,
  });

  final String id;
  final String routerProfileId;
  final String routerName;
  final String batchId;
  final String status;
  final int requestedCount;
  final int completedCount;
  final int successCount;
  final int failureCount;
  final int technicalCount;
  final int twoDevicesCount;
  final String batchPrefix;
  final int batchCodeLength;
  final String batchCharset;
  final String message;
  final DateTime createdAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  factory LegacyTestSessionRecord.fromMap(Map<String, Object?> row) {
    DateTime? date(Object? value) => value is int
        ? DateTime.fromMillisecondsSinceEpoch(value)
        : null;
    return LegacyTestSessionRecord(
      id: row['id']! as String,
      routerProfileId: row['router_profile_id']! as String,
      routerName: row['router_name_snapshot']! as String,
      batchId: row['generation_batch_id']! as String,
      status: row['status']! as String,
      requestedCount: row['requested_count']! as int,
      completedCount: row['completed_count']! as int,
      successCount: row['success_count']! as int,
      failureCount: row['failure_count']! as int,
      technicalCount: row['technical_count']! as int,
      twoDevicesCount: row['two_devices_count'] as int? ?? 0,
      batchPrefix: row['batch_prefix'] as String? ?? '',
      batchCodeLength: row['batch_code_length'] as int? ?? 0,
      batchCharset: row['batch_charset'] as String? ?? '',
      message: row['message'] as String? ?? '',
      createdAt: date(row['created_at'])!,
      startedAt: date(row['started_at']),
      finishedAt: date(row['finished_at']),
    );
  }
}

class LegacyTestResultRecord {
  const LegacyTestResultRecord({
    required this.id,
    required this.sessionId,
    required this.draftId,
    required this.code,
    required this.state,
    required this.category,
    required this.subReason,
    required this.message,
    required this.durationMs,
    required this.successReason,
    required this.testedAt,
  });

  final String id;
  final String sessionId;
  final String draftId;
  final String code;
  final String state;
  final String category;
  final String subReason;
  final String message;
  final int durationMs;
  final String? successReason;
  final DateTime testedAt;

  factory LegacyTestResultRecord.fromMap(Map<String, Object?> row) =>
      LegacyTestResultRecord(
        id: row['id']! as String,
        sessionId: row['session_id']! as String,
        draftId: row['draft_id']! as String,
        code: row['code'] as String? ?? row['code_hint'] as String? ?? '',
        state: row['state']! as String,
        category: row['category']! as String,
        subReason: row['sub_reason']! as String,
        message: row['message']! as String,
        durationMs: row['duration_ms']! as int,
        successReason: row['success_reason'] as String?,
        testedAt: DateTime.fromMillisecondsSinceEpoch(row['tested_at']! as int),
      );
}

/// Persists WebView test sessions and acknowledged per-card outcomes.
/// Codes remain encrypted in SQLite and are decrypted only when a caller
/// explicitly requests result details for on-screen display.
class LegacyTestRepository {
  LegacyTestRepository(
    this._database, {
    required VoucherCodeProtector codeProtector,
  }) : _codeProtector = codeProtector;

  final AppDatabase _database;
  final VoucherCodeProtector _codeProtector;

  static const _terminal = {
    'completed',
    'partial',
    'failed',
    'cancelled',
    'indeterminate',
  };

  Future<String> createSession({
    required String routerProfileId,
    required String routerName,
    required String batchId,
    bool incrementalGeneration = false,
  }) async {
    if (routerProfileId.trim().isEmpty ||
        routerName.trim().isEmpty ||
        batchId.trim().isEmpty) {
      throw const FormatException('A router profile and generated batch are required.');
    }
    final db = await _database.database;
    final id = const Uuid().v4();
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final batches = await txn.query(
        'voucher_generation_batches',
        columns: ['router_profile_id', 'requested_count'],
        where: 'id = ?',
        whereArgs: [batchId],
        limit: 1,
      );
      if (batches.isEmpty ||
          batches.single['router_profile_id'] != routerProfileId) {
        throw const FormatException('The generated batch does not belong to this router.');
      }
      final draftRows = await txn.rawQuery(
        'SELECT COUNT(*) AS total FROM voucher_drafts WHERE batch_id = ?',
        [batchId],
      );
      final count = draftRows.single['total'] as int? ?? 0;
      final requested = batches.single['requested_count'] as int? ?? 0;
      if (requested <= 0 ||
          (incrementalGeneration ? count != 0 : count != requested)) {
        throw const FormatException(
          'The generated batch is not in the expected state for this session.',
        );
      }
      await txn.insert('legacy_test_sessions', {
        'id': id,
        'router_profile_id': routerProfileId,
        'router_name_snapshot': routerName,
        'generation_batch_id': batchId,
        'status': 'queued',
        'requested_count': requested,
        'completed_count': 0,
        'success_count': 0,
        'failure_count': 0,
        'technical_count': 0,
        'message': '',
        'created_at': now,
        'started_at': null,
        'finished_at': null,
      });
    });
    return id;
  }

  Future<bool> recordResult({
    required String sessionId,
    required String draftId,
    required String state,
    required String category,
    required String subReason,
    required String message,
    required int durationMs,
    required String? successReason,
  }) async {
    const categories = {
      'SUCCESS',
      'FAILURE',
      'TIMEOUT',
      'NETWORK_ERROR',
      'ENGINE_ERROR',
    };
    if (!categories.contains(category) ||
        sessionId.trim().isEmpty ||
        draftId.trim().isEmpty) {
      return false;
    }

    final db = await _database.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      final sessions = await txn.query(
        'legacy_test_sessions',
        columns: ['generation_batch_id', 'status'],
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (sessions.isEmpty) return false;
      final status = sessions.single['status']! as String;
      if (_terminal.contains(status)) return false;

      final drafts = await txn.rawQuery(
        'SELECT d.id FROM voucher_drafts d '
        'INNER JOIN voucher_generation_batches b ON b.id = d.batch_id '
        'WHERE d.id = ? AND b.id = ?',
        [draftId, sessions.single['generation_batch_id']],
      );
      if (drafts.isEmpty) return false;

      final existing = await txn.query(
        'legacy_test_results',
        columns: ['id'],
        where: 'session_id = ? AND draft_id = ?',
        whereArgs: [sessionId, draftId],
        limit: 1,
      );
      if (existing.isNotEmpty) return true;

      await txn.insert('legacy_test_results', {
        'id': const Uuid().v4(),
        'session_id': sessionId,
        'draft_id': draftId,
        'state': state,
        'category': category,
        'sub_reason': subReason,
        'message': SensitiveDataRedactor.redact(message),
        'duration_ms': durationMs.clamp(0, 86400000).toInt(),
        'success_reason': successReason,
        'tested_at': now,
      });

      final totals = await txn.rawQuery(
        'SELECT '
        'COUNT(*) AS completed, '
        "SUM(CASE WHEN category = 'SUCCESS' THEN 1 ELSE 0 END) AS successes, "
        "SUM(CASE WHEN category = 'FAILURE' THEN 1 ELSE 0 END) AS failures, "
        "SUM(CASE WHEN category IN ('TIMEOUT','NETWORK_ERROR','ENGINE_ERROR') THEN 1 ELSE 0 END) AS technical "
        'FROM legacy_test_results WHERE session_id = ?',
        [sessionId],
      );
      final row = totals.single;
      await txn.update(
        'legacy_test_sessions',
        {
          'status': 'running',
          'started_at': now,
          'completed_count': row['completed'] as int? ?? 0,
          'success_count': row['successes'] as int? ?? 0,
          'failure_count': row['failures'] as int? ?? 0,
          'technical_count': row['technical'] as int? ?? 0,
        },
        where: "id = ? AND status NOT IN ('completed','partial','failed','cancelled','indeterminate')",
        whereArgs: [sessionId],
      );
      return true;
    });
  }

  Future<void> updateSessionState({
    required String sessionId,
    required String state,
    String message = '',
  }) async {
    const supported = {
      'queued',
      'running',
      'paused',
      'waiting_wifi',
      'completed',
      'partial',
      'failed',
      'cancelled',
      'indeterminate',
    };
    if (!supported.contains(state)) throw ArgumentError.value(state, 'state');

    final db = await _database.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'legacy_test_sessions',
        columns: ['status'],
        where: 'id = ?',
        whereArgs: [sessionId],
        limit: 1,
      );
      if (rows.isEmpty) return;
      final current = rows.single['status']! as String;
      if (_terminal.contains(current)) return;
      final values = <String, Object?>{
        'status': state,
        'message': message,
      };
      if (state == 'running') values['started_at'] = now;
      if (_terminal.contains(state)) values['finished_at'] = now;
      await txn.update(
        'legacy_test_sessions',
        values,
        where: 'id = ?',
        whereArgs: [sessionId],
      );
    });
  }

  static const _sessionSelect = '''
    SELECT
      s.*,
      COALESCE(b.prefix, '') AS batch_prefix,
      COALESCE(b.code_length, 0) AS batch_code_length,
      COALESCE(b.charset, '') AS batch_charset,
      (
        SELECT COUNT(*)
        FROM legacy_test_results r
        WHERE r.session_id = s.id
          AND r.category = 'SUCCESS'
          AND (
            r.sub_reason = 'TWO_DEVICES_SUCCESS'
            OR r.success_reason = 'TWO_DEVICES_ACTIVE_CARD'
          )
      ) AS two_devices_count
    FROM legacy_test_sessions s
    LEFT JOIN voucher_generation_batches b
      ON b.id = s.generation_batch_id
  ''';

  Future<LegacyTestSessionRecord?> getSession(String id) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      '$_sessionSelect WHERE s.id = ? LIMIT 1',
      [id],
    );
    return rows.isEmpty ? null : LegacyTestSessionRecord.fromMap(rows.single);
  }

  Future<List<LegacyTestSessionRecord>> getRecentSessions({int limit = 5000}) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      '$_sessionSelect ORDER BY s.created_at DESC LIMIT ?',
      [limit.clamp(1, 5000).toInt()],
    );
    return rows.map(LegacyTestSessionRecord.fromMap).toList(growable: false);
  }

  Future<List<LegacyTestResultRecord>> getResults(String sessionId) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT r.*, d.code_hint, d.code_ciphertext, d.code_nonce, d.code_mac '
      'FROM legacy_test_results r '
      'INNER JOIN voucher_drafts d ON d.id = r.draft_id '
      'WHERE r.session_id = ? ORDER BY r.tested_at ASC, r.id ASC',
      [sessionId],
    );

    final results = <LegacyTestResultRecord>[];
    for (final row in rows) {
      var displayCode = row['code_hint'] as String? ?? '';
      final ciphertext = row['code_ciphertext'] as String?;
      final nonce = row['code_nonce'] as String?;
      final mac = row['code_mac'] as String?;
      if (ciphertext != null && nonce != null && mac != null) {
        try {
          displayCode = await _codeProtector.reveal(
            ciphertext: ciphertext,
            nonce: nonce,
            mac: mac,
          );
        } catch (_) {
          // Keep legacy masked hints available if secure-storage keys are
          // temporarily unavailable; never overwrite the encrypted record.
        }
      }
      results.add(
        LegacyTestResultRecord.fromMap({...row, 'code': displayCode}),
      );
    }
    return results.toList(growable: false);
  }

  Future<void> recoverInterruptedSessions() async {
    final db = await _database.database;
    final now = DateTime.now().millisecondsSinceEpoch;
    await db.update(
      'legacy_test_sessions',
      {
        'status': 'indeterminate',
        'message': 'انقطعت عملية الاختبار قبل وصول تأكيد الإنهاء من محرك Android.',
        'finished_at': now,
      },
      where: "status IN ('queued','running','paused','waiting_wifi')",
    );
  }
}
