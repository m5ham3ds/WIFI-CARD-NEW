import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/storage/app_settings_repository.dart';
import '../core/theme/app_palette.dart';

class AppController extends ChangeNotifier {
  AppController({required AppSettingsRepository settingsRepository})
      : _settingsRepository = settingsRepository;

  final AppSettingsRepository _settingsRepository;

  Locale _locale = const Locale('ar');
  ThemeMode _themeMode = ThemeMode.system;
  AppAccent _accent = AppAccent.blue;
  bool _settingsSaveFailed = false;

  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;
  AppAccent get accent => _accent;
  bool get settingsSaveFailed => _settingsSaveFailed;

  Future<void> initialize() async {
    await _settingsRepository.ensureDefaults();
    final stored = await _settingsRepository.loadAll();

    final language = stored['locale'];
    _locale = language == 'en' ? const Locale('en') : const Locale('ar');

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
    notifyListeners();
  }

  Future<void> setLocale(Locale locale) async {
    if (_locale.languageCode == locale.languageCode) return;
    _locale = locale.languageCode == 'en'
        ? const Locale('en')
        : const Locale('ar');
    notifyListeners();
    await _persist('locale', _locale.languageCode);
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
    notifyListeners();
  }
}
