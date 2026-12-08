/// Colour tokens for the Locket Design System (R-139, D-154, D-159).
///
/// One place owns every colour the app may use. Screens and components
/// read these tokens (through [LocketTheme]) and never hard-code a hex
/// value of their own.
///
/// This file is the DART TRANSLATION of the owner's Ocean Blue palette
/// (supplied 2026-12-08, R-142 Phase B). The owner's
/// `design-tokens.css` (stored at `docs/design-tokens.css`, supplied
/// 2026-12-07) is FROZEN at its D-156 values: per D-159 it remains in
/// the repo as the previous source, superseded for colours by this
/// palette, and no CSS is loaded at runtime — every colour below is
/// a Dart constant, and the two themes map to the two palette blocks:
///
/// - Ocean Blue light -> [LocketColorScheme.light]
/// - Ocean Blue dark  -> [LocketColorScheme.dark]
///
/// The palette is blue and theme-aware: a pale blue page `#F4F8FF`
/// with navy text in light, a deep navy page `#0D1B2E` with pale blue
/// text in dark, a blue primary action fill (`#2563EB` light /
/// `#3B82F6` dark) and the accent as text (`#2563EB` light /
/// `#38BDF8` dark) for links, focus and selection. It replaces the
/// D-156 neutral direction (literal `--primary` black/white
/// main-action fill); where that look and the palette conflict, the
/// palette wins (D-159). All primary text/background pairs meet WCAG
/// AA (4.5:1) and graphical elements (control borders, chart series)
/// meet at least 3:1 — both pinned by the design-system tests, never
/// by eye. The pairs that sit below the bar are pinned as documented
/// D-159 floors, never silently darkened. Meaning is never carried by
/// colour alone (icons, labels and weights accompany every status).
///
/// D-159 (the Ocean Blue direction, from the owner's palette):
/// the literal `--primary` is the main-action fill ONLY — the big
/// primary button is blue in light mode and blue in dark mode, with
/// a white label in light and a deep-navy label in dark (white on
/// the dark primary fails 4.5:1). The accent blue is reserved for
/// icons and active/selected states (links, focus, text selection,
/// selected segments and tabs, switch and checkbox fills, icon
/// tiles); it never floods a surface. The hero is deep navy
/// `#0D1B2E` in BOTH themes, never the bright accent flood: the
/// D-156 deep-hero character, now blue, with white content. The
/// five surface-container tones are five distinct steps of the
/// palette ramp (card surface -> page/raised -> variant -> chart grid
/// -> border), never one flat value, so tonal steps stay visible.
/// The D-156 *application rules* survive — only the *values* change.
///
/// The palette as supplied cannot be used literally for text, so
/// this file carries the mitigations (D-159): the raw light accent
/// `#0EA5E9` is never text or icon (2.77:1) — light text-accent is
/// the primary `#2563EB`; light success text is `#047857` and
/// warning text `#B45309` (raw `#059669` / `#D97706` are graphic/fill
/// only); light danger text is `#B91C1C` (raw `#DC2626` fails on its
/// own container); control borders use the derived border-strong
/// `#64748B` / `#5B7FA6` (raw `--border` is hairline-only); dark
/// primary buttons take navy `#0D1B2E` text and dark `onAccent` is
/// navy `#0D1B2E`; dark text-accent is `#38BDF8`, not `#3B82F6`.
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
/// carry the Ocean Blue values above.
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
/// and borders follow the Ocean Blue palette (R-142 Phase B, D-159);
/// the primary action is the blue fill, the accent is blue as text,
/// and the status colours are the mitigated palette values.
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

  // Surfaces and text (the Ocean Blue base).
  //
  // [surface] is the PAGE background (`--bg`); [cardSurface] is
  // `--surface`, the colour of cards, panels and tables. The five
  // surface container tones are five DISTINCT steps of the palette
  // ramp (D-156, kept by D-159), so tonal steps stay visible: lowest
  // is the card surface (`--surface`), low is the page in light and
  // the `--sidebar` surface in dark (one step BELOW the card, so
  // the rail/bar reads as the sidebar surface), container is the
  // subtle fill (`--surface-2`: inputs, chips, tabs, row hover, nav
  // bar), high is the `--border` tone, and highest is a derived
  // step above it — so the nav indicator and the selected chip stay
  // visible on both the page and the variant fill. Copying
  // `--surface-2` into four tones collapsed the steps; the ramp
  // below never does.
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
  // else (D-156, kept by D-159): the big primary button, filled blue
  // in light mode (`#2563EB`, white label) and blue in dark mode
  // (`#3B82F6`, deep-navy label). Active and selected states are NOT
  // the primary fill — they use the accent container
  // ([primaryContainer] with [onPrimaryContainer] text) or the
  // accent itself ([primaryText] for icons, tab indicators, switch
  // and checkbox fills, progress). `--accent` is the ONE accent for
  // links, focus and selection. In the palette the accent works as
  // text in BOTH themes (`--accent` on the page clears 4.5:1 light
  // and dark), so [primaryText] — the accent used as text or icon —
  // is the same token as the accent fill's text counterpart
  // [onAccent] implies: accent *text* reads [primaryText], accent
  // *fills* carry [onAccent].
  final Color primary;
  final Color primaryHover;
  final Color primaryActive;
  final Color onPrimary;
  final Color primaryContainer;
  final Color onPrimaryContainer;

  /// The accent (`--accent`) used as text or icon on a background.
  /// Light `#2563EB` on the page is 4.85:1; dark `#38BDF8` on the
  /// deep navy page is 8.08:1 — both clear AA, so ONE token serves
  /// both themes (unlike the old two-step accent, D-091). The dark
  /// text-accent is the accent, NOT the primary `#3B82F6` (3.95:1
  /// on the card surface — fails); the light text-accent is the
  /// primary `#2563EB` (the raw light accent `#0EA5E9` is 2.77:1
  /// and is never text).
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

  // Hero fill (D-159): the hero is DEEP NAVY `#0D1B2E` in BOTH
  // themes, never the bright accent flood — the D-156 deep-hero
  // character, now blue. White content sits on it at 17.31:1 in
  // both themes. The hero is reserved for the hero surfaces
  // (Dashboard balance, lock screen) and the bank-card fallback
  // face; every other surface stays flat.
  final Color heroFill;

  /// Content colour on [heroFill]: white in BOTH themes, 17.31:1 on
  /// the deep navy fill.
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

  /// The light theme's colour set — the Ocean Blue light block.
  static const LocketColorScheme light = LocketColorScheme(
    brightness: Brightness.light,
    surface: LocketColors.paper,
    onSurface: LocketColors.ink,
    onSurfaceVariant: Color(0xFF33475F),
    textMuted: Color(0xFF5B718C),
    textDisabled: Color(0xFF8AA0B8),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF4F8FF),
    surfaceContainer: Color(0xFFEAF1FE),
    surfaceContainerHigh: Color(0xFFDCE8FB),
    surfaceContainerHighest: Color(0xFFC9DBF5),
    surfaceRaised: Color(0xFFFFFFFF),
    cardSurface: Color(0xFFFFFFFF),
    borderSubtle: Color(0xFFD9E4F5),
    outline: Color(0xFF64748B),
    outlineVariant: Color(0xFFD9E4F5),
    inverseSurface: Color(0xFF12263F),
    onInverseSurface: Color(0xFFFFFFFF),
    primary: Color(0xFF2563EB),
    primaryHover: Color(0xFF1D4ED8),
    primaryActive: Color(0xFF1E40AF),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFDBEAFE),
    onPrimaryContainer: Color(0xFF1D4ED8),
    primaryText: Color(0xFF2563EB),
    accentHover: Color(0xFF1D4ED8),
    accentBorder: Color(0xFFBFDBFE),
    onAccent: Color(0xFFFFFFFF),
    link: Color(0xFF2563EB),
    focusRing: Color(0xFF2563EB),
    selection: Color(0x2E2563EB),
    stateHover: Color(0x0D12263F),
    statePressed: Color(0x1712263F),
    overlay: Color(0x7312263F),
    shadowTint: Color(0xFF12263F),
    heroFill: Color(0xFF0D1B2E),
    onHero: Color(0xFFFFFFFF),
    heroChipFill: Color(0x24FFFFFF),
    onBrandGradient: Color(0xFFFFFFFF),
    secondary: Color(0xFF33475F),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFEAF1FE),
    onSecondaryContainer: Color(0xFF12263F),
    success: SemanticColors(
      color: Color(0xFF047857),
      container: Color(0xFFD1FAE5),
      onContainer: Color(0xFF047857),
    ),
    successBorder: Color(0xFFA8D8C0),
    warning: SemanticColors(
      color: Color(0xFFB45309),
      container: Color(0xFFFEF3C7),
      onContainer: Color(0xFFB45309),
    ),
    warningBorder: Color(0xFFE4CF8E),
    error: SemanticColors(
      color: Color(0xFFB91C1C),
      container: Color(0xFFFEE2E2),
      onContainer: Color(0xFFB91C1C),
    ),
    errorBorder: Color(0xFFF0B4AE),
    info: SemanticColors(
      color: Color(0xFF0369A1),
      container: Color(0xFFE0F2FE),
      onContainer: Color(0xFF0369A1),
    ),
    infoBorder: Color(0xFFA5D5E5),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFFEE2E2),
    onErrorContainer: Color(0xFFB91C1C),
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
      positive: Color(0xFF047857),
      negative: Color(0xFFB91C1C),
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
      grid: Color(0xFFD9E4F5),
      axis: Color(0xFF6E8CB5),
      label: Color(0xFF33475F),
      crosshair: Color(0xFF5B718C),
      track: Color(0xFFD9E4F5),
      areaOpacity: 0.16,
      tooltipBackground: Color(0xFFFFFFFF),
      tooltipText: Color(0xFF12263F),
      tooltipBorder: Color(0xFFD9E4F5),
    ),
  );

  /// The dark theme's colour set — the Ocean Blue dark block.
  /// Deep navy base (never pure black), the sky accent `#38BDF8`,
  /// and the dark chart ramp.
  static const LocketColorScheme dark = LocketColorScheme(
    brightness: Brightness.dark,
    surface: LocketColors.night,
    onSurface: LocketColors.nightInk,
    onSurfaceVariant: Color(0xFFC3D4E8),
    textMuted: Color(0xFF93A9C4),
    textDisabled: Color(0xFF64748B),
    surfaceContainerLowest: Color(0xFF152A44),
    surfaceContainerLow: Color(0xFF10233B),
    surfaceContainer: Color(0xFF1B3556),
    surfaceContainerHigh: Color(0xFF24405F),
    surfaceContainerHighest: Color(0xFF2E4A6B),
    surfaceRaised: Color(0xFF1B3556),
    cardSurface: Color(0xFF152A44),
    borderSubtle: Color(0xFF24405F),
    outline: Color(0xFF5B7FA6),
    outlineVariant: Color(0xFF24405F),
    inverseSurface: Color(0xFFEAF2FC),
    onInverseSurface: Color(0xFF0D1B2E),
    primary: Color(0xFF3B82F6),
    primaryHover: Color(0xFF60A5FA),
    primaryActive: Color(0xFF93C5FD),
    onPrimary: Color(0xFF0D1B2E),
    primaryContainer: Color(0xFF172A52),
    onPrimaryContainer: Color(0xFF60A5FA),
    primaryText: Color(0xFF38BDF8),
    accentHover: Color(0xFF7DD3FC),
    accentBorder: Color(0xFF1E3A5F),
    onAccent: Color(0xFF0D1B2E),
    link: Color(0xFF38BDF8),
    focusRing: Color(0xFF38BDF8),
    selection: Color(0x4D38BDF8),
    stateHover: Color(0x0FF3F3F0),
    statePressed: Color(0x1AF3F3F0),
    overlay: Color(0xA6000000),
    shadowTint: Color(0xFF000000),
    heroFill: Color(0xFF0D1B2E),
    onHero: Color(0xFFFFFFFF),
    heroChipFill: Color(0x24FFFFFF),
    onBrandGradient: Color(0xFFFFFFFF),
    secondary: Color(0xFF93A9C4),
    onSecondary: Color(0xFF0D1B2E),
    secondaryContainer: Color(0xFF1B3556),
    onSecondaryContainer: Color(0xFFEAF2FC),
    success: SemanticColors(
      color: Color(0xFF34D399),
      container: Color(0xFF064E3B),
      onContainer: Color(0xFF34D399),
    ),
    successBorder: Color(0xFF1F5A44),
    warning: SemanticColors(
      color: Color(0xFFFBBF24),
      container: Color(0xFF451A03),
      onContainer: Color(0xFFFBBF24),
    ),
    warningBorder: Color(0xFF5E4A1C),
    error: SemanticColors(
      color: Color(0xFFF87171),
      container: Color(0xFF450A0A),
      onContainer: Color(0xFFF87171),
    ),
    errorBorder: Color(0xFF6B2E29),
    info: SemanticColors(
      color: Color(0xFF7DD3FC),
      container: Color(0xFF0C2E44),
      onContainer: Color(0xFF7DD3FC),
    ),
    infoBorder: Color(0xFF1D5468),
    onError: Color(0xFF111111),
    errorContainer: Color(0xFF450A0A),
    onErrorContainer: Color(0xFFF87171),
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
      positive: Color(0xFF34D399),
      negative: Color(0xFFF87171),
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
      grid: Color(0xFF24405F),
      axis: Color(0xFF5B7FA6),
      label: Color(0xFF93A9C4),
      crosshair: Color(0xFF93A9C4),
      track: Color(0xFF24405F),
      areaOpacity: 0.22,
      tooltipBackground: Color(0xFF1B3556),
      tooltipText: Color(0xFFEAF2FC),
      tooltipBorder: Color(0xFF24405F),
    ),
  );
}

/// Raw token constants of the Design System, the Ocean Blue palette
/// (R-142 Phase B, D-159). Only this file carries raw hex values;
/// screens and components read [LocketColorScheme] through
/// [LocketTheme] instead.
class LocketColors {
  /// The light-theme page background (`--bg`, pale blue).
  static const Color paper = Color(0xFFF4F8FF);

  /// The light-theme text (`--text`, deep navy ink).
  static const Color ink = Color(0xFF12263F);

  /// The ONE accent of the light theme (`--accent`): links, focus,
  /// selection, and the primary fill. White text on it is 5.17:1.
  static const Color accent = Color(0xFF2563EB);

  /// The dark-theme page background (`--bg`, deep navy; never pure
  /// black).
  static const Color night = Color(0xFF0D1B2E);

  /// The dark-theme text (`--text`, pale blue ink).
  static const Color nightInk = Color(0xFFEAF2FC);

  /// The ONE accent of the dark theme (`--accent`, sky blue).
  /// Deep-navy text on it is 8.08:1, and it clears AA as text on the
  /// dark page too (8.08:1), so one token serves as fill and text.
  static const Color accentDark = Color(0xFF38BDF8);

  /// The colour set for a theme brightness.
  static LocketColorScheme scheme(Brightness brightness) {
    return brightness == Brightness.light
        ? LocketColorScheme.light
        : LocketColorScheme.dark;
  }
}
