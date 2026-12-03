/// Colour tokens for the Locket Design System (R-075, D-052).
///
/// One place owns every colour the app may use. Screens and components
/// read these tokens (through [LocketTheme]) and never hard-code a hex
/// value of their own.
///
/// The palette is the "Ledgerly" personal-budgeting design system
/// (https://tool-foundry-io.lovable.app/skills/design-system-generator):
/// a complete, published light + dark palette for a calm personal
/// finance app, with every contrast ratio computed from the hex values
/// with the WCAG 2.1 formula. All ratios quoted here were re-verified
/// from the hex values with the same formula in
/// `lib/core/design_system/contrast.dart` (see the contrast tests)
/// instead of taken on trust.
///
/// - Light theme: warm Paper #FAF8F4 background, Ink #1E2A32 text,
///   white Surface cards, Deep Teal #1F5F5B as the ONE accent.
/// - Dark theme: Dark Paper #12191D background (never pure black),
///   Dark Ink #EDEFEA text, Dark Surface #1B2429 cards, light teal
///   #6FC2B6 as the ONE accent.
/// - The primary button clears 4.5:1 in both themes with no
///   exception (D-052): light uses the deep teal fill #1F5F5B with
///   white text (7.38:1); dark uses the light teal fill #6FC2B6 with
///   dark-paper text (8.51:1).
/// - There are no per-module colours: modules are distinguished by
///   layout, typography and icons, never by colour.
/// - Semantic colours are muted so status never competes with the
///   teal accent: On Track green #2E7550 / #7CCB9C, Heads-up amber
///   #8A5A00 / #E8B860, Over clay #A84530 / #E9917C (a warm clay,
///   not alarm red, on purpose).
/// - The container ramps (surfaceContainerLowest … Highest and the
///   dark semantic containers) are stepped from the published Paper/
///   Surface values; every text pair on them was re-checked to 4.5:1.
/// - The logo (cream #FEFBED rounded square, charcoal #343A40 mark)
///   sits with this palette: the light Paper is a warm off-white
///   next to the logo's cream, and the Ink is a near-black next to
///   the logo's charcoal, so the launcher icon and lock-screen mark
///   read as part of the same family.
library;

import 'package:material_ui/material_ui.dart';

/// The five navigation modules of the app. The enum is an identity
/// for navigation icons ([LocketIcons]) only — it owns no colour.
/// Modules are distinguished by layout, typography and icons, never
/// by colour (D-051, kept by D-052).
enum LocketModule {
  dashboard,
  accounting,
  notebook,
  authenticator,
  more,
}

/// One semantic (status) colour: [color] for text and icons on the
/// theme surface, [container] for the pale status background, and
/// [onContainer] for text on that background.
class SemanticColors {
  const SemanticColors({
    required this.color,
    required this.container,
    required this.onContainer,
  });

  final Color color;
  final Color container;
  final Color onContainer;
}

/// The full colour set for one theme (light or dark). Surfaces, text
/// and borders follow the Ledgerly palette (D-052); the interactive
/// roles are its single Deep Teal accent.
class LocketColorScheme {
  const LocketColorScheme({
    required this.brightness,
    required this.surface,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.outline,
    required this.outlineVariant,
    required this.inverseSurface,
    required this.onInverseSurface,
    required this.primary,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.success,
    required this.warning,
    required this.error,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
  });

  final Brightness brightness;

  // Surfaces and text (Ledgerly Paper / Ink).
  final Color surface;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;
  final Color outline;
  final Color outlineVariant;
  final Color inverseSurface;
  final Color onInverseSurface;

  // Interactive (Deep Teal, one accent only).
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;

  // Semantic (muted, independent of the teal accent).
  final SemanticColors success;
  final SemanticColors warning;
  final SemanticColors error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;

  /// The light theme's colour set.
  static const LocketColorScheme light = LocketColorScheme(
    brightness: Brightness.light,
    surface: LocketColors.paper,
    onSurface: LocketColors.ink,
    onSurfaceVariant: Color(0xFF56636C),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF6F3EC),
    surfaceContainer: Color(0xFFF1EEE8),
    surfaceContainerHigh: Color(0xFFE9E5DB),
    surfaceContainerHighest: Color(0xFFE4DFD3),
    outline: Color(0xFF7D8A84),
    outlineVariant: Color(0xFFDDE2DF),
    inverseSurface: LocketColors.ink,
    onInverseSurface: LocketColors.paper,
    primary: LocketColors.teal,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE3F0EE),
    onPrimaryContainer: LocketColors.teal,
    secondary: Color(0xFF56636C),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFF1EEE8),
    onSecondaryContainer: LocketColors.ink,
    success: SemanticColors(
      color: Color(0xFF2E7550),
      container: Color(0xFFE4F1E9),
      onContainer: Color(0xFF2E7550),
    ),
    warning: SemanticColors(
      color: Color(0xFF8A5A00),
      container: Color(0xFFFBEFD5),
      onContainer: Color(0xFF8A5A00),
    ),
    error: SemanticColors(
      color: Color(0xFFA84530),
      container: Color(0xFFF8E6E1),
      onContainer: Color(0xFFA84530),
    ),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF8E6E1),
    onErrorContainer: Color(0xFFA84530),
  );

  /// The dark theme's colour set. Surfaces stay deep teal-tinted
  /// charcoal (never pure black); the teal accent and semantic
  /// colours are the lighter values that still clear 4.5:1 on them.
  static const LocketColorScheme dark = LocketColorScheme(
    brightness: Brightness.dark,
    surface: LocketColors.darkPaper,
    onSurface: LocketColors.darkInk,
    onSurfaceVariant: Color(0xFFA3AEB4),
    surfaceContainerLowest: Color(0xFF161F24),
    surfaceContainerLow: Color(0xFF1B2429),
    surfaceContainer: Color(0xFF222D33),
    surfaceContainerHigh: Color(0xFF28363D),
    surfaceContainerHighest: Color(0xFF2F3F47),
    outline: Color(0xFF6E7B81),
    outlineVariant: Color(0xFF2A343B),
    inverseSurface: LocketColors.darkInk,
    onInverseSurface: LocketColors.darkPaper,
    primary: LocketColors.tealLight,
    onPrimary: LocketColors.darkPaper,
    primaryContainer: Color(0xFF24343A),
    onPrimaryContainer: LocketColors.tealLight,
    secondary: Color(0xFFA3AEB4),
    onSecondary: LocketColors.darkPaper,
    secondaryContainer: Color(0xFF28363D),
    onSecondaryContainer: LocketColors.darkInk,
    success: SemanticColors(
      color: Color(0xFF7CCB9C),
      container: Color(0xFF22392C),
      onContainer: Color(0xFF7CCB9C),
    ),
    warning: SemanticColors(
      color: Color(0xFFE8B860),
      container: Color(0xFF3A3220),
      onContainer: Color(0xFFE8B860),
    ),
    error: SemanticColors(
      color: Color(0xFFE9917C),
      container: Color(0xFF3D2A26),
      onContainer: Color(0xFFE9917C),
    ),
    onError: LocketColors.darkPaper,
    errorContainer: Color(0xFF3D2A26),
    onErrorContainer: Color(0xFFE9917C),
  );
}

/// Brand and accent colour constants of the Design System, from the
/// Ledgerly palette (D-052).
class LocketColors {
  /// Warm off-white paper (Ledgerly "Paper"): the light-theme
  /// background. Never pure white behind content.
  static const Color paper = Color(0xFFFAF8F4);

  /// Near-black ink (Ledgerly "Ink"): all body text, headings and
  /// amounts in the light theme. 13.82:1 on Paper.
  static const Color ink = Color(0xFF1E2A32);

  /// Deep Teal (Ledgerly "Primary"): the single accent in the light
  /// theme — primary buttons, links, active nav. White text on it
  /// is 7.38:1; teal text on Paper is 6.96:1.
  static const Color teal = Color(0xFF1F5F5B);

  /// Dark app background (Ledgerly "Dark Paper"): never pure black.
  static const Color darkPaper = Color(0xFF12191D);

  /// Light ink (Ledgerly "Dark Ink"): body text in the dark theme.
  /// 15.34:1 on Dark Paper.
  static const Color darkInk = Color(0xFFEDEFEA);

  /// Light teal (Ledgerly "Dark Primary"): the single accent in the
  /// dark theme. Dark-paper text on it is 8.51:1; teal text on Dark
  /// Paper is also 8.51:1.
  static const Color tealLight = Color(0xFF6FC2B6);

  /// The colour set for a theme brightness.
  static LocketColorScheme scheme(Brightness brightness) {
    return brightness == Brightness.light
        ? LocketColorScheme.light
        : LocketColorScheme.dark;
  }
}
