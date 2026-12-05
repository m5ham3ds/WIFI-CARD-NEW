import 'dart:async';

import '../../../core/platform/foreground_session_service.dart';
import '../../../core/platform/wifi_connectivity.dart';
import '../../../core/security/secure_credential_store.dart';
import '../../history/data/audit_repository.dart';
import '../../operations/application/verification_session_control.dart';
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
  cancelled,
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
  wifiUnavailable,
  alreadyRunning,
  notificationsPermissionDenied,
  foregroundServiceUnavailable,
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

/// Runs one request at a time against a documented HTTPS administrative
/// verifier. It never falls back to Captive Portal or WebView automation.
class VoucherVerificationService {
  VoucherVerificationService({
    required RouterProfileRepository routerProfiles,
    required SecureCredentialStore credentialStore,
    required VoucherRepository vouchers,
    required VoucherVerifierRegistry registry,
    required VerificationSessionRepository sessions,
    required OperationRepository operations,
    required AuditRepository auditRepository,
    required Future<bool> Function() isWifiConnected,
    required ForegroundSessionService foregroundService,
  })  : _routerProfiles = routerProfiles,
        _credentialStore = credentialStore,
        _vouchers = vouchers,
        _registry = registry,
        _sessions = sessions,
        _operations = operations,
        _auditRepository = auditRepository,
        _isWifiConnected = isWifiConnected,
        _foregroundService = foregroundService;

  final RouterProfileRepository _routerProfiles;
  final SecureCredentialStore _credentialStore;
  final VoucherRepository _vouchers;
  final VoucherVerifierRegistry _registry;
  final VerificationSessionRepository _sessions;
  final OperationRepository _operations;
  final AuditRepository _auditRepository;
  final Future<bool> Function() _isWifiConnected;
  final ForegroundSessionService _foregroundService;

  bool _active = false;
  VerificationSessionControl? _activeControl;
  VerificationSessionRuntimeSnapshot _runtimeSnapshot =
      const VerificationSessionRuntimeSnapshot(active: false);
  final StreamController<VerificationSessionRuntimeSnapshot> _runtimeChanges =
      StreamController<VerificationSessionRuntimeSnapshot>.broadcast();

  List<RouterVoucherVerifier> get verifiers => _registry.verifiers;
  bool get hasActiveSession => _active;
  ForegroundSessionService get foregroundSessionService => _foregroundService;
  VerificationSessionRuntimeSnapshot get runtimeSnapshot => _runtimeSnapshot;
  Stream<VerificationSessionRuntimeSnapshot> get runtimeChanges =>
      _runtimeChanges.stream;

  void pauseActiveSession() => _activeControl?.pause();
  void resumeActiveSession() => _activeControl?.resume();
  void cancelActiveSession() => _activeControl?.cancel();

  void _publishRuntime({
    required bool active,
    VerificationSessionProgress? progress,
  }) {
    _runtimeSnapshot = VerificationSessionRuntimeSnapshot(
      active: active,
      progress: progress,
    );
    if (!_runtimeChanges.isClosed) _runtimeChanges.add(_runtimeSnapshot);
  }

  Future<void> recoverInterruptedSessions() async {
    await _sessions.recoverInterruptedSessions();

    // A cold app start means the prior Dart coordinator no longer exists.
    // Stop any sticky notification service after the repository has marked
    // unfinished sessions indeterminate; never resume a remote request.
    await _foregroundService.stop();

    final running = await _operations.getAll(
      status: AdminOperationStatus.running,
      limit: 1000,
    );
    for (final operation in running) {
      if (operation.type != AdminOperationType.officialApiSync ||
          operation.totalItems < 1) {
        continue;
      }
      final events = await _operations.getEvents(operation.id);
      if (!events.any(
        (event) => event.eventCode == 'verification.session.started',
      )) {
        continue;
      }
      final fullyRecorded = operation.completedItems == operation.totalItems;
      await _operations.updateProgress(
        operationId: operation.id,
        status: fullyRecorded
            ? AdminOperationStatus.completed
            : AdminOperationStatus.failed,
        completedItems: operation.completedItems,
        totalItems: operation.totalItems,
        resultSummary: fullyRecorded
            ? 'All item results had been persisted before the app restarted.'
            : 'The app stopped during verification. The outcome was not retried automatically.',
      );
    }
  }

  Future<VoucherVerificationStartResult> verifyIssuedVouchers({
    required String routerProfileId,
    required List<String> voucherIds,
    required ForegroundSessionLabels notificationLabels,
    VerificationSessionControl? control,
    void Function(VerificationSessionProgress progress)? onProgress,
  }) async {
    if (_active) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.alreadyRunning,
      );
    }
    if (voucherIds.isEmpty ||
        voucherIds.length > 500 ||
        voucherIds.toSet().length != voucherIds.length) {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.invalidSelection,
      );
    }

    _active = true;
    final sessionControl = control ?? VerificationSessionControl();
    _activeControl = sessionControl;
    _publishRuntime(active: true);
    String? sessionId;
    String? operationId;
    var sessionFinalized = false;
    var foregroundStarted = false;
    var processed = 0;
    var valid = 0;
    var invalid = 0;
    var suspended = 0;
    var unknown = 0;

    void publish(
      VerificationExecutionState state, {
      String? currentItemLabel,
    }) {
      final progress = VerificationSessionProgress(
        sessionId: sessionId ?? '',
        requestedCount: voucherIds.length,
        completedCount: processed,
        validCount: valid,
        invalidCount: invalid,
        suspendedCount: suspended,
        unknownCount: unknown,
        state: state,
        currentItemLabel: currentItemLabel,
      );
      try {
        onProgress?.call(progress);
      } catch (_) {
        // A detached UI listener must never interrupt a verification session.
      }
      _publishRuntime(active: _active, progress: progress);

      if (foregroundStarted) {
        final nativeState = switch (state) {
          VerificationExecutionState.paused => 'paused',
          VerificationExecutionState.waitingForWifi => 'waitingForWifi',
          VerificationExecutionState.cancelling => 'cancelling',
          VerificationExecutionState.cancelled => 'cancelled',
          VerificationExecutionState.completed => 'completed',
          VerificationExecutionState.failed => 'failed',
          VerificationExecutionState.running => 'running',
        };
        unawaited(
          _foregroundService.update(
            state: nativeState,
            completedItems: processed,
            totalItems: voucherIds.length,
            labels: notificationLabels,
          ).catchError((_) {}),
        );
      }
    }

    try {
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

      final credentials = await _credentialStore.readRouterCredentials(
        profile.credentialRef ?? profile.id,
      );
      if (credentials == null ||
          (credentials.username.isEmpty &&
              credentials.password.isEmpty &&
              (credentials.apiToken?.isNotEmpty ?? false) == false)) {
        return const VoucherVerificationStartResult(
          status: VoucherVerificationStartStatus.credentialsMissing,
        );
      }

      var wifiConnected = false;
      try {
        wifiConnected = await _isWifiConnected();
      } catch (_) {
        wifiConnected = false;
      }
      if (!wifiConnected) {
        return const VoucherVerificationStartResult(
          status: VoucherVerificationStartStatus.wifiUnavailable,
        );
      }

      if (!await _foregroundService.ensureNotificationPermission()) {
        return const VoucherVerificationStartResult(
          status: VoucherVerificationStartStatus.notificationsPermissionDenied,
        );
      }

      final secrets = await _vouchers.getVoucherCodesForVerification(
        routerProfileId: profile.id,
        voucherIds: voucherIds,
      );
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

      foregroundStarted = await _foregroundService.start(
        sessionId: session.id,
        totalItems: secrets.length,
        labels: notificationLabels,
      );
      if (!foregroundStarted) {
        await _sessions.markUncertain(
          sessionId: session.id,
          status: VerificationSessionStatus.indeterminate,
        );
        sessionFinalized = true;
        await _operations.updateProgress(
          operationId: operation.id,
          status: AdminOperationStatus.failed,
          completedItems: 0,
          totalItems: secrets.length,
          resultSummary: 'Android foreground notification service could not be started. No voucher request was sent.',
        );
        return VoucherVerificationStartResult(
          status: VoucherVerificationStartStatus.foregroundServiceUnavailable,
          sessionId: session.id,
          operationId: operation.id,
        );
      }

      for (var itemIndex = 0; itemIndex < secrets.length; itemIndex++) {
        final canContinue = await sessionControl.waitUntilRunnable(
          isWifiConnected: _isWifiConnected,
          onState: (state) => publish(state),
        );
        if (!canContinue) {
          await _sessions.markUncertain(
            sessionId: session.id,
            status: VerificationSessionStatus.indeterminate,
          );
          sessionFinalized = true;
          await _operations.updateProgress(
            operationId: operation.id,
            status: AdminOperationStatus.cancelled,
            completedItems: processed,
            totalItems: secrets.length,
            resultSummary:
                'Cancelled at a safe checkpoint. No request was repeated.',
          );
          publish(VerificationExecutionState.cancelled);
          return VoucherVerificationStartResult(
            status: VoucherVerificationStartStatus.cancelled,
            sessionId: session.id,
            operationId: operation.id,
          );
        }

        final secret = secrets[itemIndex];
        final currentLabel = 'Voucher ' +
            (itemIndex + 1).toString() +
            ' of ' +
            secrets.length.toString();
        publish(
          VerificationExecutionState.running,
          currentItemLabel: currentLabel,
        );

        // Exactly one request is in flight. Each adapter must apply a bounded
        // timeout and must not perform hidden retries.
        final item = await verifier.verifyVoucher(
          profile: profile,
          credentials: credentials,
          sessionId: session.id,
          voucher: RouterVoucherVerificationPayload(
            voucherId: secret.voucherId,
            code: secret.code,
          ),
        );
        if (item.voucherId != secret.voucherId) {
          throw const FormatException(
            'Verifier returned a result for a different voucher.',
          );
        }

        await _sessions.recordItemResult(
          sessionId: session.id,
          item: item,
        );
        processed++;
        switch (item.status) {
          case VoucherVerificationItemStatus.valid:
            valid++;
            break;
          case VoucherVerificationItemStatus.invalid:
            invalid++;
            break;
          case VoucherVerificationItemStatus.suspended:
            suspended++;
            break;
          case VoucherVerificationItemStatus.unknown:
            unknown++;
            break;
        }
        await _operations.updateProgress(
          operationId: operation.id,
          status: AdminOperationStatus.running,
          completedItems: processed,
          totalItems: secrets.length,
        );
        publish(
          VerificationExecutionState.running,
          currentItemLabel: currentLabel,
        );
      }

      final status = await _sessions.finishRecorded(sessionId: session.id);
      sessionFinalized = true;
      final finalStatus = status == VerificationSessionStatus.completed
          ? VoucherVerificationStartStatus.completed
          : VoucherVerificationStartStatus.partial;

      await _operations.appendEvent(
        operationId: operation.id,
        level: status == VerificationSessionStatus.completed
            ? OperationEventLevel.success
            : OperationEventLevel.warning,
        eventCode: 'verification.session.completed',
        message: 'Per-voucher verification results were stored',
        safeMetadata: {
          'session_id': session.id,
          'processed': processed,
          'unknown': unknown,
        },
      );
      await _operations.updateProgress(
        operationId: operation.id,
        status: AdminOperationStatus.completed,
        completedItems: secrets.length,
        totalItems: secrets.length,
        resultSummary:
            'Verification session: ' + valid.toString() + ' valid, ' +
            invalid.toString() + ' invalid, ' + suspended.toString() +
            ' suspended, ' + unknown.toString() + ' unresolved.',
      );

      try {
        await _auditRepository.record(
          entityType: 'verification_session',
          entityId: session.id,
          action: 'provider_response_recorded',
          summary: 'Provider verification results recorded incrementally',
          safeMetadata: {
            'verifier': verifier.id,
            'count': processed,
            'unknown': unknown,
          },
        );
      } catch (_) {
        // Persisted per-item results remain authoritative if audit writing fails.
      }

      publish(VerificationExecutionState.completed);
      return VoucherVerificationStartResult(
        status: finalStatus,
        sessionId: session.id,
        operationId: operation.id,
      );
    } on VoucherNotEligibleForVerificationException {
      return const VoucherVerificationStartResult(
        status: VoucherVerificationStartStatus.vouchersNotConfirmed,
      );
    } catch (_) {
      if (sessionId != null && !sessionFinalized) {
        if (processed == voucherIds.length) {
          try {
            await _sessions.finishRecorded(sessionId: sessionId);
            sessionFinalized = true;
          } catch (_) {
            // Preserve the session as indeterminate if finalization is not safe.
          }
        }
        if (!sessionFinalized) {
          try {
            await _sessions.markUncertain(
              sessionId: sessionId,
              status: VerificationSessionStatus.indeterminate,
            );
            sessionFinalized = true;
          } catch (_) {
            // Never repeat the potentially completed remote request.
          }
        }
      }
      if (operationId != null) {
        try {
          final operation = await _operations.getById(operationId);
          if (operation != null &&
              operation.status != AdminOperationStatus.completed &&
              operation.status != AdminOperationStatus.failed &&
              operation.status != AdminOperationStatus.cancelled) {
            final allStored = processed == voucherIds.length && sessionFinalized;
            await _operations.updateProgress(
              operationId: operationId,
              status: allStored
                  ? AdminOperationStatus.completed
                  : AdminOperationStatus.failed,
              completedItems: processed.clamp(0, operation.totalItems).toInt(),
              totalItems: operation.totalItems,
              resultSummary: allStored
                  ? 'All voucher results were persisted before a secondary operation update failed.'
                  : 'Verification stopped with an indeterminate transport or persistence outcome. No automatic retry was performed.',
            );
          }
        } catch (_) {
          // Best-effort local bookkeeping only.
        }
      }
      publish(VerificationExecutionState.failed);
      return VoucherVerificationStartResult(
        status: sessionFinalized && processed == voucherIds.length
            ? (unknown == 0
                ? VoucherVerificationStartStatus.completed
                : VoucherVerificationStartStatus.partial)
            : sessionId == null
                ? VoucherVerificationStartStatus.failed
                : VoucherVerificationStartStatus.indeterminate,
        sessionId: sessionId,
        operationId: operationId,
      );
    } finally {
      if (foregroundStarted) {
        await _foregroundService.stop();
      }
      _active = false;
      _activeControl = null;
      _publishRuntime(
        active: false,
        progress: _runtimeSnapshot.progress,
      );
    }
  }
}
