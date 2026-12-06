import 'package:uuid/uuid.dart';

enum RouterProtocol {
  http,
  https;

  String get databaseValue => name;

  static RouterProtocol fromDatabase(String value) =>
      value == 'http' ? RouterProtocol.http : RouterProtocol.https;
}

enum RouterAuthType {
  form,
  basic,
  mikrotikApi;

  String get databaseValue => switch (this) {
        RouterAuthType.form => 'FORM',
        RouterAuthType.basic => 'BASIC',
        RouterAuthType.mikrotikApi => 'MIKROTIK_API',
      };

  static RouterAuthType fromDatabase(String value) => switch (value.toUpperCase()) {
        'BASIC' => RouterAuthType.basic,
        'MIKROTIK_API' => RouterAuthType.mikrotikApi,
        _ => RouterAuthType.form,
      };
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
///
/// Legacy portal fields are retained for data parity only. The current
/// verification service does not execute WebView selectors or custom scripts.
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
    this.strategyId = 'generic',
    this.loginPath = '/login',
    this.usernameSelector = 'input[name=username]',
    this.passwordSelector = 'input[name=password]',
    this.submitSelector = 'input[type=submit]',
    this.logoutSelector = 'a[href*=logout]',
    this.successIndicator = 'logout',
    this.failureIndicator = 'error',
    this.authType = RouterAuthType.form,
    this.passwordEnabled = false,
    this.md5Salt = '',
    this.customJs,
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

  // Legacy RouterProfile fields from WIFI-CARD-TEST.
  final String strategyId;
  final String loginPath;
  final String usernameSelector;
  final String passwordSelector;
  final String submitSelector;
  final String logoutSelector;
  final String successIndicator;
  final String failureIndicator;
  final RouterAuthType authType;
  final bool passwordEnabled;
  final String md5Salt;
  final String? customJs;

  factory RouterProfile.create({
    required String name,
    required String host,
    RouterProtocol protocol = RouterProtocol.http,
    int port = 80,
    String description = '',
    RouterIntegrationKind integrationKind = RouterIntegrationKind.manual,
    bool isActive = true,
    bool isDefault = false,
    String strategyId = 'generic',
    String loginPath = '/login',
    String usernameSelector = 'input[name=username]',
    String passwordSelector = 'input[name=password]',
    String submitSelector = 'input[type=submit]',
    String logoutSelector = 'a[href*=logout]',
    String successIndicator = 'logout',
    String failureIndicator = 'error',
    RouterAuthType authType = RouterAuthType.form,
    bool passwordEnabled = false,
    String md5Salt = '',
    String? customJs,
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
      strategyId: strategyId.trim(),
      loginPath: loginPath.trim(),
      usernameSelector: usernameSelector.trim(),
      passwordSelector: passwordSelector.trim(),
      submitSelector: submitSelector.trim(),
      logoutSelector: logoutSelector.trim(),
      successIndicator: successIndicator,
      failureIndicator: failureIndicator,
      authType: authType,
      passwordEnabled: passwordEnabled,
      md5Salt: md5Salt,
      customJs: customJs,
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
    String? strategyId,
    String? loginPath,
    String? usernameSelector,
    String? passwordSelector,
    String? submitSelector,
    String? logoutSelector,
    String? successIndicator,
    String? failureIndicator,
    RouterAuthType? authType,
    bool? passwordEnabled,
    String? md5Salt,
    String? customJs,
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
      strategyId: strategyId ?? this.strategyId,
      loginPath: loginPath ?? this.loginPath,
      usernameSelector: usernameSelector ?? this.usernameSelector,
      passwordSelector: passwordSelector ?? this.passwordSelector,
      submitSelector: submitSelector ?? this.submitSelector,
      logoutSelector: logoutSelector ?? this.logoutSelector,
      successIndicator: successIndicator ?? this.successIndicator,
      failureIndicator: failureIndicator ?? this.failureIndicator,
      authType: authType ?? this.authType,
      passwordEnabled: passwordEnabled ?? this.passwordEnabled,
      md5Salt: md5Salt ?? this.md5Salt,
      customJs: customJs ?? this.customJs,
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
        'strategy_id': strategyId,
        'login_path': loginPath,
        'username_selector': usernameSelector,
        'password_selector': passwordSelector,
        'submit_selector': submitSelector,
        'logout_selector': logoutSelector,
        'success_indicator': successIndicator,
        'failure_indicator': failureIndicator,
        'auth_type': authType.databaseValue,
        'password_enabled': passwordEnabled ? 1 : 0,
        'md5_salt': md5Salt,
        'custom_js': customJs,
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
      strategyId: (row['strategy_id'] as String?) ?? 'generic',
      loginPath: (row['login_path'] as String?) ?? '/login',
      usernameSelector:
          (row['username_selector'] as String?) ?? 'input[name=username]',
      passwordSelector:
          (row['password_selector'] as String?) ?? 'input[name=password]',
      submitSelector:
          (row['submit_selector'] as String?) ?? 'input[type=submit]',
      logoutSelector: (row['logout_selector'] as String?) ?? 'a[href*=logout]',
      successIndicator: (row['success_indicator'] as String?) ?? 'logout',
      failureIndicator: (row['failure_indicator'] as String?) ?? 'error',
      authType: RouterAuthType.fromDatabase(
        (row['auth_type'] as String?) ?? 'FORM',
      ),
      passwordEnabled: row['password_enabled'] == 1,
      md5Salt: (row['md5_salt'] as String?) ?? '',
      customJs: row['custom_js'] as String?,
    );
  }
}
