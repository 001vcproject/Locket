// Locket design tokens. Light theme only.
//
// STATUS: written against Flutter >= 3.47 with the standalone material_ui
// package. NOT compiled or analyzed: run `dart analyze` first.
//
// pubspec.yaml (bundle the font files; do not fetch at runtime):
//   dependencies:
//     material_ui: ^1.14.0
//   flutter:
//     fonts:
//       - family: Vazirmatn
//         fonts:
//           - { asset: assets/fonts/Vazirmatn-Regular.ttf, weight: 400 }
//           - { asset: assets/fonts/Vazirmatn-Medium.ttf,  weight: 500 }
//           - { asset: assets/fonts/Vazirmatn-Bold.ttf,    weight: 700 }
//       - family: JetBrainsMono            # secrets only
//         fonts:
//           - { asset: assets/fonts/JetBrainsMono-Regular.ttf, weight: 400 }
//       - family: PhosphorRegular          # Phosphor.ttf
//         fonts: [ { asset: assets/fonts/Phosphor.ttf } ]
//       - family: PhosphorFill             # Phosphor-Fill.ttf
//         fonts: [ { asset: assets/fonts/Phosphor-Fill.ttf } ]

import 'dart:ui' show ImageFilter;

import 'package:flutter/physics.dart';
import 'package:material_ui/material_ui.dart';

// ---------------------------------------------------------------------------
// Color
// ---------------------------------------------------------------------------

/// Semantic colors. A dark theme later = one more const instance.
@immutable
class LocketColors extends ThemeExtension<LocketColors> {
  const LocketColors({
    required this.bgCanvas,
    required this.bgSurface,
    required this.bgSunken,
    required this.bgScrim,
    required this.textPrimary,
    required this.textSecondary,
    required this.textTertiary,
    required this.textDisabled,
    required this.textOnAccent,
    required this.accent,
    required this.accentPressed,
    required this.accentStrong,
    required this.accentSoft,
    required this.positive,
    required this.positiveSoft,
    required this.danger,
    required this.dangerStrong,
    required this.dangerSoft,
    required this.warning,
    required this.warningSoft,
    required this.separator,
    required this.borderControl,
    required this.focusRing,
    required this.hoverOverlay,
    required this.pressOverlay,
    required this.glassTint,
    required this.glassEdge,
    required this.glassHighlight,
    required this.shadow,
  });

  final Color bgCanvas, bgSurface, bgSunken, bgScrim;
  final Color textPrimary, textSecondary, textTertiary, textDisabled, textOnAccent;
  final Color accent, accentPressed, accentStrong, accentSoft;
  final Color positive, positiveSoft;
  final Color danger, dangerStrong, dangerSoft;
  final Color warning, warningSoft;
  final Color separator, borderControl, focusRing, hoverOverlay, pressOverlay;
  final Color glassTint, glassEdge, glassHighlight, shadow;

  static const light = LocketColors(
    bgCanvas: Color(0xFFF4F5F7),
    bgSurface: Color(0xFFFFFFFF),
    bgSunken: Color(0xFFECEEF2),
    bgScrim: Color(0x520B1526), // 32%
    textPrimary: Color(0xFF14161A),
    textSecondary: Color(0xFF474D57),
    textTertiary: Color(0xFF5F6672),
    textDisabled: Color(0xFF9AA0AB),
    textOnAccent: Color(0xFFFFFFFF),
    accent: Color(0xFF1F5FD6),
    accentPressed: Color(0xFF184BAA),
    accentStrong: Color(0xFF0E3A91),
    accentSoft: Color(0xFFE8EFFD),
    positive: Color(0xFF0C6B41),
    positiveSoft: Color(0xFFE3F4EC),
    danger: Color(0xFFB3261E),
    dangerStrong: Color(0xFF8C1D18),
    dangerSoft: Color(0xFFFCEBEA),
    warning: Color(0xFF855000),
    warningSoft: Color(0xFFFFF2D9),
    separator: Color(0xFFE3E5EA),
    borderControl: Color(0xFF7A818E),
    focusRing: Color(0xFF1F5FD6),
    hoverOverlay: Color(0x0A14161A), // 4%
    pressOverlay: Color(0x1414161A), // 8%
    glassTint: Color(0xFFFFFFFF), // alpha comes from GlassSpec
    glassEdge: Color(0xFF14161A), // alpha comes from GlassSpec
    glassHighlight: Color(0xFFFFFFFF),
    shadow: Color(0xFF0B1526),
  );

  @override
  LocketColors copyWith() => this; // Tokens are not overridden per widget.

  @override
  LocketColors lerp(covariant LocketColors? other, double t) {
    if (other == null) return this;
    Color m(Color a, Color b) => Color.lerp(a, b, t)!;
    return LocketColors(
      bgCanvas: m(bgCanvas, other.bgCanvas),
      bgSurface: m(bgSurface, other.bgSurface),
      bgSunken: m(bgSunken, other.bgSunken),
      bgScrim: m(bgScrim, other.bgScrim),
      textPrimary: m(textPrimary, other.textPrimary),
      textSecondary: m(textSecondary, other.textSecondary),
      textTertiary: m(textTertiary, other.textTertiary),
      textDisabled: m(textDisabled, other.textDisabled),
      textOnAccent: m(textOnAccent, other.textOnAccent),
      accent: m(accent, other.accent),
      accentPressed: m(accentPressed, other.accentPressed),
      accentStrong: m(accentStrong, other.accentStrong),
      accentSoft: m(accentSoft, other.accentSoft),
      positive: m(positive, other.positive),
      positiveSoft: m(positiveSoft, other.positiveSoft),
      danger: m(danger, other.danger),
      dangerStrong: m(dangerStrong, other.dangerStrong),
      dangerSoft: m(dangerSoft, other.dangerSoft),
      warning: m(warning, other.warning),
      warningSoft: m(warningSoft, other.warningSoft),
      separator: m(separator, other.separator),
      borderControl: m(borderControl, other.borderControl),
      focusRing: m(focusRing, other.focusRing),
      hoverOverlay: m(hoverOverlay, other.hoverOverlay),
      pressOverlay: m(pressOverlay, other.pressOverlay),
      glassTint: m(glassTint, other.glassTint),
      glassEdge: m(glassEdge, other.glassEdge),
      glassHighlight: m(glassHighlight, other.glassHighlight),
      shadow: m(shadow, other.shadow),
    );
  }
}

// ---------------------------------------------------------------------------
// Space, size, radius, elevation
// ---------------------------------------------------------------------------

abstract final class LocketSpace {
  static const double x1 = 4, x2 = 8, x3 = 12, x4 = 16, x5 = 20;
  static const double x6 = 24, x8 = 32, x10 = 40, x12 = 48, x16 = 64;
}

abstract final class LocketSize {
  static const double touchMin = 48;
  static const double icon = 24, iconSmall = 20, iconLarge = 32;
  static const double appBar = 56;
  static const double tabBar = 64, tabBarInset = 12;
  static const double rowMin = 64, buttonHeight = 52, fieldHeight = 56;
  static const double chipVisual = 36;
  static const double pinKey = 72, pinDot = 14;
  static const double ringSmall = 32, ringLarge = 56, ringStroke = 3;
  static const double sidebarWidth = 264, railWidth = 80;
  static const double listPaneMin = 360, listPaneMax = 440, contentMax = 720;
}

abstract final class LocketRadius {
  static const double xs = 8; // tags, skeletons
  static const double sm = 12; // fields, small buttons
  static const double md = 16; // buttons, banners, toasts
  static const double lg = 22; // cards, grouped lists
  static const double xl = 28; // dialogs
  static const double sheet = 36; // sheet top corners
  static const double full = 999; // capsule
}

/// Drop shadows for opaque surfaces (e0 = none).
abstract final class LocketElevation {
  static const e0 = <BoxShadow>[];
  static const e1 = <BoxShadow>[
    BoxShadow(color: Color(0x0A0B1526), offset: Offset(0, 1), blurRadius: 2),
  ];
  static const e2 = <BoxShadow>[
    BoxShadow(color: Color(0x0F0B1526), offset: Offset(0, 4), blurRadius: 12),
  ];
  static const e3 = <BoxShadow>[
    BoxShadow(color: Color(0x1A0B1526), offset: Offset(0, 8), blurRadius: 24),
  ];
  static const e4 = <BoxShadow>[
    BoxShadow(color: Color(0x290B1526), offset: Offset(0, 16), blurRadius: 48),
  ];
}

// ---------------------------------------------------------------------------
// Typography
// ---------------------------------------------------------------------------

/// Sizes are logical px before user text scaling. Letter spacing is always 0:
/// tracking breaks Persian letter joining.
abstract final class LocketType {
  static const family = 'Vazirmatn';
  static const secretFamily = 'JetBrainsMono';
  static const _tabular = <FontFeature>[FontFeature.tabularFigures()];

  static TextStyle _s(double size, FontWeight w, double h,
          [List<FontFeature>? f]) =>
      TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: w,
        height: h,
        letterSpacing: 0,
        fontFeatures: f,
        leadingDistribution: TextLeadingDistribution.even,
      );

  static final display = _s(32, FontWeight.w700, 1.45, _tabular);
  static final titleLarge = _s(24, FontWeight.w700, 1.50);
  static final title = _s(18, FontWeight.w700, 1.55);
  static final bodyLarge = _s(16, FontWeight.w400, 1.75);
  static final body = _s(15, FontWeight.w400, 1.70);
  static final label = _s(14, FontWeight.w500, 1.60);
  static final button = _s(16, FontWeight.w500, 1.55);
  static final caption = _s(12, FontWeight.w400, 1.65);
  static final tabLabel = _s(12, FontWeight.w500, 1.55);
  static final amount = _s(16, FontWeight.w700, 1.55, _tabular);
  static final amountHero = display;
  static final totp = _s(28, FontWeight.w500, 1.50, _tabular);
  static final pinDigit = _s(28, FontWeight.w400, 1.50, _tabular);

  /// Passwords and tokens. Always render with TextDirection.ltr.
  static const secret = TextStyle(
    fontFamily: secretFamily,
    fontFamilyFallback: <String>[family],
    fontSize: 16,
    height: 1.6,
    letterSpacing: 0,
  );

  static TextTheme textTheme(LocketColors c) {
    TextStyle p(TextStyle s) => s.copyWith(color: c.textPrimary);
    return TextTheme(
      displayLarge: p(display),
      displayMedium: p(display),
      displaySmall: p(display),
      headlineLarge: p(titleLarge),
      headlineMedium: p(titleLarge),
      headlineSmall: p(titleLarge),
      titleLarge: p(title),
      titleMedium: p(button),
      titleSmall: p(label),
      bodyLarge: p(bodyLarge),
      bodyMedium: p(body),
      bodySmall: caption.copyWith(color: c.textSecondary),
      labelLarge: p(button),
      labelMedium: p(label),
      labelSmall: p(tabLabel),
    );
  }
}

// ---------------------------------------------------------------------------
// Glass
// ---------------------------------------------------------------------------

enum GlassTier { full, reduced, solid }

@immutable
class GlassSpec {
  const GlassSpec({
    required this.sigma,
    required this.tintAlpha,
    required this.saturation,
    required this.edgeAlpha,
    required this.highlightTop,
    required this.highlightMid,
    required this.highlightBottom,
    required this.shadowAlpha,
    required this.shadowY,
    required this.shadowBlur,
  });

  final double sigma; // ImageFilter.blur sigmaX = sigmaY
  final double tintAlpha; // white fill
  final double saturation; // 1 = unchanged
  final double edgeAlpha; // 1 dp outer hairline
  final double highlightTop, highlightMid, highlightBottom; // 1 dp inner rim
  final double shadowAlpha, shadowY, shadowBlur;

  static const subtle = GlassSpec(
    sigma: 12, tintAlpha: 0.72, saturation: 1.4, edgeAlpha: 0.06,
    highlightTop: 0.70, highlightMid: 0.10, highlightBottom: 0.35,
    shadowAlpha: 0.06, shadowY: 4, shadowBlur: 12,
  );
  static const regular = GlassSpec(
    sigma: 20, tintAlpha: 0.80, saturation: 1.6, edgeAlpha: 0.08,
    highlightTop: 0.90, highlightMid: 0.15, highlightBottom: 0.45,
    shadowAlpha: 0.10, shadowY: 8, shadowBlur: 24,
  );
  static const prominent = GlassSpec(
    sigma: 28, tintAlpha: 0.92, saturation: 1.2, edgeAlpha: 0.10,
    highlightTop: 1.00, highlightMid: 0.20, highlightBottom: 0.50,
    shadowAlpha: 0.16, shadowY: 16, shadowBlur: 48,
  );

  static const double reducedSigma = 12;
  static const double reducedTintFloor = 0.90;
  static const double solidTint = 0.97;

  double tintFor(GlassTier tier) => switch (tier) {
        GlassTier.full => tintAlpha,
        GlassTier.reduced =>
          tintAlpha < reducedTintFloor ? reducedTintFloor : tintAlpha,
        GlassTier.solid => solidTint,
      };

  /// Null means: do not insert a BackdropFilter at all.
  ImageFilter? filterFor(GlassTier tier) {
    if (tier == GlassTier.solid) return null;
    final s = tier == GlassTier.reduced ? reducedSigma : sigma;
    final blur =
        ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: TileMode.mirror);
    if (tier == GlassTier.reduced) return blur;
    return ImageFilter.compose(
      outer: ColorFilter.matrix(_saturationMatrix(saturation)),
      inner: blur,
    );
  }

  static List<double> _saturationMatrix(double s) {
    const r = 0.2126, g = 0.7152, b = 0.0722;
    final i = 1 - s;
    return <double>[
      i * r + s, i * g, i * b, 0, 0, //
      i * r, i * g + s, i * b, 0, 0, //
      i * r, i * g, i * b + s, 0, 0, //
      0, 0, 0, 1, 0, //
    ];
  }
}

// ---------------------------------------------------------------------------
// Motion
// ---------------------------------------------------------------------------

abstract final class LocketSprings {
  static const press = SpringDescription(mass: 1, stiffness: 600, damping: 40);
  static const selection =
      SpringDescription(mass: 1, stiffness: 420, damping: 34);
  static const page = SpringDescription(mass: 1, stiffness: 340, damping: 36);
  static const sheet = SpringDescription(mass: 1, stiffness: 380, damping: 36);
  static const pop = SpringDescription(mass: 1, stiffness: 500, damping: 34);
  static const list = SpringDescription(mass: 1, stiffness: 300, damping: 34);
  static const number = SpringDescription(mass: 1, stiffness: 200, damping: 28);
}

abstract final class LocketDurations {
  static const fadeFast = Duration(milliseconds: 120); // also reduced motion
  static const fade = Duration(milliseconds: 200);
  static const page = Duration(milliseconds: 380); // LocketSprings.page settle
  static const pageReverse = Duration(milliseconds: 320);
  static const toast = Duration(seconds: 4);
  static const toastWithAction = Duration(seconds: 8);
  static const secretReveal = Duration(seconds: 20);
  static const clipboardClear = Duration(seconds: 30);
  static const listStagger = Duration(milliseconds: 30);
  static const digitStagger = Duration(milliseconds: 20);
}

abstract final class LocketMotion {
  static const fadeCurve = Curves.easeOutCubic;
  static const exitCurve = Curves.easeInCubic;
  static const pressScale = 0.97;
  static const pressScaleSmall = 0.94; // icon buttons, chips, PIN keys
  static const pressSigma = 0.6; // self-blur on pressed glass buttons only
  static const rubberBand = 0.55; // drag beyond a limit
  static const maxStaggeredItems = 8;

  static bool reduced(BuildContext context, {bool userSetting = false}) =>
      userSetting ||
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  /// iOS-style resistance for over-drag. [d] = view height or width.
  static double rubberBandOffset(double x, double d) =>
      (x * d * rubberBand) / (d + rubberBand * x.abs());
}

/// A spring sampled as a Curve, for APIs that only accept curves (routes).
/// Do not use on opacity: springs can exceed 1.
class SpringCurve extends Curve {
  SpringCurve(SpringDescription spring, Duration duration)
      : _sim = SpringSimulation(spring, 0, 1, 0),
        _seconds = duration.inMicroseconds / 1e6;

  final SpringSimulation _sim;
  final double _seconds;

  @override
  double transformInternal(double t) => _sim.x(t * _seconds);
}

class LocketPageTransitionsBuilder extends PageTransitionsBuilder {
  const LocketPageTransitionsBuilder();

  @override
  Duration get transitionDuration => LocketDurations.page;

  @override
  Duration get reverseTransitionDuration => LocketDurations.pageReverse;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (LocketMotion.reduced(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    final curve = SpringCurve(LocketSprings.page, LocketDurations.page);
    final dir = Directionality.of(context);
    // Logical offsets: +x = toward the end side. SlideTransition mirrors them.
    final enter = Tween(begin: const Offset(1, 0), end: Offset.zero)
        .chain(CurveTween(curve: curve));
    final cover = Tween(begin: Offset.zero, end: const Offset(-0.25, 0))
        .chain(CurveTween(curve: curve));
    return SlideTransition(
      position: secondaryAnimation.drive(cover),
      textDirection: dir,
      child: SlideTransition(
        position: animation.drive(enter),
        textDirection: dir,
        child: child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Icons (Phosphor, MIT). Declared here because phosphor_flutter subclasses
// IconData, which is final since Flutter 3.44.
// matchTextDirection is true ONLY for directional glyphs; they are picked as
// left-to-right drawings and Flutter mirrors them in RTL.
// ---------------------------------------------------------------------------

abstract final class LocketIcons {
  static const _f = 'PhosphorRegular';
  static const _ff = 'PhosphorFill';

  // Mirrored in RTL
  static const back = IconData(0xe058, fontFamily: _f, matchTextDirection: true);
  static const disclosure =
      IconData(0xe13a, fontFamily: _f, matchTextDirection: true);
  static const send = IconData(0xe396, fontFamily: _f, matchTextDirection: true);
  static const signOut =
      IconData(0xe42a, fontFamily: _f, matchTextDirection: true);
  static const checklist =
      IconData(0xeadc, fontFamily: _f, matchTextDirection: true);
  static const backspace =
      IconData(0xe0ae, fontFamily: _f, matchTextDirection: true);

  // Never mirrored
  static const home = IconData(0xe2c2, fontFamily: _f);
  static const homeFill = IconData(0xe2c2, fontFamily: _ff);
  static const accounts = IconData(0xe68a, fontFamily: _f);
  static const accountsFill = IconData(0xe68a, fontFamily: _ff);
  static const notebook = IconData(0xe34e, fontFamily: _f);
  static const notebookFill = IconData(0xe34e, fontFamily: _ff);
  static const vault = IconData(0xe2fe, fontFamily: _f);
  static const vaultFill = IconData(0xe2fe, fontFamily: _ff);
  static const settings = IconData(0xe270, fontFamily: _f);
  static const search = IconData(0xe30c, fontFamily: _f);
  static const add = IconData(0xe3d4, fontFamily: _f);
  static const close = IconData(0xe4f6, fontFamily: _f);
  static const check = IconData(0xe182, fontFamily: _f);
  static const checkCircle = IconData(0xe184, fontFamily: _f);
  static const circle = IconData(0xe18a, fontFamily: _f);
  static const copy = IconData(0xe1ca, fontFamily: _f);
  static const reveal = IconData(0xe220, fontFamily: _f);
  static const hide = IconData(0xe224, fontFamily: _f);
  static const fingerprint = IconData(0xe23e, fontFamily: _f);
  static const warning = IconData(0xe4e0, fontFamily: _f);
  static const error = IconData(0xe4e2, fontFamily: _f);
  static const info = IconData(0xe2ce, fontFamily: _f);
  static const delete = IconData(0xe4a6, fontFamily: _f);
  static const edit = IconData(0xe3b4, fontFamily: _f);
  static const expand = IconData(0xe136, fontFamily: _f);
  static const bank = IconData(0xe0b4, fontFamily: _f);
  static const card = IconData(0xe1d2, fontFamily: _f);
  static const calendar = IconData(0xe10a, fontFamily: _f);
  static const reminder = IconData(0xe0ce, fontFamily: _f);
  static const tag = IconData(0xe478, fontFamily: _f);
  static const filter = IconData(0xe266, fontFamily: _f);
  static const more = IconData(0xe208, fontFamily: _f);
  static const password = IconData(0xe752, fontFamily: _f);
  static const token = IconData(0xe2d6, fontFamily: _f);
  static const totp = IconData(0xed2c, fontFamily: _f);
  static const note = IconData(0xe348, fontFamily: _f);
  static const report = IconData(0xe150, fontFamily: _f);
  static const pin = IconData(0xe3e2, fontFamily: _f);
  static const sync = IconData(0xe094, fontFamily: _f);
  static const moneyOut = IconData(0xe092, fontFamily: _f); // up-right arrow
  static const moneyIn = IconData(0xe040, fontFamily: _f); // down-left arrow
}

// ---------------------------------------------------------------------------
// Theme
// ---------------------------------------------------------------------------

ThemeData buildLocketTheme() {
  const c = LocketColors.light;
  final text = LocketType.textTheme(c);

  RoundedSuperellipseBorder shape(double r) => RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(r));

  OutlineInputBorder field(Color color, double width) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(LocketRadius.sm),
        borderSide: BorderSide(color: color, width: width),
      );

  const transitions = LocketPageTransitionsBuilder();

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: LocketType.family,
    textTheme: text,
    extensions: const <ThemeExtension<dynamic>>[c],
    colorScheme: ColorScheme.light(
      primary: c.accent,
      onPrimary: c.textOnAccent,
      secondary: c.accentStrong,
      onSecondary: c.textOnAccent,
      error: c.danger,
      onError: c.textOnAccent,
      surface: c.bgSurface,
      onSurface: c.textPrimary,
      onSurfaceVariant: c.textSecondary,
      outline: c.borderControl,
      outlineVariant: c.separator,
    ),
    scaffoldBackgroundColor: c.bgCanvas,
    splashFactory: NoSplash.splashFactory, // press = scale + overlay
    highlightColor: Colors.transparent,
    hoverColor: c.hoverOverlay,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    dividerTheme: DividerThemeData(color: c.separator, thickness: 1, space: 1),
    iconTheme: IconThemeData(color: c.textPrimary, size: LocketSize.icon),
    appBarTheme: AppBarThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: LocketSize.appBar,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: c.bgSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: shape(LocketRadius.lg),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.transparent, // GlassSurface paints it
      elevation: 0,
      shape: shape(LocketRadius.xl),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      elevation: 0,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(LocketSize.touchMin, LocketSize.buttonHeight),
        textStyle: LocketType.button,
        shape: shape(LocketRadius.md),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(LocketSize.touchMin, LocketSize.touchMin),
        textStyle: LocketType.button,
        shape: shape(LocketRadius.sm),
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: c.bgSurface,
      contentPadding: const EdgeInsetsDirectional.symmetric(
        horizontal: LocketSpace.x4,
        vertical: LocketSpace.x3,
      ),
      labelStyle: LocketType.body.copyWith(color: c.textSecondary),
      errorStyle: LocketType.caption.copyWith(color: c.danger),
      errorMaxLines: 3,
      enabledBorder: field(c.borderControl, 1),
      focusedBorder: field(c.focusRing, 2),
      errorBorder: field(c.danger, 1),
      focusedErrorBorder: field(c.danger, 2),
      disabledBorder: field(c.separator, 1),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: transitions,
        TargetPlatform.windows: transitions,
      },
    ),
  );
}
