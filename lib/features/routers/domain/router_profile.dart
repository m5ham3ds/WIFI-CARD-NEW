import 'package:uuid/uuid.dart';

enum RouterProtocol {
  http,
  https;

  String get databaseValue => name;

  static RouterProtocol fromDatabase(String value) =>
      value == 'http' ? RouterProtocol.http : RouterProtocol.https;
}

enum RouterIntegrationKind {
  manual,
  officialAdminApi;

  String get databaseValue =>
      this == RouterIntegrationKind.officialAdminApi
          ? 'official_admin_api'
          : 'manual';

  static RouterIntegrationKind fromDatabase(String value) =>
      value == 'official_admin_api'
          ? RouterIntegrationKind.officialAdminApi
          : RouterIntegrationKind.manual;
}

/// Non-secret router configuration. Usernames, passwords and API tokens are
/// stored by SecureCredentialStore and referenced only by [credentialRef].
class RouterProfile {
  const RouterProfile({
    required this.id,
    required this.name,
    required this.host,
    required this.protocol,
    required this.port,
    required this.description,
    required this.integrationKind,
    required this.credentialRef,
    required this.isActive,
    required this.isDefault,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final String host;
  final RouterProtocol protocol;
  final int port;
  final String description;
  final RouterIntegrationKind integrationKind;
  final String? credentialRef;
  final bool isActive;
  final bool isDefault;
  final DateTime createdAt;
  final DateTime updatedAt;

  factory RouterProfile.create({
    required String name,
    required String host,
    RouterProtocol protocol = RouterProtocol.https,
    int port = 443,
    String description = '',
    RouterIntegrationKind integrationKind = RouterIntegrationKind.manual,
    bool isActive = true,
    bool isDefault = false,
  }) {
    final now = DateTime.now();
    final id = const Uuid().v4();
    return RouterProfile(
      id: id,
      name: name.trim(),
      host: host.trim(),
      protocol: protocol,
      port: port,
      description: description.trim(),
      integrationKind: integrationKind,
      credentialRef: id,
      isActive: isActive,
      isDefault: isDefault,
      createdAt: now,
      updatedAt: now,
    );
  }

  RouterProfile copyWith({
    String? name,
    String? host,
    RouterProtocol? protocol,
    int? port,
    String? description,
    RouterIntegrationKind? integrationKind,
    bool? isActive,
    bool? isDefault,
    DateTime? updatedAt,
  }) {
    return RouterProfile(
      id: id,
      name: name ?? this.name,
      host: host ?? this.host,
      protocol: protocol ?? this.protocol,
      port: port ?? this.port,
      description: description ?? this.description,
      integrationKind: integrationKind ?? this.integrationKind,
      credentialRef: credentialRef,
      isActive: isActive ?? this.isActive,
      isDefault: isDefault ?? this.isDefault,
      createdAt: createdAt,
      updatedAt: updatedAt ?? DateTime.now(),
    );
  }

  Map<String, Object?> toDatabaseMap() => {
        'id': id,
        'name': name,
        'host': host,
        'protocol': protocol.databaseValue,
        'port': port,
        'description': description,
        'integration_kind': integrationKind.databaseValue,
        'credential_ref': credentialRef,
        'is_active': isActive ? 1 : 0,
        'is_default': isDefault ? 1 : 0,
        'created_at': createdAt.millisecondsSinceEpoch,
        'updated_at': updatedAt.millisecondsSinceEpoch,
      };

  factory RouterProfile.fromDatabaseMap(Map<String, Object?> row) {
    return RouterProfile(
      id: row['id']! as String,
      name: row['name']! as String,
      host: row['host']! as String,
      protocol: RouterProtocol.fromDatabase(row['protocol']! as String),
      port: row['port']! as int,
      description: row['description']! as String,
      integrationKind: RouterIntegrationKind.fromDatabase(
        row['integration_kind']! as String,
      ),
      credentialRef: row['credential_ref'] as String?,
      isActive: row['is_active'] == 1,
      isDefault: row['is_default'] == 1,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row['updated_at']! as int),
    );
  }
}
