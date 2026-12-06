import 'dart:convert';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:sqflite/sqflite.dart';

import '../../features/vouchers/data/voucher_repository.dart';
import 'app_database.dart';

/// Password-protected, portable backup.
///
/// Router credentials and platform PIN/keystore material are deliberately
/// excluded. Voucher codes are revealed only while constructing the encrypted
/// envelope and are re-encrypted with the current device's vault on restore.
class BackupService {
  BackupService({
    required AppDatabase database,
    required VoucherRepository vouchers,
  })  : _database = database,
        _vouchers = vouchers;

  static const String formatId = 'WIFI_CARD_ENCRYPTED_BACKUP';
  static const int formatVersion = 1;
  static const int kdfIterations = 310000;
  static const int maxPackageBytes = 50 * 1024 * 1024;
  static const int maxRows = 200000;
  static const String _aad = 'wifi-card:backup:v1';

  final AppDatabase _database;
  final VoucherRepository _vouchers;
  final AesGcm _cipher = AesGcm.with256bits();
  final Pbkdf2 _kdf = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: kdfIterations,
    bits: 256,
  );

  static const List<String> _tables = [
    'app_settings',
    'router_profiles',
    'voucher_import_batches',
    'router_voucher_settings',
    'voucher_generation_batches',
    'vouchers',
    'voucher_drafts',
    'admin_operations',
    'operation_events',
    'audit_events',
    'verification_sessions',
    'verification_session_items',
  ];

  static const List<String> _deleteOrder = [
    'verification_session_items',
    'verification_sessions',
    'voucher_drafts',
    'vouchers',
    'operation_events',
    'audit_events',
    'admin_operations',
    'voucher_generation_batches',
    'router_voucher_settings',
    'voucher_import_batches',
    'router_profiles',
    'app_settings',
  ];

  static const List<String> _insertOrder = [
    'app_settings',
    'router_profiles',
    'voucher_import_batches',
    'router_voucher_settings',
    'voucher_generation_batches',
    'admin_operations',
    'vouchers',
    'voucher_drafts',
    'operation_events',
    'audit_events',
    'verification_sessions',
    'verification_session_items',
  ];

  Future<String> createEncryptedBackup(String password) async {
    _validatePassword(password);
    final db = await _database.database;
    await _ensureNoRunningWork(db);

    final tables = <String, Object?>{};
    var totalRows = 0;
    for (final table in _tables) {
      final rows = await db.query(table);
      totalRows += rows.length;
      if (totalRows > maxRows) {
        throw StateError('The backup exceeds the supported total row limit.');
      }
      tables[table] = rows.map((row) => Map<String, Object?>.from(row)).toList();
    }

    final voucherRows = (tables['vouchers']! as List)
        .cast<Map<String, Object?>>();
    for (final row in voucherRows) {
      row['backup_code'] = await _vouchers.revealCode(row['id']! as String);
      row.remove('code_ciphertext');
      row.remove('code_nonce');
      row.remove('code_mac');
      row.remove('code_fingerprint');
    }

    final draftRows = (tables['voucher_drafts']! as List)
        .cast<Map<String, Object?>>();
    for (final row in draftRows) {
      row['backup_code'] = await _vouchers.revealDraftCode(row['id']! as String);
      row.remove('code_ciphertext');
      row.remove('code_nonce');
      row.remove('code_mac');
      row.remove('code_fingerprint');
    }

    final payload = jsonEncode({
      'format': formatId,
      'version': formatVersion,
      'schema_version': AppDatabase.schemaVersion,
      'created_at': DateTime.now().toUtc().toIso8601String(),
      'tables': tables,
      'security': {
        'router_credentials_included': false,
        'device_lock_material_included': false,
        'voucher_codes_reencrypted_on_restore': true,
      },
    });
    if (utf8.encode(payload).length > maxPackageBytes) {
      throw const FormatException('Backup contents exceed the supported package size.');
    }
    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final key = await _derive(password, salt);
    final box = await _cipher.encrypt(
      utf8.encode(payload),
      secretKey: key,
      nonce: nonce,
      aad: utf8.encode(_aad),
    );
    final packageText = jsonEncode({
      'format': formatId,
      'version': formatVersion,
      'kdf': 'PBKDF2-HMAC-SHA256',
      'iterations': kdfIterations,
      'salt': base64Encode(salt),
      'nonce': base64Encode(nonce),
      'ciphertext': base64Encode(box.cipherText),
      'mac': base64Encode(box.mac.bytes),
    });
    if (utf8.encode(packageText).length > maxPackageBytes) {
      throw const FormatException('Encrypted backup exceeds the supported package size.');
    }
    return packageText;
  }

  /// Replaces local application data only after the caller has explicitly
  /// confirmed replacement. Existing router credentials are not touched.
  Future<void> restoreEncryptedBackup({
    required String packageText,
    required String password,
    required bool confirmReplaceExistingData,
  }) async {
    _validatePassword(password);
    if (!confirmReplaceExistingData) {
      throw StateError('Restore requires explicit confirmation to replace local data.');
    }
    if (utf8.encode(packageText).length > maxPackageBytes) {
      throw const FormatException('Backup package exceeds the supported size.');
    }

    final decodedEnvelope = jsonDecode(packageText);
    if (decodedEnvelope is! Map<String, dynamic> ||
        decodedEnvelope['format'] != formatId ||
        decodedEnvelope['version'] != formatVersion ||
        decodedEnvelope['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        decodedEnvelope['iterations'] != kdfIterations) {
      throw const FormatException('Unsupported or malformed backup package.');
    }

    final salt = _decodeFixed(decodedEnvelope['salt'], 16);
    final nonce = _decodeFixed(decodedEnvelope['nonce'], 12);
    final ciphertext = _decodeBase64(decodedEnvelope['ciphertext']);
    final mac = _decodeFixed(decodedEnvelope['mac'], 16);
    final key = await _derive(password, salt);
    final clear = await _cipher.decrypt(
      SecretBox(ciphertext, nonce: nonce, mac: Mac(mac)),
      secretKey: key,
      aad: utf8.encode(_aad),
    );

    final payload = jsonDecode(utf8.decode(clear));
    if (payload is! Map<String, dynamic> ||
        payload['format'] != formatId ||
        payload['version'] != formatVersion ||
        payload['schema_version'] != AppDatabase.schemaVersion ||
        payload['tables'] is! Map<String, dynamic>) {
      throw const FormatException('Backup contents are incompatible with this app version.');
    }
    final sourceTables = payload['tables'] as Map<String, dynamic>;
    final rowsByTable = <String, List<Map<String, Object?>>>{};
    var rowCount = 0;
    for (final table in _tables) {
      final rawRows = sourceTables[table];
      if (rawRows is! List) {
        throw FormatException('Backup is missing table: $table');
      }
      final rows = <Map<String, Object?>>[];
      for (final raw in rawRows) {
        if (raw is! Map) {
          throw FormatException('Invalid row in table: $table');
        }
        rows.add(Map<String, Object?>.from(raw));
        rowCount++;
        if (rowCount > maxRows) {
          throw const FormatException('Backup contains too many records.');
        }
      }
      rowsByTable[table] = rows;
    }

    // Re-encrypt all voucher material with the current device's secure vault
    // before touching existing database rows.
    final voucherRows = rowsByTable['vouchers']!;
    for (final row in voucherRows) {
      final code = row.remove('backup_code');
      if (code is! String || code.trim().isEmpty) {
        throw const FormatException('Backup contains an invalid issued voucher code.');
      }
      final protected = await _vouchers.protectCodeForBackupRestore(code);
      row.addAll({
        'code_ciphertext': protected.ciphertext,
        'code_nonce': protected.nonce,
        'code_mac': protected.mac,
        'code_fingerprint': protected.fingerprint,
      });
    }
    final draftRows = rowsByTable['voucher_drafts']!;
    for (final row in draftRows) {
      final code = row.remove('backup_code');
      if (code is! String || code.trim().isEmpty) {
        throw const FormatException('Backup contains an invalid voucher draft code.');
      }
      final protected = await _vouchers.protectCodeForBackupRestore(code);
      row.addAll({
        'code_ciphertext': protected.ciphertext,
        'code_nonce': protected.nonce,
        'code_mac': protected.mac,
        'code_fingerprint': protected.fingerprint,
      });
    }

    final db = await _database.database;
    await _ensureNoRunningWork(db);
    await db.transaction((txn) async {
      for (final table in _deleteOrder) {
        await txn.delete(table);
      }
      for (final table in _insertOrder) {
        for (final row in rowsByTable[table]!) {
          await txn.insert(table, row);
        }
      }
    });
  }

  Future<void> _ensureNoRunningWork(DatabaseExecutor db) async {
    final activeOperations = await db.query(
      'admin_operations',
      columns: ['id'],
      where: "status IN ('queued', 'running')",
      limit: 1,
    );
    final activeSessions = await db.query(
      'verification_sessions',
      columns: ['id'],
      where: "status = 'running'",
      limit: 1,
    );
    if (activeOperations.isNotEmpty || activeSessions.isNotEmpty) {
      throw StateError('Finish or safely stop active work before backing up or restoring.');
    }
  }

  Future<SecretKey> _derive(String password, List<int> salt) =>
      _kdf.deriveKey(
        secretKey: SecretKey(utf8.encode(password)),
        nonce: salt,
      );

  List<int> _randomBytes(int length) {
    final random = math.Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  List<int> _decodeBase64(Object? value) {
    if (value is! String) throw const FormatException('Invalid backup field.');
    try {
      return base64Decode(value);
    } catch (_) {
      throw const FormatException('Invalid backup encoding.');
    }
  }

  List<int> _decodeFixed(Object? value, int length) {
    final decoded = _decodeBase64(value);
    if (decoded.length != length) {
      throw const FormatException('Invalid cryptographic backup field length.');
    }
    return decoded;
  }

  void _validatePassword(String password) {
    if (password.length < 12 || password.length > 1024) {
      throw const FormatException('Backup password must contain at least 12 characters.');
    }
  }
}
