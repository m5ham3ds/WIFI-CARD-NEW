import 'package:material_ui/material_ui.dart';

import 'app_palette.dart';

abstract final class AppTheme {
  static ThemeData light(AppAccent accent) {
    final onPrimary = accent == AppAccent.yellow
        ? AppPalette.lightTextPrimary
        : Colors.white;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent.color,
      brightness: Brightness.light,
    ).copyWith(
      primary: accent.color,
      onPrimary: onPrimary,
      surface: AppPalette.lightSurface,
      onSurface: AppPalette.lightTextPrimary,
      outline: AppPalette.lightBorder,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppPalette.lightBackground,
      appBarTheme: const AppBarTheme(
        toolbarHeight: 72,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppPalette.lightTextPrimary),
        iconTheme: IconThemeData(color: AppPalette.lightTextPrimary),
        backgroundColor: AppPalette.lightBackground,
        foregroundColor: AppPalette.lightTextPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dividerTheme: const DividerThemeData(
        color: AppPalette.lightBorder,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.lightSurfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppPalette.lightBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppPalette.lightBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: accent.color, width: 1.5),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppPalette.lightBackground,
        width: 320,
        elevation: 14,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: AppPalette.lightSurface,
        indicatorColor: accent.color.withAlpha(30),
        elevation: 8,
        labelTextStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
        iconTheme: const WidgetStatePropertyAll(IconThemeData(size: 21)),
      ),
    );
  }

  static ThemeData dark(AppAccent accent) {
    final onPrimary = accent == AppAccent.yellow
        ? AppPalette.darkBackground
        : Colors.white;
    final scheme = ColorScheme.fromSeed(
      seedColor: accent.color,
      brightness: Brightness.dark,
    ).copyWith(
      primary: accent.color,
      onPrimary: onPrimary,
      surface: AppPalette.darkSurface,
      onSurface: AppPalette.darkTextPrimary,
      outline: AppPalette.darkBorder,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: AppPalette.darkBackground,
      appBarTheme: const AppBarTheme(
        toolbarHeight: 72,
        centerTitle: false,
        titleTextStyle: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: AppPalette.darkTextPrimary),
        iconTheme: IconThemeData(color: AppPalette.darkTextPrimary),
        backgroundColor: AppPalette.darkBackground,
        foregroundColor: AppPalette.darkTextPrimary,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      dividerTheme: const DividerThemeData(
        color: AppPalette.darkBorder,
        thickness: 1,
        space: 1,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppPalette.darkSurfaceRaised,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppPalette.darkBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppPalette.darkBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: accent.color, width: 1.5),
        ),
      ),
      drawerTheme: const DrawerThemeData(
        backgroundColor: AppPalette.darkBackground,
        width: 320,
        elevation: 14,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 68,
        backgroundColor: AppPalette.darkSurface,
        indicatorColor: accent.color.withAlpha(42),
        elevation: 8,
        labelTextStyle: const WidgetStatePropertyAll(
          TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
        ),
        iconTheme: const WidgetStatePropertyAll(IconThemeData(size: 21)),
      ),
    );
  }
}
