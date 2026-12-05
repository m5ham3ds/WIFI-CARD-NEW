enum VerificationSessionStatus {
  running,
  completed,
  partial,
  indeterminate,
  failed,
}

class VerificationSession {
  const VerificationSession({
    required this.id,
    required this.routerProfileId,
    required this.verifierId,
    required this.status,
    required this.requestedCount,
    required this.validCount,
    required this.invalidCount,
    required this.suspendedCount,
    required this.unknownCount,
    required this.createdAt,
    required this.startedAt,
    this.finishedAt,
  });

  final String id;
  final String routerProfileId;
  final String verifierId;
  final VerificationSessionStatus status;
  final int requestedCount;
  final int validCount;
  final int invalidCount;
  final int suspendedCount;
  final int unknownCount;
  final DateTime createdAt;
  final DateTime startedAt;
  final DateTime? finishedAt;

  factory VerificationSession.fromDatabaseMap(Map<String, Object?> row) {
    final finished = row['finished_at'] as int?;
    return VerificationSession(
      id: row['id']! as String,
      routerProfileId: row['router_profile_id']! as String,
      verifierId: row['verifier_id']! as String,
      status: VerificationSessionStatus.values.firstWhere(
        (value) => value.name == row['status'],
        orElse: () => VerificationSessionStatus.indeterminate,
      ),
      requestedCount: row['requested_count']! as int,
      validCount: row['valid_count']! as int,
      invalidCount: row['invalid_count']! as int,
      suspendedCount: row['suspended_count']! as int,
      unknownCount: row['unknown_count']! as int,
      createdAt: DateTime.fromMillisecondsSinceEpoch(row['created_at']! as int),
      startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at']! as int),
      finishedAt: finished == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(finished),
    );
  }
}


/// Display-safe history item; full encrypted voucher data is never queried.
class VerificationSessionItem {
  const VerificationSessionItem({
    required this.id,
    required this.voucherId,
    required this.maskedCode,
    required this.status,
    required this.safeMessage,
    required this.verifiedAt,
    this.providerReference,
  });

  final String id;
  final String voucherId;
  final String maskedCode;
  final String status;
  final String safeMessage;
  final DateTime verifiedAt;
  final String? providerReference;

  factory VerificationSessionItem.fromDatabaseMap(Map<String, Object?> row) {
    return VerificationSessionItem(
      id: row['id']! as String,
      voucherId: row['voucher_id']! as String,
      maskedCode: row['masked_code'] as String? ?? '••••',
      status: row['result_status']! as String,
      safeMessage: row['safe_message'] as String? ?? '',
      verifiedAt: DateTime.fromMillisecondsSinceEpoch(row['verified_at']! as int),
      providerReference: row['provider_reference'] as String?,
    );
  }
}
