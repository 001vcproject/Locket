import 'package:material_ui/material_ui.dart';

/// Design tokens adapted from docs/design/tokens.dart and the approved
/// prototype palette (indigo accent, light canvas). Light theme only (R-004).
abstract final class LocketColors {
  static const canvas = Color(0xFFF4F5F9);
  static const surface = Color(0xFFFFFFFF);
  static const sunken = Color(0xFFECEEF4);
  static const textPrimary = Color(0xFF14161A);
  static const textSecondary = Color(0xFF474D57);
  static const textDisabled = Color(0xFF9AA0AB);
  static const accent = Color(0xFF2B3FD6);
  static const accentSoft = Color(0xFFE7EAFC);
  static const positive = Color(0xFF0C6B41);
  static const positiveSoft = Color(0xFFE3F4EC);
  static const danger = Color(0xFFB3261E);
  static const dangerSoft = Color(0xFFFCEBEA);
  static const warning = Color(0xFF855000);
  static const warningSoft = Color(0xFFFFF2D9);
  static const separator = Color(0xFFE3E5EA);
  // Design-skills pass (R-065): literal colours that used to sit in
  // feature/component code now live here as tokens (Hallmark floor).
  static const onColor = Color(0xFFFFFFFF);
  static const shadowInk = Color(0xFF0B1526);
  static const cardShade = Color(0xFF0B1030);
  static const switchOffTrack = Color(0xFFD6DAE4);
  static const switchOffOutline = Color(0xFFC3C9D6);
  static const sheetHandle = Color(0xFF7A818E);
  static const meshBaseTop = Color(0xFFEEF0FB);
  static const meshBaseMid = Color(0xFFF6F5FA);
  static const meshBaseBottom = Color(0xFFF2F3F8);
  static const meshPeach = Color(0xFFF6C9B8);
  static const meshPeriwinkle = Color(0xFFB9C4F7);
  static const meshLavender = Color(0xFFD9CFF5);
  static const meshMint = Color(0xFFC9E4DC);
  // Bank brand colours: real material on the bank cards, kept as
  // tokens so no feature file invents its own hex (R-052 later
  // bundles the full bank set).
  static const bankBlu = Color(0xFF2456E6);
  static const bankMellat = Color(0xFFC1272D);
  static const bankMelli = Color(0xFF0E7C86);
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
    // Transparent: the ambient gradient mesh (prototype) paints
    // behind every route; a flat canvas hid it (R-064).
    scaffoldBackgroundColor: Colors.transparent,
    // Keyboard focus and mouse hover must be visible (design
    // system 7/10/12): the Material defaults measured ~4% alpha
    // and Tab/hover screenshots were pixel-identical to rest
    // (audit). Accent tints at clearly visible strength.
    focusColor: LocketColors.accent.withValues(alpha: 0.16),
    hoverColor: LocketColors.accent.withValues(alpha: 0.08),
    splashColor: LocketColors.accent.withValues(alpha: 0.12),
    highlightColor: LocketColors.accent.withValues(alpha: 0.08),
    // Vazirmatn bundled locally (OFL, assets/fonts/OFL.txt).
    // Never fetch fonts at runtime.
    fontFamily: 'Vazirmatn',
    // App bar sits on the canvas, not a white/lavender band, with the
    // title at the start edge (design system section 7; audit). The
    // default Material bar showed a distinct strip above the canvas
    // and a hard edge once content scrolled under it.
    appBarTheme: const AppBarThemeData(
      backgroundColor: Colors.transparent,
      foregroundColor: LocketColors.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        height: 1.55,
        color: LocketColors.textPrimary,
      ),
    ),
    // Icon-only buttons are 48x48 touch targets (design system
    // sections 5 and 12); the Material default measured 40x40 in the
    // audit (search, notifications, eye, copy, back).
    iconButtonTheme: IconButtonThemeData(
      // Same visible focus/hover as the theme tints above;
      // IconButton does not read focusColor (audit).
      style: IconButton.styleFrom(minimumSize: const Size(48, 48)).copyWith(
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? LocketColors.accent.withValues(alpha: 0.18)
              : states.contains(WidgetState.pressed)
              ? LocketColors.accent.withValues(alpha: 0.14)
              : states.contains(WidgetState.hovered)
              ? LocketColors.accent.withValues(alpha: 0.08)
              : null,
        ),
      ),
    ),
    cardTheme: CardThemeData(
      // Translucent white over the ambient mesh = the prototype
      // glass card; opaque white read as flat Material (R-064).
      color: LocketColors.surface.withValues(alpha: 0.78),
      elevation: 0,
      // No default 4dp margin: account/notebook/vault cards sat 4dp
      // inside the screen padding and misaligned with their titles
      // and with LocketCard (audit).
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadius.lg),
        side: BorderSide(color: LocketColors.surface.withValues(alpha: 0.65)),
      ),
    ),
    // Switches use the accent token, not the seed-derived slate the
    // screenshot audit found (prototype toggles are accent blue). The
    // off track is a clearly visible grey like the prototype; sunken
    // on white with a separator outline was almost invisible (audit).
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(LocketColors.onColor),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? LocketColors.accent
            : LocketColors.switchOffTrack,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? LocketColors.accent
            : LocketColors.switchOffOutline,
      ),
    ),
    // Segmented control: sunken track with a white selected thumb,
    // as in the prototype and design system section 7. It was a white
    // track with an accent-soft segment and a check icon eating label
    // width at large text scales (audit).
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? LocketColors.surface
              : LocketColors.sunken,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? LocketColors.textPrimary
              : LocketColors.textSecondary,
        ),
        textStyle: WidgetStateProperty.resolveWith(
          (states) => TextStyle(
            fontFamily: 'Vazirmatn',
            fontWeight: states.contains(WidgetState.selected)
                ? FontWeight.w600
                : FontWeight.w500,
          ),
        ),
        side: WidgetStateProperty.all(
          const BorderSide(color: LocketColors.sunken),
        ),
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
