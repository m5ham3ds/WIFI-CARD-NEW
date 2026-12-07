import 'dart:convert';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum PinResult { success, invalid, locked, unavailable }

enum BiometricUnlockResult { success, failed, cancelled, unavailable, pinRequired }

class PinActionException implements Exception {
  const PinActionException(this.result);
  final PinResult result;
}

/// Local PIN gate. The clear PIN is never persisted.
class AppLockService extends ChangeNotifier {
  AppLockService({
    FlutterSecureStorage? storage,
    LocalAuthentication? localAuth,
  })  : _storage = storage ?? const FlutterSecureStorage(),
        _localAuth = localAuth ?? LocalAuthentication();

  static const _key = 'app.lock.pin.v1';
  static const _biometricKey = 'app.lock.biometricEnabled.v1';
  static const _biometricFailuresKey = 'app.lock.biometricFailures.v1';
  static const _biometricChannel = MethodChannel('wifi_card/app_lock_biometrics');
  static final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 120000,
    bits: 256,
  );

  final FlutterSecureStorage _storage;
  final LocalAuthentication _localAuth;
  bool _ready = false;
  bool _available = true;
  bool _enabled = false;
  bool _pinEnabled = false;
  bool _locked = false;
  bool _biometricEnabled = false;
  int _biometricFailureCount = 0;

  bool get isAvailable => _available;
  bool get isEnabled => _enabled;
  bool get hasPin => _pinEnabled;
  bool get isLocked => _locked;
  bool get isBiometricEnabled => _biometricEnabled;
  int get biometricFailureCount => _biometricFailureCount;

  Future<void> initialize() async {
    try {
      final r = await _read();
      _ready = true;
      _available = true;
      _pinEnabled = r != null;
      final biometricValue = await _storage.read(key: _biometricKey);
      final failureValue = await _storage.read(key: _biometricFailuresKey);
      _biometricEnabled = biometricValue == 'true';
      _enabled = _pinEnabled || _biometricEnabled;
      _biometricFailureCount =
          (int.tryParse(failureValue ?? '') ?? 0).clamp(0, 3).toInt();
      if (!_enabled) {
        await _storage.delete(key: _biometricKey);
        await _storage.delete(key: _biometricFailuresKey);
        _biometricFailureCount = 0;
      }
      _locked = _enabled;
    } catch (_) {
      _failClosed();
    }
    notifyListeners();
  }

  Future<void> retryInitialize() => initialize();

  void lock() {
    if (_enabled) {
      _locked = true;
      notifyListeners();
    }
  }

  Future<void> setPin(String pin) async {
    _validate(pin);
    _ensureAvailable();
    if (_pinEnabled) throw StateError('PIN is already configured.');
    final salt = _random(16);
    try {
      final hash = await _derive(pin, salt);
      await _write(_PinRecord(salt, hash, 0, null));
      _pinEnabled = true;
      _enabled = true;
      _locked = false;
      notifyListeners();
    } catch (_) {
      _failClosed();
      rethrow;
    }
  }

  Future<PinResult> verify(String pin) => _verify(pin, unlock: true);

  Future<bool> isBiometricAvailable() async {
    try {
      if (!await _localAuth.isDeviceSupported() ||
          !await _localAuth.canCheckBiometrics) {
        return false;
      }
      return (await _localAuth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> setBiometricEnabled(
    bool enabled, {
    required String localizedReason,
  }) async {
    _ensureAvailable();
    if (!enabled) {
      await _storage.delete(key: _biometricKey);
      await _storage.delete(key: _biometricFailuresKey);
      _biometricFailureCount = 0;
      _biometricEnabled = false;
      _enabled = _pinEnabled;
      if (!_enabled) _locked = false;
      notifyListeners();
      return true;
    }
    if (!await isBiometricAvailable()) return false;
    final authenticated = await _localAuth.authenticate(
      localizedReason: localizedReason,
      biometricOnly: true,
    );
    if (!authenticated) return false;
    await _storage.write(key: _biometricKey, value: 'true');
    await _storage.write(key: _biometricFailuresKey, value: '0');
    _biometricFailureCount = 0;
    _biometricEnabled = true;
    _enabled = true;
    _locked = false;
    notifyListeners();
    return true;
  }

  Future<BiometricUnlockResult> unlockWithBiometrics({
    required String localizedReason,
    required String fallbackLabel,
  }) async {
    if (!_ready || !_available || !_enabled || !_biometricEnabled) {
      return BiometricUnlockResult.unavailable;
    }
    if (_pinEnabled && _biometricFailureCount >= 3) {
      return BiometricUnlockResult.pinRequired;
    }

    try {
      final response = await _biometricChannel.invokeMapMethod<String, dynamic>(
        'authenticate',
        {
          'localizedReason': localizedReason,
          'fallbackLabel': fallbackLabel,
          'hasPin': _pinEnabled,
          'failedAttempts': _biometricFailureCount,
        },
      );
      final status = response?['status'] as String? ?? 'unavailable';
      final attempts =
          (response?['failedAttempts'] as num?)?.toInt() ?? _biometricFailureCount;

      switch (status) {
        case 'success':
          await _storage.delete(key: _biometricFailuresKey);
          _biometricFailureCount = 0;
          _locked = false;
          notifyListeners();
          return BiometricUnlockResult.success;
        case 'failed':
        case 'cancelled':
          _biometricFailureCount = attempts.clamp(0, 3).toInt();
          await _storage.write(
            key: _biometricFailuresKey,
            value: _biometricFailureCount.toString(),
          );
          if (_biometricFailureCount >= 3) {
            if (_pinEnabled) return _switchToPin();
            _biometricFailureCount = 0;
            await _storage.write(key: _biometricFailuresKey, value: '0');
          }
          notifyListeners();
          return status == 'cancelled'
              ? BiometricUnlockResult.cancelled
              : BiometricUnlockResult.failed;
        case 'pin_required':
          if (_pinEnabled) {
            _biometricFailureCount = 3;
            return _switchToPin();
          }
          _biometricFailureCount = 0;
          await _storage.write(key: _biometricFailuresKey, value: '0');
          notifyListeners();
          return BiometricUnlockResult.failed;
        default:
          return BiometricUnlockResult.unavailable;
      }
    } catch (_) {
      return BiometricUnlockResult.unavailable;
    }
  }

  Future<BiometricUnlockResult> _switchToPin() async {
    try {
      // Keep the user's biometric preference enabled. Three failures select PIN
      // for this unlock only; biometrics remain available on the next lock cycle.
      await _storage.write(key: _biometricFailuresKey, value: '3');
      _biometricFailureCount = 3;
      _biometricEnabled = true;
      notifyListeners();
      return BiometricUnlockResult.pinRequired;
    } catch (_) {
      _failClosed();
      return BiometricUnlockResult.unavailable;
    }
  }

  Future<void> changePin(String current, String next) async {
    _validate(next);
    _ensureAvailable();
    final result = await _verify(current, unlock: false);
    if (result != PinResult.success) throw PinActionException(result);
    final salt = _random(16);
    try {
      await _write(_PinRecord(salt, await _derive(next, salt), 0, null));
      notifyListeners();
    } catch (_) {
      _failClosed();
      rethrow;
    }
  }

  Future<void> disable(String current) async {
    _ensureAvailable();
    if (!_pinEnabled) throw StateError('No app PIN is configured.');
    final result = await _verify(current, unlock: false);
    if (result != PinResult.success) throw PinActionException(result);
    try {
      await _storage.delete(key: _key);
      await _storage.delete(key: _biometricKey);
      await _storage.delete(key: _biometricFailuresKey);
      _biometricFailureCount = 0;
      _pinEnabled = false;
      _enabled = false;
      _biometricEnabled = false;
      _locked = false;
      notifyListeners();
    } catch (_) {
      _failClosed();
      rethrow;
    }
  }

  Future<PinResult> _verify(String pin, {required bool unlock}) async {
    if (!_ready || !_available || !_pinEnabled) return PinResult.unavailable;

    try {
      final r = await _read();
      if (r == null) {
        _failClosed();
        return PinResult.unavailable;
      }
      final now = DateTime.now();
      if (r.until != null && now.isBefore(r.until!)) return PinResult.locked;

      final candidate = await _derive(pin, r.salt);
      if (!_equal(candidate, r.hash)) {
        final attempts = r.failures + 1;
        DateTime? until;
        if (attempts >= 5) {
          final exponent = math.min(attempts - 5, 7).toInt();
          final seconds = math.min(30 * (1 << exponent), 3600).toInt();
          until = now.add(Duration(seconds: seconds));
        }
        await _write(_PinRecord(r.salt, r.hash, attempts, until));
        notifyListeners();
        return until == null ? PinResult.invalid : PinResult.locked;
      }

      await _write(_PinRecord(r.salt, r.hash, 0, null));
      if (unlock) {
        _locked = false;
        await _storage.delete(key: _biometricFailuresKey);
        _biometricFailureCount = 0;
      }
      notifyListeners();
      return PinResult.success;
    } catch (_) {
      _failClosed();
      return PinResult.unavailable;
    }
  }

  Future<_PinRecord?> _read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic> ||
          json['version'] != 1 ||
          json['failures'] is! int) {
        throw const FormatException();
      }
      final salt = base64Decode(json['salt'] as String);
      final hash = base64Decode(json['hash'] as String);
      final untilMillis = json['until'];
      if (salt.length != 16 ||
          hash.length != 32 ||
          (untilMillis != null && untilMillis is! int)) {
        throw const FormatException();
      }
      return _PinRecord(
        salt,
        hash,
        json['failures'] as int,
        untilMillis == null
            ? null
            : DateTime.fromMillisecondsSinceEpoch(
                untilMillis as int,
                isUtc: true,
              ).toLocal(),
      );
    } catch (_) {
      throw const _PinStorageException();
    }
  }

  Future<void> _write(_PinRecord r) => _storage.write(
        key: _key,
        value: jsonEncode({
          'version': 1,
          'salt': base64Encode(r.salt),
          'hash': base64Encode(r.hash),
          'failures': r.failures,
          'until': r.until?.toUtc().millisecondsSinceEpoch,
        }),
      );

  Future<List<int>> _derive(String pin, List<int> salt) async {
    final derived = await _pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(pin)),
      nonce: salt,
    );
    return derived.extractBytes();
  }

  List<int> _random(int length) {
    final random = math.Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }

  bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  void _validate(String pin) {
    if (!RegExp(r'^\d{6,10}$').hasMatch(pin)) {
      throw const FormatException('PIN must contain 6 to 10 digits.');
    }
  }

  void _ensureAvailable() {
    if (!_ready || !_available) throw const _PinStorageException();
  }

  void _failClosed() {
    _ready = true;
    _available = false;
    _enabled = true;
    _pinEnabled = true;
    _biometricEnabled = false;
    _locked = true;
    notifyListeners();
  }
}

class _PinRecord {
  const _PinRecord(this.salt, this.hash, this.failures, this.until);
  final List<int> salt;
  final List<int> hash;
  final int failures;
  final DateTime? until;
}

class _PinStorageException implements Exception {
  const _PinStorageException();
}
