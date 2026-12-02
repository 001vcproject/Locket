/// Typography scale for the Locket Design System (R-072, R-040 to
/// R-047).
///
/// Vazirmatn is the ONLY font family, bundled locally, weights 100-900.
/// No screen defines its own font size, weight or line height.
///
/// Swiss Modern direction: a strong hierarchy (display 700, page
/// titles 800), tight tracking on large text, generous line height on
/// body text, and generous whitespace around it (see
/// [LocketSpacing.sectionGap]).
///
/// Role names are kept from the existing central Typography System
/// ([AppTypography]) where sensible — pageTitle, sectionTitle,
/// cardTitle, balanceHero/Large/Medium/Small/Compact, caption,
/// overlineLabel, numberText, signedAmount — so the Phase 2 screen
/// migration is mechanical: same role, new values.
library;

import 'package:material_ui/material_ui.dart';

class LocketTypography {
  static const String fontFamily = 'Vazirmatn';

  /// Tabular figures for grouped financial values, so amounts stay
  /// visually stable while they change.
  static const List<FontFeature> _numberFeatures = [
    FontFeature.tabularFigures(),
  ];

  // Material 3 type scale slots, all in Vazirmatn, Swiss Modern
  // treatment: heavier display/headline weights, tight tracking.

  static const TextStyle displayLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 57,
    fontWeight: FontWeight.w700,
    letterSpacing: -1.0,
    height: 1.1,
  );
  static const TextStyle displayMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 45,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.75,
    height: 1.12,
  );
  static const TextStyle displaySmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 36,
    fontWeight: FontWeight.w700,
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
    fontWeight: FontWeight.w700,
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
    letterSpacing: 0.2,
    height: 1.35,
  );
  static const TextStyle labelSmall = TextStyle(
    fontFamily: fontFamily,
    fontSize: 11,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
    height: 1.35,
  );

  // Semantic styles: what each piece of text is, not just its size.
  // Names match the previous Typography System (R-043).

  /// Page titles, for example "Dashboard" at the top of a page.
  static const TextStyle pageTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 30,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.25,
    height: 1.2,
  );

  /// Section titles inside a page, for example "Shortcuts" or "Charts".
  static const TextStyle sectionTitle = TextStyle(
    fontFamily: fontFamily,
    fontSize: 18,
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
  /// figure in the app.
  static const TextStyle balanceHero = TextStyle(
    fontFamily: fontFamily,
    fontSize: 40,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.5,
    height: 1.2,
    fontFeatures: _numberFeatures,
  );

  /// The main balance on a bank card: large, bold, easy to read.
  static const TextStyle balanceLarge = TextStyle(
    fontFamily: fontFamily,
    fontSize: 32,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.25,
    height: 1.25,
    fontFeatures: _numberFeatures,
  );

  /// A secondary balance, for example the balance in the history header.
  static const TextStyle balanceMedium = TextStyle(
    fontFamily: fontFamily,
    fontSize: 22,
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

  /// Small label above a value, for example "Total Balance". Swiss
  /// Modern overline: spaced capitals-style tracking, never all-caps
  /// text (the caller keeps the words as written).
  static const TextStyle overlineLabel = TextStyle(
    fontFamily: fontFamily,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
    height: 1.35,
  );

  /// Grouped numbers such as card and account numbers.
  static const TextStyle numberText = TextStyle(
    fontFamily: fontFamily,
    fontSize: 15,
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

  /// The Material 3 text theme built from the scale above, for
  /// [LocketTheme].
  static const TextTheme textTheme = TextTheme(
    displayLarge: displayLarge,
    displayMedium: displayMedium,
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
