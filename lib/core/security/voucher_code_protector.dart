import 'dart:convert';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class ProtectedVoucherCode {
  const ProtectedVoucherCode({
    required this.ciphertext,
    required this.nonce,
    required this.mac,
    required this.fingerprint,
    required this.maskedHint,
  });

  final String ciphertext;
  final String nonce;
  final String mac;
  final String fingerprint;
  final String maskedHint;
}

/// Encrypts voucher codes before they enter SQLite.
///
/// AES-GCM key material and random HMAC key bytes are kept
/// in platform secure storage. The keyed fingerprint allows duplicate
/// detection without storing a plaintext code or an unkeyed code hash.
class VoucherCodeProtector {
  VoucherCodeProtector({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _keyBundleName = 'vault.voucher-codes.key-bundle.v1';
  static const String _associatedData = 'wifi-card:voucher-code:v1';

  final FlutterSecureStorage _storage;
  final AesGcm _cipher = AesGcm.with256bits();
  final Hmac _fingerprintAlgorithm = Hmac.sha256();

  Future<({SecretKey encryptionKey, SecretKey fingerprintKey})>? _keysFuture;

  Future<ProtectedVoucherCode> protect(
    String value, {
    required bool hasExistingRecords,
  }) async {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      throw const FormatException('Voucher code cannot be empty.');
    }
    if (normalized.length > 256) {
      throw const FormatException('Voucher code is too long.');
    }

    final keys = await _loadKeys(hasExistingRecords: hasExistingRecords);
    final clearBytes = utf8.encode(normalized);

    final encrypted = await _cipher.encrypt(
      clearBytes,
      secretKey: keys.encryptionKey,
      aad: utf8.encode(_associatedData),
    );

    // Preserve case sensitivity. Different issued values must not be merged
    // merely because one source uses upper- and another lower-case characters.
    final fingerprint = await _fingerprintAlgorithm.calculateMac(
      utf8.encode(normalized),
      secretKey: keys.fingerprintKey,
    );

    return ProtectedVoucherCode(
      ciphertext: base64Encode(encrypted.cipherText),
      nonce: base64Encode(encrypted.nonce),
      mac: base64Encode(encrypted.mac.bytes),
      fingerprint: base64Encode(fingerprint.bytes),
      maskedHint: _mask(normalized),
    );
  }

  Future<String> reveal({
    required String ciphertext,
    required String nonce,
    required String mac,
  }) async {
    final keys = await _loadKeys(hasExistingRecords: true);
    final box = SecretBox(
      base64Decode(ciphertext),
      nonce: base64Decode(nonce),
      mac: Mac(base64Decode(mac)),
    );

    final clearBytes = await _cipher.decrypt(
      box,
      secretKey: keys.encryptionKey,
      aad: utf8.encode(_associatedData),
    );
    return utf8.decode(clearBytes);
  }

  Future<({SecretKey encryptionKey, SecretKey fingerprintKey})> _loadKeys({
    required bool hasExistingRecords,
  }) async {
    final pending = _keysFuture;
    if (pending != null) return pending;

    final opening = _createOrReadKeys(hasExistingRecords: hasExistingRecords);
    _keysFuture = opening;
    try {
      return await opening;
    } catch (_) {
      _keysFuture = null;
      rethrow;
    }
  }

  Future<({SecretKey encryptionKey, SecretKey fingerprintKey})>
      _createOrReadKeys({required bool hasExistingRecords}) async {
    final storedBundle = await _storage.read(key: _keyBundleName);

    if (storedBundle == null) {
      if (hasExistingRecords) {
        throw const VoucherVaultKeyUnavailableException();
      }

      final encryptionBytes =
          await (await _cipher.newSecretKey()).extractBytes();
      final random = math.Random.secure();
      final fingerprintBytes =
          List<int>.generate(32, (_) => random.nextInt(256));

      // One secure-storage entry avoids a half-written two-key state.
      await _storage.write(
        key: _keyBundleName,
        value: base64Encode([...encryptionBytes, ...fingerprintBytes]),
      );

      return (
        encryptionKey: SecretKey(encryptionBytes),
        fingerprintKey: SecretKey(fingerprintBytes),
      );
    }

    final bundle = base64Decode(storedBundle);
    if (bundle.length != 64) {
      throw const VoucherVaultKeyUnavailableException();
    }

    return (
      encryptionKey: SecretKey(bundle.sublist(0, 32)),
      fingerprintKey: SecretKey(bundle.sublist(32, 64)),
    );
  }

  String _mask(String value) {
    if (value.length <= 4) return '••••';
    return '••••${value.substring(value.length - 4)}';
  }
}

class VoucherVaultKeyUnavailableException implements Exception {
  const VoucherVaultKeyUnavailableException();

  @override
  String toString() =>
      'Voucher encryption keys are unavailable. Existing voucher data was not changed.';
}
