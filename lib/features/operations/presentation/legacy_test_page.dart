import 'dart:async';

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
    super.dispose();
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
        'running' => strings.verificationStatusRunning,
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
        'running' => AppPalette.successDark,
        'paused' || 'waiting_wifi' || 'cancelling' => AppPalette.warningDark,
        'completed' => AppPalette.successDark,
        'partial' => AppPalette.warningDark,
        'failed' => Theme.of(context).colorScheme.error,
        'cancelled' => Theme.of(context).colorScheme.onSurfaceVariant,
        _ => AppPalette.darkTextMuted,
      };

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final active = _progress.active;
    final ratio = _progress.fraction;
    final image = _progress.screenshot;

    return Scaffold(
      appBar: widget.showAppBar ? AppBar(title: Text(strings.testTab)) : null,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppPalette.darkSurface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: active ? AppPalette.brandSignalRed : AppPalette.darkBorder,
                    width: active ? 1.5 : 1,
                  ),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Icon(
                          active ? Icons.wifi_tethering_rounded : Icons.wifi_tethering_off_rounded,
                          color: _statusColor(context),
                          size: 25,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _statusLabel(strings),
                            textAlign: TextAlign.end,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w900,
                                ),
                          ),
                        ),
                        Text(
                          '${(ratio * 100).round()}%',
                          style: TextStyle(
                            color: colors.primary,
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: _progress.total == 0 ? 0 : ratio,
                        minHeight: 8,
                        backgroundColor: const Color(0xFF161E2E),
                        color: colors.primary,
                      ),
                    ),
                    const SizedBox(height: 9),
                    Text(
                      strings.legacyTestCounters(
                        _progress.completed,
                        _progress.total,
                        _progress.success,
                        _progress.failure,
                        _progress.technical,
                      ),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: AppPalette.darkTextSecondary,
                          ),
                    ),
                    if (_progress.currentCard.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        _progress.currentCard,
                        textDirection: TextDirection.ltr,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontFamily: 'monospace',
                            ),
                      ),
                    ],
                    if (_progress.message.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        _progress.message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: _progress.status == 'failed'
                                  ? colors.error
                                  : AppPalette.darkTextSecondary,
                            ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: Container(
                  width: double.infinity,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: const Color(0xFF090D15),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppPalette.darkBorder),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                        color: AppPalette.darkSurface,
                        child: Row(
                          children: [
                            const Icon(Icons.language_rounded, color: AppPalette.brandSignalRed, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                strings.legacyTestPreviewTitle,
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                      color: Colors.white,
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
                                  'LIVE',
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
                                      Icon(
                                        active ? Icons.public_rounded : Icons.web_asset_off_rounded,
                                        color: AppPalette.darkTextMuted,
                                        size: 42,
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        active ? strings.legacyTestPreviewWaiting : strings.legacyTestNoActiveSession,
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              color: AppPalette.darkTextSecondary,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : InteractiveViewer(
                                minScale: 0.7,
                                maxScale: 3,
                                child: Center(
                                  child: Image.memory(
                                    image,
                                    fit: BoxFit.contain,
                                    gaplessPlayback: true,
                                    errorBuilder: (_, __, ___) => Center(
                                      child: Text(strings.legacyTestPreviewWaiting),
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
                  height: 132,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: AppPalette.darkSurface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppPalette.darkBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        strings.legacyTestResultsTitle,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                      const SizedBox(height: 5),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _results.length > 5 ? 5 : _results.length,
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
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                succeeded
                                    ? Icons.check_circle_outline_rounded
                                    : failed
                                        ? Icons.cancel_outlined
                                        : Icons.warning_amber_rounded,
                                color: color,
                                size: 18,
                              ),
                              title: Text(
                                item.maskedCode,
                                textDirection: TextDirection.ltr,
                                style: TextStyle(
                                  color: color,
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w800,
                                  fontSize: 12,
                                ),
                              ),
                              subtitle: Text(
                                item.message,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: AppPalette.darkTextSecondary,
                                  fontSize: 11,
                                ),
                              ),
                            );
                          },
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
                      onPressed: active && !_commandBusy
                          ? () => _command(() => widget.engine.cancel())
                          : null,
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: Text(strings.legacyTestCancel),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.error,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: active && !_commandBusy
                          ? () => _command(
                                _progress.status == 'paused' || _progress.status == 'waiting_wifi'
                                    ? () => widget.engine.resume()
                                    : () => widget.engine.pause(),
                              )
                          : widget.onNavigateHome,
                      icon: Icon(
                        active && _progress.status != 'paused' && _progress.status != 'waiting_wifi'
                            ? Icons.pause_rounded
                            : active
                                ? Icons.play_arrow_rounded
                                : Icons.home_rounded,
                      ),
                      label: Text(
                        active
                            ? (_progress.status == 'paused' || _progress.status == 'waiting_wifi'
                                ? strings.legacyTestResume
                                : strings.legacyTestPause)
                            : strings.testReturnHome,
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
