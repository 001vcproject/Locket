/// Iconography rules for the Locket Design System (R-075).
///
/// Material outlined icons only; no custom icon set, no illustrations.
/// The rule is simple and mechanical for Phase 2: an icon is outlined
/// by default and filled only when it marks a selected state (for
/// example the selected navigation destination). Icons that mirror in
/// RTL (chevron_right, arrow_back) already do so through
/// `matchTextDirection`, so no icon swap is needed per locale.
library;

/// Icon sizes. One of these four is used everywhere; no ad-hoc sizes.
class LocketIconSizes {
  /// Small inline icons, for example inside chips and banners.
  static const double small = 18;

  /// The standard icon size: list rows, buttons, inputs.
  static const double medium = 24;

  /// Large icons, for example section headers and FABs.
  static const double large = 32;

  /// Hero icons, for example the empty-state circle.
  static const double hero = 40;
}

/// The navigation icons are written inline at each destination in
/// [AppShell]: the outlined/filled pair used to live here
/// (outlinedFor/filledFor) with zero callers, so the dead lookup was
/// removed (docs/audits/AUDIT_R077.md C-S03).
