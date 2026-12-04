import 'dart:convert';
import 'dart:math' as math;

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

enum PinResult { success, invalid, locked, unavailable }

class PinActionException implements Exception {
  const PinActionException(this.result);
  final PinResult result;
}

/// Local PIN gate. The clear PIN is never persisted.
class AppLockService extends ChangeNotifier {
  AppLockService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'app.lock.pin.v1';
  static final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 120000,
    bits: 256,
  );

  final FlutterSecureStorage _storage;
  bool _ready = false;
  bool _available = true;
  bool _enabled = false;
  bool _locked = false;

  bool get isAvailable => _available;
  bool get isEnabled => _enabled;
  bool get isLocked => _locked;

  Future<void> initialize() async {
    try {
      final r = await _read();
      _ready = true;
      _available = true;
      _enabled = r != null;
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
    if (_enabled) throw StateError('PIN is already enabled.');
    final salt = _random(16);
    try {
      final hash = await _derive(pin, salt);
      await _write(_PinRecord(salt, hash, 0, null));
      _enabled = true;
      _locked = false;
      notifyListeners();
    } catch (_) {
      _failClosed();
      rethrow;
    }
  }

  Future<PinResult> verify(String pin) => _verify(pin, unlock: true);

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
    final result = await _verify(current, unlock: false);
    if (result != PinResult.success) throw PinActionException(result);
    try {
      await _storage.delete(key: _key);
      _enabled = false;
      _locked = false;
      notifyListeners();
    } catch (_) {
      _failClosed();
      rethrow;
    }
  }

  Future<PinResult> _verify(String pin, {required bool unlock}) async {
    if (!_ready || !_available) return PinResult.unavailable;
    if (!_enabled) return PinResult.success;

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
      if (unlock) _locked = false;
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
