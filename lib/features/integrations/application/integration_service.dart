import '../../../core/security/secure_credential_store.dart';
import '../../../core/security/sensitive_data_redactor.dart';
import '../../history/data/audit_repository.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../data/integration_registry.dart';
import '../domain/router_admin_connector.dart';

enum IntegrationStatus {
  connected,
  accessDenied,
  unavailable,
  connectorMissing,
  credentialsMissing,
  insecureTransport,
  profileMissing,
  profileInactive,
  notOfficialApi,
}

class IntegrationCheckResult {
  const IntegrationCheckResult({
    required this.status,
    required this.checkedAt,
    this.providerName,
    this.message = '',
  });

  final IntegrationStatus status;
  final DateTime checkedAt;
  final String? providerName;
  final String message;

  bool get succeeded => status == IntegrationStatus.connected;
}

class IntegrationService {
  IntegrationService({
    required RouterProfileRepository routerProfiles,
    required SecureCredentialStore credentialStore,
    required AuditRepository auditRepository,
    required IntegrationRegistry registry,
  })  : _routerProfiles = routerProfiles,
        _credentialStore = credentialStore,
        _auditRepository = auditRepository,
        _registry = registry;

  final RouterProfileRepository _routerProfiles;
  final SecureCredentialStore _credentialStore;
  final AuditRepository _auditRepository;
  final IntegrationRegistry _registry;

  List<RouterAdminConnector> get connectors => _registry.connectors;

  RouterAdminConnector? connectorFor(RouterProfile profile) =>
      _registry.forProfile(profile);

  Future<IntegrationCheckResult> checkAdministrativeAccess(
    String profileId,
  ) async {
    final checkedAt = DateTime.now();
    final profile = await _routerProfiles.getById(profileId);
    if (profile == null) {
      return _record(
        profileId: profileId,
        status: IntegrationStatus.profileMissing,
        checkedAt: checkedAt,
        message: 'The router profile no longer exists.',
      );
    }
    if (!profile.isActive) {
      return _record(
        profileId: profile.id,
        status: IntegrationStatus.profileInactive,
        checkedAt: checkedAt,
        message: 'The router profile is disabled.',
      );
    }
    if (profile.integrationKind != RouterIntegrationKind.officialAdminApi) {
      return _record(
        profileId: profile.id,
        status: IntegrationStatus.notOfficialApi,
        checkedAt: checkedAt,
        message: 'The profile is not configured for an official admin API.',
      );
    }

    if (profile.protocol != RouterProtocol.https) {
      return _record(
        profileId: profile.id,
        status: IntegrationStatus.insecureTransport,
        checkedAt: checkedAt,
        message: 'Official administrative connectors require HTTPS.',
      );
    }

    final connector = _registry.forProfile(profile);
    if (connector == null) {
      return _record(
        profileId: profile.id,
        status: IntegrationStatus.connectorMissing,
        checkedAt: checkedAt,
        message: 'No documented API adapter is registered for this profile.',
      );
    }

    final credentialRef = profile.credentialRef ?? profile.id;
    RouterCredentials? credentials;
    try {
      credentials =
          await _credentialStore.readRouterCredentials(credentialRef);
    } catch (_) {
      return _record(
        profileId: profile.id,
        providerName: connector.displayName,
        status: IntegrationStatus.unavailable,
        checkedAt: checkedAt,
        message: 'Secure credential storage could not be read.',
      );
    }

    final hasCredentials = credentials != null &&
        (credentials.username.isNotEmpty ||
            credentials.password.isNotEmpty ||
            (credentials.apiToken?.isNotEmpty ?? false));
    if (!hasCredentials) {
      return _record(
        profileId: profile.id,
        providerName: connector.displayName,
        status: IntegrationStatus.credentialsMissing,
        checkedAt: checkedAt,
        message: 'No administrative credentials are saved for this profile.',
      );
    }

    try {
      final response = await connector.checkAdministrativeAccess(
        profile: profile,
        credentials: credentials,
      );
      final status = switch (response.status) {
        ConnectorAccessStatus.granted => IntegrationStatus.connected,
        ConnectorAccessStatus.denied => IntegrationStatus.accessDenied,
        ConnectorAccessStatus.unavailable => IntegrationStatus.unavailable,
      };
      return _record(
        profileId: profile.id,
        providerName: connector.displayName,
        status: status,
        checkedAt: checkedAt,
        message: response.message,
      );
    } catch (_) {
      // Never persist exception text: client libraries may expose request data.
      return _record(
        profileId: profile.id,
        providerName: connector.displayName,
        status: IntegrationStatus.unavailable,
        checkedAt: checkedAt,
        message: 'The administrative connector could not complete the check.',
      );
    }
  }

  Future<IntegrationCheckResult> _record({
    required String profileId,
    required IntegrationStatus status,
    required DateTime checkedAt,
    required String message,
    String? providerName,
  }) async {
    final safeMessage = SensitiveDataRedactor.redact(message);
    try {
      await _auditRepository.record(
        entityType: 'router_integration',
        entityId: profileId,
        action: 'administrative_access_check',
        summary: safeMessage,
        safeMetadata: {
          'status': status.name,
          'provider': providerName ?? 'none',
          'checked_at': checkedAt.toUtc().toIso8601String(),
        },
      );
    } catch (_) {
      // Do not expose raw storage exceptions or sensitive request context.
    }
    return IntegrationCheckResult(
      status: status,
      checkedAt: checkedAt,
      providerName: providerName,
      message: safeMessage,
    );
  }
}
