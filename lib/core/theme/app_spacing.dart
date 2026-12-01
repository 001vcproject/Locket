/// Central spacing, corner radius and elevation scale for the app.
/// Every screen uses these values instead of hard-coded numbers, so the
/// look stays consistent and can be tuned in one place (R-010, R-050).
class AppSpacing {
  // 4-point spacing scale.
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// Standard page padding on phones.
  static const double pagePadding = 16;

  /// Padding inside cards and sheets.
  static const double cardPadding = 16;

  /// Gap between cards in a list.
  static const double cardGap = 12;

  /// Gap between sections on a page.
  static const double sectionGap = 24;

  /// Minimum touch target size (R-050 accessibility).
  static const double minTouchTarget = 48;
}

/// Corner radii used across the app.
class AppRadii {
  static const double small = 8;
  static const double medium = 12;
  static const double large = 16;
  static const double extraLarge = 24;
  static const double full = 999;
}

/// Material 3 elevation levels used across the app.
class AppElevation {
  static const double level1 = 1;
  static const double level2 = 3;
  static const double level3 = 6;
}
