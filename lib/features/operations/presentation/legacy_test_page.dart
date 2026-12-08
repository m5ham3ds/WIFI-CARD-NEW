import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../application/legacy_voucher_test_engine.dart';
import '../data/legacy_test_repository.dart';

class LegacyTestPage extends StatefulWidget {
  const LegacyTestPage({
    super.key,
    required this.engine,
    required this.repository,
    required this.onNavigateHome,
    this.showAppBar = true,
  });

  final LegacyVoucherTestEngine engine;
  final LegacyTestRepository repository;
  final VoidCallback onNavigateHome;
  final bool showAppBar;

  @override
  State<LegacyTestPage> createState() => _LegacyTestPageState();
}

class _LegacyTestPageState extends State<LegacyTestPage> {
  late LegacyTestProgress _progress;
  StreamSubscription<LegacyTestProgress>? _subscription;
  bool _commandBusy = false;
  List<LegacyTestResultRecord> _results = const [];
  String _loadedSessionId = '';
  final ScrollController _resultsScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _progress = widget.engine.snapshot;
    _subscription = widget.engine.progress.listen(_handleProgress);
    if (_progress.sessionId.isNotEmpty) _refreshResults(_progress.sessionId);
  }

  @override
  void didUpdateWidget(covariant LegacyTestPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.engine != widget.engine) {
      _subscription?.cancel();
      _progress = widget.engine.snapshot;
      _subscription = widget.engine.progress.listen(_handleProgress);
      if (_progress.sessionId.isNotEmpty) _refreshResults(_progress.sessionId);
    }
  }

  void _handleProgress(LegacyTestProgress progress) {
    if (!mounted) return;
    setState(() => _progress = progress);
    if (progress.sessionId.isNotEmpty &&
        (progress.sessionId != _loadedSessionId ||
            progress.completed > _results.length)) {
      _refreshResults(progress.sessionId);
    }
  }

  Future<void> _refreshResults(String sessionId) async {
    try {
      final results = await widget.repository.getResults(sessionId);
      if (!mounted || sessionId != _progress.sessionId) return;
      setState(() {
        _loadedSessionId = sessionId;
        _results = results;
      });
    } catch (_) {
      // Keep the live session usable if the history query temporarily fails.
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _resultsScrollController.dispose();
    super.dispose();
  }

  Future<void> _confirmCancel() async {
    if (_commandBusy ||
        !_progress.active ||
        _progress.status == 'starting' ||
        _progress.status == 'cancelling') return;
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(strings.legacyTestCancelConfirmTitle),
        content: Text(strings.legacyTestCancelConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(strings.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(strings.legacyTestCancel),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted && _progress.active) {
      await _command(() => widget.engine.cancel());
    }
  }

  Future<void> _command(Future<void> Function() action) async {
    if (_commandBusy) return;
    setState(() => _commandBusy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).verificationFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _commandBusy = false);
    }
  }

  String _statusLabel(AppStrings strings) => switch (_progress.status) {
        'starting' || 'running' => strings.verificationStatusRunning,
        'paused' => strings.verificationPaused,
        'waiting_wifi' => strings.verificationWaitingForWifi,
        'cancelling' => strings.verificationCancelling,
        'completed' => strings.verificationStatusCompleted,
        'partial' => strings.verificationStatusPartial,
        'cancelled' => strings.verificationCancelled,
        'failed' => strings.verificationStatusFailed,
        _ => strings.legacyTestStandby,
      };

  Color _statusColor(BuildContext context) => switch (_progress.status) {
        'starting' || 'running' => AppPalette.successDark,
        'paused' || 'waiting_wifi' || 'cancelling' => AppPalette.warningDark,
        'completed' => AppPalette.successDark,
        'partial' => AppPalette.warningDark,
        'failed' => Theme.of(context).colorScheme.error,
        'cancelled' => Theme.of(context).colorScheme.onSurfaceVariant,
        _ => Theme.of(context).colorScheme.onSurfaceVariant,
      };

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final active = _progress.active;
    final ratio = _progress.fraction;
    // Mirror the old Test screen: show the captured WebView only while a
    // session is active; completed/idle screens return to the standby state.
    final image = active ? _progress.screenshot : null;

    return Scaffold(
      appBar: widget.showAppBar ? AppBar(title: Text(strings.testTab)) : null,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
            children: [
              _LegacyTestStatusCard(
                progress: _progress,
                statusLabel: _statusLabel(strings),
                statusColor: _statusColor(context),
                active: active,
                strings: strings,
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        color: Theme.of(context).colorScheme.surface,
                        child: Row(
                          children: [
                            Icon(Icons.language_rounded, color: Theme.of(context).colorScheme.primary, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                strings.legacyTestPreviewTitle,
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      color: Theme.of(context).colorScheme.onSurface,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ),
                            if (active)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: AppPalette.successDark.withAlpha(30),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppPalette.successDark.withAlpha(120)),
                                ),
                                child: Text(
                                  _progress.screenshotFrameSequence > 0
                                      ? 'LIVE · ${_progress.screenshotFrameSequence}'
                                      : 'LIVE',
                                  style: TextStyle(
                                    color: AppPalette.successDark,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: image == null
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (active)
                                        SizedBox(
                                          width: 30,
                                          height: 30,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            valueColor: AlwaysStoppedAnimation<Color>(
                                              colors.primary,
                                            ),
                                          ),
                                        )
                                      else
                                        Icon(
                                          Icons.web_asset_off_rounded,
                                          color: colors.onSurfaceVariant,
                                          size: 42,
                                        ),
                                      const SizedBox(height: 10),
                                      Text(
                                        active ? strings.legacyTestPreviewWaiting : strings.legacyTestNoActiveSession,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ClipRect(
                                child: InteractiveViewer(
                                  constrained: true,
                                  minScale: 0.7,
                                  maxScale: 3,
                                  child: SizedBox.expand(
                                    child: Image.memory(
                                      image,
                                      fit: BoxFit.contain,
                                      gaplessPlayback: true,
                                      filterQuality: FilterQuality.low,
                                      errorBuilder: (_, __, ___) => Center(
                                        child: Text(strings.legacyTestPreviewWaiting),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
              if (_results.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  height: 188,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        strings.legacyTestResultsTitle,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                      const SizedBox(height: 5),
                      Expanded(
                        child: Scrollbar(
                          controller: _resultsScrollController,
                          thumbVisibility: _results.length > 3,
                          interactive: true,
                          child: ListView.separated(
                            controller: _resultsScrollController,
                            primary: false,
                            padding: EdgeInsets.zero,
                            physics: const AlwaysScrollableScrollPhysics(),
                            itemCount: _results.length,
                            separatorBuilder: (context, index) => Divider(
                              height: 1,
                              thickness: 0.7,
                              indent: 5,
                              endIndent: 5,
                              color: Theme.of(context).colorScheme.outlineVariant,
                            ),
                            itemBuilder: (context, index) {
                              final item = _results[_results.length - 1 - index];
                              final succeeded = item.category == 'SUCCESS';
                              final failed = item.category == 'FAILURE';
                              final color = succeeded
                                  ? AppPalette.successDark
                                  : failed
                                      ? AppPalette.failureDark
                                      : AppPalette.warningDark;
                              return ListTile(
                                dense: true,
                                visualDensity: VisualDensity.compact,
                                minVerticalPadding: 0,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                ),
                                minLeadingWidth: 72,
                                horizontalTitleGap: 8,
                                leading: SizedBox(
                                  width: 72,
                                  child: Text(
                                    item.code,
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    textDirection: TextDirection.ltr,
                                    style: TextStyle(
                                      color: color,
                                      fontFamily: 'monospace',
                                      fontWeight: FontWeight.w800,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                                title: Text(
                                  item.message,
                                  maxLines: 1,
                                  softWrap: false,
                                  overflow: TextOverflow.ellipsis,
                                  textDirection: TextDirection.rtl,
                                  textAlign: TextAlign.right,
                                  style: TextStyle(
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                    fontSize: 11,
                                  ),
                                ),
                                trailing: Icon(
                                  succeeded
                                      ? Icons.check_circle_outline_rounded
                                      : failed
                                          ? Icons.cancel_outlined
                                          : Icons.warning_amber_rounded,
                                  color: color,
                                  size: 17,
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: active &&
                              _progress.status != 'starting' &&
                              _progress.status != 'cancelling' &&
                              !_commandBusy
                          ? _confirmCancel
                          : null,
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: Text(
                        _progress.status == 'cancelling'
                            ? strings.verificationCancelling
                            : strings.legacyTestCancel,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: active
                          ? (_progress.status != 'starting' && !_commandBusy
                              ? () => _command(
                                    _progress.status == 'paused' || _progress.status == 'waiting_wifi'
                                        ? () => widget.engine.resume()
                                        : () => widget.engine.pause(),
                                  )
                              : null)
                          : widget.onNavigateHome,
                      icon: Icon(
                        active && _progress.status != 'paused' && _progress.status != 'waiting_wifi'
                            ? Icons.pause_rounded
                            : active
                                ? Icons.play_arrow_rounded
                                : Icons.home_rounded,
                      ),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          active
                              ? (_progress.status == 'paused' || _progress.status == 'waiting_wifi'
                                  ? strings.legacyTestResume
                                  : strings.legacyTestPause)
                              : strings.testReturnHome,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LegacyTestStatusCard extends StatelessWidget {
  const _LegacyTestStatusCard({
    required this.progress,
    required this.statusLabel,
    required this.statusColor,
    required this.active,
    required this.strings,
  });

  final LegacyTestProgress progress;
  final String statusLabel;
  final Color statusColor;
  final bool active;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ratio = progress.total == 0
        ? 0.0
        : progress.fraction.clamp(0.0, 1.0).toDouble();
    final current = progress.currentCard.isNotEmpty
        ? progress.currentCard
        : strings.legacyTestCounters(
            progress.completed,
            progress.total,
            progress.success,
            progress.failure,
            progress.technical,
          );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: active ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant,
          width: active ? 1.5 : 1,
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
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: statusColor.withAlpha(130)),
                ),
                child: Icon(
                  active ? Icons.wifi_tethering_rounded : Icons.wifi_tethering_off_rounded,
                  color: statusColor,
                  size: 27,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.testStatusTitle,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      statusLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: statusColor,
                            fontWeight: FontWeight.w900,
                          ),
                    ),
                    if (progress.message.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        progress.message,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              height: 1.3,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 52,
                height: 52,
                child: CustomPaint(
                  painter: _LegacyTestProgressPainter(
                    progress: ratio,
                    trackColor: Theme.of(context).colorScheme.outlineVariant,
                    progressColor: colors.primary,
                  ),
                  child: Center(
                    child: Text(
                      '${(ratio * 100).round()}%',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurface,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            children: [
              SizedBox(
                width: 132,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: ratio,
                    minHeight: 7,
                    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest,
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  current,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textDirection: progress.currentCard.isNotEmpty ? TextDirection.ltr : null,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LegacyTestProgressPainter extends CustomPainter {
  const _LegacyTestProgressPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 4.2;
    final radius = size.shortestSide / 2 - stroke / 2;
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: radius);
    final track = Paint()
      ..color = trackColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    final value = Paint()
      ..color = progressColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    const start = 135 * math.pi / 180;
    const sweep = 270 * math.pi / 180;
    canvas.drawArc(rect, start, sweep, false, track);
    if (progress > 0) {
      canvas.drawArc(rect, start, sweep * progress.clamp(0.0, 1.0), false, value);
    }
  }

  @override
  bool shouldRepaint(covariant _LegacyTestProgressPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor;
}
