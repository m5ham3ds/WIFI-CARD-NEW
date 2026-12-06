import 'package:material_ui/material_ui.dart';

import '../core/localization/app_strings.dart';
import '../core/theme/app_theme.dart';
import '../features/dashboard/data/dashboard_summary_repository.dart';
import '../features/routers/data/router_profile_repository.dart';
import '../features/vouchers/data/voucher_repository.dart';
import '../features/vouchers/data/voucher_generation_settings_repository.dart';
import '../features/operations/data/operation_repository.dart';
import '../features/operations/data/verification_session_repository.dart';
import '../features/operations/data/legacy_test_repository.dart';
import '../features/operations/application/legacy_voucher_test_engine.dart';
import '../features/integrations/application/voucher_verification_service.dart';
import '../features/history/data/history_repository.dart';
import '../features/integrations/application/integration_service.dart';
import '../features/diagnostics/application/diagnostics_service.dart';
import '../core/security/app_lock_gate.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/secure_credential_store.dart';
import '../core/storage/app_settings_repository.dart';
import '../core/storage/backup_service.dart';
import '../core/storage/retention_service.dart';
import 'app_controller.dart';
import 'main_shell.dart';

class WifiCardApp extends StatelessWidget {
  const WifiCardApp({
    super.key,
    required this.controller,
    required this.appLockService,
    required this.historyRepository,
    required this.integrationService,
    required this.diagnosticsService,
    required this.dashboardSummaryRepository,
    required this.routerProfileRepository,
    required this.voucherRepository,
    required this.voucherGenerationSettingsRepository,
    required this.operationRepository,
    required this.secureCredentialStore,
    required this.backupService,
    required this.settingsRepository,
    required this.retentionService,
    required this.verificationSessions,
    required this.verificationService,
    required this.legacyTestRepository,
    required this.legacyTestEngine,
  });

  final AppController controller;
  final AppLockService appLockService;
  final HistoryRepository historyRepository;
  final IntegrationService integrationService;
  final DiagnosticsService diagnosticsService;
  final DashboardSummaryRepository dashboardSummaryRepository;
  final RouterProfileRepository routerProfileRepository;
  final VoucherRepository voucherRepository;
  final VoucherGenerationSettingsRepository voucherGenerationSettingsRepository;
  final OperationRepository operationRepository;
  final SecureCredentialStore secureCredentialStore;
  final BackupService backupService;
  final AppSettingsRepository settingsRepository;
  final RetentionService retentionService;
  final VerificationSessionRepository verificationSessions;
  final VoucherVerificationService verificationService;
  final LegacyTestRepository legacyTestRepository;
  final LegacyVoucherTestEngine legacyTestEngine;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'WiFi Card',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(controller.accent),
          darkTheme: AppTheme.dark(controller.accent),
          themeMode: controller.themeMode,
          locale: controller.locale,
          supportedLocales: AppStrings.supportedLocales,
          localizationsDelegates: const [
            AppStrings.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: AppLockGate(
            service: appLockService,
            child: MainShell(
              controller: controller,
              appLockService: appLockService,
              historyRepository: historyRepository,
              integrationService: integrationService,
              diagnosticsService: diagnosticsService,
              dashboardSummaryRepository: dashboardSummaryRepository,
              routerProfileRepository: routerProfileRepository,
              voucherRepository: voucherRepository,
              voucherGenerationSettingsRepository: voucherGenerationSettingsRepository,
              operationRepository: operationRepository,
              secureCredentialStore: secureCredentialStore,
              backupService: backupService,
              settingsRepository: settingsRepository,
              retentionService: retentionService,
              verificationSessions: verificationSessions,
              verificationService: verificationService,
              legacyTestRepository: legacyTestRepository,
              legacyTestEngine: legacyTestEngine,
            ),
          ),
        );
      },
    );
  }
}
