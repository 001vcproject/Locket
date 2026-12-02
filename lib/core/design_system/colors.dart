/// Colour tokens for the Locket Design System (R-072, D-047).
///
/// One place owns every colour the app may use. Screens and components
/// read these tokens (through [LocketTheme]) and never hard-code a hex
/// value of their own.
///
/// The palette follows the owner's Light/Dark reference
/// (`~/workspace/goals/locket/design-ref-light-dark-cobalt.jpg`):
/// - Brand base: Charcoal #343A40 and Ivory #FEFBED, kept from the
///   owner's logo (D-042, D-043). Ivory is the light surface, Charcoal
///   is the dark surface; text is Charcoal on light, Ivory on dark.
/// - Primary interactive colour: Electric Cobalt #536DFE (R-072), the
///   single strong interactive colour in BOTH themes — the same cobalt
///   button, the same cobalt pill tint family, the same cobalt
///   progress, in light and in dark. The reference shows white text on
///   that cobalt button; white on #536DFE is 4.21:1, below the 4.5:1
///   text bar and above the 3:1 large-text bar — the owner pointed at
///   this exact combination, so the button keeps raw cobalt and the
///   exception is recorded here and in D-047 rather than hidden. All
///   other text pairs in the system clear 4.5:1.
/// - The "Active" status pill is a cobalt tint, not a separate green:
///   a pale blue tint in light mode, a dark blue tint in dark mode.
///   The pill text is not raw cobalt (3.43:1 on the light tint) but
///   the darker/lighter cobalt step ([cobaltStrong] /
///   [cobaltLight]), which clears 4.5:1 on its tint.
/// - One accent per module, harmonious with cobalt and purposeful:
///   Dashboard sky (open, airy overview), Accounting teal (money,
///   calm), Notebook violet (notes, creativity), Authenticator rose
///   (security, stands out on purpose), More slate (neutral, settings).
///   Each accent has a light and a dark value, both clearing 4.5:1 as
///   text on their theme's surface, plus a pale container tone whose
///   text is the accent itself (also 4.5:1 or better).
/// - Semantic colours (success / warning / error) are their own token
///   family, independent of the module accents: a status is never told
///   by a module colour, and a module is never identified by a status
///   colour.
library;

import 'package:material_ui/material_ui.dart';

/// The five navigation modules of the app. Each one owns a single
/// accent colour in the Design System.
enum LocketModule {
  dashboard,
  accounting,
  notebook,
  authenticator,
  more,
}

/// The identity colours of one module: the [accent] is used for icons
/// and small text on the theme surface, [container] is the pale tint
/// behind module tiles and highlights, and [onContainer] is the text
/// colour on that container (the accent itself, checked to 4.5:1).
class ModuleColors {
  const ModuleColors({
    required this.accent,
    required this.container,
    required this.onContainer,
  });

  final Color accent;
  final Color container;
  final Color onContainer;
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

/// The full colour set for one theme (light or dark). Surface, text
/// and border roles are the charcoal/cream roles of D-043; the
/// interactive roles are the new Electric Cobalt system of D-047.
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
    required this.modules,
  });

  final Brightness brightness;

  // Surfaces and text (charcoal/cream brand base).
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

  // Interactive (Electric Cobalt).
  final Color primary;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;
  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;

  // Semantic (independent of the module colours).
  final SemanticColors success;
  final SemanticColors warning;
  final SemanticColors error;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;

  /// Module identity colours, keyed by module.
  final Map<LocketModule, ModuleColors> modules;

  /// The identity colours of one module in this theme.
  ModuleColors module(LocketModule module) => modules[module]!;

  /// The light theme's colour set.
  static const LocketColorScheme light = LocketColorScheme(
    brightness: Brightness.light,
    surface: LocketColors.ivory,
    onSurface: LocketColors.charcoal,
    onSurfaceVariant: Color(0xFF555B62),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFFDF9EA),
    surfaceContainer: Color(0xFFF7F1DC),
    surfaceContainerHigh: Color(0xFFEFE7CC),
    surfaceContainerHighest: Color(0xFFE6DDBE),
    outline: Color(0xFF757B81),
    outlineVariant: Color(0xFFD5CFBB),
    inverseSurface: LocketColors.charcoal,
    onInverseSurface: LocketColors.ivory,
    primary: LocketColors.cobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE2E7FF),
    onPrimaryContainer: LocketColors.cobaltStrong,
    secondary: Color(0xFF5F656C),
    onSecondary: LocketColors.ivory,
    secondaryContainer: Color(0xFFE8E2CF),
    onSecondaryContainer: LocketColors.charcoal,
    success: SemanticColors(
      color: Color(0xFF15803D),
      container: Color(0xFFF5F6E6),
      onContainer: Color(0xFF15803D),
    ),
    warning: SemanticColors(
      color: Color(0xFFB45309),
      container: Color(0xFFFBF4E4),
      onContainer: Color(0xFFB45309),
    ),
    error: SemanticColors(
      color: Color(0xFFB3261E),
      container: Color(0xFFF8EADC),
      onContainer: Color(0xFFB3261E),
    ),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF8EADC),
    onErrorContainer: Color(0xFFB3261E),
    modules: {
      LocketModule.dashboard: ModuleColors(
        accent: Color(0xFF0369A1),
        container: Color(0xFFEAEFE7),
        onContainer: Color(0xFF0369A1),
      ),
      LocketModule.accounting: ModuleColors(
        accent: Color(0xFF0F766E),
        container: Color(0xFFEBF0E3),
        onContainer: Color(0xFF0F766E),
      ),
      LocketModule.notebook: ModuleColors(
        accent: Color(0xFF6D28D9),
        container: Color(0xFFF2EAEB),
        onContainer: Color(0xFF6D28D9),
      ),
      LocketModule.authenticator: ModuleColors(
        accent: Color(0xFFBE185D),
        container: Color(0xFFF9E9E1),
        onContainer: Color(0xFFBE185D),
      ),
      LocketModule.more: ModuleColors(
        accent: Color(0xFF475569),
        container: Color(0xFFEFEEE2),
        onContainer: Color(0xFF475569),
      ),
    },
  );

  /// The dark theme's colour set. Surfaces stay charcoal (never pure
  /// black); accents and semantic colours are the lighter values that
  /// still clear 4.5:1 on charcoal.
  static const LocketColorScheme dark = LocketColorScheme(
    brightness: Brightness.dark,
    surface: LocketColors.charcoal,
    onSurface: LocketColors.ivory,
    onSurfaceVariant: Color(0xFFC9C2AC),
    surfaceContainerLowest: Color(0xFF2B3036),
    surfaceContainerLow: Color(0xFF2F353B),
    surfaceContainer: Color(0xFF3A4046),
    surfaceContainerHigh: Color(0xFF42484E),
    surfaceContainerHighest: Color(0xFF4A5056),
    outline: Color(0xFF878D94),
    outlineVariant: Color(0xFF4A5056),
    inverseSurface: LocketColors.ivory,
    onInverseSurface: LocketColors.charcoal,
    primary: LocketColors.cobalt,
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFF2B355E),
    onPrimaryContainer: LocketColors.cobaltLight,
    secondary: Color(0xFFD8D2BE),
    onSecondary: LocketColors.charcoal,
    secondaryContainer: Color(0xFF4E545A),
    onSecondaryContainer: LocketColors.ivory,
    success: SemanticColors(
      color: Color(0xFF4ADE80),
      container: Color(0xFF37534A),
      onContainer: Color(0xFF4ADE80),
    ),
    warning: SemanticColors(
      color: Color(0xFFFBBF24),
      container: Color(0xFF524E3C),
      onContainer: Color(0xFFFBBF24),
    ),
    error: SemanticColors(
      color: Color(0xFFF2B8B5),
      container: Color(0xFF504D52),
      onContainer: Color(0xFFF2B8B5),
    ),
    onError: Color(0xFF601410),
    errorContainer: Color(0xFF504D52),
    onErrorContainer: Color(0xFFF2B8B5),
    modules: {
      LocketModule.dashboard: ModuleColors(
        accent: Color(0xFF38BDF8),
        container: Color(0xFF34444F),
        onContainer: Color(0xFF38BDF8),
      ),
      LocketModule.accounting: ModuleColors(
        accent: Color(0xFF2DD4BF),
        container: Color(0xFF335153),
        onContainer: Color(0xFF2DD4BF),
      ),
      LocketModule.notebook: ModuleColors(
        accent: Color(0xFFC4B5FD),
        container: Color(0xFF4A4C5C),
        onContainer: Color(0xFFC4B5FD),
      ),
      LocketModule.authenticator: ModuleColors(
        accent: Color(0xFFF9A8D4),
        container: Color(0xFF524A56),
        onContainer: Color(0xFFF9A8D4),
      ),
      LocketModule.more: ModuleColors(
        accent: Color(0xFFB6C2D2),
        container: Color(0xFF484E56),
        onContainer: Color(0xFFB6C2D2),
      ),
    },
  );
}

/// Brand and primary colour constants of the Design System.
class LocketColors {
  /// Dark charcoal brand colour (R-067): surface in dark, text in
  /// light. Kept from the owner's logo.
  static const Color charcoal = Color(0xFF343A40);

  /// Warm off-white cream brand colour (R-067): surface in light,
  /// text in dark. Kept from the owner's logo.
  static const Color ivory = Color(0xFFFEFBED);

  /// Electric Cobalt, the primary interactive colour (R-072) and the
  /// single strong accent in BOTH themes, per the owner's Light/Dark
  /// reference: the same cobalt button, pill tint family and progress
  /// in light and in dark. Used as the filled primary surface with
  /// white text (4.21:1 — the owner's chosen combination, recorded in
  /// D-047) and for large display text, indicators and decorative
  /// marks.
  static const Color cobalt = Color(0xFF536DFE);

  /// Darker cobalt step: text on the light cobalt tint (the "Active"
  /// pill, 5.04:1) and anywhere cobalt text must clear 4.5:1 on ivory.
  static const Color cobaltStrong = Color(0xFF3D4FE0);

  /// Lighter cobalt step: text on the dark cobalt tint (the "Active"
  /// pill, 5.94:1) and anywhere cobalt text must clear 4.5:1 on
  /// charcoal.
  static const Color cobaltLight = Color(0xFFA5B4FC);

  /// The colour set for a theme brightness.
  static LocketColorScheme scheme(Brightness brightness) {
    return brightness == Brightness.light
        ? LocketColorScheme.light
        : LocketColorScheme.dark;
  }

  /// The module identity colours for a module in a theme brightness.
  static ModuleColors module(LocketModule module, Brightness brightness) {
    return scheme(brightness).module(module);
  }
}
