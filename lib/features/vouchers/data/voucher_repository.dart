import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../../core/security/sensitive_data_redactor.dart';
import '../../../core/security/voucher_code_protector.dart';
import '../../../core/storage/app_database.dart';
import '../../history/data/audit_repository.dart';
import '../domain/voucher.dart';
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
    final currentCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM vouchers'),
        ) ??
        0;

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
      if (duplicate.isNotEmpty) {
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
    final existingCount = Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM vouchers'),
        ) ??
        0;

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
        final existingRows = await txn.query(
          'vouchers',
          columns: ['code_fingerprint'],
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
        sourceLabel: row['source_label']! as String,
        notes: row['notes']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
      );
}
