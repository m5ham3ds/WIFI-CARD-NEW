class VoucherDraftBatch {
  const VoucherDraftBatch({
    required this.id,
    required this.routerProfileId,
    required this.routerNameSnapshot,
    required this.prefix,
    required this.codeLength,
    required this.requestedCount,
    required this.charset,
    required this.createdAt,
  });

  final String id;
  final String routerProfileId;
  final String routerNameSnapshot;
  final String prefix;
  final int codeLength;
  final int requestedCount;
  final String charset;
  final DateTime createdAt;

  factory VoucherDraftBatch.fromDatabaseMap(Map<String, Object?> row) =>
      VoucherDraftBatch(
        id: row['id']! as String,
        routerProfileId: row['router_profile_id']! as String,
        routerNameSnapshot: row['router_name_snapshot']! as String,
        prefix: row['prefix']! as String,
        codeLength: row['code_length']! as int,
        requestedCount: row['requested_count']! as int,
        charset: row['charset']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      );
}

class VoucherDraft {
  const VoucherDraft({
    required this.id,
    required this.batchId,
    required this.maskedCode,
    required this.createdAt,
  });

  final String id;
  final String batchId;
  final String maskedCode;
  final DateTime createdAt;

  factory VoucherDraft.fromDatabaseMap(Map<String, Object?> row) =>
      VoucherDraft(
        id: row['id']! as String,
        batchId: row['batch_id']! as String,
        maskedCode: row['code_hint']! as String,
        createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      );
}


/// Plaintext draft data is returned only to the issuance service after it has
/// validated the router profile and the registered provider adapter.
/// Never store this object or write its code field to logs.
class VoucherDraftSecret {
  const VoucherDraftSecret({
    required this.draftId,
    required this.code,
  });

  final String draftId;
  final String code;
}

/// Provider-confirmed issuance data used to transfer an encrypted draft into
/// the issued-voucher inventory without exposing or re-encrypting its code.
class VoucherDraftIssueConfirmation {
  const VoucherDraftIssueConfirmation({
    required this.draftId,
    this.providerReference,
  });

  final String draftId;
  final String? providerReference;
}
