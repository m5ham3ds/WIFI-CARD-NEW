import '../../../core/security/secure_credential_store.dart';
import '../../history/data/audit_repository.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../../vouchers/data/voucher_repository.dart';
import '../../vouchers/domain/voucher_draft.dart';
import '../data/voucher_issuer_registry.dart';
import '../domain/router_voucher_issuer.dart';

enum VoucherIssuanceStatus {
  completed,
  partiallyCompleted,
  rejected,
  indeterminate,
  issuerMissing,
  issuerAmbiguous,
  credentialsMissing,
  secureStorageUnavailable,
  profileMissing,
  profileInactive,
  notOfficialApi,
  insecureTransport,
  draftBatchMissing,
  draftBatchRouterMismatch,
  draftBatchIncomplete,
  responseInvalid,
  alreadyAttempted,
}

class VoucherIssuanceResult {
  const VoucherIssuanceResult({
    required this.status,
    required this.checkedAt,
    required this.requestedCount,
    required this.confirmedCount,
    required this.rejectedCount,
    required this.unknownCount,
    this.items = const [],
    this.issuerId,
  });

  final VoucherIssuanceStatus status;
  final DateTime checkedAt;
  final int requestedCount;
  final int confirmedCount;
  final int rejectedCount;
  final int unknownCount;
  final List<RouterVoucherIssueItemResult> items;
  final String? issuerId;

  bool get fullyIssued =>
      status == VoucherIssuanceStatus.completed &&
      requestedCount > 0 &&
      confirmedCount == requestedCount;
}

/// Coordinates an explicitly requested issuance using a registered,
/// documented API adapter. It never falls back to a portal or generic URL.
class VoucherIssuanceService {
  VoucherIssuanceService({
    required RouterProfileRepository routerProfiles,
    required SecureCredentialStore credentialStore,
    required VoucherRepository vouchers,
    required VoucherIssuerRegistry registry,
    required AuditRepository auditRepository,
  })  : _routerProfiles = routerProfiles,
        _credentialStore = credentialStore,
        _vouchers = vouchers,
        _registry = registry,
        _auditRepository = auditRepository;

  final RouterProfileRepository _routerProfiles;
  final SecureCredentialStore _credentialStore;
  final VoucherRepository _vouchers;
  final VoucherIssuerRegistry _registry;
  final AuditRepository _auditRepository;

  List<RouterVoucherIssuer> get issuers => _registry.issuers;

  Future<VoucherIssuanceResult> issueDraftBatch({
    required String routerProfileId,
    required String draftBatchId,
  }) async {
    final checkedAt = DateTime.now();
    final profile = await _routerProfiles.getById(routerProfileId);
    if (profile == null) {
      return _record(
        profileId: routerProfileId,
        status: VoucherIssuanceStatus.profileMissing,
        checkedAt: checkedAt,
      );
    }
    if (!profile.isActive) {
      return _record(
        profileId: profile.id,
        status: VoucherIssuanceStatus.profileInactive,
        checkedAt: checkedAt,
      );
    }
    if (profile.integrationKind != RouterIntegrationKind.officialAdminApi) {
      return _record(
        profileId: profile.id,
        status: VoucherIssuanceStatus.notOfficialApi,
        checkedAt: checkedAt,
      );
    }
    if (profile.protocol != RouterProtocol.https) {
      return _record(
        profileId: profile.id,
        status: VoucherIssuanceStatus.insecureTransport,
        checkedAt: checkedAt,
      );
    }

    RouterVoucherIssuer? issuer;
    try {
      issuer = _registry.forProfile(profile);
    } on StateError {
      return _record(
        profileId: profile.id,
        status: VoucherIssuanceStatus.issuerAmbiguous,
        checkedAt: checkedAt,
      );
    }
    if (issuer == null) {
      return _record(
        profileId: profile.id,
        status: VoucherIssuanceStatus.issuerMissing,
        checkedAt: checkedAt,
      );
    }

    RouterCredentials? credentials;
    try {
      credentials = await _credentialStore.readRouterCredentials(
        profile.credentialRef ?? profile.id,
      );
    } catch (_) {
      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: VoucherIssuanceStatus.secureStorageUnavailable,
        checkedAt: checkedAt,
      );
    }
    if (credentials == null ||
        (credentials.username.isEmpty &&
            credentials.password.isEmpty &&
            (credentials.apiToken?.isNotEmpty ?? false) == false)) {
      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: VoucherIssuanceStatus.credentialsMissing,
        checkedAt: checkedAt,
      );
    }

    final draftBatch = await _vouchers.getDraftBatchById(draftBatchId);
    if (draftBatch == null) {
      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: VoucherIssuanceStatus.draftBatchMissing,
        checkedAt: checkedAt,
      );
    }
    if (draftBatch.routerProfileId != profile.id) {
      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: VoucherIssuanceStatus.draftBatchRouterMismatch,
        checkedAt: checkedAt,
      );
    }

    // Decryption happens before the one-shot claim. A local vault failure
    // therefore does not consume the batch's network issuance attempt.
    final drafts = await _vouchers.getDraftCodesForIssuance(draftBatch.id)
        .catchError((_) => <VoucherDraftSecret>[]);
    if (drafts.length != draftBatch.requestedCount ||
        drafts.isEmpty ||
        drafts.any((draft) => draft.code.isEmpty)) {
      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: VoucherIssuanceStatus.draftBatchIncomplete,
        checkedAt: checkedAt,
        requestedCount: draftBatch.requestedCount,
        unknownCount: draftBatch.requestedCount,
      );
    }

    final claimed = await _vouchers.claimDraftBatchForIssuance(
      batchId: draftBatch.id,
      issuerId: issuer.id,
    );
    if (!claimed) {
      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: VoucherIssuanceStatus.alreadyAttempted,
        checkedAt: checkedAt,
        requestedCount: drafts.length,
      );
    }

    try {
      final response = await issuer.issueBatch(
        profile: profile,
        credentials: credentials,
        idempotencyKey: 'wifi-card-draft-batch-${draftBatch.id}',
        vouchers: drafts
            .map(
              (draft) => RouterVoucherIssuePayload(
                draftId: draft.draftId,
                code: draft.code,
              ),
            )
            .toList(growable: false),
      );

      final expectedIds = drafts.map((draft) => draft.draftId).toSet();
      final seenIds = <String>{};
      var confirmed = 0;
      var rejected = 0;
      var unknown = 0;
      var responseInvalid = false;
      final confirmations = <VoucherDraftIssueConfirmation>[];

      for (final item in response.items) {
        if (!expectedIds.contains(item.draftId) || !seenIds.add(item.draftId)) {
          responseInvalid = true;
          continue;
        }
        switch (item.status) {
          case VoucherIssueItemStatus.confirmedIssued:
            confirmed++;
            confirmations.add(
              VoucherDraftIssueConfirmation(
                draftId: item.draftId,
                providerReference: item.providerVoucherReference,
              ),
            );
            break;
          case VoucherIssueItemStatus.rejected:
            rejected++;
            break;
          case VoucherIssueItemStatus.unknown:
            unknown++;
            break;
        }
      }
      if (seenIds.length != expectedIds.length) responseInvalid = true;

      if (responseInvalid) {
        await _vouchers.finalizeDraftBatchIssuance(
          batchId: draftBatch.id,
          issuerId: issuer.id,
          state: 'indeterminate',
          confirmedItems: const [],
        );
        return _record(
          profileId: profile.id,
          issuerId: issuer.id,
          status: VoucherIssuanceStatus.responseInvalid,
          checkedAt: checkedAt,
          requestedCount: drafts.length,
          unknownCount: drafts.length,
        );
      }

      final state = unknown > 0
          ? 'indeterminate'
          : confirmed == drafts.length
              ? 'completed'
              : confirmed > 0
                  ? 'partial'
                  : 'rejected';
      await _vouchers.finalizeDraftBatchIssuance(
        batchId: draftBatch.id,
        issuerId: issuer.id,
        state: state,
        confirmedItems: confirmations,
      );

      final resultStatus = unknown > 0
          ? VoucherIssuanceStatus.indeterminate
          : confirmed == drafts.length
              ? VoucherIssuanceStatus.completed
              : confirmed > 0
                  ? VoucherIssuanceStatus.partiallyCompleted
                  : VoucherIssuanceStatus.rejected;

      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: resultStatus,
        checkedAt: checkedAt,
        requestedCount: drafts.length,
        confirmedCount: confirmed,
        rejectedCount: rejected,
        unknownCount: unknown,
        items: response.items,
      );
    } catch (_) {
      // A network or local persistence exception cannot prove router rejection.
      // The batch remains one-shot and is never blindly submitted again.
      try {
        await _vouchers.finalizeDraftBatchIssuance(
          batchId: draftBatch.id,
          issuerId: issuer.id,
          state: 'indeterminate',
          confirmedItems: const [],
        );
      } catch (_) {
        // Keeping the batch in "in_progress" still blocks another submission.
      }
      return _record(
        profileId: profile.id,
        issuerId: issuer.id,
        status: VoucherIssuanceStatus.indeterminate,
        checkedAt: checkedAt,
        requestedCount: drafts.length,
        unknownCount: drafts.length,
      );
    }
  }

  Future<VoucherIssuanceResult> _record({
    required String profileId,
    required VoucherIssuanceStatus status,
    required DateTime checkedAt,
    String? issuerId,
    int requestedCount = 0,
    int confirmedCount = 0,
    int rejectedCount = 0,
    int unknownCount = 0,
    List<RouterVoucherIssueItemResult> items = const [],
  }) async {
    try {
      await _auditRepository.record(
        entityType: 'voucher_issuance',
        entityId: profileId,
        action: 'issue_draft_batch',
        summary: 'Voucher issuance request result: ${status.name}',
        safeMetadata: {
          'status': status.name,
          'issuer': issuerId ?? 'none',
          'requested': requestedCount,
          'confirmed': confirmedCount,
          'rejected': rejectedCount,
          'unknown': unknownCount,
          'checked_at': checkedAt.toUtc().toIso8601String(),
        },
      );
    } catch (_) {
      // The caller receives a safe operation result without raw storage details.
    }
    return VoucherIssuanceResult(
      status: status,
      checkedAt: checkedAt,
      issuerId: issuerId,
      requestedCount: requestedCount,
      confirmedCount: confirmedCount,
      rejectedCount: rejectedCount,
      unknownCount: unknownCount,
      items: List.unmodifiable(items),
    );
  }
}
