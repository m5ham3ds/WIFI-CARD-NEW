import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_palette.dart';
import 'app/app_controller.dart';
import 'app/app_services.dart';
import 'app/wifi_card_app.dart';
import 'features/crash/presentation/crash_recovery_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _installCrashHandlers();

  final savedPreferences = await _readCrashPreferences();
  final previousCrash = await _readCrashReport();
  if (previousCrash != null && previousCrash.trim().isNotEmpty) {
    _crashRecoveryPresented = true;
    runApp(_buildCrashRecoveryApp(previousCrash, savedPreferences));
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

  try {
    final opened = await _crashSupportChannel.invokeMethod<bool>(
      'showCrashRecovery',
      report,
    );
    if (opened == true) return;
  } catch (_) {
    // Fall back to the in-process Flutter recovery UI only if Android cannot
    // start the isolated native recovery Activity.
  }

  try {
    await _crashSupportChannel.invokeMethod<bool>('writeCrashReport', report);
  } catch (_) {
    // Keep the in-memory report available as a final fallback.
  }
  final preferences = await _readCrashPreferences();
  runApp(_buildCrashRecoveryApp(report, preferences));
}

Future<String?> _readCrashReport() async {
  try {
    return await _crashSupportChannel.invokeMethod<String>('readCrashReport');
  } catch (_) {
    return null;
  }
}

Future<Map<String, String>> _readCrashPreferences() async {
  try {
    final values = await _crashSupportChannel.invokeMapMethod<String, dynamic>(
      'readUiPreferences',
    );
    if (values == null) return const {};
    return {
      'locale': values['locale'] is String ? values['locale'] as String : 'system',
      'theme': values['theme'] is String ? values['theme'] as String : 'system',
      'accent': values['accent'] is String ? values['accent'] as String : 'blue',
    };
  } catch (_) {
    return const {};
  }
}

Widget _buildCrashRecoveryApp(
  String report,
  Map<String, String> preferences,
) {
  final themeMode = switch (preferences['theme']) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
  final accent = AppAccent.values.firstWhere(
    (value) => value.name == preferences['accent'],
    orElse: () => AppAccent.blue,
  );
  final localePreference = switch (preferences['locale']) {
    'ar' => 'ar',
    'en' => 'en',
    _ => 'system',
  };

  return CrashRecoveryApp(
    report: report,
    localePreference: localePreference,
    themeMode: themeMode,
    accent: accent,
  );
}
