import '../../routers/domain/router_profile.dart';
import '../../../core/security/secure_credential_store.dart';

enum ConnectorAccessStatus { granted, denied, unavailable }

class ConnectorAccessResponse {
  const ConnectorAccessResponse({required this.status, required this.message});
  final ConnectorAccessStatus status;
  final String message;
}

/// Implement only documented administrative APIs. Never probe captive portals,
/// guess credentials, or submit bulk login attempts.
abstract interface class RouterAdminConnector {
  String get id;
  String get displayName;
  bool supports(RouterProfile profile);

  Future<ConnectorAccessResponse> checkAdministrativeAccess({
    required RouterProfile profile,
    required RouterCredentials credentials,
  });
}
