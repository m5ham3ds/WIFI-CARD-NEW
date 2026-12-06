import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app_controller.dart';
import 'app/app_services.dart';
import 'app/wifi_card_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    final services = await AppServices.initialize();
    final controller = AppController(settingsRepository: services.settings);
    await controller.initialize();

    runApp(
      WifiCardApp(
        controller: controller,
        appLockService: services.appLock,
        historyRepository: services.history,
        integrationService: services.integrations,
        diagnosticsService: services.diagnostics,
        dashboardSummaryRepository: services.dashboardSummary,
        routerProfileRepository: services.routerProfiles,
        voucherRepository: services.vouchers,
        voucherGenerationSettingsRepository: services.voucherGenerationSettings,
        operationRepository: services.operations,
        secureCredentialStore: services.secureCredentials,
        backupService: services.backup,
        settingsRepository: services.settings,
        retentionService: services.retention,
        verificationSessions: services.verificationSessions,
        verificationService: services.voucherVerification,
        legacyTestRepository: services.legacyTestRepository,
        legacyTestEngine: services.legacyTestEngine,
      ),
    );
  } catch (_) {
    runApp(const StartupFailureApp());
  }
}

class StartupFailureApp extends StatelessWidget {
  const StartupFailureApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: const [
                  Icon(Icons.storage_rounded, size: 48),
                  SizedBox(height: 16),
                  Text(
                    'تعذر فتح مساحة البيانات المحلية. لم يتم تعديل أو حذف أي بيانات.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
