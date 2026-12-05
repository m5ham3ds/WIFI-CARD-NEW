import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_controller.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/security/app_lock_service.dart';
import '../../../core/security/app_lock_settings_card.dart';
import '../../../core/theme/app_palette.dart';
import '../../../core/storage/app_settings_repository.dart';
import '../../../core/storage/backup_service.dart';
import '../../../core/storage/retention_service.dart';
import 'data_protection_settings_cards.dart';
import '../../routers/data/router_profile_repository.dart';
import '../../integrations/application/integration_service.dart';
import '../../integrations/presentation/integrations_page.dart';
import '../../diagnostics/application/diagnostics_service.dart';
import '../../diagnostics/presentation/diagnostics_page.dart';
import '../../operations/data/verification_session_repository.dart';
import '../../integrations/application/voucher_verification_service.dart';
import '../../vouchers/data/voucher_repository.dart';
import '../../operations/presentation/verification_sessions_page.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({
    super.key,
    required this.controller,
    required this.appLockService,
    required this.routerRepository,
    required this.integrationService,
    required this.diagnosticsService,
    required this.backupService,
    required this.settingsRepository,
    required this.retentionService,
    required this.verificationSessions,
    required this.verificationService,
    required this.voucherRepository,
    this.showAppBar = true,
  });

  final AppController controller;
  final AppLockService appLockService;
  final RouterProfileRepository routerRepository;
  final IntegrationService integrationService;
  final DiagnosticsService diagnosticsService;
  final BackupService backupService;
  final AppSettingsRepository settingsRepository;
  final RetentionService retentionService;
  final VerificationSessionRepository verificationSessions;
  final VoucherVerificationService verificationService;
  final VoucherRepository voucherRepository;
  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final strings = AppStrings.of(context);
        final colors = Theme.of(context).colorScheme;

        return Scaffold(
          appBar: showAppBar ? AppBar(title: Text(strings.settings)) : null,
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
            children: [
              AppLockSettingsCard(service: appLockService),
              const SizedBox(height: 14),
              BackupSettingsCard(service: backupService),
              const SizedBox(height: 14),
              RetentionSettingsCard(
                settings: settingsRepository,
                service: retentionService,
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
                            routerRepository: routerRepository,
                            voucherRepository: voucherRepository,
                            sessionRepository: verificationSessions,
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
                title: strings.language,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: [
                    ButtonSegment<String>(
                      value: 'ar',
                      label: Text(strings.arabic),
                    ),
                    ButtonSegment<String>(
                      value: 'en',
                      label: Text(strings.english),
                    ),
                  ],
                  selected: {controller.locale.languageCode},
                  onSelectionChanged: (selection) {
                    if (selection.isNotEmpty) {
                      unawaited(controller.setLocale(Locale(selection.first)));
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
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppPalette.darkBorder
                        : AppPalette.lightBorder,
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
    final icon = title == strings.managementTools
        ? Icons.hub_outlined
        : title == strings.appearance
            ? Icons.palette_outlined
            : title == strings.language
                ? Icons.translate_rounded
                : Icons.color_lens_outlined;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppPalette.darkSurface : AppPalette.lightSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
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
            color: isDark ? AppPalette.darkBorder : AppPalette.lightBorder,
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
        color: AppPalette.warning.withAlpha(10),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: AppPalette.warning.withAlpha(70)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: AppPalette.warningDark, size: 19),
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

