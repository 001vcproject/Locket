/// Colour tokens for the Locket Design System (R-093, D-091).
///
/// One place owns every colour the app may use. Screens and components
/// read these tokens (through [LocketTheme]) and never hard-code a hex
/// value of their own.
///
/// The palette is **Electric Cobalt** (Revolut-style) — the BOLD
/// direction the owner picked on 2026-12-04
/// (`INSPIRATION_R093.md`, section 10). It replaces the Ledgerly
/// palette (D-052, D-053): the warm paper base and the single
/// deep-teal accent are gone; the base is now white / near-black and
/// the accent is a vivid cobalt, with a cobalt-to-pink gradient
/// reserved for hero surfaces and bank cards.
///
/// - Light theme: white `#FFFFFF` background, pale-cobalt `#F2F3FE`
///   cards, ink `#191C1F` text, Electric Cobalt `#494FDF` as the ONE
///   accent. White text on the accent is 6.06:1.
/// - Dark theme: near-black `#0A0A12` background (never pure black),
///   deep-navy `#171A26` cards, white `#FFFFFF` text, lighter cobalt
///   `#5B61F5` as the ONE accent. White text on the accent is 4.69:1.
///   Dark is a first-class bold theme, not a dimmed copy of light.
/// - Gradient (hero surfaces and bank cards only): cobalt `#494FDF`
///   -> pink `#E61E49` light, `#5B61F5` -> `#FF4D6D` dark. The
///   gradient is never used behind text.
/// - Semantics are vivid (they are part of the bold look, not muted):
///   light success `#047857`, warning `#B45309`, error `#D92D20`;
///   dark success `#34D399`, warning `#FBBF24`, error `#F87171`.
///
/// The accent is one colour with two jobs, so the scheme carries two
/// tokens for it: [LocketColorScheme.primary] is the *fill* (buttons,
/// selected fills, progress) — white text on it meets 4.5:1 in both
/// themes — and [LocketColorScheme.primaryText] is the accent used as
/// *text or icon* on a background. In light mode that is the accent
/// itself (`#494FDF` on white is 6.06:1); in dark mode `#5B61F5` on the
/// near-black background is only 4.20:1, so dark text uses the lighter
/// `#A5A9FF` (9.13:1 on the background, 8.02:1 on a dark card). No
/// single colour can do both jobs in dark mode — the WCAG bounds
/// contradict each other — hence the split.
///
/// Every text-bearing pair in both schemes was re-verified against
/// the WCAG 2.1 formula after the palette change (see
/// `lib/core/design_system/contrast.dart` and the contrast tests).
/// The two pairs that needed a darker text on their container are
/// the light warning and error containers: `#92400E` on `#FDEED3`
/// (6.19:1) and `#B42318` on `#FBDCD7` (5.11:1).
///
/// The logo (cream `#FEFBED` rounded square, charcoal `#343A40`
/// mark) is unchanged (R-074); the white / near-black base sits
/// neutrally next to it, and the cobalt accent is a deliberate
/// contrast to the logo's cream, not a match.
library;

import 'package:material_ui/material_ui.dart';

/// The five navigation modules of the app. The enum is an identity
/// for navigation icons ([LocketIcons]) only — it owns no colour.
/// Modules are distinguished by layout, typography and icons, never
/// by colour (D-051, kept by D-091).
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
/// and borders follow the Electric Cobalt palette (D-091); the
/// interactive roles are its single cobalt accent.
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
    required this.primaryText,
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
    required this.gradientStart,
    required this.gradientEnd,
  });

  final Brightness brightness;

  // Surfaces and text (white / near-black base).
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

  // Interactive (Electric Cobalt, one accent only).
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// The accent as text or icon on a background. In light mode this
  /// is the accent itself; in dark mode it is a lighter cobalt (see
  /// the file doc comment for why the fill and the text differ).
  final Color primaryText;

  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;

  // Semantic (vivid, independent of the cobalt accent).
  final SemanticColors success;
  final SemanticColors warning;
  final SemanticColors error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;

  /// Gradient stops for hero surfaces and bank cards (R-093):
  /// cobalt -> pink. Never used behind text.
  final Color gradientStart;
  final Color gradientEnd;

  /// The light theme's colour set.
  static const LocketColorScheme light = LocketColorScheme(
    brightness: Brightness.light,
    surface: LocketColors.paper,
    onSurface: LocketColors.ink,
    onSurfaceVariant: Color(0xFF4A5568),
    surfaceContainerLowest: Color(0xFFF2F3FE),
    surfaceContainerLow: Color(0xFFE9EAFD),
    surfaceContainer: Color(0xFFDEE0FB),
    surfaceContainerHigh: Color(0xFFD3D6F9),
    surfaceContainerHighest: Color(0xFFC6C9F6),
    outline: Color(0xFF7A8494),
    outlineVariant: Color(0xFFD8DCE8),
    inverseSurface: LocketColors.night,
    onInverseSurface: LocketColors.nightInk,
    primary: LocketColors.cobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE3E5FD),
    onPrimaryContainer: LocketColors.cobalt,
    primaryText: LocketColors.cobalt,
    secondary: Color(0xFF4A5568),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFE9EAFD),
    onSecondaryContainer: LocketColors.ink,
    success: SemanticColors(
      color: Color(0xFF047857),
      container: Color(0xFFD9F0E4),
      onContainer: Color(0xFF047857),
    ),
    warning: SemanticColors(
      color: Color(0xFFB45309),
      container: Color(0xFFFDEED3),
      onContainer: Color(0xFF92400E),
    ),
    error: SemanticColors(
      color: Color(0xFFD92D20),
      container: Color(0xFFFBDCD7),
      onContainer: Color(0xFFB42318),
    ),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFBDCD7),
    onErrorContainer: Color(0xFFB42318),
    gradientStart: LocketColors.cobalt,
    gradientEnd: LocketColors.pink,
  );

  /// The dark theme's colour set. Surfaces stay deep navy (never pure
  /// black); the cobalt accent and semantic colours are the lighter
  /// values that still clear 4.5:1 on them.
  static const LocketColorScheme dark = LocketColorScheme(
    brightness: Brightness.dark,
    surface: LocketColors.night,
    onSurface: LocketColors.nightInk,
    onSurfaceVariant: Color(0xFFA8B0C2),
    surfaceContainerLowest: Color(0xFF171A26),
    surfaceContainerLow: Color(0xFF1D2334),
    surfaceContainer: Color(0xFF252C40),
    surfaceContainerHigh: Color(0xFF2C344B),
    surfaceContainerHighest: Color(0xFF343D57),
    outline: Color(0xFF6B7488),
    outlineVariant: Color(0xFF2A3249),
    inverseSurface: LocketColors.nightInk,
    onInverseSurface: LocketColors.night,
    primary: LocketColors.cobaltLight,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF1E2450),
    onPrimaryContainer: Color(0xFFB9BCFF),
    primaryText: Color(0xFFA5A9FF),
    secondary: Color(0xFFA8B0C2),
    onSecondary: LocketColors.night,
    secondaryContainer: Color(0xFF2A3249),
    onSecondaryContainer: LocketColors.nightInk,
    success: SemanticColors(
      color: Color(0xFF34D399),
      container: Color(0xFF0F2E22),
      onContainer: Color(0xFF34D399),
    ),
    warning: SemanticColors(
      color: Color(0xFFFBBF24),
      container: Color(0xFF3A2E10),
      onContainer: Color(0xFFFBBF24),
    ),
    error: SemanticColors(
      color: Color(0xFFF87171),
      container: Color(0xFF3D1A15),
      onContainer: Color(0xFFF87171),
    ),
    onError: LocketColors.night,
    errorContainer: Color(0xFF3D1A15),
    onErrorContainer: Color(0xFFF87171),
    gradientStart: LocketColors.cobaltLight,
    gradientEnd: LocketColors.pinkLight,
  );
}

/// Brand and accent colour constants of the Design System, from the
/// Electric Cobalt palette (D-091).
class LocketColors {
  /// White: the light-theme background.
  static const Color paper = Color(0xFFFFFFFF);

  /// Near-black ink: all body text, headings and amounts in the
  /// light theme. 17.11:1 on white.
  static const Color ink = Color(0xFF191C1F);

  /// Electric Cobalt: the single accent in the light theme —
  /// primary buttons, links, active nav. White text on it is 6.06:1;
  /// cobalt text on white is 6.06:1.
  static const Color cobalt = Color(0xFF494FDF);

  /// Near-black navy: the dark-theme background. Never pure black.
  static const Color night = Color(0xFF0A0A12);

  /// Deep-navy card surface in the dark theme.
  static const Color nightSurface = Color(0xFF171A26);

  /// White ink: body text in the dark theme. 19.72:1 on night.
  static const Color nightInk = Color(0xFFFFFFFF);

  /// Lighter Electric Cobalt: the single accent in the dark theme,
  /// for fills. White text on it is 4.69:1. For accent *text* on a
  /// dark background use the scheme's `primaryText` (`#A5A9FF`,
  /// 9.13:1), not this colour.
  static const Color cobaltLight = Color(0xFF5B61F5);

  /// Pale cobalt tint: the light-theme card surface.
  static const Color cobaltTint = Color(0xFFF2F3FE);

  /// Vivid pink: the gradient end in the light theme (hero surfaces
  /// and bank cards only).
  static const Color pink = Color(0xFFE61E49);

  /// Bright pink: the gradient end in the dark theme.
  static const Color pinkLight = Color(0xFFFF4D6D);

  /// The colour set for a theme brightness.
  static LocketColorScheme scheme(Brightness brightness) {
    return brightness == Brightness.light
        ? LocketColorScheme.light
        : LocketColorScheme.dark;
  }
}
