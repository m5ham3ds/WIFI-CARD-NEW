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
///
/// Each call verifies exactly one provider-confirmed voucher. Implementations
/// must use a bounded timeout and must not retry internally: the coordinator
/// persists every response before it advances to the next voucher.
abstract interface class RouterVoucherVerifier {
  String get id;
  String get displayName;
  bool supports(RouterProfile profile);

  Future<RouterVoucherVerificationItemResult> verifyVoucher({
    required RouterProfile profile,
    required RouterCredentials credentials,
    required String sessionId,
    required RouterVoucherVerificationPayload voucher,
  });
}
