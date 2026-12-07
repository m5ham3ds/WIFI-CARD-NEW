import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';

const _crashSupportChannel = MethodChannel('wifi_card/crash_support');

class CrashRecoveryApp extends StatelessWidget {
  const CrashRecoveryApp({
    super.key,
    required this.report,
    required this.localePreference,
    required this.themeMode,
    required this.accent,
  });

  final String report;
  final String localePreference;
  final ThemeMode themeMode;
  final AppAccent accent;

  @override
  Widget build(BuildContext context) {
    final locale = switch (localePreference) {
      'ar' => const Locale('ar'),
      'en' => const Locale('en'),
      _ => null,
    };

    return MaterialApp(
      title: 'WiFi Card',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(accent),
      darkTheme: AppTheme.dark(accent),
      themeMode: themeMode,
      locale: locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const [
        AppStrings.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      home: CrashRecoveryPage(report: report),
    );
  }
}

class CrashRecoveryPage extends StatefulWidget {
  const CrashRecoveryPage({super.key, required this.report});

  final String report;

  @override
  State<CrashRecoveryPage> createState() => _CrashRecoveryPageState();
}

class _CrashRecoveryPageState extends State<CrashRecoveryPage> {
  bool _copyingLogs = false;
  bool _restarting = false;

  Future<void> _copyLogs() async {
    if (_copyingLogs) return;
    setState(() => _copyingLogs = true);
    final strings = AppStrings.of(context);
    try {
      final logs = await _crashSupportChannel.invokeMethod<String>('collectLogcat');
      final text = (logs == null || logs.trim().isEmpty)
          ? widget.report
          : logs;
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.crashLogsCopied)),
      );
    } catch (_) {
      if (!mounted) return;
      await Clipboard.setData(ClipboardData(text: widget.report));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.crashCopyFailed),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _copyingLogs = false);
    }
  }

  Future<void> _restart() async {
    if (_restarting) return;
    setState(() => _restarting = true);
    final strings = AppStrings.of(context);
    try {
      final restarted = await _crashSupportChannel.invokeMethod<bool>('restartApp');
      if (restarted != true) throw StateError('Restart was not accepted.');
    } catch (_) {
      if (!mounted) return;
      setState(() => _restarting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.crashRestartFailed),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    final colors = Theme.of(context).colorScheme;
    final brightness = Theme.of(context).brightness;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(22, 28, 22, 24),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(28),
                        gradient: LinearGradient(
                          begin: AlignmentDirectional.topStart,
                          end: AlignmentDirectional.bottomEnd,
                          colors: [
                            colors.primary.withAlpha(brightness == Brightness.dark ? 44 : 24),
                            colors.surface,
                          ],
                        ),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 82,
                            height: 82,
                            decoration: BoxDecoration(
                              color: colors.error.withAlpha(20),
                              shape: BoxShape.circle,
                              border: Border.all(color: colors.error.withAlpha(90)),
                            ),
                            child: Icon(
                              Icons.error_outline_rounded,
                              size: 44,
                              color: colors.error,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Text(
                            strings.crashTitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w900,
                                  color: colors.onSurface,
                                ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            strings.crashSubtitle,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                                  color: colors.primary,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            strings.crashDescription,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  height: 1.65,
                                  color: colors.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    Card(
                      elevation: 0,
                      color: colors.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: ExpansionTile(
                        leading: Icon(Icons.terminal_rounded, color: colors.primary),
                        title: Text(
                          strings.crashDetails,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
                        children: [
                          Container(
                            width: double.infinity,
                            constraints: const BoxConstraints(maxHeight: 260),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: brightness == Brightness.dark
                                  ? AppPalette.darkBackground
                                  : AppPalette.lightSurfaceRaised,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: SingleChildScrollView(
                              child: SelectableText(
                                widget.report,
                                textDirection: TextDirection.ltr,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      fontFamily: 'monospace',
                                      height: 1.45,
                                    ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      height: 54,
                      child: FilledButton.icon(
                        onPressed: _restarting ? null : _restart,
                        icon: _restarting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.restart_alt_rounded),
                        label: Text(
                          strings.crashRestart,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed: _copyingLogs ? null : _copyLogs,
                        icon: _copyingLogs
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.copy_all_rounded),
                        label: Text(
                          _copyingLogs ? strings.crashCopyingLogs : strings.crashCopyLogs,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
