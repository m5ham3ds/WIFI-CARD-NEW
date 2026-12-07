import 'dart:math' as math;

import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/sensitive_data_redactor.dart';
import '../../../core/security/voucher_code_protector.dart';
import '../../../core/storage/app_database.dart';
import '../../history/data/audit_repository.dart';
import '../domain/voucher.dart';
import '../domain/voucher_draft.dart';
import '../domain/voucher_generation_settings.dart';
import '../domain/voucher_import_batch.dart';

class DuplicateVoucherException implements Exception {
  const DuplicateVoucherException();

  @override
  String toString() => 'This voucher is already present in the local inventory.';
}

class VoucherRepository {
  VoucherRepository(
    this._database, {
    required VoucherCodeProtector codeProtector,
    AuditRepository? auditRepository,
  })  : _codeProtector = codeProtector,
        _auditRepository = auditRepository ?? AuditRepository(_database);

  final AppDatabase _database;
  final VoucherCodeProtector _codeProtector;
  final AuditRepository _auditRepository;

  Future<Voucher> addIssuedVoucher({
    required String code,
    String? batchId,
    String? routerProfileId,
    String sourceLabel = 'manual',
    String notes = '',
  }) async {
    final db = await _database.database;
    final existingFingerprintRows = await db.rawQuery(
      'SELECT code_fingerprint FROM vouchers '
      'UNION SELECT code_fingerprint FROM voucher_drafts',
    );
    final currentCount = existingFingerprintRows.length;

    final protected = await _codeProtector.protect(
      code,
      hasExistingRecords: currentCount > 0,
    );
    final now = DateTime.now();
    final id = const Uuid().v4();

    final voucher = Voucher(
      id: id,
      batchId: batchId,
      routerProfileId: routerProfileId,
      maskedCode: protected.maskedHint,
      localState: VoucherLocalState.available,
      verificationStatus: VoucherVerificationStatus.unknown,
      sourceLabel: SensitiveDataRedactor.redact(sourceLabel),
      notes: SensitiveDataRedactor.redact(notes),
      createdAt: now,
      updatedAt: now,
    );

    await db.transaction((txn) async {
      final duplicate = await txn.query(
        'vouchers',
        columns: ['id'],
        where: 'code_fingerprint = ?',
        whereArgs: [protected.fingerprint],
        limit: 1,
      );
      final duplicateDraft = await txn.query(
        'voucher_drafts',
        columns: ['id'],
        where: 'code_fingerprint = ?',
        whereArgs: [protected.fingerprint],
        limit: 1,
      );
      if (duplicate.isNotEmpty || duplicateDraft.isNotEmpty) {
        throw const DuplicateVoucherException();
      }

      await txn.insert('vouchers', {
        'id': id,
        'batch_id': batchId,
        'router_profile_id': routerProfileId,
        'code_ciphertext': protected.ciphertext,
        'code_nonce': protected.nonce,
        'code_mac': protected.mac,
        'code_fingerprint': protected.fingerprint,
        'code_hint': protected.maskedHint,
        'local_state': VoucherLocalState.available.name,
        'verification_status': VoucherVerificationStatus.unknown.name,
        'verification_source': null,
        'verified_at': null,
        'issuance_confirmed': 0,
        'issuance_source': null,
        'provider_reference': null,
        'issued_at': null,
        'generation_batch_id': null,
        'source_label': SensitiveDataRedactor.redact(sourceLabel),
        'notes': SensitiveDataRedactor.redact(notes),
        'created_at': now.millisecondsSinceEpoch,
        'updated_at': now.millisecondsSinceEpoch,
      });

      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'voucher',
        entityId: id,
        action: 'issued_voucher_added',
        summary: 'Issued voucher added to local inventory',
        safeMetadata: {
          'masked_code': protected.maskedHint,
          'source': sourceLabel,
        },
      );
    });

    return voucher;
  }


  /// Creates a locally encrypted draft batch. It never sends codes to a
  /// router. Previously created batches and issued vouchers are preserved.
  Future<VoucherDraftBatch> createDraftBatch({
    required String routerProfileId,
    required String routerName,
    required VoucherGenerationSettings settings,
  }) async {
    if (routerProfileId.trim().isEmpty || routerName.trim().isEmpty) {
      throw const FormatException('A valid router profile is required.');
    }
    if (settings.routerProfileId != routerProfileId) {
      throw const FormatException('The generation settings belong to another router.');
    }
    settings.validate();

    final db = await _database.database;
    final existingRows = await db.rawQuery(
      'SELECT code_fingerprint FROM vouchers '
      'UNION SELECT code_fingerprint FROM voucher_drafts',
    );
    final knownFingerprints = <String>{
      for (final row in existingRows) row['code_fingerprint']! as String,
    };
    final hasExistingRecords = knownFingerprints.isNotEmpty;
    final alphabet = settings.charset.runes.toList(growable: false);
    var codeSpace = BigInt.one;
    for (var index = 0; index < settings.codeLength; index++) {
      codeSpace *= BigInt.from(alphabet.length);
    }
    final random = math.Random.secure();
    final prepared = <ProtectedVoucherCode>[];
    final attemptedCodes = <String>{};
    final uniqueTarget = codeSpace < BigInt.from(settings.count)
        ? codeSpace.toInt()
        : settings.count;
    final maxUniqueAttempts = uniqueTarget * 50 + 50;
    var attempts = 0;

    // Generate as many unique values as this suffix space can provide. If
    // the request is larger, fill the remaining slots with repeated values.
    while (prepared.length < uniqueTarget &&
        attempts < maxUniqueAttempts) {
      attempts++;
      final suffix = String.fromCharCodes(
        List<int>.generate(
          settings.codeLength,
          (_) => alphabet[random.nextInt(alphabet.length)],
          growable: false,
        ),
      );
      final code = settings.prefix + suffix;
      if (!attemptedCodes.add(code)) continue;

      final protected = await _codeProtector.protect(
        code,
        hasExistingRecords: hasExistingRecords,
      );
      if (knownFingerprints.add(protected.fingerprint)) {
        prepared.add(protected);
      }
    }

    // Exhausted code space or existing inventory collisions: keep the user's
    // requested quantity instead of rejecting their settings.
    while (prepared.length < settings.count) {
      final suffix = String.fromCharCodes(
        List<int>.generate(
          settings.codeLength,
          (_) => alphabet[random.nextInt(alphabet.length)],
          growable: false,
        ),
      );
      final code = settings.prefix + suffix;
      prepared.add(
        await _codeProtector.protect(
          code,
          hasExistingRecords: hasExistingRecords,
        ),
      );
    }

    final batch = VoucherDraftBatch(
      id: const Uuid().v4(),
      routerProfileId: routerProfileId,
      routerNameSnapshot: routerName,
      prefix: settings.prefix,
      codeLength: settings.codeLength,
      requestedCount: settings.count,
      charset: settings.charset,
      createdAt: DateTime.now(),
    );

    await db.transaction((txn) async {
      await txn.insert('voucher_generation_batches', {
        'id': batch.id,
        'router_profile_id': batch.routerProfileId,
        'router_name_snapshot': batch.routerNameSnapshot,
        'prefix': batch.prefix,
        'code_length': batch.codeLength,
        'requested_count': batch.requestedCount,
        'charset': batch.charset,
        'created_at': batch.createdAt.millisecondsSinceEpoch,
      });
      for (final protected in prepared) {
        await txn.insert('voucher_drafts', {
          'id': const Uuid().v4(),
          'batch_id': batch.id,
          'code_ciphertext': protected.ciphertext,
          'code_nonce': protected.nonce,
          'code_mac': protected.mac,
          'code_fingerprint': protected.fingerprint,
          'code_hint': protected.maskedHint,
          'created_at': batch.createdAt.millisecondsSinceEpoch,
        });
      }
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'voucher_draft_batch',
        entityId: batch.id,
        action: 'generated',
        summary: 'Encrypted voucher draft batch generated',
        safeMetadata: {
          'router_profile_id': routerProfileId,
          'draft_count': prepared.length,
          'code_length': settings.codeLength,
        },
      );
    });
    return batch;
  }


  /// Creates only the batch metadata for a live test. Voucher codes are
  /// generated later, one at a time, when the native engine requests them.
  Future<VoucherDraftBatch> createIncrementalDraftBatch({
    required String routerProfileId,
    required String routerName,
    required VoucherGenerationSettings settings,
  }) async {
    if (routerProfileId.trim().isEmpty || routerName.trim().isEmpty) {
      throw const FormatException('A valid router profile is required.');
    }
    if (settings.routerProfileId != routerProfileId) {
      throw const FormatException('The generation settings belong to another router.');
    }
    settings.validate();

    final db = await _database.database;
    final batch = VoucherDraftBatch(
      id: const Uuid().v4(),
      routerProfileId: routerProfileId,
      routerNameSnapshot: routerName,
      prefix: settings.prefix,
      codeLength: settings.codeLength,
      requestedCount: settings.count,
      charset: settings.charset,
      createdAt: DateTime.now(),
    );
    await db.transaction((txn) async {
      await txn.insert('voucher_generation_batches', {
        'id': batch.id,
        'router_profile_id': batch.routerProfileId,
        'router_name_snapshot': batch.routerNameSnapshot,
        'prefix': batch.prefix,
        'code_length': batch.codeLength,
        'requested_count': batch.requestedCount,
        'charset': batch.charset,
        'created_at': batch.createdAt.millisecondsSinceEpoch,
      });
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'voucher_draft_batch',
        entityId: batch.id,
        action: 'incremental_generation_started',
        summary: 'Incremental voucher generation started for a live test session',
        safeMetadata: {
          'router_profile_id': routerProfileId,
          'requested_count': settings.count,
          'code_length': settings.codeLength,
        },
      );
    });
    return batch;
  }

  /// Generates one code, encrypts it and commits its draft row before returning
  /// plaintext to Android. The router therefore cannot receive a card that
  /// does not already exist in the local batch.
  Future<VoucherDraftSecret?> generateNextDraftForTesting({
    required String batchId,
    required VoucherGenerationSettings settings,
  }) async {
    final db = await _database.database;
    final batches = await db.query(
      'voucher_generation_batches',
      columns: [
        'router_profile_id',
        'prefix',
        'code_length',
        'requested_count',
        'charset',
      ],
      where: 'id = ?',
      whereArgs: [batchId],
      limit: 1,
    );
    if (batches.isEmpty) {
      throw StateError('The live voucher batch no longer exists.');
    }
    final batch = batches.single;
    if (batch['router_profile_id'] != settings.routerProfileId ||
        batch['prefix'] != settings.prefix ||
        batch['code_length'] != settings.codeLength ||
        batch['requested_count'] != settings.count ||
        batch['charset'] != settings.charset) {
      throw const FormatException('Generation settings no longer match the active batch.');
    }

    final existingCountRows = await db.rawQuery(
      'SELECT COUNT(*) AS total FROM voucher_drafts WHERE batch_id = ?',
      [batchId],
    );
    if ((existingCountRows.single['total'] as int? ?? 0) >= settings.count) {
      return null;
    }

    final inventoryRows = await db.rawQuery(
      'SELECT (SELECT COUNT(*) FROM vouchers) + '
      '(SELECT COUNT(*) FROM voucher_drafts) AS total',
    );
    final hasExistingRecords = (inventoryRows.single['total'] as int? ?? 0) > 0;
    final alphabet = settings.charset.runes.toList(growable: false);
    final random = math.Random.secure();

    Future<String?> persistCandidate(
      ProtectedVoucherCode protected, {
      required bool allowDuplicate,
    }) async {
      final draftId = const Uuid().v4();
      final inserted = await db.transaction((txn) async {
        final lockedBatch = await txn.query(
          'voucher_generation_batches',
          columns: ['router_profile_id', 'requested_count'],
          where: 'id = ?',
          whereArgs: [batchId],
          limit: 1,
        );
        if (lockedBatch.isEmpty ||
            lockedBatch.single['router_profile_id'] != settings.routerProfileId) {
          throw StateError('The live voucher batch is no longer valid.');
        }

        final rows = await txn.rawQuery(
          'SELECT COUNT(*) AS total FROM voucher_drafts WHERE batch_id = ?',
          [batchId],
        );
        final count = rows.single['total'] as int? ?? 0;
        if (count >= (lockedBatch.single['requested_count'] as int)) {
          return false;
        }

        if (!allowDuplicate) {
          final duplicates = await txn.rawQuery(
            'SELECT code_fingerprint FROM vouchers WHERE code_fingerprint = ? '
            'UNION SELECT code_fingerprint FROM voucher_drafts WHERE code_fingerprint = ? '
            'LIMIT 1',
            [protected.fingerprint, protected.fingerprint],
          );
          if (duplicates.isNotEmpty) return false;
        }

        await txn.insert('voucher_drafts', {
          'id': draftId,
          'batch_id': batchId,
          'code_ciphertext': protected.ciphertext,
          'code_nonce': protected.nonce,
          'code_mac': protected.mac,
          'code_fingerprint': protected.fingerprint,
          'code_hint': protected.maskedHint,
          'created_at': DateTime.now().millisecondsSinceEpoch,
        });
        return true;
      });
      return inserted ? draftId : null;
    }

    ProtectedVoucherCode? fallbackProtected;
    String? fallbackCode;
    for (var attempt = 0; attempt < 128; attempt++) {
      final suffix = String.fromCharCodes(
        List<int>.generate(
          settings.codeLength,
          (_) => alphabet[random.nextInt(alphabet.length)],
          growable: false,
        ),
      );
      final code = settings.prefix + suffix;
      final protected = await _codeProtector.protect(
        code,
        hasExistingRecords: hasExistingRecords,
      );
      fallbackProtected ??= protected;
      fallbackCode ??= code;

      final draftId = await persistCandidate(
        protected,
        allowDuplicate: false,
      );
      if (draftId != null) {
        return VoucherDraftSecret(draftId: draftId, code: code);
      }

      final latestCountRows = await db.rawQuery(
        'SELECT COUNT(*) AS total FROM voucher_drafts WHERE batch_id = ?',
        [batchId],
      );
      if ((latestCountRows.single['total'] as int? ?? 0) >= settings.count) {
        return null;
      }
    }

    // Preserve the existing generator behavior when the character space is
    // exhausted: repeated codes still receive separate draft IDs and results.
    final fallbackId = await persistCandidate(
      fallbackProtected!,
      allowDuplicate: true,
    );
    if (fallbackId == null) return null;
    return VoucherDraftSecret(
      draftId: fallbackId,
      code: fallbackCode!,
    );
  }

  Future<List<VoucherDraftBatch>> getDraftBatches({
    String? routerProfileId,
    int limit = 50,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      'voucher_generation_batches',
      where: routerProfileId == null ? null : 'router_profile_id = ?',
      whereArgs: routerProfileId == null ? null : [routerProfileId],
      orderBy: 'created_at DESC',
      limit: limit.clamp(1, 200).toInt(),
    );
    return rows.map(VoucherDraftBatch.fromDatabaseMap).toList(growable: false);
  }

  Future<VoucherDraftBatch?> getDraftBatchById(String batchId) async {
    final db = await _database.database;
    final rows = await db.query(
      'voucher_generation_batches',
      where: 'id = ?',
      whereArgs: [batchId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return VoucherDraftBatch.fromDatabaseMap(rows.single);
  }

  /// Reveals draft values for one explicitly authorized issuance call.
  /// Callers must validate the target router and connector before invoking it.

  /// Atomically reserves a generation batch for its one automatic issuance
  /// attempt. An in-progress or indeterminate batch cannot be resubmitted.
  Future<bool> claimDraftBatchForIssuance({
    required String batchId,
    required String issuerId,
  }) async {
    final db = await _database.database;
    final changed = await db.update(
      'voucher_generation_batches',
      {
        'issuance_state': 'in_progress',
        'issuance_attempted_at': DateTime.now().millisecondsSinceEpoch,
        'issuer_id': SensitiveDataRedactor.redact(issuerId),
      },
      where: "id = ? AND issuance_state = 'pending'",
      whereArgs: [batchId],
    );
    return changed == 1;
  }

  /// Persists the final provider result and transfers only provider-confirmed
  /// draft rows into the issued inventory in one transaction.
  Future<void> finalizeDraftBatchIssuance({
    required String batchId,
    required String issuerId,
    required String state,
    required List<VoucherDraftIssueConfirmation> confirmedItems,
  }) async {
    const validStates = {'completed', 'partial', 'rejected', 'indeterminate'};
    if (!validStates.contains(state)) {
      throw ArgumentError.value(state, 'state');
    }

    final db = await _database.database;
    await db.transaction((txn) async {
      final batches = await txn.query(
        'voucher_generation_batches',
        columns: ['router_profile_id', 'issuance_state'],
        where: 'id = ?',
        whereArgs: [batchId],
        limit: 1,
      );
      if (batches.isEmpty) throw StateError('Voucher draft batch not found.');
      if (batches.single['issuance_state'] != 'in_progress') {
        throw StateError('Voucher draft batch is not awaiting a result.');
      }
      final routerProfileId = batches.single['router_profile_id']! as String;
      final now = DateTime.now().millisecondsSinceEpoch;
      final seen = <String>{};

      for (final confirmation in confirmedItems) {
        if (!seen.add(confirmation.draftId)) {
          throw const FormatException('Duplicate confirmed draft identifier.');
        }
        final rows = await txn.query(
          'voucher_drafts',
          where: 'id = ? AND batch_id = ?',
          whereArgs: [confirmation.draftId, batchId],
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException('Confirmed draft does not belong to this batch.');
        }
        final draft = rows.single;
        final existing = await txn.query(
          'vouchers',
          columns: ['id'],
          where: 'code_fingerprint = ?',
          whereArgs: [draft['code_fingerprint']],
          limit: 1,
        );
        if (existing.isNotEmpty) {
          throw const DuplicateVoucherException();
        }
        await txn.insert('vouchers', {
          'id': const Uuid().v4(),
          'batch_id': null,
          'router_profile_id': routerProfileId,
          'code_ciphertext': draft['code_ciphertext'],
          'code_nonce': draft['code_nonce'],
          'code_mac': draft['code_mac'],
          'code_fingerprint': draft['code_fingerprint'],
          'code_hint': draft['code_hint'],
          'local_state': VoucherLocalState.available.name,
          'verification_status': VoucherVerificationStatus.unknown.name,
          'verification_source': null,
          'verified_at': null,
          'issuance_confirmed': 1,
          'issuance_source': 'official_admin_api:${SensitiveDataRedactor.redact(issuerId)}',
          'provider_reference': confirmation.providerReference == null
              ? null
              : SensitiveDataRedactor.redact(confirmation.providerReference!),
          'issued_at': now,
          'generation_batch_id': batchId,
          'source_label': 'official_admin_api',
          'notes': '',
          'created_at': now,
          'updated_at': now,
        });
      }

      await txn.update(
        'voucher_generation_batches',
        {'issuance_state': state},
        where: 'id = ?',
        whereArgs: [batchId],
      );
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'voucher_issuance_batch',
        entityId: batchId,
        action: 'result_recorded',
        summary: 'Documented router voucher issuance result recorded',
        safeMetadata: {
          'issuer': SensitiveDataRedactor.redact(issuerId),
          'state': state,
          'confirmed_count': confirmedItems.length,
        },
      );
    });
  }

  /// Returns plaintext only for vouchers whose issuance was confirmed by a
  /// registered provider adapter and whose router matches the session target.
  Future<List<VoucherVerificationSecret>> getVoucherCodesForVerification({
    required String routerProfileId,
    required List<String> voucherIds,
  }) async {
    if (voucherIds.isEmpty || voucherIds.length > 500) {
      throw const FormatException('Select between 1 and 500 vouchers.');
    }
    if (voucherIds.toSet().length != voucherIds.length) {
      throw const FormatException('The selected voucher list contains duplicates.');
    }

    final db = await _database.database;
    final placeholders = List.filled(voucherIds.length, '?').join(',');
    final rows = await db.rawQuery(
      'SELECT id, code_ciphertext, code_nonce, code_mac, '
      'issuance_confirmed, router_profile_id FROM vouchers '
      'WHERE id IN ($placeholders)',
      voucherIds,
    );
    if (rows.length != voucherIds.length ||
        rows.any((row) =>
            row['issuance_confirmed'] != 1 ||
            row['router_profile_id'] != routerProfileId)) {
      throw const VoucherNotEligibleForVerificationException();
    }

    final byId = {for (final row in rows) row['id']! as String: row};
    final secrets = <VoucherVerificationSecret>[];
    for (final id in voucherIds) {
      final row = byId[id]!;
      secrets.add(
        VoucherVerificationSecret(
          voucherId: id,
          code: await _codeProtector.reveal(
            ciphertext: row['code_ciphertext']! as String,
            nonce: row['code_nonce']! as String,
            mac: row['code_mac']! as String,
          ),
        ),
      );
    }
    return List.unmodifiable(secrets);
  }

  /// Reveals a generated draft batch for one legacy router test session.
  /// Plaintext codes are short-lived in memory and are never stored in the
  /// legacy session/result tables.
  Future<List<VoucherDraftSecret>> getDraftCodesForTesting(
    String batchId,
  ) => getDraftCodesForIssuance(batchId);

  Future<List<VoucherDraftSecret>> getDraftCodesForIssuance(
    String batchId,
  ) async {
    final drafts = await getDraftsByBatch(batchId);
    final secrets = <VoucherDraftSecret>[];
    for (final draft in drafts) {
      secrets.add(
        VoucherDraftSecret(
          draftId: draft.id,
          code: await revealDraftCode(draft.id),
        ),
      );
    }
    return List.unmodifiable(secrets);
  }

  Future<List<VoucherDraft>> getDraftsByBatch(String batchId) async {
    final db = await _database.database;
    final rows = await db.query(
      'voucher_drafts',
      where: 'batch_id = ?',
      whereArgs: [batchId],
      orderBy: 'created_at ASC, id ASC',
      limit: 9999,
    );
    return rows.map(VoucherDraft.fromDatabaseMap).toList(growable: false);
  }

  Future<String> revealDraftCode(String draftId) async {
    final db = await _database.database;
    final rows = await db.query(
      'voucher_drafts',
      columns: ['code_ciphertext', 'code_nonce', 'code_mac'],
      where: 'id = ?',
      whereArgs: [draftId],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Voucher draft not found.');
    final row = rows.single;
    return _codeProtector.reveal(
      ciphertext: row['code_ciphertext']! as String,
      nonce: row['code_nonce']! as String,
      mac: row['code_mac']! as String,
    );
  }

  Future<List<Voucher>> getAll({
    VoucherLocalState? localState,
    String? batchId,
    int limit = 500,
  }) async {
    final db = await _database.database;
    final clauses = <String>[];
    final args = <Object?>[];

    if (localState != null) {
      clauses.add('local_state = ?');
      args.add(localState.name);
    }
    if (batchId != null) {
      clauses.add('batch_id = ?');
      args.add(batchId);
    }

    final rows = await db.query(
      'vouchers',
      where: clauses.isEmpty ? null : clauses.join(' AND '),
      whereArgs: args.isEmpty ? null : args,
      orderBy: 'created_at DESC',
      limit: limit.clamp(1, 2000).toInt(),
    );
    return rows.map(_voucherFromRow).toList(growable: false);
  }

  /// Lists only vouchers whose issuance was confirmed by a registered
  /// administrative adapter for this exact router profile.
  Future<List<Voucher>> getIssuedConfirmedForRouter(
    String routerProfileId, {
    int limit = 500,
  }) async {
    final db = await _database.database;
    final rows = await db.query(
      'vouchers',
      where: 'router_profile_id = ? AND issuance_confirmed = 1',
      whereArgs: [routerProfileId],
      orderBy: 'issued_at DESC, created_at DESC',
      limit: limit.clamp(1, 500).toInt(),
    );
    return rows.map(_voucherFromRow).toList(growable: false);
  }

  Future<Voucher?> getById(String id) async {
    final db = await _database.database;
    final rows = await db.query(
      'vouchers',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return _voucherFromRow(rows.single);
  }

  /// Reveals a code only when the caller explicitly requests it.
  /// The code is never included in Voucher objects or audit records.
  /// Re-encrypts a code during a confirmed backup restore using this
  /// installation's secure vault. Existing encrypted records are never
  /// re-keyed or overwritten by this method.
  Future<ProtectedVoucherCode> protectCodeForBackupRestore(String code) async {
    final db = await _database.database;
    final rows = await db.rawQuery(
      'SELECT code_fingerprint FROM vouchers '
      'UNION SELECT code_fingerprint FROM voucher_drafts',
    );
    return _codeProtector.protect(
      code,
      hasExistingRecords: rows.isNotEmpty,
    );
  }

  Future<String> revealCode(String id) async {
    final db = await _database.database;
    final rows = await db.query(
      'vouchers',
      columns: ['code_ciphertext', 'code_nonce', 'code_mac'],
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) throw StateError('Voucher not found.');

    final row = rows.single;
    return _codeProtector.reveal(
      ciphertext: row['code_ciphertext']! as String,
      nonce: row['code_nonce']! as String,
      mac: row['code_mac']! as String,
    );
  }

  Future<void> updateLocalState(
    String id,
    VoucherLocalState state,
  ) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      final changed = await txn.update(
        'vouchers',
        {
          'local_state': state.name,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      if (changed == 0) throw StateError('Voucher not found.');

      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'voucher',
        entityId: id,
        action: 'local_state_changed',
        summary: 'Voucher local inventory state changed',
        safeMetadata: {'local_state': state.name},
      );
    });
  }

  Future<VoucherImportBatch> createImportBatch({
    required String sourceName,
    String sourceLabel = '',
    required int totalRows,
  }) async {
    if (sourceName.trim().isEmpty) {
      throw ArgumentError.value(sourceName, 'sourceName');
    }
    if (totalRows < 0) throw RangeError.value(totalRows, 'totalRows');

    final db = await _database.database;
    final now = DateTime.now();
    final batch = VoucherImportBatch(
      id: const Uuid().v4(),
      sourceName: sourceName.trim(),
      sourceLabel: SensitiveDataRedactor.redact(sourceLabel.trim()),
      status: VoucherImportBatchStatus.pending,
      totalRows: totalRows,
      acceptedRows: 0,
      duplicateRows: 0,
      rejectedRows: 0,
      createdAt: now,
    );

    await db.transaction((txn) async {
      await txn.insert('voucher_import_batches', {
        'id': batch.id,
        'source_name': batch.sourceName,
        'source_label': batch.sourceLabel,
        'status': batch.status.databaseValue,
        'total_rows': batch.totalRows,
        'accepted_rows': 0,
        'duplicate_rows': 0,
        'rejected_rows': 0,
        'created_at': now.millisecondsSinceEpoch,
        'completed_at': null,
      });
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'voucher_import_batch',
        entityId: batch.id,
        action: 'created',
        summary: 'Voucher import batch created',
        safeMetadata: {
          'source': batch.sourceLabel,
          'total_rows': batch.totalRows,
        },
      );
    });
    return batch;
  }

  /// Imports a complete file in one SQLite transaction after protecting
  /// codes. Each row is classified as accepted, duplicate or rejected.
  /// The returned batch retains counts even when the database transaction fails.
  Future<VoucherImportBatch> importCodes({
    required String sourceName,
    required String sourceLabel,
    required List<String?> codes,
  }) async {
    if (sourceName.trim().isEmpty) {
      throw ArgumentError.value(sourceName, 'sourceName');
    }
    if (codes.isEmpty) {
      throw const FormatException('Import file contains no rows.');
    }
    if (codes.length > 5000) {
      throw const FormatException('Import file contains more than 5000 rows.');
    }

    final db = await _database.database;
    final existingFingerprintRows = await db.rawQuery(
      'SELECT code_fingerprint FROM vouchers '
      'UNION SELECT code_fingerprint FROM voucher_drafts',
    );
    final existingCount = existingFingerprintRows.length;

    final prepared = <ProtectedVoucherCode>[];
    var rejectedRows = 0;
    for (final rawCode in codes) {
      final code = rawCode?.trim() ?? '';
      if (code.isEmpty || code.length > 256) {
        rejectedRows++;
        continue;
      }

      try {
        prepared.add(
          await _codeProtector.protect(
            code,
            hasExistingRecords: existingCount > 0,
          ),
        );
      } on FormatException {
        rejectedRows++;
      }
    }

    final batch = await createImportBatch(
      sourceName: sourceName,
      sourceLabel: sourceLabel,
      totalRows: codes.length,
    );

    var acceptedRows = 0;
    var duplicateRows = 0;
    var failed = false;

    try {
      await db.transaction((txn) async {
        final existingRows = await txn.rawQuery(
          'SELECT code_fingerprint FROM vouchers '
          'UNION SELECT code_fingerprint FROM voucher_drafts',
        );
        final knownFingerprints = <String>{
          for (final row in existingRows)
            row['code_fingerprint']! as String,
        };

        for (final protected in prepared) {
          if (!knownFingerprints.add(protected.fingerprint)) {
            duplicateRows++;
            continue;
          }

          final id = const Uuid().v4();
          final now = DateTime.now().millisecondsSinceEpoch;
          await txn.insert('vouchers', {
            'id': id,
            'batch_id': batch.id,
            'router_profile_id': null,
            'code_ciphertext': protected.ciphertext,
            'code_nonce': protected.nonce,
            'code_mac': protected.mac,
            'code_fingerprint': protected.fingerprint,
            'code_hint': protected.maskedHint,
            'local_state': VoucherLocalState.available.name,
            'verification_status': VoucherVerificationStatus.unknown.name,
            'verification_source': null,
            'verified_at': null,
            'issuance_confirmed': 0,
            'issuance_source': null,
            'provider_reference': null,
            'issued_at': null,
            'generation_batch_id': null,
            'source_label': SensitiveDataRedactor.redact(sourceLabel),
            'notes': '',
            'created_at': now,
            'updated_at': now,
          });
          acceptedRows++;
        }

        final status = (duplicateRows > 0 || rejectedRows > 0)
            ? VoucherImportBatchStatus.completedWithErrors
            : VoucherImportBatchStatus.completed;
        final completedAt = DateTime.now().millisecondsSinceEpoch;

        await txn.update(
          'voucher_import_batches',
          {
            'status': status.databaseValue,
            'accepted_rows': acceptedRows,
            'duplicate_rows': duplicateRows,
            'rejected_rows': rejectedRows,
            'completed_at': completedAt,
          },
          where: 'id = ?',
          whereArgs: [batch.id],
        );

        await _auditRepository.insertInTransaction(
          txn,
          entityType: 'voucher_import_batch',
          entityId: batch.id,
          action: 'completed',
          summary: 'Voucher import batch completed',
          safeMetadata: {
            'status': status.databaseValue,
            'accepted_rows': acceptedRows,
            'duplicate_rows': duplicateRows,
            'rejected_rows': rejectedRows,
          },
        );
      });
    } catch (_) {
      failed = true;
      acceptedRows = 0;
      duplicateRows = 0;
      rejectedRows = codes.length;
      await completeImportBatch(
        id: batch.id,
        acceptedRows: acceptedRows,
        duplicateRows: duplicateRows,
        rejectedRows: rejectedRows,
        failed: true,
      );
    }

    final status = failed
        ? VoucherImportBatchStatus.failed
        : (duplicateRows > 0 || rejectedRows > 0
            ? VoucherImportBatchStatus.completedWithErrors
            : VoucherImportBatchStatus.completed);

    return VoucherImportBatch(
      id: batch.id,
      sourceName: batch.sourceName,
      sourceLabel: batch.sourceLabel,
      status: status,
      totalRows: codes.length,
      acceptedRows: acceptedRows,
      duplicateRows: duplicateRows,
      rejectedRows: rejectedRows,
      createdAt: batch.createdAt,
      completedAt: DateTime.now(),
    );
  }

  Future<void> completeImportBatch({
    required String id,
    required int acceptedRows,
    required int duplicateRows,
    required int rejectedRows,
    bool failed = false,
  }) async {
    if (acceptedRows < 0 || duplicateRows < 0 || rejectedRows < 0) {
      throw const FormatException('Import row counts cannot be negative.');
    }

    final db = await _database.database;
    await db.transaction((txn) async {
      final rows = await txn.query(
        'voucher_import_batches',
        columns: ['total_rows'],
        where: 'id = ?',
        whereArgs: [id],
        limit: 1,
      );
      if (rows.isEmpty) throw StateError('Import batch not found.');

      final totalRows = rows.single['total_rows']! as int;
      final classifiedRows = acceptedRows + duplicateRows + rejectedRows;
      if (classifiedRows > totalRows ||
          (!failed && classifiedRows != totalRows)) {
        throw const FormatException(
          'A completed batch must classify every row; a failed batch may remain partial.',
        );
      }

      final status = failed
          ? VoucherImportBatchStatus.failed
          : (duplicateRows > 0 || rejectedRows > 0
              ? VoucherImportBatchStatus.completedWithErrors
              : VoucherImportBatchStatus.completed);
      final now = DateTime.now().millisecondsSinceEpoch;

      await txn.update(
        'voucher_import_batches',
        {
          'status': status.databaseValue,
          'accepted_rows': acceptedRows,
          'duplicate_rows': duplicateRows,
          'rejected_rows': rejectedRows,
          'completed_at': now,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await _auditRepository.insertInTransaction(
        txn,
        entityType: 'voucher_import_batch',
        entityId: id,
        action: 'completed',
        summary: 'Voucher import batch processing completed',
        safeMetadata: {
          'status': status.databaseValue,
          'accepted_rows': acceptedRows,
          'duplicate_rows': duplicateRows,
          'rejected_rows': rejectedRows,
        },
      );
    });
  }

  Voucher _voucherFromRow(Map<String, Object?> row) => Voucher(
        id: row['id']! as String,
        batchId: row['batch_id'] as String?,
        routerProfileId: row['router_profile_id'] as String?,
        maskedCode: row['code_hint']! as String,
        localState: VoucherLocalState.fromDatabase(row['local_state']! as String),
        verificationStatus: VoucherVerificationStatus.fromDatabase(
          row['verification_status']! as String,
        ),
        verificationSource: row['verification_source'] as String?,
        verifiedAt: (row['verified_at'] as int?) == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(row['verified_at']! as int),
        issuanceConfirmed: row['issuance_confirmed'] == 1,
        issuanceSource: row['issuance_source'] as String?,
        providerReference: row['provider_reference'] as String?,
        issuedAt: (row['issued_at'] as int?) == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(row['issued_at']! as int),
        generationBatchId: row['generation_batch_id'] as String?,
        sourceLabel: row['source_label']! as String,
        notes: row['notes']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
      );
}


class VoucherNotEligibleForVerificationException implements Exception {
  const VoucherNotEligibleForVerificationException();

  @override
  String toString() => 'Only provider-confirmed vouchers for the selected router may be verified.';
}
