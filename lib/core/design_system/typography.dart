/// Typography scale for the Locket Design System (R-093, R-040 to
/// R-047).
///
/// Vazirmatn is the ONLY font family, bundled locally, weights 100-900.
/// No screen defines its own font size, weight or line height.
///
/// BOLD direction (D-091): big heavy numerals and a strong hierarchy
/// — the balance is first and largest, in w800, and titles are heavy
/// (w700) instead of the quiet-luxury light display weights the
/// Ledgerly scale used (nothing heavier than w600, display numerals
/// w300). Tracking stays tight on large text and generous on body
/// text; no letter-spacing on Persian text (it breaks Arabic-script
/// letter joining — see [overlineLabel]).
///
/// Role names are kept from the previous Typography System where
/// sensible — pageTitle, sectionTitle, cardTitle,
/// balanceHero/Large/Medium/Small/Compact, caption, overlineLabel,
/// numberText, signedAmount — so call sites keep working; new roles
/// ([displayNumeral], [sectionLabel]) are added only where the
/// system needs them.
library;

import 'package:material_ui/material_ui.dart';

class LocketTypography {
  static const String fontFamily = 'Vazirmatn';

  /// Tabular figures for grouped financial values, so amounts stay
  /// visually stable while they change.
  static const List<FontFeature> _numberFeatures = [
    FontFeature.tabularFigures(),
  ];

  // Material 3 type scale slots, all in Vazirmatn, bold treatment:
  // heavy display weights, heavy titles, tight tracking.

  static const TextStyle displaySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 36,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.15,
  );
  static const TextStyle headlineMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.25,
    height: 1.2,
  );
  static const TextStyle headlineSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.25,
  );
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );
  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
    height: 1.45,
  );
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );
  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    height: 1.35,
  );

  // Semantic styles: what each piece of text is, not just its size.
  // Names match the previous Typography System (R-043).

  /// Page titles, for example "Dashboard" at the top of a page.
  static const TextStyle pageTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.25,
    height: 1.2,
  );

  /// Section titles inside a page, for example "Shortcuts" or "Charts".
  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  /// Titles of cards, for example a bank or a service name.
  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  /// The hero balance on the Dashboard header: the largest financial
  /// figure in the app. Heavy on purpose: in the bold direction the
  /// number itself is the billboard. R-146: 56 px (was 48 px) — the
  /// owner asked for a bigger hero figure, and the token is hero-only
  /// (only the two Dashboard hero call sites use it), so the token
  /// itself carries the size instead of a call-site override.
  static const TextStyle balanceHero = TextStyle(
    fontFamily: fontFamily,
    fontSize: 56,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.2,
    fontFeatures: _numberFeatures,
  );

  /// The main balance on a bank card: large and heavy, easy to read
  /// at a glance.
  static const TextStyle balanceLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 36,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.25,
    height: 1.25,
    fontFeatures: _numberFeatures,
  );

  /// A secondary balance, for example the balance in the history header.
  static const TextStyle balanceMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.3,
    fontFeatures: _numberFeatures,
  );

  /// The value of a dashboard summary card: smaller than a main
  /// balance so two cards fit side by side on a phone.
  static const TextStyle balanceSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.3,
    fontFeatures: _numberFeatures,
  );

  /// The most compact balance, for example the balance in the history
  /// header, where it shares a row with the account identity.
  static const TextStyle balanceCompact = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.35,
    fontFeatures: _numberFeatures,
  );

  /// Small supporting text under a label or value.
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  /// Small label above a value, for example "Total Balance".
  /// Editorial overline: spaced capitals-style tracking, never
  /// all-caps text (the caller keeps the words as written).
  static const TextStyle overlineLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    // No letter-spacing (U-S7): spacing inserts gaps between
    // Arabic-script characters and breaks Persian letter joining.
    height: 1.35,
  );

  /// Grouped numbers such as card and account numbers.
  static const TextStyle numberText = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    height: 1.4,
    fontFeatures: _numberFeatures,
  );

  /// Signed document amounts in the history rows.
  static const TextStyle signedAmount = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w700,
    height: 1.35,
    fontFeatures: _numberFeatures,
  );

  /// A large display numeral, for example a balance shown on its own
  /// outside the Dashboard hero. Same heavy treatment as
  /// [balanceHero]: the size and the weight carry the hierarchy.
  static const TextStyle displayNumeral = TextStyle(
    fontFamily: fontFamily,
    fontSize: 48,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.2,
    fontFeatures: _numberFeatures,
  );

  /// Avatar initials in a 44 px circle (R-086 F-09): the same
  /// metrics as [titleMedium], named so the three avatar sites
  /// share one role instead of re-stating the weight each time.
  static const TextStyle avatarInitial = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    height: 1.35,
  );

  /// Avatar initials in a 52 px circle (R-086 F-09): the same
  /// metrics as [titleLarge], named for the same reason.
  static const TextStyle avatarInitialLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    height: 1.3,
  );

  /// A small tracked section label, for example "Shortcuts" above a
  /// list. Uppercase-style tracking, never all-caps text (the caller
  /// keeps the words as written); used where a section needs a quiet
  /// label rather than a bold title.
  static const TextStyle sectionLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    // No letter-spacing, see overlineLabel (U-S7).
    height: 1.35,
  );

  /// Chart axis and bar value labels, for example the y-axis numbers
  /// on the spending report. 10 px w600 in the app font: text painted
  /// inside a CustomPainter does not scale with the OS text scale,
  /// and 10 px stays legible and never overflows the band it was
  /// measured for (D-157 M-1) — do not "fix" the size.
  static const TextStyle chartLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 10,
    fontWeight: FontWeight.w600,
  );

  /// The Material 3 text theme built from the scale above, for
  /// [LocketTheme]. Every slot carries [onSurface] (R-086 F-01):
  /// a [Text] whose style has no colour inherits the ambient
  /// [DefaultTextStyle], which the theme builds from
  /// `bodyMedium` here, so every bare DS-styled text renders in
  /// the theme ink instead of the Material default black87 /
  /// white70. Call sites that need a different role colour keep
  /// their explicit `copyWith(color: ...)`.
  static TextTheme textThemeFor(Color onSurface) => TextTheme(
    displaySmall: displaySmall.copyWith(color: onSurface),
    headlineMedium: headlineMedium.copyWith(color: onSurface),
    headlineSmall: headlineSmall.copyWith(color: onSurface),
    titleLarge: titleLarge.copyWith(color: onSurface),
    titleMedium: titleMedium.copyWith(color: onSurface),
    titleSmall: titleSmall.copyWith(color: onSurface),
    bodyLarge: bodyLarge.copyWith(color: onSurface),
    bodyMedium: bodyMedium.copyWith(color: onSurface),
    bodySmall: bodySmall.copyWith(color: onSurface),
    labelLarge: labelLarge.copyWith(color: onSurface),
    labelMedium: labelMedium.copyWith(color: onSurface),
    labelSmall: labelSmall.copyWith(color: onSurface),
  );

  /// The Material 3 text theme built from the scale above, for
  /// [LocketTheme].
  static const TextTheme textTheme = TextTheme(
    displaySmall: displaySmall,
    headlineMedium: headlineMedium,
    headlineSmall: headlineSmall,
    titleLarge: titleLarge,
    titleMedium: titleMedium,
    titleSmall: titleSmall,
    bodyLarge: bodyLarge,
    bodyMedium: bodyMedium,
    bodySmall: bodySmall,
    labelLarge: labelLarge,
    labelMedium: labelMedium,
    labelSmall: labelSmall,
  );
}
