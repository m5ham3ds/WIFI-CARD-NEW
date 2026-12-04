import '../../../core/security/secure_credential_store.dart';
import '../../routers/domain/router_profile.dart';

enum VoucherIssueItemStatus {
  confirmedIssued,
  rejected,
  unknown,
}

/// Contains a plaintext draft code only for the lifetime of one issuance call.
/// Adapters must not persist it, log it, or include it in exception text.
class RouterVoucherIssuePayload {
  const RouterVoucherIssuePayload({
    required this.draftId,
    required this.code,
  });

  final String draftId;
  final String code;
}

class RouterVoucherIssueItemResult {
  const RouterVoucherIssueItemResult({
    required this.draftId,
    required this.status,
    this.providerVoucherReference,
  });

  final String draftId;
  final VoucherIssueItemStatus status;
  final String? providerVoucherReference;
}

class RouterVoucherIssueResponse {
  const RouterVoucherIssueResponse({
    required this.items,
    this.providerBatchReference,
  });

  final List<RouterVoucherIssueItemResult> items;
  final String? providerBatchReference;
}

/// Implement only against a documented router administration API or an
/// owner-controlled sandbox. A connector must use HTTPS with normal TLS
/// verification, least-privilege credentials, and the stable idempotency key.
/// It must not automate captive-portal logins or attempt voucher-code guesses.
abstract interface class RouterVoucherIssuer {
  String get id;
  String get displayName;
  bool supports(RouterProfile profile);

  Future<RouterVoucherIssueResponse> issueBatch({
    required RouterProfile profile,
    required RouterCredentials credentials,
    required String idempotencyKey,
    required List<RouterVoucherIssuePayload> vouchers,
  });
}
