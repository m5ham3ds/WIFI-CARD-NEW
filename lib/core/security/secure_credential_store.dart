import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class RouterCredentials {
  const RouterCredentials({
    required this.username,
    required this.password,
    this.apiToken,
  });

  final String username;
  final String password;
  final String? apiToken;

  Map<String, Object?> toJson() => {
        'username': username,
        'password': password,
        'api_token': apiToken,
      };

  static RouterCredentials fromJson(Map<String, dynamic> json) {
    return RouterCredentials(
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      apiToken: json['api_token'] as String?,
    );
  }
}

/// Stores router credentials outside SQLite using the platform secure store.
///
/// Only the opaque profile ID is used to form the key. Passwords and tokens
/// must never be copied into router_profiles, logs, audit events or exports.
class SecureCredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// Reads a harmless, fixed key to confirm secure storage is reachable.
  /// It does not create or change any secure-storage entry.
  Future<void> checkAvailability() async {
    await _storage.read(key: 'wifi-card.diagnostics.probe.v1');
  }

  String _keyFor(String profileId) {
    if (profileId.trim().isEmpty) {
      throw ArgumentError.value(profileId, 'profileId');
    }
    return 'router.credentials.v1.$profileId';
  }

  Future<void> saveRouterCredentials(
    String profileId,
    RouterCredentials credentials,
  ) async {
    await _storage.write(
      key: _keyFor(profileId),
      value: jsonEncode(credentials.toJson()),
    );
  }

  Future<RouterCredentials?> readRouterCredentials(String profileId) async {
    final stored = await _storage.read(key: _keyFor(profileId));
    if (stored == null) return null;

    final decoded = jsonDecode(stored);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Stored router credential payload is invalid.');
    }
    return RouterCredentials.fromJson(decoded);
  }

  Future<void> deleteRouterCredentials(String profileId) async {
    await _storage.delete(key: _keyFor(profileId));
  }
}
