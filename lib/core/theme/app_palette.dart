import 'dart:ui';

enum AppAccent { red, blue, purple, yellow, green }

extension AppAccentPresentation on AppAccent {
  Color get color => switch (this) {
        AppAccent.red => AppPalette.paletteRed,
        AppAccent.blue => AppPalette.paletteBlue,
        AppAccent.purple => AppPalette.palettePurple,
        AppAccent.yellow => AppPalette.paletteYellow,
        AppAccent.green => AppPalette.paletteGreen,
      };

  String get labelArabic => switch (this) {
        AppAccent.red => 'أحمر',
        AppAccent.blue => 'أزرق',
        AppAccent.purple => 'بنفسجي',
        AppAccent.yellow => 'أصفر',
        AppAccent.green => 'أخضر',
      };

  String get labelEnglish => switch (this) {
        AppAccent.red => 'Red',
        AppAccent.blue => 'Blue',
        AppAccent.purple => 'Purple',
        AppAccent.yellow => 'Yellow',
        AppAccent.green => 'Green',
      };
}

/// One source of truth for the legacy-derived color palette.
///
/// The old application used slightly different red and neutral values in
/// AppPrimaryColor, Compose Theme and XML. The named tokens below preserve
/// those meaningful values without allowing individual screens to drift.
abstract final class AppPalette {
  // Neon brand signal from the legacy Compose UI.
  static const brandSignalRed = Color(0xFFFF1E27);
  static const brandSignalRedDark = Color(0xFFD50000);

  // User-selectable accents from the legacy AppPrimaryColor enum.
  static const paletteRed = Color(0xFFE53935);
  static const paletteBlue = Color(0xFF1976D2);
  static const palettePurple = Color(0xFF5E35B1);
  static const paletteYellow = Color(0xFFFBC02D);
  static const paletteGreen = Color(0xFF2E7D32);

  // Legacy dark surfaces and text from Compose Theme.
  static const darkBackground = Color(0xFF06070B);
  static const darkSurface = Color(0xFF0E131F);
  static const darkSurfaceRaised = Color(0xFF0A0F1A);
  static const darkBorder = Color(0xFF1E283C);
  static const darkTextPrimary = Color(0xFFFFFFFF);
  static const darkTextSecondary = Color(0xFF94A3B8);
  static const darkTextMuted = Color(0xFF64748B);

  // Legacy light surfaces and text from Compose Theme.
  static const lightBackground = Color(0xFFF1F5F9);
  static const lightSurface = Color(0xFFFFFFFF);
  static const lightSurfaceRaised = Color(0xFFF8FAFC);
  static const lightBorder = Color(0xFFCBD5E1);
  static const lightTextPrimary = Color(0xFF0F172A);
  static const lightTextSecondary = Color(0xFF475569);
  static const lightTextMuted = Color(0xFF64748B);

  // Legacy semantic result colors, reused for administrative status.
  static const success = Color(0xFF2E7D32);
  static const successDark = Color(0xFF81C784);
  static const successTwoDevices = Color(0xFFE65100);
  static const successTwoDevicesDark = Color(0xFFFFB74D);
  static const failure = Color(0xFFD32F2F);
  static const failureDark = Color(0xFFEF5350);
  static const warning = Color(0xFFF57F17);
  static const warningDark = Color(0xFFFFEE58);
  static const networkError = Color(0xFF0288D1);
  static const networkErrorDark = Color(0xFF4FC3F7);
  static const engineError = Color(0xFFC2185B);
  static const engineErrorDark = Color(0xFFF06292);
}
