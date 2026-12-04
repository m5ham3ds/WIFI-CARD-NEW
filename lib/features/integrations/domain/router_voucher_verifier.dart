import '../../../core/security/secure_credential_store.dart';
import '../../routers/domain/router_profile.dart';

enum VoucherVerificationItemStatus {
  valid,
  invalid,
  suspended,
  unknown,
}

class RouterVoucherVerificationPayload {
  const RouterVoucherVerificationPayload({
    required this.voucherId,
    required this.code,
  });

  final String voucherId;

  /// Plaintext is memory-only. Verifiers must not persist or log this value.
  final String code;
}

class RouterVoucherVerificationItemResult {
  const RouterVoucherVerificationItemResult({
    required this.voucherId,
    required this.status,
    this.providerReference,
    this.safeMessage = '',
  });

  final String voucherId;
  final VoucherVerificationItemStatus status;
  final String? providerReference;
  final String safeMessage;
}

/// Implement only against a documented administrative API or an
/// owner-controlled sandbox. Never automate captive-portal login forms.
abstract interface class RouterVoucherVerifier {
  String get id;
  String get displayName;
  bool supports(RouterProfile profile);

  Future<List<RouterVoucherVerificationItemResult>> verifyBatch({
    required RouterProfile profile,
    required RouterCredentials credentials,
    required String sessionId,
    required List<RouterVoucherVerificationPayload> vouchers,
  });
}
