import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_controller.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/security/app_lock_service.dart';
import '../../../core/security/app_lock_settings_card.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/storage/app_settings_repository.dart';
import '../../../core/storage/data_management_service.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../integrations/application/integration_service.dart';
import '../../integrations/presentation/integrations_page.dart';
import '../../diagnostics/application/diagnostics_service.dart';
import '../../diagnostics/presentation/diagnostics_page.dart';
import '../../operations/data/verification_session_repository.dart';
import '../../integrations/application/voucher_verification_service.dart';
import '../../vouchers/data/voucher_repository.dart';
import '../../operations/presentation/verification_sessions_page.dart';
import 'background_execution_settings_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.controller,
    required this.appLockService,
    required this.dataManagementService,
    required this.routerRepository,
    required this.integrationService,
    required this.diagnosticsService,
    required this.settingsRepository,
    required this.verificationSessions,
    required this.verificationService,
    required this.voucherRepository,
    required this.onOpenRoutersPage,
    this.showAppBar = true,
  });

  final AppController controller;
  final AppLockService appLockService;
  final DataManagementService dataManagementService;
  final RouterProfileRepository routerRepository;
  final IntegrationService integrationService;
  final DiagnosticsService diagnosticsService;
  final AppSettingsRepository settingsRepository;
  final VerificationSessionRepository verificationSessions;
  final VoucherVerificationService verificationService;
  final VoucherRepository voucherRepository;
  final VoidCallback onOpenRoutersPage;
  final bool showAppBar;

  Future<void> _clearHistory(BuildContext context) async {
    final strings = AppStrings.of(context);
    final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(strings.dataManagementClearHistory),
            content: Text(strings.dataManagementConfirmClear),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(strings.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: FilledButton.styleFrom(
                  backgroundColor: Theme.of(dialogContext).colorScheme.error,
                ),
                child: Text(strings.dataManagementClearHistory),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !context.mounted) return;
    try {
      final removed = await dataManagementService.clearHistory();
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            removed == 0
                ? strings.dataManagementNothingToClear
                : strings.dataManagementCleared(removed),
          ),
        ),
      );
    } on StateError {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.dataManagementBusy),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.dataManagementClearFailed),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _exportHistory(BuildContext context) async {
    final strings = AppStrings.of(context);
    try {
      final json = await dataManagementService.exportHistoryJson();
      final timestamp = DateTime.now().toIso8601String().replaceAll(':', '-');
      final savedPath = await FilePicker.saveFile(
        fileName: 'wifi-card-history-$timestamp.json',
        bytes: Uint8List.fromList(utf8.encode(json)),
        mimeType: 'application/json',
      );
      if (!context.mounted || savedPath == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.dataManagementExported)),
      );
    } catch (_) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.dataManagementExportFailed),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  Future<void> _openProjectRepository(BuildContext context) async {
    final opened = await launchUrl(
      Uri.parse('https://github.com/m5ham3ds/WIFI-CARD-NEW'),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.of(context).aboutGithubLaunchFailed)),
      );
    }
  }

  Future<void> _showAppLockOptions(BuildContext context) async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.only(
            left: 16,
            right: 16,
            top: 8,
            bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 20,
          ),
          child: AppLockSettingsCard(service: appLockService),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final strings = AppStrings.of(context);
        final colors = Theme.of(context).colorScheme;

        return Scaffold(
          appBar: showAppBar ? AppBar(title: Text(strings.settings)) : null,
          floatingActionButton: FloatingActionButton.small(
            tooltip: strings.appLockTitle,
            onPressed: () => _showAppLockOptions(context),
            child: const Icon(Icons.fingerprint_rounded),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              _SettingsGroup(
                title: strings.language,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment<String>(
                      value: 'system',
                      label: Text(strings.system),
                      icon: const Icon(Icons.language_rounded),
                    ),
                    ButtonSegment<String>(
                      value: 'ar',
                      label: Text(strings.arabic),
                    ),
                    ButtonSegment<String>(
                      value: 'en',
                      label: Text(strings.english),
                    ),
                  ],
                  selected: {controller.localePreference},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      unawaited(controller.setLocalePreference(selection.first));
                    }
                  },
                ),
              ),
              const SizedBox(height: 14),
              _SettingsGroup(
                title: strings.appearance,
                child: SegmentedButton<ThemeMode>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.system,
                      label: Text(strings.system),
                      icon: const Icon(Icons.brightness_auto_rounded),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      label: Text(strings.light),
                      icon: const Icon(Icons.light_mode_outlined),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      label: Text(strings.dark),
                      icon: const Icon(Icons.dark_mode_outlined),
                    ),
                  ],
                  selected: {controller.themeMode},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      unawaited(controller.setThemeMode(selection.first));
                    }
                  },
                ),
              ),
              const SizedBox(height: 14),
              _SettingsGroup(
                title: strings.accentColor,
                child: Wrap(
                  spacing: 10,
                  runSpacing: 12,
                  children: AppAccent.values.map((accent) {
                    final selected = controller.accent == accent;
                    final label = strings.isArabic
                        ? accent.labelArabic
                        : accent.labelEnglish;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: label,
                      child: Tooltip(
                        message: label,
                        child: InkWell(
                          onTap: () => unawaited(controller.setAccent(accent)),
                          customBorder: const CircleBorder(),
                          child: AnimatedContainer(
                          duration: const Duration(milliseconds: 160),
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: accent.color,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? colors.onSurface : Colors.transparent,
                              width: selected ? 3 : 1,
                            ),
                            boxShadow: selected
                                ? [
                                    BoxShadow(
                                      color: accent.color.withAlpha(70),
                                      blurRadius: 12,
                                      spreadRadius: 1,
                                    ),
                                  ]
                                : const [],
                          ),
                          child: selected
                              ? const Icon(Icons.check_rounded, color: Colors.white)
                              : null,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: 14),
              _SettingsGroup(
                title: strings.backgroundExecutionTitle,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.battery_saver_outlined),
                  title: Text(strings.backgroundExecutionTitle),
                  subtitle: Text(strings.backgroundExecutionSubtitle),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const BackgroundExecutionSettingsPage(),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _SettingsGroup(
                title: strings.legacyEngineSettingsTitle,
                child: LegacyEngineSettingsCard(settings: settingsRepository),
              ),
              const SizedBox(height: 14),
              _SettingsGroup(
                title: strings.managementTools,
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.hub_outlined),
                      title: Text(strings.integrationsTitle),
                      subtitle: Text(strings.integrationsSubtitle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => IntegrationsPage(
                            routerRepository: routerRepository,
                            integrationService: integrationService,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.verified_user_outlined),
                      title: Text(strings.verificationTitle),
                      subtitle: Text(strings.verificationDescription),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => VerificationSessionsPage(
                            verificationService: verificationService,
                          ),
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.health_and_safety_outlined),
                      title: Text(strings.diagnosticsTitle),
                      subtitle: Text(strings.diagnosticsSubtitle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DiagnosticsPage(service: diagnosticsService),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsGroup(
                title: strings.dataManagementTitle,
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.router_outlined),
                      title: Text(strings.dataManagementRouters),
                      subtitle: Text(strings.dataManagementRoutersDescription),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: onOpenRoutersPage,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.delete_sweep_outlined, color: colors.error),
                      title: Text(strings.dataManagementClearHistory),
                      subtitle: Text(strings.dataManagementClearHistoryDescription),
                      onTap: () => _clearHistory(context),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.file_download_outlined),
                      title: Text(strings.dataManagementExportHistory),
                      subtitle: Text(strings.dataManagementExportDescription),
                      onTap: () => _exportHistory(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _SettingsGroup(
                title: strings.aboutApp,
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.info_outline_rounded),
                      title: Text(strings.appName),
                      subtitle: Text(strings.versionLabel),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.code_rounded),
                      title: Text(strings.aboutGithub),
                      subtitle: Text(strings.aboutGithubDescription),
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => _openProjectRepository(context),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _LegacySettingsNotice(text: strings.settingsLegacyOptionsNotice),
              const SizedBox(height: 14),
              if (controller.settingsSaveFailed) ...[
                const SizedBox(height: 14),
                Text(
                  strings.settingsSaveFailed,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.error,
                        height: 1.5,
                      ),
                ),
              ],
              const SizedBox(height: 18),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.info_outline_rounded, color: colors.primary),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Text(
                        strings.settingsNote,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.55,
                            ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              Center(
                child: Text(
                  strings.versionLabel,
                  style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final strings = AppStrings.of(context);
    final icon = title == strings.backgroundExecutionTitle
        ? Icons.battery_saver_outlined
        : title == strings.managementTools
            ? Icons.hub_outlined
            : title == strings.dataManagementTitle
            ? Icons.storage_rounded
            : title == strings.aboutApp
                ? Icons.info_outline_rounded
                : title == strings.appearance
                    ? Icons.palette_outlined
                    : title == strings.language
                        ? Icons.translate_rounded
                        : Icons.color_lens_outlined;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: Theme.of(context).colorScheme.outlineVariant,
        ),
        boxShadow: isDark
            ? const []
            : [
                BoxShadow(
                  color: Colors.black.withAlpha(7),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: colors.primary, size: 19),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w900,
                      ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(
            height: 1,
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

class _LegacySettingsNotice extends StatelessWidget {
  const _LegacySettingsNotice({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.settings_suggest_outlined, color: colors.primary, size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              textAlign: TextAlign.end,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.5,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}



class LegacyEngineSettingsCard extends StatefulWidget {
  const LegacyEngineSettingsCard({super.key, required this.settings});

  final AppSettingsRepository settings;

  @override
  State<LegacyEngineSettingsCard> createState() => _LegacyEngineSettingsCardState();
}

class _LegacyEngineSettingsCardState extends State<LegacyEngineSettingsCard> {
  bool _loading = true;
  bool _preloadEnabled = false;
  bool _vibrate = true;
  bool _sound = false;
  int _preloadPages = 1;
  int _pageLoadMs = 2000;
  int _cardTestMs = 3000;
  bool _pageLoadResultMode = true;
  bool _cardResultMode = true;
  bool _pageLoadHintExpanded = false;
  bool _cardResultHintExpanded = false;
  int _screenshotMs = 500;
  bool _saving = false;
  bool _previewingSound = false;
  static const MethodChannel _legacyTestMethods = MethodChannel('wifi_card/legacy_test');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final values = await widget.settings.loadAll();
      if (!mounted) return;
      setState(() {
        _preloadEnabled = values['legacy_preload_enabled'] == 'true';
        _preloadPages =
            (int.tryParse(values['legacy_worker_count'] ?? '') ?? 1)
                .clamp(1, 3)
                .toInt();
        _pageLoadMs = int.tryParse(values['legacy_page_load_delay_ms'] ?? '') ?? 2000;
        _cardTestMs = int.tryParse(values['legacy_card_test_delay_ms'] ?? '') ?? 3000;
        _pageLoadResultMode =
            (values['legacy_page_load_wait_mode'] ?? 'result') != 'timed';
        _cardResultMode =
            (values['legacy_card_result_wait_mode'] ?? 'result') != 'timed';
        final savedScreenshotMs =
            int.tryParse(values['legacy_screenshot_delay_ms'] ?? '') ?? 500;
        _screenshotMs = const [250, 500, 750, 1000, 1500, 2000, 3000, 5000]
                .contains(savedScreenshotMs)
            ? savedScreenshotMs
            : 500;
        _vibrate = values['legacy_vibrate_on_success'] != 'false';
        _sound = values['legacy_sound_on_success'] != 'false';
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _previewSuccessSound() async {
    if (_saving || _previewingSound) return;
    setState(() => _previewingSound = true);
    try {
      final played =
          await _legacyTestMethods.invokeMethod<bool>('previewSuccessSound') ??
              false;
      if (!mounted) return;
      if (!played) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(AppStrings.of(context).legacySoundPreviewUnavailable),
          ),
        );
      }
    } on PlatformException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.of(context).legacySoundPreviewUnavailable),
        ),
      );
    } on MissingPluginException {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppStrings.of(context).legacySoundPreviewUnavailable),
        ),
      );
    } finally {
      if (mounted) setState(() => _previewingSound = false);
    }
  }

  Future<void> _save(String key, String value) async {
    setState(() => _saving = true);
    try {
      await widget.settings.save(key, value);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).settingsSaveFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _dropdown<T>({
    required String title,
    required T value,
    required List<T> values,
    required String Function(T) label,
    required ValueChanged<T?> onChanged,
  }) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      trailing: DropdownButton<T>(
        value: value,
        underline: const SizedBox.shrink(),
        items: values
            .map((item) => DropdownMenuItem<T>(
                  value: item,
                  child: Text(label(item)),
                ))
            .toList(growable: false),
        onChanged: _saving ? null : onChanged,
      ),
    );
  }

  String _seconds(int milliseconds, AppStrings strings) =>
      '${(milliseconds / 1000).toStringAsFixed(milliseconds % 1000 == 0 ? 0 : 1)} ${strings.legacySecondsSuffix}';

  Future<void> _saveWaitMode({
    required String modeKey,
    required String durationKey,
    required bool resultDriven,
    int? durationMs,
  }) async {
    setState(() => _saving = true);
    try {
      await widget.settings.save(modeKey, resultDriven ? 'result' : 'timed');
      if (!resultDriven && durationMs != null) {
        await widget.settings.save(durationKey, durationMs.toString());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppStrings.of(context).settingsSaveFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _waitModeLabel(String value, AppStrings strings) {
    if (value == 'result') return strings.legacyResultDrivenMode;
    return _seconds(int.parse(value), strings);
  }

  Widget _expandableHint({
    required bool expanded,
    required VoidCallback onTap,
    required String summary,
    required String details,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: _saving ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              height: 1.3,
                            ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      expanded ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeInOut,
                  child: expanded
                      ? Padding(
                          padding: const EdgeInsets.only(top: 7, bottom: 3),
                          child: Text(
                            details,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.45,
                                ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = AppStrings.of(context);
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return Column(
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(strings.legacyPreloadLabel),
          subtitle: Text(strings.legacyPreloadDescription),
          value: _preloadEnabled,
          onChanged: _saving
              ? null
              : (value) {
                  setState(() => _preloadEnabled = value);
                  _save('legacy_preload_enabled', value.toString());
                },
        ),
        if (_preloadEnabled) ...[
          _dropdown<int>(
            title: strings.legacyWorkerCountLabel,
            value: _preloadPages,
            values: const [1, 2, 3],
            label: (value) => value.toString(),
            onChanged: (value) {
              if (value == null) return;
              setState(() => _preloadPages = value);
              _save('legacy_worker_count', value.toString());
            },
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              strings.legacyPreloadCountHint,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ),
        ],
        _dropdown<String>(
          title: strings.legacyPageLoadDelayLabel,
          value: _pageLoadResultMode ? 'result' : _pageLoadMs.toString(),
          values: const ['result', '1000', '2000', '3000', '5000', '8000', '10000'],
          label: (value) => _waitModeLabel(value, strings),
          onChanged: (value) {
            if (value == null) return;
            final resultDriven = value == 'result';
            final duration = resultDriven ? null : int.parse(value);
            setState(() {
              _pageLoadResultMode = resultDriven;
              if (duration != null) _pageLoadMs = duration;
            });
            _saveWaitMode(
              modeKey: 'legacy_page_load_wait_mode',
              durationKey: 'legacy_page_load_delay_ms',
              resultDriven: resultDriven,
              durationMs: duration,
            );
          },
        ),
        _expandableHint(
          expanded: _pageLoadHintExpanded,
          onTap: () => setState(
            () => _pageLoadHintExpanded = !_pageLoadHintExpanded,
          ),
          summary: _pageLoadResultMode
              ? strings.legacyPageLoadResultSummary
              : strings.legacyPageLoadTimedSummary,
          details: _pageLoadResultMode
              ? strings.legacyPageLoadResultDetails
              : strings.legacyPageLoadTimedDetails,
        ),
        _dropdown<String>(
          title: strings.legacyCardTestDelayLabel,
          value: _cardResultMode ? 'result' : _cardTestMs.toString(),
          values: const ['result', '2000', '3000', '5000', '8000', '10000', '15000'],
          label: (value) => _waitModeLabel(value, strings),
          onChanged: (value) {
            if (value == null) return;
            final resultDriven = value == 'result';
            final duration = resultDriven ? null : int.parse(value);
            setState(() {
              _cardResultMode = resultDriven;
              if (duration != null) _cardTestMs = duration;
            });
            _saveWaitMode(
              modeKey: 'legacy_card_result_wait_mode',
              durationKey: 'legacy_card_test_delay_ms',
              resultDriven: resultDriven,
              durationMs: duration,
            );
          },
        ),
        _expandableHint(
          expanded: _cardResultHintExpanded,
          onTap: () => setState(
            () => _cardResultHintExpanded = !_cardResultHintExpanded,
          ),
          summary: _cardResultMode
              ? strings.legacyCardResultResultSummary
              : strings.legacyCardResultTimedSummary,
          details: _cardResultMode
              ? strings.legacyCardResultResultDetails
              : strings.legacyCardResultTimedDetails,
        ),
        _dropdown<int>(
          title: strings.legacyScreenshotDelayLabel,
          value: _screenshotMs,
          values: const [250, 500, 750, 1000, 1500, 2000, 3000, 5000],
          label: (value) => _seconds(value, strings),
          onChanged: (value) {
            if (value == null) return;
            setState(() => _screenshotMs = value);
            _save('legacy_screenshot_delay_ms', value.toString());
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(strings.legacyVibrateLabel),
          value: _vibrate,
          onChanged: _saving
              ? null
              : (value) {
                  setState(() => _vibrate = value);
                  _save('legacy_vibrate_on_success', value.toString());
                },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(strings.legacySoundLabel),
          subtitle: Text(strings.legacySoundDescription),
          value: _sound,
          onChanged: _saving
              ? null
              : (value) {
                  setState(() => _sound = value);
                  _save('legacy_sound_on_success', value.toString());
                },
        ),
        ListTile(
          contentPadding: const EdgeInsetsDirectional.only(start: 12, end: 4),
          leading: const Icon(Icons.volume_up_outlined),
          title: Text(strings.legacySoundPreviewLabel),
          subtitle: Text(strings.legacySoundPreviewDescription),
          trailing: IconButton(
            tooltip: strings.legacySoundPreviewLabel,
            onPressed: _saving || _previewingSound ? null : _previewSuccessSound,
            icon: _previewingSound
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_circle_outline_rounded),
          ),
        ),
      ],
    );
  }
}
