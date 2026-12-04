enum VoucherLocalState {
  available,
  assigned,
  archived,
  unknown;

  static VoucherLocalState fromDatabase(String value) =>
      VoucherLocalState.values.firstWhere(
        (state) => state.name == value,
        orElse: () => VoucherLocalState.unknown,
      );
}

enum VoucherVerificationStatus {
  unknown,
  valid,
  invalid,
  suspended;

  static VoucherVerificationStatus fromDatabase(String value) =>
      VoucherVerificationStatus.values.firstWhere(
        (status) => status.name == value,
        orElse: () => VoucherVerificationStatus.unknown,
      );
}

/// A voucher view never contains its plaintext code.
class Voucher {
  const Voucher({
    required this.id,
    required this.maskedCode,
    required this.localState,
    required this.verificationStatus,
    required this.sourceLabel,
    required this.notes,
    required this.createdAt,
    required this.updatedAt,
    this.batchId,
    this.routerProfileId,
    this.verificationSource,
    this.verifiedAt,
  });

  final String id;
  final String maskedCode;
  final VoucherLocalState localState;
  final VoucherVerificationStatus verificationStatus;
  final String sourceLabel;
  final String notes;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? batchId;
  final String? routerProfileId;
  final String? verificationSource;
  final DateTime? verifiedAt;
}
