import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../integrations/application/voucher_verification_service.dart';
import '../application/verification_session_control.dart';

class VerificationSessionsPage extends StatefulWidget {
  const VerificationSessionsPage({
    super.key,
    required this.verificationService,
    this.onNavigateHome,
    this.showAppBar = true,
  });

  final VoucherVerificationService verificationService;
  final VoidCallback? onNavigateHome;
  final bool showAppBar;

  @override
  State<VerificationSessionsPage> createState() =>
      _VerificationSessionsPageState();
}

class _VerificationSessionsPageState extends State<VerificationSessionsPage> {
  late VerificationSessionRuntimeSnapshot _runtime;
  late final StreamSubscription<VerificationSessionRuntimeSnapshot>
      _runtimeSubscription;

  VerificationSessionProgress? get _progress => _runtime.progress;
  bool get _busy => _runtime.active;
  bool get _paused =>
      _progress?.state == VerificationExecutionState.paused;

  @override
  void initState() {
    super.initState();
    _runtime = widget.verificationService.runtimeSnapshot;
    _runtimeSubscription =
        widget.verificationService.runtimeChanges.listen((runtime) {
      if (!mounted) return;
      setState(() => _runtime = runtime);
    });
  }

  @override
  void dispose() {
    _runtimeSubscription.cancel();
    super.dispose();
  }

  Future<void> _requestCancel() async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.homeCancelConfirmTitle),
        content: Text(strings.homeCancelConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.homeStopSession),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      widget.verificationService.cancelActiveSession();
    }
  }

  String _statusLabel(AppStrings strings) {
    final progress = _progress;
    if (progress == null) {
      return _busy ? strings.homeSessionPreparing : strings.verificationStandby;
    }
    return switch (progress.state) {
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

  Color _statusColor(BuildContext context) {
    final progress = _progress;
    if (progress == null) {
      return _busy
          ? Theme.of(context).colorScheme.primary
          : Theme.of(context).colorScheme.onSurfaceVariant;
    }
    return switch (progress.state) {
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
    final strings = AppStrings.of(context);
    return Scaffold(
      appBar: widget.showAppBar ? AppBar(title: Text(strings.testTab)) : null,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
            children: [
              _LegacyTestStatusPanel(
                progress: _progress,
                busy: _busy,
                status: _statusLabel(strings),
                statusColor: _statusColor(context),
                strings: strings,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: _LegacyTestPreviewPanel(
                  progress: _progress,
                  busy: _busy,
                  strings: strings,
                  statusColor: _statusColor(context),
                ),
              ),
              const SizedBox(height: 12),
              _VerificationActionControls(
                busy: _busy,
                paused: _paused,
                strings: strings,
                onPause: widget.verificationService.pauseActiveSession,
                onResume: widget.verificationService.resumeActiveSession,
                onCancel: _requestCancel,
                onNavigateHome: widget.onNavigateHome,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegacyTestStatusPanel extends StatelessWidget {
  const _LegacyTestStatusPanel({
    required this.progress,
    required this.busy,
    required this.status,
    required this.statusColor,
    required this.strings,
  });

  final VerificationSessionProgress? progress;
  final bool busy;
  final String status;
  final Color statusColor;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final requested = progress?.requestedCount ?? 0;
    final completed = progress?.completedCount ?? 0;
    final ratio = requested <= 0
        ? 0.0
        : (completed / requested).clamp(0.0, 1.0).toDouble();
    final percent = progress == null ? '--' : '${(ratio * 100).round()}%';
    final currentLabel = progress?.currentItemLabel ??
        (progress == null
            ? strings.verificationStandby
            : strings.verificationProgressCount(completed, requested));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: busy ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant,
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
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        status,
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
                    Icon(Icons.check_circle_outline_rounded,
                        color: statusColor, size: 15),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        strings.testStatusTitle,
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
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
                        value: progress == null ? 0 : ratio,
                        strokeWidth: 4,
                        backgroundColor: Theme.of(context).colorScheme.outlineVariant,
                        color: statusColor,
                      ),
                    ),
                    Icon(Icons.wifi_rounded, color: statusColor, size: 21),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress == null ? 0 : ratio,
                    minHeight: 6,
                    backgroundColor: const Theme.of(context).colorScheme.surfaceContainerHighest,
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
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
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

class _LegacyTestPreviewPanel extends StatelessWidget {
  const _LegacyTestPreviewPanel({
    required this.progress,
    required this.busy,
    required this.strings,
    required this.statusColor,
  });

  final VerificationSessionProgress? progress;
  final bool busy;
  final AppStrings strings;
  final Color statusColor;

  String _badgeLabel() {
    if (progress == null) {
      return busy ? strings.testPreviewPreparing : strings.testPreviewStandby;
    }
    return switch (progress!.state) {
      VerificationExecutionState.running => strings.testPreviewVerifying,
      VerificationExecutionState.paused => strings.testPreviewPaused,
      VerificationExecutionState.waitingForWifi => strings.testPreviewWaiting,
      VerificationExecutionState.cancelling => strings.testPreviewStopping,
      VerificationExecutionState.cancelled => strings.testPreviewCancelled,
      VerificationExecutionState.completed => strings.testPreviewDone,
      VerificationExecutionState.failed => strings.testPreviewFailed,
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(1),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: busy ? statusColor : Theme.of(context).colorScheme.outlineVariant,
          width: busy ? 1.5 : 1,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                border: Border(
                  bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withAlpha(22),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: statusColor.withAlpha(100)),
                    ),
                    child: Text(
                      _badgeLabel(),
                      style: TextStyle(
                        color: statusColor,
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
                          color: Theme.of(context).colorScheme.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.desktop_windows_outlined, color: colors.primary, size: 18),
                ],
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                color: const Theme.of(context).colorScheme.surfaceContainerLowest,
                padding: const EdgeInsets.all(22),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: const Theme.of(context).colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                      ),
                      child: Icon(
                        Icons.web_asset_off_rounded,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        size: 34,
                      ),
                    ),
                    const SizedBox(height: 13),
                    Text(
                      strings.testPreviewUnavailable,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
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
    required this.strings,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
    required this.onNavigateHome,
  });

  final bool busy;
  final bool paused;
  final AppStrings strings;
  final VoidCallback onPause;
  final VoidCallback onResume;
  final VoidCallback onCancel;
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
              label: Text(strings.homeStopSession),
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
              icon: Icon(paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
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
            onPressed: onNavigateHome,
            icon: const Icon(Icons.play_circle_outline_rounded),
            label: Text(strings.testStartFromHome),
          ),
        ),
      ],
    );
  }
}
