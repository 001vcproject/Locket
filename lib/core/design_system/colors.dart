/// Colour tokens for the Locket Design System (R-139, D-154, D-156).
///
/// One place owns every colour the app may use. Screens and components
/// read these tokens (through [LocketTheme]) and never hard-code a hex
/// value of their own.
///
/// This file is the DART TRANSLATION of the owner's `design-tokens.css`
/// (stored at `docs/design-tokens.css`, supplied 2026-12-07). The CSS
/// file is web-oriented (CSS custom properties, `html data-theme`,
/// `localStorage`, `getComputedStyle`); per D-154 no CSS is loaded at
/// runtime — every custom property is translated 1:1 into a Dart
/// constant here, and the two themes map to the two token blocks:
///
/// - CSS `:root, [data-theme="light"]`  -> [LocketColorScheme.light]
/// - CSS `[data-theme="dark"]`          -> [LocketColorScheme.dark]
///
/// The token file is neutral and theme-aware: near-monochrome surfaces
/// (warm paper `#F6F6F4` page, white cards) with a near-black primary
/// action fill and ONE accent (`#2056D6` light / `#7AA7FF` dark) for
/// links, focus and selection. It replaces the former bold palette
/// (D-091); where that look and the tokens conflicted, the tokens
/// won (D-154). All primary text/background pairs meet WCAG AA
/// (4.5:1) and graphical elements (control borders, chart series) meet
/// at least 3:1 — both pinned by the design-system tests, never by
/// eye. Meaning is never carried by colour alone (icons, labels and
/// weights accompany every status).
///
/// D-156 (the redo direction, from the owner's sample mockups):
/// the literal `--primary` is the main-action fill ONLY — the big
/// primary button is black in light mode and off-white in dark mode.
/// The accent blue is reserved for icons and active/selected states
/// (links, focus, text selection, selected segments and tabs, switch
/// and checkbox fills, icon tiles); it never floods a surface. The
/// hero is deep and neutral, never the bright accent flood: light
/// floods the near-black `--primary`, dark floods the deep
/// `--surface-variant` step, both with their on-colour content.
/// The five surface-container tones are five distinct steps of the
/// token ramp (card surface -> page/raised -> variant -> chart grid
/// -> border), never one flat value, so tonal steps stay visible.
///
/// Token name mapping (CSS -> Dart field):
/// - `--bg`            -> [LocketColorScheme.surface] (the page/scaffold)
/// - `--surface`       -> [LocketColorScheme.cardSurface] (cards, panels)
/// - `--surface-variant` -> surface container tones (subtle fills: inputs,
///   chips, tabs, row hover, nav bar)
/// - `--surface-raised` -> [LocketColorScheme.surfaceRaised] (sheets,
///   dialogs, popovers, tooltips, chart tooltips)
/// - `--surface-inverse` / `--on-surface-inverse` -> inverse surface pair
///   (snack bars, tooltips)
/// - `--text` / `--text-secondary` / `--text-muted` / `--text-disabled`
///   -> [LocketColorScheme.onSurface], [LocketColorScheme.onSurfaceVariant],
///   [LocketColorScheme.textMuted], [LocketColorScheme.textDisabled]
/// - `--border-subtle` / `--border` / `--border-strong`
///   -> [LocketColorScheme.borderSubtle], [LocketColorScheme.outlineVariant],
///   [LocketColorScheme.outline] (control borders carry the 3:1 bar)
/// - `--primary` (+hover/active) / `--on-primary`
///   -> [LocketColorScheme.primary] (+hover/active) / [LocketColorScheme.onPrimary]
/// - `--accent` (+hover/border) / `--accent-container` / `--on-accent`
///   -> [LocketColorScheme.primaryText] and the accent fields below
///   ([LocketColorScheme.accentHover], [LocketColorScheme.accentBorder],
///   [LocketColorScheme.primaryContainer], [LocketColorScheme.onAccent])
/// - `--link`, `--focus-ring` -> [LocketColorScheme.link], [LocketColorScheme.focusRing]
/// - `--selection` -> [LocketColorScheme.selection]
/// - `--state-hover` / `--state-pressed` / `--overlay`
///   -> [LocketColorScheme.stateHover], [LocketColorScheme.statePressed],
///   [LocketColorScheme.overlay]
/// - `--success` / `--warning` / `--danger` / `--info` (+`-container`,
///   `-border`, `--on-*`) -> the [SemanticColors] set below
/// - `--shadow-sm` / `--shadow-md` / `--shadow-lg` -> Material elevations
///   tinted with [LocketColorScheme.shadowTint] (the CSS shadows are
///   rgba(17,17,17,…) in light and pure black in dark)
/// - the `CHARTS` block -> [LocketChartPalette] ([LocketColorScheme.charts])
///
/// The former accent constants were renamed: the light accent is now
/// [LocketColors.accent], the dark accent [LocketColors.accentDark];
/// `paper`, `ink`, `night` and `nightInk` keep their names and now
/// carry the token values above.
///
/// Every text-bearing pair in both schemes was verified against the
/// WCAG 2.1 formula (see `lib/core/design_system/contrast.dart` and the
/// contrast tests) before this file landed.
library;

import 'package:material_ui/material_ui.dart';

/// One semantic (status) colour: [color] for text and icons on the
/// theme surface, [container] for the pale status background, and
/// [onContainer] for text on that background.
///
/// In the token file the status base colour doubles as the text colour
/// on its own container ("Status: text/icon/solid = base | soft
/// background = container"), so [onContainer] equals [color] — the
/// pairing is verified AA in both themes.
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

/// The chart tokens for one theme, translated from the CHARTS block of
/// `design-tokens.css` (R-139, D-154).
///
/// [categorical] is `--chart-1` … `--chart-8` in order: the first 2-4
/// series are the most distinct, and the ramp is tuned against
/// colour-vision-deficiency simulation in the token file. For more
/// than 6 series the CSS file says to use direct labels or patterns —
/// the Dashboard donut uses exactly the first 6. [positive] and
/// [negative] alias the semantic status colours (`--chart-positive` /
/// `--chart-negative`). [sequential] is `--chart-seq-1..7` (low ->
/// high; in dark, "low" is dark and "high" is bright) and [diverging]
/// is `--chart-div-1..7` (blue <-> orange, never red/green, centre at
/// index 3). The rest are chart chrome: grid, axis, label, crosshair,
/// track, the area-fill opacity, and the tooltip surface.
class LocketChartPalette {
  const LocketChartPalette({
    required this.categorical,
    required this.neutral,
    required this.positive,
    required this.negative,
    required this.sequential,
    required this.diverging,
    required this.grid,
    required this.axis,
    required this.label,
    required this.crosshair,
    required this.track,
    required this.areaOpacity,
    required this.tooltipBackground,
    required this.tooltipText,
    required this.tooltipBorder,
  });

  /// `--chart-1` … `--chart-8`: the categorical series ramp, in order.
  final List<Color> categorical;

  /// `--chart-neutral`: "Other", null or baseline series.
  final Color neutral;

  /// `--chart-positive` (aliases the success status colour).
  final Color positive;

  /// `--chart-negative` (aliases the danger status colour).
  final Color negative;

  /// `--chart-seq-1` … `--chart-seq-7` for heatmaps and choropleths.
  final List<Color> sequential;

  /// `--chart-div-1` … `--chart-div-7`; index 3 is the centre.
  final List<Color> diverging;

  /// `--chart-grid`.
  final Color grid;

  /// `--chart-axis`.
  final Color axis;

  /// `--chart-label` (the secondary text colour).
  final Color label;

  /// `--chart-crosshair` (the muted text colour).
  final Color crosshair;

  /// `--chart-track` (progress / gauge background).
  final Color track;

  /// `--chart-area-opacity` (area-chart fill opacity).
  final double areaOpacity;

  /// `--chart-tooltip-bg` (the raised surface).
  final Color tooltipBackground;

  /// `--chart-tooltip-text`.
  final Color tooltipText;

  /// `--chart-tooltip-border`.
  final Color tooltipBorder;
}

/// The full colour set for one theme (light or dark). Surfaces, text
/// and borders follow the owner's token file (R-139, D-154); the
/// primary action is the near-black fill, the ONE accent is blue,
/// and the status colours come from the file's status block.
class LocketColorScheme {
  const LocketColorScheme({
    required this.brightness,
    required this.surface,
    required this.onSurface,
    required this.onSurfaceVariant,
    required this.textMuted,
    required this.textDisabled,
    required this.surfaceContainerLowest,
    required this.surfaceContainerLow,
    required this.surfaceContainer,
    required this.surfaceContainerHigh,
    required this.surfaceContainerHighest,
    required this.surfaceRaised,
    required this.cardSurface,
    required this.borderSubtle,
    required this.outline,
    required this.outlineVariant,
    required this.inverseSurface,
    required this.onInverseSurface,
    required this.primary,
    required this.primaryHover,
    required this.primaryActive,
    required this.onPrimary,
    required this.primaryContainer,
    required this.onPrimaryContainer,
    required this.primaryText,
    required this.accentHover,
    required this.accentBorder,
    required this.onAccent,
    required this.link,
    required this.focusRing,
    required this.selection,
    required this.stateHover,
    required this.statePressed,
    required this.overlay,
    required this.shadowTint,
    required this.heroFill,
    required this.onHero,
    required this.heroChipFill,
    required this.onBrandGradient,
    required this.secondary,
    required this.onSecondary,
    required this.secondaryContainer,
    required this.onSecondaryContainer,
    required this.success,
    required this.successBorder,
    required this.warning,
    required this.warningBorder,
    required this.error,
    required this.errorBorder,
    required this.info,
    required this.infoBorder,
    required this.onError,
    required this.errorContainer,
    required this.onErrorContainer,
    required this.charts,
  });

  final Brightness brightness;

  // Surfaces and text (the neutral token base).
  //
  // [surface] is the PAGE background (`--bg`); [cardSurface] is
  // `--surface`, the colour of cards, panels and tables. The five
  // surface container tones are five DISTINCT steps of the token
  // ramp (D-156), so tonal steps stay visible: lowest is the card
  // surface (`--surface`), low is the page / raised surface
  // (`--bg` / `--surface-raised`), container is the subtle fill
  // (`--surface-variant`: inputs, chips, tabs, row hover, nav bar),
  // high is the chart-grid tone, and highest is `--border` — so the
  // nav indicator and the selected chip stay visible on both the
  // page and the variant fill. Copying `--surface-variant` into
  // four tones collapsed the steps; the ramp below never does.
  final Color surface;
  final Color onSurface;
  final Color onSurfaceVariant;
  final Color textMuted;
  final Color textDisabled;
  final Color surfaceContainerLowest;
  final Color surfaceContainerLow;
  final Color surfaceContainer;
  final Color surfaceContainerHigh;
  final Color surfaceContainerHighest;

  /// `--surface-raised`: modal, popover, dropdown — the surface above
  /// [cardSurface] (sheets, dialogs, pop-up menus, chart tooltips).
  final Color surfaceRaised;

  /// The card surface (`--surface`): cards sit on the plain page
  /// surface in light mode and are lifted by their shadow, not by a
  /// tint; in dark mode a black shadow is invisible, so the card
  /// takes one tonal step above the scaffold instead (R-123, D-144).
  final Color cardSurface;

  /// `--border-subtle`: row dividers and hairlines.
  final Color borderSubtle;

  /// `--border-strong`: control borders (inputs, checkboxes, selects).
  /// The token file pins this pair to at least 3:1 on the surfaces.
  final Color outline;

  /// `--border`: the card and panel border.
  final Color outlineVariant;

  /// `--surface-inverse` (tooltip, toast).
  final Color inverseSurface;

  /// `--on-surface-inverse`.
  final Color onInverseSurface;

  // Interactive: `--primary` is the main-action FILL and nothing
  // else (D-156): the big primary button, filled black in light
  // mode and off-white in dark mode. Active and selected states
  // are NOT the primary fill — they use the accent container
  // ([primaryContainer] with [onPrimaryContainer] text) or the
  // accent itself ([primaryText] for icons, tab indicators, switch
  // and checkbox fills, progress). `--accent` is the ONE accent for
  // links, focus and selection. In the token file the accent works
  // as text in BOTH themes (`--accent` on the page clears 4.5:1
  // light and dark), so [primaryText] — the accent used as text or
  // icon — is the same token as the accent fill's text counterpart
  // [onAccent] implies: accent *text* reads [primaryText], accent
  // *fills* carry [onAccent].
  final Color primary;
  final Color primaryHover;
  final Color primaryActive;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// The accent (`--accent`) used as text or icon on a background.
  /// Light `#2056D6` on the page is 5.77:1; dark `#7AA7FF` on the
  /// near-black page is 8.20:1 — both clear AA, so ONE token serves
  /// both themes (unlike the old two-step accent, D-091).
  final Color primaryText;

  /// `--accent-hover`.
  final Color accentHover;

  /// `--accent-border` (a subtle edge on accent containers, not the
  /// 3:1 control border — that is [outline]).
  final Color accentBorder;

  /// `--on-accent`: text on solid accent fills (switch thumbs,
  /// checkbox checks, the selected date day).
  final Color onAccent;

  /// `--link` (aliases the accent).
  final Color link;

  /// `--focus-ring` (aliases the accent).
  final Color focusRing;

  /// `--selection`: the text-selection highlight, alpha baked in.
  final Color selection;

  /// `--state-hover`: the hover overlay that works on any surface.
  final Color stateHover;

  /// `--state-pressed`.
  final Color statePressed;

  /// `--overlay`: the scrim behind modals.
  final Color overlay;

  /// The CSS shadow colour (`rgba(17,17,17,…)` in light, black in
  /// dark): the tint Material elevations use.
  final Color shadowTint;

  // Hero fill (D-156): the hero is DEEP and neutral, never the
  // bright accent flood. Light floods the near-black `--primary`
  // (`#141414`, the same fill as the big primary button) with white
  // content; dark floods the deep `--surface-variant` step
  // (`#1F1F1D`, one step above the card surface) with off-white
  // content — a quiet surface, not a glowing block. The hero is
  // reserved for the hero surfaces (Dashboard balance, lock screen)
  // and the bank-card fallback face; every other surface stays flat.
  final Color heroFill;

  /// Content colour on [heroFill]: `--on-primary` in light (white
  /// on the near-black fill), `--text` in dark (off-white on the
  /// deep variant step). Both clear 4.5:1 by a wide margin.
  final Color onHero;

  /// The hero count-pill fill: translucent white over the deep hero
  /// in BOTH themes, so [onHero] clears 4.5:1 on the painted
  /// composite in both themes (U-M02 rule). The fill lightens the
  /// dark hero just enough for the pill to read as a pill.
  final Color heroChipFill;

  /// The content colour on the per-bank brand gradient faces
  /// (D-143(1), D-154). The gradients are brand data, not theme data,
  /// so their text colour is pinned too: white in BOTH themes — white
  /// clears 4.5:1 on every gradient's lightest stop
  /// (bank_card_gradients_test.dart). Not [onPrimary]/[onHero]: those
  /// flip with the theme; the brand faces do not.
  final Color onBrandGradient;

  final Color secondary;
  final Color onSecondary;
  final Color secondaryContainer;
  final Color onSecondaryContainer;

  // Semantic status colours (`--success`, `--warning`, `--danger`,
  // `--info` with their containers and borders; text on the container
  // is the base colour, per the token file).
  final SemanticColors success;
  final Color successBorder;
  final SemanticColors warning;
  final Color warningBorder;
  final SemanticColors error;
  final Color errorBorder;
  final SemanticColors info;
  final Color infoBorder;
  final Color onError;
  final Color errorContainer;
  final Color onErrorContainer;

  /// The chart tokens for this theme (R-139, D-154).
  final LocketChartPalette charts;

  /// The light theme's colour set — the `:root / [data-theme="light"]`
  /// block of `design-tokens.css`.
  static const LocketColorScheme light = LocketColorScheme(
    brightness: Brightness.light,
    surface: LocketColors.paper,
    onSurface: LocketColors.ink,
    onSurfaceVariant: Color(0xFF52524E),
    textMuted: Color(0xFF6B6B67),
    textDisabled: Color(0xFFA9A9A4),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF6F6F4),
    surfaceContainer: Color(0xFFF1F1EF),
    surfaceContainerHigh: Color(0xFFECECE8),
    surfaceContainerHighest: Color(0xFFE9E9E6),
    surfaceRaised: Color(0xFFFFFFFF),
    cardSurface: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFFF0F0ED),
    outline: Color(0xFF8B8B86),
    outlineVariant: Color(0xFFE9E9E6),
    inverseSurface: Color(0xFF141414),
    onInverseSurface: Color(0xFFF3F3F0),
    primary: Color(0xFF141414),
    primaryHover: Color(0xFF2E2E2C),
    primaryActive: Color(0xFF444441),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE8EFFD),
    onPrimaryContainer: Color(0xFF2056D6),
    primaryText: Color(0xFF2056D6),
    accentHover: Color(0xFF1A47B3),
    accentBorder: Color(0xFFB7CBF7),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF2056D6),
    focusRing: Color(0xFF2056D6),
    selection: Color(0x2E2056D6),
    stateHover: Color(0x0D111111),
    statePressed: Color(0x17111111),
    overlay: Color(0x730C0C0B),
    shadowTint: Color(0xFF111111),
    heroFill: Color(0xFF141414),
    onHero: Color(0xFFFFFFFF),
    heroChipFill: Color(0x24FFFFFF),
    onBrandGradient: Color(0xFFFFFFFF),
    secondary: Color(0xFF52524E),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFF1F1EF),
    onSecondaryContainer: Color(0xFF111111),
    success: SemanticColors(
      color: Color(0xFF17794F),
      container: Color(0xFFDDF1E7),
      onContainer: Color(0xFF17794F),
    ),
    successBorder: Color(0xFFA8D8C0),
    warning: SemanticColors(
      color: Color(0xFF8F5A00),
      container: Color(0xFFF6EBCB),
      onContainer: Color(0xFF8F5A00),
    ),
    warningBorder: Color(0xFFE4CF8E),
    error: SemanticColors(
      color: Color(0xFFB93A31),
      container: Color(0xFFFBE3E0),
      onContainer: Color(0xFFB93A31),
    ),
    errorBorder: Color(0xFFF0B4AE),
    info: SemanticColors(
      color: Color(0xFF0E6F8E),
      container: Color(0xFFDCF1F8),
      onContainer: Color(0xFF0E6F8E),
    ),
    infoBorder: Color(0xFFA5D5E5),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFBE3E0),
    onErrorContainer: Color(0xFFB93A31),
    charts: LocketChartPalette(
      categorical: [
        Color(0xFF2563EB),
        Color(0xFFDE6A05),
        Color(0xFF0F9D6B),
        Color(0xFFC2379B),
        Color(0xFF4B2E9F),
        Color(0xFF7A5A00),
        Color(0xFF0E8FB0),
        Color(0xFF5B6B7F),
      ],
      neutral: Color(0xFF8E8E89),
      positive: Color(0xFF17794F),
      negative: Color(0xFFB93A31),
      sequential: [
        Color(0xFFEAF1FE),
        Color(0xFFC9DBFB),
        Color(0xFF9FBFF7),
        Color(0xFF709BF0),
        Color(0xFF4577E6),
        Color(0xFF2A58C9),
        Color(0xFF1E3F96),
      ],
      diverging: [
        Color(0xFF1E4FBF),
        Color(0xFF5A86E6),
        Color(0xFFA9C4F5),
        Color(0xFFEEEEEA),
        Color(0xFFF6C79A),
        Color(0xFFEE9244),
        Color(0xFFB9560C),
      ],
      grid: Color(0xFFECECE8),
      axis: Color(0xFFCFCFCA),
      label: Color(0xFF52524E),
      crosshair: Color(0xFF6B6B67),
      track: Color(0xFFE9E9E6),
      areaOpacity: 0.16,
      tooltipBackground: Color(0xFFFFFFFF),
      tooltipText: Color(0xFF111111),
      tooltipBorder: Color(0xFFE9E9E6),
    ),
  );

  /// The dark theme's colour set — the `[data-theme="dark"]` block of
  /// `design-tokens.css`. Near-black base (never pure black), the
  /// lighter accent `#7AA7FF`, and the dark chart ramp.
  static const LocketColorScheme dark = LocketColorScheme(
    brightness: Brightness.dark,
    surface: LocketColors.night,
    onSurface: LocketColors.nightInk,
    onSurfaceVariant: Color(0xFFA8A8A3),
    textMuted: Color(0xFF8A8A85),
    textDisabled: Color(0xFF5C5C58),
    surfaceContainerLowest: Color(0xFF151514),
    surfaceContainerLow: Color(0xFF1B1B19),
    surfaceContainer: Color(0xFF1F1F1D),
    surfaceContainerHigh: Color(0xFF232321),
    surfaceContainerHighest: Color(0xFF2A2A28),
    surfaceRaised: Color(0xFF1B1B19),
    cardSurface: Color(0xFF151514),
    borderSubtle: Color(0xFF1F1F1D),
    outline: Color(0xFF6B6B66),
    outlineVariant: Color(0xFF2A2A28),
    inverseSurface: Color(0xFFF3F3F0),
    onInverseSurface: Color(0xFF111111),
    primary: Color(0xFFF3F3F0),
    primaryHover: Color(0xFFFFFFFF),
    primaryActive: Color(0xFFDCDCD8),
    onPrimary: Color(0xFF111111),
    primaryContainer: Color(0xFF172A52),
    onPrimaryContainer: Color(0xFF7AA7FF),
    primaryText: Color(0xFF7AA7FF),
    accentHover: Color(0xFF9DBDFF),
    accentBorder: Color(0xFF2B4A8C),
    onAccent: Color(0xFF111111),
    link: Color(0xFF7AA7FF),
    focusRing: Color(0xFF7AA7FF),
    selection: Color(0x4D7AA7FF),
    stateHover: Color(0x0FF3F3F0),
    statePressed: Color(0x1AF3F3F0),
    overlay: Color(0xA6000000),
    shadowTint: Color(0xFF000000),
    heroFill: Color(0xFF1F1F1D),
    onHero: Color(0xFFF3F3F0),
    heroChipFill: Color(0x24FFFFFF),
    onBrandGradient: Color(0xFFFFFFFF),
    secondary: Color(0xFFA8A8A3),
    onSecondary: Color(0xFF111111),
    secondaryContainer: Color(0xFF1F1F1D),
    onSecondaryContainer: Color(0xFFF3F3F0),
    success: SemanticColors(
      color: Color(0xFF4CC38A),
      container: Color(0xFF14332A),
      onContainer: Color(0xFF4CC38A),
    ),
    successBorder: Color(0xFF1F5A44),
    warning: SemanticColors(
      color: Color(0xFFE3B04B),
      container: Color(0xFF3A2E12),
      onContainer: Color(0xFFE3B04B),
    ),
    warningBorder: Color(0xFF5E4A1C),
    error: SemanticColors(
      color: Color(0xFFFF7A6E),
      container: Color(0xFF3D1B18),
      onContainer: Color(0xFFFF7A6E),
    ),
    errorBorder: Color(0xFF6B2E29),
    info: SemanticColors(
      color: Color(0xFF5BC0E8),
      container: Color(0xFF10303D),
      onContainer: Color(0xFF5BC0E8),
    ),
    infoBorder: Color(0xFF1D5468),
    onError: Color(0xFF111111),
    errorContainer: Color(0xFF3D1B18),
    onErrorContainer: Color(0xFFFF7A6E),
    charts: LocketChartPalette(
      categorical: [
        Color(0xFF5B8DFF),
        Color(0xFFFF9B4A),
        Color(0xFF3DD598),
        Color(0xFFF276C8),
        Color(0xFFC7B6FF),
        Color(0xFFF2D04F),
        Color(0xFF4CC9E8),
        Color(0xFF8B97A6),
      ],
      neutral: Color(0xFF75756F),
      positive: Color(0xFF4CC38A),
      negative: Color(0xFFFF7A6E),
      sequential: [
        Color(0xFF13213F),
        Color(0xFF1B3468),
        Color(0xFF264F99),
        Color(0xFF3A71D0),
        Color(0xFF5C93EE),
        Color(0xFF8AB4FA),
        Color(0xFFC4D9FD),
      ],
      diverging: [
        Color(0xFF8AB4FA),
        Color(0xFF5C8FE6),
        Color(0xFF2F5FAA),
        Color(0xFF2A2A27),
        Color(0xFF9A5520),
        Color(0xFFE07B2D),
        Color(0xFFFFB070),
      ],
      grid: Color(0xFF232321),
      axis: Color(0xFF3A3A37),
      label: Color(0xFFA8A8A3),
      crosshair: Color(0xFF8A8A85),
      track: Color(0xFF2A2A28),
      areaOpacity: 0.22,
      tooltipBackground: Color(0xFF1B1B19),
      tooltipText: Color(0xFFF3F3F0),
      tooltipBorder: Color(0xFF2A2A28),
    ),
  );
}

/// Raw token constants of the Design System, translated from
/// `design-tokens.css` (R-139, D-154). Only this file carries raw hex
/// values (usage rule 1 of the token file); screens and components
/// read [LocketColorScheme] through [LocketTheme] instead.
class LocketColors {
  /// The light-theme page background (`--bg`, warm paper).
  static const Color paper = Color(0xFFF6F6F4);

  /// The light-theme text (`--text`, near-black ink).
  static const Color ink = Color(0xFF111111);

  /// The ONE accent of the light theme (`--accent`): links, focus,
  /// selection, and the hero flood. White text on it is 6.24:1.
  static const Color accent = Color(0xFF2056D6);

  /// The dark-theme page background (`--bg`, near-black; never pure
  /// black).
  static const Color night = Color(0xFF0C0C0B);

  /// The dark-theme text (`--text`, off-white ink).
  static const Color nightInk = Color(0xFFF3F3F0);

  /// The ONE accent of the dark theme (`--accent`, lighter blue).
  /// Dark-ink text on it is 7.91:1, and it clears AA as text on the
  /// dark page too (8.20:1), so one token serves as fill and text.
  static const Color accentDark = Color(0xFF7AA7FF);

  /// The colour set for a theme brightness.
  static LocketColorScheme scheme(Brightness brightness) {
    return brightness == Brightness.light
        ? LocketColorScheme.light
        : LocketColorScheme.dark;
  }
}
