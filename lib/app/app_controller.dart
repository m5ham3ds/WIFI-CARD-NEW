import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/app_settings_repository.dart';
import '../core/theme/app_palette.dart';

class AppController extends ChangeNotifier {
  AppController({required AppSettingsRepository settingsRepository})
      : _settingsRepository = settingsRepository;

  final AppSettingsRepository _settingsRepository;

  static const MethodChannel _crashSupport = MethodChannel('wifi_card/crash_support');

  String _localePreference = 'system';
  ThemeMode _themeMode = ThemeMode.system;
  AppAccent _accent = AppAccent.blue;
  bool _settingsSaveFailed = false;

  String get localePreference => _localePreference;
  Locale? get locale => switch (_localePreference) {
        'ar' => const Locale('ar'),
        'en' => const Locale('en'),
        _ => null,
      };
  ThemeMode get themeMode => _themeMode;
  AppAccent get accent => _accent;
  bool get settingsSaveFailed => _settingsSaveFailed;

  Future<void> initialize() async {
    await _settingsRepository.ensureDefaults();
    final stored = await _settingsRepository.loadAll();

    final language = stored['locale'];
    _localePreference = language == 'ar' || language == 'en' ? language! : 'system';

    _themeMode = switch (stored['theme_mode']) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.system,
    };

    _accent = AppAccent.values.firstWhere(
      (item) => item.name == stored['accent_color'],
      orElse: () => AppAccent.blue,
    );
    await _syncCrashPreferences();
    notifyListeners();
  }

  Future<void> setLocale(Locale locale) => setLocalePreference(locale.languageCode);

  Future<void> setLocalePreference(String preference) async {
    if (!{'system', 'ar', 'en'}.contains(preference) ||
        _localePreference == preference) {
      return;
    }
    _localePreference = preference;
    notifyListeners();
    await _persist('locale', preference);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _persist('theme_mode', mode.name);
  }

  Future<void> setAccent(AppAccent accent) async {
    if (_accent == accent) return;
    _accent = accent;
    notifyListeners();
    await _persist('accent_color', accent.name);
  }

  Future<void> _persist(String key, String value) async {
    try {
      await _settingsRepository.save(key, value);
      _settingsSaveFailed = false;
    } catch (_) {
      _settingsSaveFailed = true;
    }
    await _syncCrashPreferences();
    notifyListeners();
  }

  Future<void> _syncCrashPreferences() async {
    try {
      await _crashSupport.invokeMethod<void>('saveUiPreferences', {
        'locale': _localePreference,
        'theme': _themeMode.name,
        'accent': _accent.name,
      });
    } catch (_) {
      // The SQLite preferences remain authoritative; this is a crash-screen mirror.
    }
  }
}
