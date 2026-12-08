import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app/app_controller.dart';
import 'app/app_services.dart';
import 'app/wifi_card_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installCrashHandlers();

  final previousCrash = await _readCrashReport();
  if (previousCrash != null && previousCrash.trim().isNotEmpty) {
    _crashRecoveryPresented = true;
    // CrashGateActivity normally handles this before Flutter starts. Keep this
    // native-only fallback for launches that enter MainActivity directly.
    if (!await _showNativeCrashRecovery(previousCrash)) {
      await SystemNavigator.pop();
    }
    return;
  }

  try {
    final services = await AppServices.initialize();
    final controller = AppController(settingsRepository: services.settings);
    await controller.initialize();
    _activeController = controller;

    runApp(
      WifiCardApp(
        controller: controller,
        appLockService: services.appLock,
        integrationService: services.integrations,
        diagnosticsService: services.diagnostics,
        dashboardSummaryRepository: services.dashboardSummary,
        routerProfileRepository: services.routerProfiles,
        voucherRepository: services.vouchers,
        voucherGenerationSettingsRepository: services.voucherGenerationSettings,
        secureCredentialStore: services.secureCredentials,
        settingsRepository: services.settings,
        dataManagementService: services.dataManagement,
        verificationSessions: services.verificationSessions,
        verificationService: services.voucherVerification,
        legacyTestRepository: services.legacyTestRepository,
        legacyTestEngine: services.legacyTestEngine,
      ),
    );
  } catch (error, stackTrace) {
    await _presentCrashRecovery(error, stackTrace);
  }
}

const _crashSupportChannel = MethodChannel('wifi_card/crash_support');

AppController? _activeController;
bool _crashRecoveryPresented = false;

void _installCrashHandlers() {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(
      _presentCrashRecovery(
        details.exception,
        details.stack ?? StackTrace.current,
      ),
    );
  };

  PlatformDispatcher.instance.onError = (error, stackTrace) {
    unawaited(_presentCrashRecovery(error, stackTrace));
    return true;
  };
}

Future<void> _presentCrashRecovery(Object error, StackTrace stackTrace) async {
  if (_crashRecoveryPresented) return;
  _crashRecoveryPresented = true;
  final report = [
    'WiFi Card crash report',
    'Captured: ${DateTime.now().toIso8601String()}',
    'Error: $error',
    '',
    stackTrace.toString(),
  ].join('\n');

  if (await _showNativeCrashRecovery(report)) return;

  // Do not show the retired Flutter crash page as a second recovery UI.
  // Preserve the report and leave the next launch to CrashGateActivity.
  try {
    await _crashSupportChannel.invokeMethod<bool>('writeCrashReport', report);
  } catch (_) {
    // Keep the original error as the primary failure.
  }
  try {
    await SystemNavigator.pop();
  } catch (_) {
    // The process may already be leaving due to the original failure.
  }
}

Future<bool> _showNativeCrashRecovery(String report) async {
  try {
    return await _crashSupportChannel.invokeMethod<bool>(
          'showCrashRecovery',
          report,
        ) ==
        true;
  } catch (_) {
    return false;
  }
}

Future<String?> _readCrashReport() async {
  try {
    return await _crashSupportChannel.invokeMethod<String>('readCrashReport');
  } catch (_) {
    return null;
  }
}
