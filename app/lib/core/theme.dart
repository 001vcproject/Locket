import 'package:material_ui/material_ui.dart';

/// Design tokens adapted from docs/design/tokens.dart and the approved
/// prototype palette (indigo accent, light canvas). Light theme only (R-004).
abstract final class LocketColors {
  static const canvas = Color(0xFFF4F5F9);
  static const surface = Color(0xFFFFFFFF);
  static const sunken = Color(0xFFECEEF4);
  static const textPrimary = Color(0xFF14161A);
  static const textSecondary = Color(0xFF474D57);
  static const accent = Color(0xFF2B3FD6);
  static const accentSoft = Color(0xFFE7EAFC);
  static const positive = Color(0xFF0C6B41);
  static const positiveSoft = Color(0xFFE3F4EC);
  static const danger = Color(0xFFB3261E);
  static const dangerSoft = Color(0xFFFCEBEA);
  static const separator = Color(0xFFE3E5EA);
}

abstract final class LocketSpace {
  static const x2 = 8.0, x3 = 12.0, x4 = 16.0, x5 = 20.0, x6 = 24.0;
}

abstract final class LocketRadius {
  static const md = 16.0, lg = 22.0, full = 999.0;
}

ThemeData locketTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: LocketColors.accent,
    brightness: Brightness.light,
  ).copyWith(surface: LocketColors.surface);
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: LocketColors.canvas,
    // Vazirmatn is bundled in a later step; until then the platform font
    // renders Persian. Never fetch fonts at runtime.
    cardTheme: CardThemeData(
      color: LocketColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadius.lg),
        side: const BorderSide(color: LocketColors.separator),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: LocketColors.surface,
      indicatorColor: LocketColors.accentSoft,
      labelTextStyle: WidgetStateProperty.all(
        const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
    ),
  );
}
