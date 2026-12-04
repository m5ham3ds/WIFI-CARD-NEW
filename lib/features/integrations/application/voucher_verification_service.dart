import '../../../core/security/secure_credential_store.dart';
import '../../history/data/audit_repository.dart';
import '../../operations/data/operation_repository.dart';
import '../../operations/data/verification_session_repository.dart';
import '../../operations/domain/admin_operation.dart';
import '../../operations/domain/verification_session.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../../vouchers/data/voucher_repository.dart';
import '../data/voucher_verifier_registry.dart';
import '../domain/router_voucher_verifier.dart';

enum VoucherVerificationStartStatus {
  completed,
  partial,
  indeterminate,
  failed,
  invalidSelection,
  profileMissing,
  profileInactive,
  notOfficialApi,
  insecureTransport,
  verifierMissing,
  verifierAmbiguous,
  credentialsMissing,
  secureStorageUnavailable,
  vouchersNotConfirmed,
}

class VoucherVerificationStartResult {
  const VoucherVerificationStartResult({
    required this.status,
    this.sessionId,
    this.operationId,
  });

  final VoucherVerificationStartStatus status;
  final String? sessionId;
  final String? operationId;
}

/// Verifies only provider-confirmed vouchers through a registered, documented
/// HTTPS administrative verifier. There is no captive-portal fallback.
class VoucherVerificationService {
  VoucherVerificationService({
    required RouterProfileRepository routerProfiles,
    required SecureCredentialStore credentialStore,
    required VoucherRepository vouchers,
    required VoucherVerifierRegistry registry,
    required VerificationSessionRepository sessions,
    required OperationRepository operations,
    required AuditRepository auditRepository,
  })  : _routerProfiles = routerProfiles,
        _credentialStore = credentialStore,
        _vouchers = vouchers,
        _registry = registry,
        _sessions = sessions,
        _operations = operations,
        _auditRepository = auditRepository;

  final RouterProfileRepository _routerProfiles;
  final SecureCredentialStore _credentialStore;
  final VoucherRepository _vouchers;
  final VoucherVerifierRegistry _registry;
  final VerificationSessionRepository _sessions;
  final OperationRepository _operations;
  final AuditRepository _auditRepository;

  List<RouterVoucherVerifier> get verifiers => _registry.verifiers;

  Future<VoucherVerificationStartResult> verifyIssuedVouchers({
    required String routerProfileId,
    required List<String> voucherIds,
  }) async {
    if (voucherIds.isEmpty ||
        voucherIds.length > 500 ||
        voucherIds.toSet().length != voucherIds.length) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.invalidSelection,
      );
    }

    final profile = await _routerProfiles.getById(routerProfileId);
    if (profile == null) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.profileMissing,
      );
    }
    if (!profile.isActive) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.profileInactive,
      );
    }
    if (profile.integrationKind != RouterIntegrationKind.officialAdminApi) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.notOfficialApi,
      );
    }
    if (profile.protocol != RouterProtocol.https) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.insecureTransport,
      );
    }

    RouterVoucherVerifier? verifier;
    try {
      verifier = _registry.forProfile(profile);
    } on StateError {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.verifierAmbiguous,
      );
    }
    if (verifier == null) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.verifierMissing,
      );
    }

    RouterCredentials? credentials;
    try {
      credentials = await _credentialStore.readRouterCredentials(
        profile.credentialRef ?? profile.id,
      );
    } catch (_) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.secureStorageUnavailable,
      );
    }
    if (credentials == null ||
        (credentials.username.isEmpty &&
            credentials.password.isEmpty &&
            (credentials.apiToken?.isNotEmpty ?? false) == false)) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.credentialsMissing,
      );
    }

    String? sessionId;
    String? operationId;
    var sessionFinalized = false;
    var finalStatus = VoucherVerificationStartStatus.indeterminate;
    var requestedCount = voucherIds.length;

    try {
      final secrets = await _vouchers.getVoucherCodesForVerification(
        routerProfileId: profile.id,
        voucherIds: voucherIds,
      );
      requestedCount = secrets.length;

      final session = await _sessions.create(
        routerProfileId: profile.id,
        verifierId: verifier.id,
        requestedCount: secrets.length,
      );
      sessionId = session.id;

      final operation = await _operations.create(
        type: AdminOperationType.officialApiSync,
        title: 'Authorized voucher verification',
        sourceLabel: 'official_admin_api',
        routerProfileId: profile.id,
        routerNameSnapshot: profile.name,
        totalItems: secrets.length,
      );
      operationId = operation.id;

      await _operations.updateProgress(
        operationId: operation.id,
        status: AdminOperationStatus.running,
        completedItems: 0,
        totalItems: secrets.length,
      );
      await _operations.appendEvent(
        operationId: operation.id,
        level: OperationEventLevel.info,
        eventCode: 'verification.session.started',
        message: 'Verification started for provider-confirmed vouchers',
        safeMetadata: {'session_id': session.id, 'count': secrets.length},
      );

      final items = await verifier.verifyBatch(
        profile: profile,
        credentials: credentials,
        sessionId: session.id,
        vouchers: secrets
            .map(
              (secret) => RouterVoucherVerificationPayload(
                voucherId: secret.voucherId,
                code: secret.code,
              ),
            )
            .toList(growable: false),
      );

      final expectedIds = voucherIds.toSet();
      final seenIds = <String>{};
      var invalidResponse = false;
      for (final item in items) {
        if (!expectedIds.contains(item.voucherId) ||
            !seenIds.add(item.voucherId)) {
          invalidResponse = true;
        }
      }
      if (items.length != voucherIds.length ||
          seenIds.length != expectedIds.length) {
        invalidResponse = true;
      }

      if (invalidResponse) {
        await _sessions.markUncertain(
          sessionId: session.id,
          status: VerificationSessionStatus.indeterminate,
        );
        sessionFinalized = true;
        finalStatus = VoucherVerificationStartStatus.indeterminate;
        await _operations.updateProgress(
          operationId: operation.id,
          status: AdminOperationStatus.failed,
          completedItems: 0,
          totalItems: secrets.length,
          resultSummary:
              'Provider response was incomplete or ambiguous; no voucher status was changed.',
        );
        return VoucherVerificationStartResult(
          status: finalStatus,
          sessionId: sessionId,
          operationId: operationId,
        );
      }

      final unknownCount = items.where(
        (item) => item.status == VoucherVerificationItemStatus.unknown,
      ).length;
      await _sessions.complete(
        sessionId: session.id,
        status: unknownCount == 0
            ? VerificationSessionStatus.completed
            : VerificationSessionStatus.partial,
        items: items,
      );
      // Once the session and per-voucher results have committed, never turn
      // them into an indeterminate result due to a secondary history failure.
      sessionFinalized = true;
      finalStatus = unknownCount == 0
          ? VoucherVerificationStartStatus.completed
          : VoucherVerificationStartStatus.partial;

      try {
        await _operations.appendEvent(
          operationId: operation.id,
          level: OperationEventLevel.success,
          eventCode: 'verification.session.completed',
          message: 'Per-voucher verification results were stored',
          safeMetadata: {
            'session_id': session.id,
            'resolved': items.length - unknownCount,
            'unknown': unknownCount,
          },
        );
        await _operations.updateProgress(
          operationId: operation.id,
          status: AdminOperationStatus.completed,
          completedItems: secrets.length,
          totalItems: secrets.length,
          resultSummary: 'Verification session: ' +
              (items.length - unknownCount).toString() +
              ' resolved, ' +
              unknownCount.toString() +
              ' unknown.',
        );
      } catch (_) {
        // The provider result already committed. Retry only the local tracking
        // write; never repeat the remote verification request.
        try {
          await _operations.updateProgress(
            operationId: operation.id,
            status: AdminOperationStatus.completed,
            completedItems: secrets.length,
            totalItems: secrets.length,
            resultSummary: 'Verification results were persisted; an activity event could not be saved.',
          );
        } catch (_) {}
      }

      try {
        await _auditRepository.record(
          entityType: 'verification_session',
          entityId: session.id,
          action: 'provider_response_recorded',
          summary: 'Provider verification results recorded',
          safeMetadata: {
            'verifier': verifier.id,
            'count': items.length,
            'unknown': unknownCount,
          },
        );
      } catch (_) {
        // Do not downgrade a committed verification result for audit failure.
      }

      return VoucherVerificationStartResult(
        status: finalStatus,
        sessionId: sessionId,
        operationId: operationId,
      );
    } on VoucherNotEligibleForVerificationException {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.vouchersNotConfirmed,
      );
    } catch (_) {
      if (sessionId != null && !sessionFinalized) {
        try {
          await _sessions.markUncertain(
            sessionId: sessionId,
            status: VerificationSessionStatus.indeterminate,
          );
        } catch (_) {
          // The session may be unreadable; no blind network retry is made.
        }
      }
      if (operationId != null) {
        try {
          final operation = await _operations.getById(operationId);
          if (operation != null &&
              operation.status != AdminOperationStatus.completed &&
              operation.status != AdminOperationStatus.failed &&
              operation.status != AdminOperationStatus.cancelled) {
            await _operations.updateProgress(
              operationId: operationId,
              status: finalStatus == VoucherVerificationStartStatus.completed ||
                      finalStatus == VoucherVerificationStartStatus.partial
                  ? AdminOperationStatus.completed
                  : AdminOperationStatus.failed,
              completedItems: finalStatus == VoucherVerificationStartStatus.completed ||
                      finalStatus == VoucherVerificationStartStatus.partial
                  ? operation.totalItems
                  : operation.completedItems,
              totalItems: operation.totalItems,
              resultSummary: finalStatus == VoucherVerificationStartStatus.completed ||
                      finalStatus == VoucherVerificationStartStatus.partial
                  ? 'Voucher verification results were committed; a secondary history update failed.'
                  : 'Verification setup or transport outcome is indeterminate; no automatic retry was performed.',
            );
          }
        } catch (_) {
          // Best-effort cleanup only.
        }
      }
      return VoucherVerificationStartResult(
        status: sessionFinalized
            ? finalStatus
            : sessionId == null
                ? VoucherVerificationStartStatus.failed
                : VoucherVerificationStartStatus.indeterminate,
        sessionId: sessionId,
        operationId: operationId,
      );
    }
  }
}
