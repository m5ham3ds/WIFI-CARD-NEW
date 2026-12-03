import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/theme/app_palette.dart';

class AppController extends ChangeNotifier {
  Locale _locale = const Locale('ar');
  ThemeMode _themeMode = ThemeMode.dark;
  AppAccent _accent = AppAccent.red;

  Locale get locale => _locale;
  ThemeMode get themeMode => _themeMode;
  AppAccent get accent => _accent;

  void setLocale(Locale locale) {
    if (_locale.languageCode == locale.languageCode) return;
    _locale = locale;
    notifyListeners();
  }

  void setThemeMode(ThemeMode mode) {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
  }

  void setAccent(AppAccent accent) {
    if (_accent == accent) return;
    _accent = accent;
    notifyListeners();
  }
}
