import '../../../core/security/app_lock_service.dart';
import '../../../core/security/secure_credential_store.dart';
import '../../../core/storage/app_database.dart';
import '../../integrations/data/integration_registry.dart';

enum DiagnosticStatus { healthy, unavailable, notConfigured }

class DiagnosticCheck {
  const DiagnosticCheck({
    required this.key,
    required this.status,
    required this.value,
  });

  final String key;
  final DiagnosticStatus status;
  final String value;
}

class DiagnosticsSnapshot {
  const DiagnosticsSnapshot({
    required this.createdAt,
    required this.checks,
    required this.appVersion,
  });

  final DateTime createdAt;
  final List<DiagnosticCheck> checks;
  final String appVersion;

  String toSafeText() => <String>[
        'WiFi Card diagnostics',
        'Version: ' + appVersion,
        'Generated: ' + createdAt.toUtc().toIso8601String(),
        for (final check in checks)
          check.key + ': ' + check.status.name + ' (' + check.value + ')',
      ].join('\n');
}

/// Collects local health signals only. No router hosts, usernames, passwords,
/// API tokens, voucher codes, or raw exceptions are included in the report.
class DiagnosticsService {
  DiagnosticsService({
    required AppDatabase database,
    required SecureCredentialStore credentialStore,
    required AppLockService appLockService,
    required IntegrationRegistry integrationRegistry,
  })  : _database = database,
        _credentialStore = credentialStore,
        _appLockService = appLockService,
        _integrationRegistry = integrationRegistry;

  final AppDatabase _database;
  final SecureCredentialStore _credentialStore;
  final AppLockService _appLockService;
  final IntegrationRegistry _integrationRegistry;

  static const appVersion = '0.9.0+9';

  Future<DiagnosticsSnapshot> collect() async {
    final checks = <DiagnosticCheck>[];

    try {
      final db = await _database.database;
      await db.rawQuery('SELECT 1');
      checks.add(const DiagnosticCheck(
        key: 'local_database',
        status: DiagnosticStatus.healthy,
        value: 'query_ok',
      ));
    } catch (_) {
      checks.add(const DiagnosticCheck(
        key: 'local_database',
        status: DiagnosticStatus.unavailable,
        value: 'query_failed',
      ));
    }

    try {
      await _credentialStore.checkAvailability();
      checks.add(const DiagnosticCheck(
        key: 'secure_storage',
        status: DiagnosticStatus.healthy,
        value: 'read_available',
      ));
    } catch (_) {
      checks.add(const DiagnosticCheck(
        key: 'secure_storage',
        status: DiagnosticStatus.unavailable,
        value: 'read_unavailable',
      ));
    }

    checks.add(DiagnosticCheck(
      key: 'app_lock',
      status: _appLockService.isAvailable
          ? DiagnosticStatus.healthy
          : DiagnosticStatus.unavailable,
      value: _appLockService.isEnabled ? 'enabled' : 'disabled',
    ));

    final connectorCount = _integrationRegistry.connectors.length;
    checks.add(DiagnosticCheck(
      key: 'admin_connectors',
      status: connectorCount > 0
          ? DiagnosticStatus.healthy
          : DiagnosticStatus.notConfigured,
      value: connectorCount.toString() + '_registered',
    ));

    return DiagnosticsSnapshot(
      createdAt: DateTime.now(),
      checks: List.unmodifiable(checks),
      appVersion: appVersion,
    );
  }
}
