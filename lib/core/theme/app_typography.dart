import 'package:material_ui/material_ui.dart';

/// All text styles used in the app. Vazirmatn is the only font family
/// (R-040, R-044). No screen defines its own font size or weight: page
/// titles, section titles, body text, captions and numbers all come from
/// here (R-043, R-047).
///
/// Number styles use tabular figures where the font supports them, so
/// financial values stay visually stable while they change (R-052).
class AppTypography {
  static const String fontFamily = 'Vazirmatn';

  /// Tabular figures for grouped financial values.
  static const List<FontFeature> _numberFeatures = [
    FontFeature.tabularFigures(),
  ];

  // Material 3 type scale slots, all in Vazirmatn.
  static const TextStyle displayLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 57,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle displayMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 45,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle displaySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 36,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle headlineMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle headlineSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 24,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle titleLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle titleMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle titleSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );
  static const TextStyle bodyLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle bodyMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle bodySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
  );
  static const TextStyle labelLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle labelMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w500,
  );

  // Semantic styles: what each piece of text is, not just its size.

  /// Page titles, for example "Dashboard" at the top of a page.
  static const TextStyle pageTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 28,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );

  /// Section titles inside a page, for example "Shortcuts" or "Charts".
  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
    fontWeight: FontWeight.w600,
  );

  /// Titles of cards, for example a bank or a service name.
  static const TextStyle cardTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );

  /// The hero balance on the Dashboard header: the largest financial
  /// figure in the app.
  static const TextStyle balanceHero = TextStyle(
    fontFamily: fontFamily,
    fontSize: 40,
    fontWeight: FontWeight.w700,
    height: 1.25,
    fontFeatures: _numberFeatures,
  );

  /// The main balance on a bank card: large, bold, easy to read.
  static const TextStyle balanceLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    fontWeight: FontWeight.w700,
    fontFeatures: _numberFeatures,
  );

  /// A secondary balance, for example the balance in the history header.
  static const TextStyle balanceMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
    fontWeight: FontWeight.w700,
    fontFeatures: _numberFeatures,
  );

  /// The value of a dashboard summary card: smaller than a main
  /// balance so two cards fit side by side on a phone.
  static const TextStyle balanceSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 20,
    fontWeight: FontWeight.w700,
    fontFeatures: _numberFeatures,
  );

  /// The most compact balance, for example the balance in the history
  /// header, where it shares a row with the account identity.
  static const TextStyle balanceCompact = TextStyle(
    fontFamily: fontFamily,
    fontSize: 16,
    fontWeight: FontWeight.w700,
    fontFeatures: _numberFeatures,
  );

  /// Small supporting text under a label or value.
  static const TextStyle caption = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w400,
    height: 1.35,
  );

  /// Small label above a value, for example "Total Balance".
  static const TextStyle overlineLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.4,
  );

  /// Grouped numbers such as card and account numbers.
  static const TextStyle numberText = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
    fontWeight: FontWeight.w500,
    fontFeatures: _numberFeatures,
  );

  /// Signed document amounts in the history rows.
  static const TextStyle signedAmount = TextStyle(
    fontFamily: fontFamily,
    fontSize: 14,
    fontWeight: FontWeight.w700,
    fontFeatures: _numberFeatures,
  );
}
