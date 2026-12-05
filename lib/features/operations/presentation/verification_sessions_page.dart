import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/platform/foreground_session_service.dart';
import '../../../core/theme/app_palette.dart';
import '../../integrations/application/voucher_verification_service.dart';
import '../../operations/data/verification_session_repository.dart';
import '../../operations/domain/verification_session.dart';
import '../application/verification_session_control.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../routers/domain/router_profile.dart';
import '../../vouchers/data/voucher_repository.dart';
import '../../vouchers/domain/voucher.dart';

class VerificationSessionsPage extends StatefulWidget {
  const VerificationSessionsPage({
    super.key,
    required this.routerRepository,
    required this.voucherRepository,
    required this.sessionRepository,
    required this.verificationService,
    this.onNavigateHome,
    this.showAppBar = true,
  });

  final RouterProfileRepository routerRepository;
  final VoucherRepository voucherRepository;
  final VerificationSessionRepository sessionRepository;
  final VoucherVerificationService verificationService;
  final VoidCallback? onNavigateHome;
  final bool showAppBar;

  @override
  State<VerificationSessionsPage> createState() => _VerificationSessionsPageState();
}

class _VerificationSessionsPageState extends State<VerificationSessionsPage> {
  List<RouterProfile> _routers = const [];
  List<Voucher> _vouchers = const [];
  List<VerificationSession> _sessions = const [];
  final Set<String> _selectedVoucherIds = {};
  String? _routerId;
  bool _loading = true;
  bool _busy = false;
  bool _failed = false;
  VerificationSessionControl? _activeControl;
  VerificationSessionProgress? _progress;
  late final StreamSubscription<String> _foregroundCommandSubscription;

  List<RouterProfile> get _eligibleRouters => _routers
      .where((router) =>
          router.isActive &&
          router.integrationKind == RouterIntegrationKind.officialAdminApi &&
          router.protocol == RouterProtocol.https)
      .toList(growable: false);

  bool get _hasVerifier => widget.verificationService.verifiers.isNotEmpty;

  @override
  void initState() {
    super.initState();
    _foregroundCommandSubscription =
        widget.verificationService.foregroundSessionService.commands.listen(
      (command) {
        final control = _activeControl;
        if (control == null) return;
        switch (command) {
          case 'pause':
            control.pause();
            break;
          case 'resume':
            control.resume();
            break;
          case 'cancel':
            control.cancel();
            break;
        }
      },
    );
    _load();
  }

  @override
  void dispose() {
    _foregroundCommandSubscription.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final routers = await widget.routerRepository.getAll();
      final sessions = await widget.sessionRepository.getRecent(limit: 100);
      final eligible = routers
          .where((router) =>
              router.isActive &&
              router.integrationKind == RouterIntegrationKind.officialAdminApi &&
              router.protocol == RouterProtocol.https)
          .toList(growable: false);
      final nextRouterId = eligible.any((router) => router.id == _routerId)
          ? _routerId
          : eligible.isEmpty
              ? null
              : eligible.first.id;
      final vouchers = nextRouterId == null
          ? <Voucher>[]
          : await widget.voucherRepository.getIssuedConfirmedForRouter(
              nextRouterId,
              limit: 500,
            );
      if (!mounted) return;
      setState(() {
        _routers = routers;
        _sessions = sessions;
        _routerId = nextRouterId;
        _vouchers = vouchers;
        _selectedVoucherIds.removeWhere(
          (id) => !_vouchers.any((voucher) => voucher.id == id),
        );
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<void> _changeRouter(String? value) async {
    if (value == null || value == _routerId || _busy) return;
    setState(() {
      _routerId = value;
      _vouchers = const [];
      _selectedVoucherIds.clear();
      _loading = true;
    });
    try {
      final vouchers = await widget.voucherRepository
          .getIssuedConfirmedForRouter(value, limit: 500);
      if (!mounted) return;
      setState(() {
        _vouchers = vouchers;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _toggleVoucher(String id, bool selected) {
    setState(() {
      if (selected) {
        if (_selectedVoucherIds.length < 500) {
          _selectedVoucherIds.add(id);
        }
      } else {
        _selectedVoucherIds.remove(id);
      }
    });
  }

  Future<void> _startVerification() async {
    final strings = AppStrings.of(context);
    final routerId = _routerId;
    if (_busy || routerId == null || _selectedVoucherIds.isEmpty) return;
    if (!_hasVerifier) {
      _message(strings.verificationNoVerifier, error: true);
      return;
    }

    final control = VerificationSessionControl();
    setState(() {
      _busy = true;
      _activeControl = control;
      _progress = null;
    });
    try {
      final selectedIds = _vouchers
          .where((voucher) => _selectedVoucherIds.contains(voucher.id))
          .map((voucher) => voucher.id)
          .toList(growable: false);
      final result = await widget.verificationService.verifyIssuedVouchers(
        routerProfileId: routerId,
        voucherIds: selectedIds,
        notificationLabels: ForegroundSessionLabels(
          title: strings.verificationNotificationTitle,
          running: strings.verificationNotificationRunning,
          paused: strings.verificationNotificationPaused,
          waitingForWifi: strings.verificationNotificationWaitingWifi,
          cancelling: strings.verificationNotificationCancelling,
          completed: strings.verificationNotificationCompleted,
          interrupted: strings.verificationNotificationInterrupted,
          interruptedBody: strings.verificationNotificationInterruptedBody,
          pauseAction: strings.verificationNotificationPause,
          resumeAction: strings.verificationNotificationResume,
          cancelAction: strings.verificationNotificationCancel,
          dismissAction: strings.verificationNotificationDismiss,
        ),
        control: control,
        onProgress: (progress) {
          if (!mounted) return;
          setState(() => _progress = progress);
        },
      );
      if (!mounted) return;

      final message = switch (result.status) {
        VoucherVerificationStartStatus.completed => strings.verificationComplete,
        VoucherVerificationStartStatus.partial => strings.verificationPartial,
        VoucherVerificationStartStatus.indeterminate => strings.verificationIndeterminate,
        VoucherVerificationStartStatus.verifierMissing => strings.verificationNoVerifier,
        VoucherVerificationStartStatus.vouchersNotConfirmed => strings.verificationNoVouchers,
        VoucherVerificationStartStatus.invalidSelection => strings.verificationSelectFirst,
        VoucherVerificationStartStatus.cancelled => strings.verificationCancelled,
        VoucherVerificationStartStatus.wifiUnavailable => strings.verificationWifiRequired,
        VoucherVerificationStartStatus.alreadyRunning => strings.verificationAlreadyRunning,
        VoucherVerificationStartStatus.notificationsPermissionDenied =>
          strings.verificationNotificationPermissionDenied,
        VoucherVerificationStartStatus.foregroundServiceUnavailable =>
          strings.verificationForegroundUnavailable,
        VoucherVerificationStartStatus.notificationsPermissionDenied =>
          strings.verificationNotificationPermissionDenied,
        VoucherVerificationStartStatus.foregroundServiceUnavailable =>
          strings.verificationForegroundUnavailable,
        VoucherVerificationStartStatus.failed ||
        VoucherVerificationStartStatus.profileMissing ||
        VoucherVerificationStartStatus.profileInactive ||
        VoucherVerificationStartStatus.notOfficialApi ||
        VoucherVerificationStartStatus.insecureTransport ||
        VoucherVerificationStartStatus.verifierAmbiguous ||
        VoucherVerificationStartStatus.credentialsMissing ||
        VoucherVerificationStartStatus.secureStorageUnavailable =>
          strings.verificationFailed,
      };
      final isError = result.status != VoucherVerificationStartStatus.completed &&
          result.status != VoucherVerificationStartStatus.partial &&
          result.status != VoucherVerificationStartStatus.cancelled;
      _message(message, error: isError);
      _selectedVoucherIds.clear();
      await _load();
    } catch (_) {
      if (mounted) _message(strings.verificationFailed, error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _activeControl = null;
        });
      }
    }
  }

  void _message(String value, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(value),
        backgroundColor: error ? Theme.of(context).colorScheme.error : null,
      ),
    );
  }

  String _sessionStatus(AppStrings strings, VerificationSessionStatus status) =>
      switch (status) {
        VerificationSessionStatus.running => strings.verificationStatusRunning,
        VerificationSessionStatus.completed => strings.verificationStatusCompleted,
        VerificationSessionStatus.partial => strings.verificationStatusPartial,
        VerificationSessionStatus.indeterminate => strings.verificationStatusIndeterminate,
        VerificationSessionStatus.failed => strings.verificationStatusFailed,
      };

  Color _sessionColor(BuildContext context, VerificationSessionStatus status) =>
      switch (status) {
        VerificationSessionStatus.completed => const Color(0xFF16A34A),
        VerificationSessionStatus.partial => const Color(0xFFD97706),
        VerificationSessionStatus.indeterminate => const Color(0xFFD97706),
        VerificationSessionStatus.failed => Theme.of(context).colorScheme.error,
        VerificationSessionStatus.running => Theme.of(context).colorScheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: widget.showAppBar
          ? AppBar(
              title: Text(strings.verificationTitle),
              actions: [
                IconButton(
                  tooltip: strings.retry,
                  onPressed: _busy ? null : _load,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _failed
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(strings.verificationLoadFailed),
                      const SizedBox(height: 10),
                      OutlinedButton(
                        onPressed: _load,
                        child: Text(strings.retry),
                      ),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                    children: [
                      _LegacyTestStatusPanel(
                        progress: _progress,
                        selectedCount: _selectedVoucherIds.length,
                        availableCount: _vouchers.length,
                        busy: _busy,
                        strings: strings,
                      ),
                      const SizedBox(height: 12),
                      _LegacyTestPreviewPanel(
                        strings: strings,
                        progress: _progress,
                        busy: _busy,
                      ),
                      const SizedBox(height: 10),
                      _Notice(
                        icon: Icons.info_outline_rounded,
                        text: strings.testEngineNotAvailable,
                        warning: true,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        strings.verificationDescription,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.5,
                            ),
                      ),
                      const SizedBox(height: 14),
                      if (!_hasVerifier)
                        _Notice(
                          icon: Icons.link_off_rounded,
                          text: strings.verificationNoVerifier,
                          warning: true,
                        ),
                      if (_eligibleRouters.isEmpty)
                        _Notice(
                          icon: Icons.router_outlined,
                          text: strings.verificationNoRouters,
                        )
                      else ...[
                        DropdownButtonFormField<String>(
                          initialValue: _routerId,
                          decoration: InputDecoration(
                            labelText: strings.verificationRouter,
                          ),
                          items: _eligibleRouters
                              .map((router) => DropdownMenuItem(
                                    value: router.id,
                                    child: Text(router.name),
                                  ))
                              .toList(growable: false),
                          onChanged: _busy ? null : _changeRouter,
                        ),
                        const SizedBox(height: 12),
                        if (_vouchers.isEmpty)
                          _Notice(
                            icon: Icons.confirmation_number_outlined,
                            text: strings.verificationNoVouchers,
                          )
                        else ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  strings.verificationSelectedCount,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                              ),
                              Text(
                                _selectedVoucherIds.length.toString() + ' / ' + _vouchers.length.toString(),
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          ..._vouchers.map(
                            (voucher) => CheckboxListTile(
                              value: _selectedVoucherIds.contains(voucher.id),
                              onChanged: _busy
                                  ? null
                                  : (checked) => _toggleVoucher(
                                        voucher.id,
                                        checked ?? false,
                                      ),
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                voucher.maskedCode,
                                textDirection: TextDirection.ltr,
                                textAlign: TextAlign.start,
                                style: const TextStyle(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                voucher.issuanceSource ?? voucher.sourceLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                      ],
                      const SizedBox(height: 14),
                      _VerificationActionControls(
                        busy: _busy,
                        paused:
                            _progress?.state == VerificationExecutionState.paused,
                        canStart: _hasVerifier &&
                            _selectedVoucherIds.isNotEmpty &&
                            !_busy &&
                            _eligibleRouters.isNotEmpty,
                        strings: strings,
                        onNavigateHome: widget.onNavigateHome,
                        onStart: _startVerification,
                        onPause: _activeControl?.pause,
                        onResume: _activeControl?.resume,
                        onCancel: _activeControl?.cancel,
                      ),
                      const SizedBox(height: 26),
                      Text(
                        strings.verificationSessions,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 10),
                      if (_sessions.isEmpty)
                        _Notice(
                          icon: Icons.history_rounded,
                          text: strings.verificationNoSessions,
                        )
                      else
                        ..._sessions.map((session) {
                          final matchingRouters = _routers
                              .where((item) => item.id == session.routerProfileId)
                              .toList(growable: false);
                          final router = matchingRouters.isEmpty
                              ? null
                              : matchingRouters.first;
                          final color = _sessionColor(context, session.status);
                          return Container(
                            margin: const EdgeInsets.only(bottom: 9),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Theme.of(context).brightness == Brightness.dark
                                    ? AppPalette.darkBorder
                                    : AppPalette.lightBorder,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        router?.name ?? session.routerProfileId,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                              fontWeight: FontWeight.w800,
                                            ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 9,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: color.withAlpha(22),
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Text(
                                        _sessionStatus(strings, session.status),
                                        style: TextStyle(
                                          color: color,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 12,
                                  runSpacing: 6,
                                  children: [
                                    _CountLabel(label: strings.verificationValid, value: session.validCount),
                                    _CountLabel(label: strings.verificationInvalid, value: session.invalidCount),
                                    _CountLabel(label: strings.verificationSuspended, value: session.suspendedCount),
                                    _CountLabel(label: strings.verificationResultUnknown, value: session.unknownCount),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  session.createdAt.toLocal().toString(),
                                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}


class _LegacyTestStatusPanel extends StatelessWidget {
  const _LegacyTestStatusPanel({
    required this.progress,
    required this.selectedCount,
    required this.availableCount,
    required this.busy,
    required this.strings,
  });

  final VerificationSessionProgress? progress;
  final int selectedCount;
  final int availableCount;
  final bool busy;
  final AppStrings strings;

  String _statusLabel() {
    final current = progress;
    if (current == null) {
      return busy ? strings.homeSessionPreparing : strings.verificationStandby;
    }
    return switch (current.state) {
      VerificationExecutionState.running => strings.verificationStatusRunning,
      VerificationExecutionState.paused => strings.verificationPaused,
      VerificationExecutionState.waitingForWifi =>
        strings.verificationWaitingForWifi,
      VerificationExecutionState.cancelling => strings.verificationCancelling,
      VerificationExecutionState.cancelled => strings.verificationCancelled,
      VerificationExecutionState.completed =>
        strings.verificationStatusCompleted,
      VerificationExecutionState.failed => strings.verificationStatusFailed,
    };
  }

  String _statusDescription() {
    final current = progress;
    if (current == null) {
      return busy ? strings.homeSessionPreparing : strings.verificationDescription;
    }
    return switch (current.state) {
      VerificationExecutionState.running =>
        strings.verificationNotificationRunning,
      VerificationExecutionState.paused => strings.verificationPaused,
      VerificationExecutionState.waitingForWifi =>
        strings.verificationWaitingForWifi,
      VerificationExecutionState.cancelling => strings.verificationCancelling,
      VerificationExecutionState.cancelled => strings.verificationCancelled,
      VerificationExecutionState.completed => strings.verificationComplete,
      VerificationExecutionState.failed => strings.verificationFailed,
    };
  }

  Color _statusColor(BuildContext context) {
    final current = progress;
    if (current == null) {
      return busy
          ? Theme.of(context).colorScheme.primary
          : AppPalette.darkTextMuted;
    }
    return switch (current.state) {
      VerificationExecutionState.running => AppPalette.successDark,
      VerificationExecutionState.paused ||
      VerificationExecutionState.waitingForWifi ||
      VerificationExecutionState.cancelling => AppPalette.warningDark,
      VerificationExecutionState.cancelled =>
        Theme.of(context).colorScheme.onSurfaceVariant,
      VerificationExecutionState.completed => AppPalette.networkErrorDark,
      VerificationExecutionState.failed => Theme.of(context).colorScheme.error,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final current = progress;
    final hasProgress = current != null;
    final requested = current?.requestedCount ?? 0;
    final completed = current?.completedCount ?? 0;
    final ratio = requested <= 0
        ? 0.0
        : (completed / requested).clamp(0.0, 1.0).toDouble();
    final percent = hasProgress ? '${(ratio * 100).round()}%' : '--';
    final statusColor = _statusColor(context);
    final currentLabel = current?.currentItemLabel ??
        (hasProgress
            ? strings.verificationProgressCount(completed, requested)
            : strings.verificationStandby);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppPalette.darkSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: busy ? AppPalette.brandSignalRed : AppPalette.darkBorder,
          width: busy ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 50,
                height: 50,
                decoration: BoxDecoration(
                  color: statusColor.withAlpha(22),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: statusColor.withAlpha(110)),
                ),
                child: Icon(
                  busy
                      ? Icons.wifi_tethering_rounded
                      : Icons.wifi_tethering_off_rounded,
                  color: statusColor,
                  size: 25,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Text(
                            _statusLabel(),
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Icon(
                          Icons.check_circle_outline_rounded,
                          color: statusColor,
                          size: 15,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            strings.testStatusTitle,
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _statusDescription(),
                      textAlign: TextAlign.end,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppPalette.darkTextSecondary,
                        fontSize: 10,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 50,
                height: 50,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: hasProgress ? ratio : 0,
                        strokeWidth: 4,
                        backgroundColor: AppPalette.darkBorder,
                        color: statusColor,
                      ),
                    ),
                    Icon(
                      Icons.wifi_rounded,
                      color: statusColor,
                      size: 21,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 13),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: hasProgress ? ratio : 0,
                    minHeight: 6,
                    backgroundColor: const Color(0xFF141A28),
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  currentLabel,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppPalette.darkTextSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _LegacyTestCounter(
                  label: strings.verificationSelectedCount,
                  value: '${selectedCount} / ${availableCount}',
                  color: colors.primary,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: _LegacyTestCounter(
                  label: strings.verificationProgressLabel,
                  value: hasProgress
                      ? '${completed} / ${requested}'
                      : strings.verificationStandby,
                  color: statusColor,
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.only(top: 7),
              child: Text(
                percent,
                style: TextStyle(
                  color: statusColor,
                  fontSize: 10,
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LegacyTestCounter extends StatelessWidget {
  const _LegacyTestCounter({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: AppPalette.darkSurfaceRaised,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppPalette.darkBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            label,
            textAlign: TextAlign.end,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppPalette.darkTextSecondary,
                ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            textAlign: TextAlign.end,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w900,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }
}

class _LegacyTestPreviewPanel extends StatelessWidget {
  const _LegacyTestPreviewPanel({
    required this.strings,
    required this.progress,
    required this.busy,
  });

  final AppStrings strings;
  final VerificationSessionProgress? progress;
  final bool busy;

  String _badgeLabel() {
    final current = progress;
    if (current == null) {
      return busy ? strings.testPreviewPreparing : strings.testPreviewStandby;
    }
    return switch (current.state) {
      VerificationExecutionState.running => strings.testPreviewVerifying,
      VerificationExecutionState.paused => strings.testPreviewPaused,
      VerificationExecutionState.waitingForWifi => strings.testPreviewWaiting,
      VerificationExecutionState.cancelling => strings.testPreviewStopping,
      VerificationExecutionState.cancelled => strings.testPreviewCancelled,
      VerificationExecutionState.completed => strings.testPreviewDone,
      VerificationExecutionState.failed => strings.testPreviewFailed,
    };
  }

  Color _badgeColor(BuildContext context) {
    final current = progress;
    if (current == null) {
      return busy
          ? Theme.of(context).colorScheme.primary
          : AppPalette.darkTextMuted;
    }
    return switch (current.state) {
      VerificationExecutionState.running => AppPalette.successDark,
      VerificationExecutionState.paused ||
      VerificationExecutionState.waitingForWifi ||
      VerificationExecutionState.cancelling => AppPalette.warningDark,
      VerificationExecutionState.cancelled =>
        Theme.of(context).colorScheme.onSurfaceVariant,
      VerificationExecutionState.completed => AppPalette.networkErrorDark,
      VerificationExecutionState.failed => Theme.of(context).colorScheme.error,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final badgeColor = _badgeColor(context);
    return Container(
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: AppPalette.darkSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: busy ? badgeColor.withAlpha(175) : AppPalette.darkBorder,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: const BoxDecoration(
                color: Color(0xFF111827),
                border: Border(
                  bottom: BorderSide(color: AppPalette.darkBorder),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withAlpha(22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: badgeColor.withAlpha(100)),
                    ),
                    child: Text(
                      _badgeLabel(),
                      style: TextStyle(
                        color: badgeColor,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    strings.testPreviewTitle,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    Icons.desktop_windows_outlined,
                    color: colors.primary,
                    size: 18,
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(minHeight: 190),
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
              decoration: const BoxDecoration(
                color: Color(0xFF070A12),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 58,
                    height: 58,
                    decoration: BoxDecoration(
                      color: const Color(0xFF111827),
                      borderRadius: BorderRadius.circular(17),
                      border: Border.all(color: AppPalette.darkBorder),
                    ),
                    child: const Icon(
                      Icons.web_asset_off_rounded,
                      color: Color(0xFF64748B),
                      size: 29,
                    ),
                  ),
                  const SizedBox(height: 13),
                  Text(
                    strings.testPreviewUnavailable,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFFCBD5E1),
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    strings.testPreviewUnavailableDescription,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF64748B),
                      fontSize: 10,
                      height: 1.5,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VerificationActionControls extends StatelessWidget {
  const _VerificationActionControls({
    required this.busy,
    required this.paused,
    required this.canStart,
    required this.strings,
    required this.onStart,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    this.onNavigateHome,
  });

  final bool busy;
  final bool paused;
  final bool canStart;
  final AppStrings strings;
  final VoidCallback onStart;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final VoidCallback? onCancel;
  final VoidCallback? onNavigateHome;

  @override
  Widget build(BuildContext context) {
    if (busy) {
      return Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: onCancel,
              icon: const Icon(Icons.stop_circle_outlined),
              label: Text(strings.verificationCancelAfterCurrent),
              style: OutlinedButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
                side: BorderSide(
                  color: Theme.of(context).colorScheme.error.withAlpha(190),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton.icon(
              onPressed: paused ? onResume : onPause,
              icon: Icon(
                paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
              ),
              label: Text(
                paused ? strings.verificationResume : strings.verificationPause,
              ),
            ),
          ),
        ],
      );
    }

    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: onNavigateHome,
            icon: const Icon(Icons.home_outlined),
            label: Text(strings.testReturnHome),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton.icon(
            onPressed: canStart ? onStart : null,
            icon: const Icon(Icons.verified_user_outlined),
            label: Text(strings.verificationStart),
          ),
        ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.warning = false});

  final IconData icon;
  final String text;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon,
            size: 18,
            color: warning ? colors.error : colors.onSurfaceVariant,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: warning ? colors.error : colors.onSurfaceVariant,
                    height: 1.45,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CountLabel extends StatelessWidget {
  const _CountLabel({required this.label, required this.value});

  final String label;
  final int value;

  @override
  Widget build(BuildContext context) => Text(
        '$label: $value',
        style: Theme.of(context).textTheme.labelSmall,
      );
}
