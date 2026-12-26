import 'package:material_ui/material_ui.dart';

/// Design tokens adapted from docs/design/tokens.dart and the approved
/// prototype palette (indigo accent, light canvas). Light theme only (R-004).
abstract final class LocketColors {
  static const canvas = Color(0xFFF5F6FA);
  static const surface = Color(0xFFFFFFFF);
  static const sunken = Color(0xFFF0F2F7);
  static const textPrimary = Color(0xFF111827);
  static const textSecondary = Color(0xFF4B5565);
  static const textDisabled = Color(0xFF9CA3AF);
  static const accent = Color(0xFF2251E4);
  static const accentSoft = Color(0xFFECF2FF);
  static const positive = Color(0xFF0C754D);
  static const positiveSoft = Color(0xFFE6F6EF);
  static const danger = Color(0xFFBE2A20);
  static const dangerSoft = Color(0xFFFDEEEC);
  static const warning = Color(0xFFA85E08);
  static const warningSoft = Color(0xFFFFF5E1);
  static const separator = Color(0xFFE7EAF0);
  // Design-skills pass (R-065): literal colours that used to sit in
  // feature/component code now live here as tokens (Hallmark floor).
  static const onColor = Color(0xFFFFFFFF);
  static const shadowInk = Color(0xFF0B1526);
  static const cardShade = Color(0xFF0B1030);
  static const switchOffTrack = Color(0xFFB9C0CF);
  static const switchOffOutline = Color(0xFF8A93A5);
  static const sheetHandle = Color(0xFF7A818E);
  static const meshBaseTop = Color(0xFFF1F4FC);
  static const meshBaseMid = Color(0xFFF6F7FB);
  static const meshBaseBottom = Color(0xFFF4F5F9);
  static const meshPeach = Color(0xFFFFBD98);
  static const meshPeriwinkle = Color(0xFF5C80FF);
  static const meshLavender = Color(0xFF9DB4FF);
  static const meshMint = Color(0xFF6EE0C3);
  // Bank brand colours (step 5.6, R-052): real material on the
  // bank cards, kept as tokens so no feature file invents its own
  // hex. The registry in features/accounting/banks.dart pairs each
  // colour with a code-drawn logo mark; no scraped logo assets.
  static const teal = Color(0xFF0B7285);
  static const tealSoft = Color(0xFFE6F5F8);
  static const plum = Color(0xFF593BCE);
  static const plumSoft = Color(0xFFF1EDFD);
  static const accentDeep = Color(0xFF173BB0);
  static const bankBlu = Color(0xFF2456E6);
  static const bankMellat = Color(0xFFC1272D);
  static const bankMelli = Color(0xFF0E7C86);
  static const bankTejarat = Color(0xFF0057A8);
  static const bankSepah = Color(0xFF0B6E4F);
  static const bankRefah = Color(0xFF7A1E5A);
  static const bankSaderat = Color(0xFF1D4E9E);
  static const bankParsian = Color(0xFFB8860B);
  static const bankPasargad = Color(0xFF8A6D1F);
  static const bankSaman = Color(0xFF00A0B0);
  static const bankEghtesadNovin = Color(0xFF5B2D8E);
  static const bankKarafarin = Color(0xFF007A5E);
  static const bankSina = Color(0xFF2E7D32);
  static const bankShahr = Color(0xFFD84315);
  static const bankAyandeh = Color(0xFF6A1B9A);
  static const bankDey = Color(0xFF00838F);
  static const bankGardeshgari = Color(0xFFAD1457);
  static const bankIranZamin = Color(0xFF283593);
  static const bankSarmayeh = Color(0xFF4E342E);
  static const bankMaskan = Color(0xFFE65100);
  static const bankKeshavarzi = Color(0xFF33691E);
  static const bankSanatMadan = Color(0xFF37474F);
  static const bankToseeSaderat = Color(0xFF1565C0);
  static const bankPost = Color(0xFFF9A825);
  static const bankMehrIran = Color(0xFF00897B);
  static const bankResalat = Color(0xFF4527A0);
  static const bankToseeTaavon = Color(0xFF0277BD);
  static const bankKhavarMianeh = Color(0xFF795548);
  static const bankDima = Color(0xFF8E24AA);
  static const bankBankino = Color(0xFF3949AB);
  static const bankWepod = Color(0xFF00ACC1);
  static const bankUnknown = Color(0xFF5A6272);
}

abstract final class LocketSpace {
  static const x1 = 4.0, x2 = 8.0, x3 = 12.0, x4 = 16.0, x5 = 20.0, x6 = 24.0;
}

abstract final class LocketRadius {
  static const md = 16.0, lg = 22.0, full = 999.0;
}

/// Shared visible focus/hover/pressed overlay (step 10.2).
final WidgetStateProperty<Color?> _focusOverlay =
    WidgetStateProperty.resolveWith(
      (states) => states.contains(WidgetState.focused)
          ? LocketColors.accent.withValues(alpha: 0.18)
          : states.contains(WidgetState.pressed)
          ? LocketColors.accent.withValues(alpha: 0.14)
          : states.contains(WidgetState.hovered)
          ? LocketColors.accent.withValues(alpha: 0.08)
          : null,
    );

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
      color: LocketColors.surface,
      elevation: 0,
      // No default 4dp margin: account/notebook/vault cards sat 4dp
      // inside the screen padding and misaligned with their titles
      // and with LocketCard (audit).
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadius.lg),
        side: const BorderSide(color: LocketColors.separator),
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
        overlayColor: _focusOverlay,
      ),
    ),
    // Step 10.2: visible keyboard focus for every plain
    // Material control, not only IconButton -- dialog buttons,
    // chips and segmented controls relied on the ~4% default
    // overlay the audit measured as invisible. Chips also get
    // taller padding so rows reach a 48dp target.
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(overlayColor: _focusOverlay),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(overlayColor: _focusOverlay),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(overlayColor: _focusOverlay),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(overlayColor: _focusOverlay),
    ),
    chipTheme: ChipThemeData(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
      // R-088 prototype filter chips: white idle, ink-black active.
      backgroundColor: LocketColors.surface.withValues(alpha: 0.85),
      selectedColor: LocketColors.textPrimary,
      checkmarkColor: LocketColors.onColor,
      side: const BorderSide(color: LocketColors.separator),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadius.full),
      ),
      labelStyle: const TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 12.5,
        fontWeight: FontWeight.w600,
        color: LocketColors.textSecondary,
      ),
      secondaryLabelStyle: const TextStyle(
        fontFamily: 'Vazirmatn',
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: LocketColors.onColor,
      ),
    ),
    checkboxTheme: CheckboxThemeData(
      overlayColor: _focusOverlay,
      fillColor: WidgetStateProperty.resolveWith(
        (states) =>
            states.contains(WidgetState.selected) ? LocketColors.accent : null,
      ),
    ),
    sliderTheme: SliderThemeData(
      overlayColor: LocketColors.accent.withValues(alpha: 0.18),
      activeTrackColor: LocketColors.accent,
      thumbColor: LocketColors.accent,
    ),
    // Unified chic glass inputs app-wide (R-080): soft translucent
    // fill, generous radius, hairline border, accent focus ring.
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: LocketColors.surface.withValues(alpha: 0.72),
      hintStyle: const TextStyle(color: LocketColors.textSecondary),
      labelStyle: const TextStyle(color: LocketColors.textSecondary),
      floatingLabelStyle: const TextStyle(
        color: LocketColors.accent,
        fontWeight: FontWeight.w700,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(
          color: LocketColors.surface.withValues(alpha: 0.9),
        ),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: LocketColors.separator),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: LocketColors.accent, width: 1.6),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: LocketColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: LocketColors.danger, width: 1.6),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    // Dialogs cap at 560 centred on wide windows (design system
    // section 10, step 9.2); phone dialogs keep Material insets.
    dialogTheme: DialogThemeData(
      constraints: const BoxConstraints(maxWidth: 560),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    // Visible desktop scrollbar (step 9.2): thicker thumb with a
    // clear colour; visibility itself is decided by the scroll
    // behavior in main.dart (wide windows only).
    scrollbarTheme: ScrollbarThemeData(
      thumbVisibility: WidgetStateProperty.all(false),
      thickness: WidgetStateProperty.all(8),
      radius: const Radius.circular(4),
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.hovered)
            ? LocketColors.accent.withValues(alpha: 0.55)
            : LocketColors.textDisabled.withValues(alpha: 0.7),
      ),
      trackVisibility: WidgetStateProperty.all(false),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: LocketColors.accent,
      foregroundColor: LocketColors.onColor,
      elevation: 6,
      shape: StadiumBorder(),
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
