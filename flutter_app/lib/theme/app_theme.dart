import 'package:material_ui/material_ui.dart';

class AppColors {
  static const ink = Color(0xFF070B14);
  static const surface = Color(0xFF101726);
  static const surfaceRaised = Color(0xFF151F34);
  static const line = Color(0xFF26334A);
  static const muted = Color(0xFF94A3B8);
  static const indigo = Color(0xFF6366F1);
  static const indigoDark = Color(0xFF4F46E5);
  static const accentTextLight = Color(0xFF4338CA);
  static const accentTextDark = Color(0xFFA5B4FC);
  static const textPrimaryLight = Color(0xFF0F172A);
  static const textSecondaryLight = Color(0xFF334155);
  static const textPrimaryDark = Color(0xFFF1F5F9);
  static const textSecondaryDark = Color(0xFFCBD5E1);
  static const violet = Color(0xFF9C66FF);
  static const mint = Color(0xFF61E1B2);
  static const amber = Color(0xFFFFB766);
  static const sky = Color(0xFF63C8FF);
  static const rose = Color(0xFFFF8290);
  static const lightBg = Color(0xFFF3F6FC);
  static const lightBorder = Color(0xFFE2E8F0);
}

ThemeData buildAppTheme({required bool lightMode}) {
  final brightness = lightMode ? Brightness.light : Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: lightMode ? AppColors.indigoDark : AppColors.indigo,
    brightness: brightness,
  );
  final primaryText =
      lightMode ? AppColors.textPrimaryLight : AppColors.textPrimaryDark;
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: lightMode ? AppColors.lightBg : AppColors.ink,
    cardColor: lightMode ? Colors.white : AppColors.surface,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor:
          lightMode ? const Color(0xFF20263A) : AppColors.surfaceRaised,
      contentTextStyle: const TextStyle(color: Colors.white),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: lightMode ? AppColors.lightBg : AppColors.ink,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(13),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
    ),
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      bodyColor: primaryText,
      displayColor: primaryText,
      fontFamilyFallback: const ['Inter', 'Segoe UI', 'Roboto', 'sans-serif'],
    ),
  );
}
