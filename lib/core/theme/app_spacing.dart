/// Central spacing, corner radius, elevation and layout scale for the
/// app. Every screen uses these values instead of hard-coded numbers,
/// so the look stays consistent and can be tuned in one place
/// (R-010, R-050, R-052).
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

  /// Extra page padding on desktop/wide windows.
  static const double pagePaddingWide = 24;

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

/// Responsive layout rules shared by every screen (R-052). The shell
/// and the pages read these instead of picking their own thresholds.
class AppLayout {
  /// Below this width the shell shows a bottom navigation bar
  /// (compact phones).
  static const double compact = 600;

  /// From this width up the shell uses an expanded side navigation
  /// (desktop windows); between [compact] and this a labelled rail is
  /// used.
  static const double expanded = 1024;

  /// Maximum width for main page content on wide screens, so text lines
  /// stay readable and cards do not stretch across the whole window.
  static const double maxContentWidth = 760;

  /// Maximum width for the bank account pager on wide screens, so a
  /// phone-sized card is never stretched across a desktop window.
  static const double maxPagerCardWidth = 560;

  /// Maximum width for modal forms (bottom sheets and dialogs).
  static const double maxFormWidth = 560;

  /// Page padding appropriate for the current window width.
  static double pagePaddingFor(double width) {
    return width >= expanded
        ? AppSpacing.pagePaddingWide
        : AppSpacing.pagePadding;
  }
}
