import 'package:material_ui/material_ui.dart';

import '../core/localization/app_strings.dart';
import '../core/theme/app_theme.dart';
import '../features/dashboard/data/dashboard_summary_repository.dart';
import '../features/routers/data/router_profile_repository.dart';
import '../features/vouchers/data/voucher_repository.dart';
import '../features/operations/data/operation_repository.dart';
import '../core/security/app_lock_gate.dart';
import '../core/security/app_lock_service.dart';
import '../core/security/secure_credential_store.dart';
import 'app_controller.dart';
import 'main_shell.dart';

class WifiCardApp extends StatelessWidget {
  const WifiCardApp({
    super.key,
    required this.controller,
    required this.appLockService,
    required this.dashboardSummaryRepository,
    required this.routerProfileRepository,
    required this.voucherRepository,
    required this.operationRepository,
    required this.secureCredentialStore,
  });

  final AppController controller;
  final AppLockService appLockService;
  final DashboardSummaryRepository dashboardSummaryRepository;
  final RouterProfileRepository routerProfileRepository;
  final VoucherRepository voucherRepository;
  final OperationRepository operationRepository;
  final SecureCredentialStore secureCredentialStore;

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
            dashboardSummaryRepository: dashboardSummaryRepository,
            routerProfileRepository: routerProfileRepository,
            voucherRepository: voucherRepository,
            operationRepository: operationRepository,
              secureCredentialStore: secureCredentialStore,
            ),
          ),
        );
      },
    );
  }
}
