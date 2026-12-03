/// Iconography rules for the Locket Design System (R-075).
///
/// Material outlined icons only; no custom icon set, no illustrations.
/// The rule is simple and mechanical for Phase 2: an icon is outlined
/// by default and filled only when it marks a selected state (for
/// example the selected navigation destination). Icons that mirror in
/// RTL (chevron_right, arrow_back) already do so through
/// `matchTextDirection`, so no icon swap is needed per locale.
library;

import 'package:material_ui/material_ui.dart';

import 'colors.dart';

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

/// The navigation icon of each module, outlined (unselected) and
/// filled (selected). The shell shows the filled variant only for the
/// active destination.
class LocketIcons {
  /// The outlined (unselected) icon of a module.
  static IconData outlinedFor(LocketModule module) {
    switch (module) {
      case LocketModule.dashboard:
        return Icons.dashboard_outlined;
      case LocketModule.accounting:
        return Icons.account_balance_outlined;
      case LocketModule.notebook:
        return Icons.menu_book_outlined;
      case LocketModule.authenticator:
        return Icons.verified_user_outlined;
      case LocketModule.more:
        return Icons.more_horiz;
    }
  }

  /// The filled (selected) icon of a module.
  static IconData filledFor(LocketModule module) {
    switch (module) {
      case LocketModule.dashboard:
        return Icons.dashboard;
      case LocketModule.accounting:
        return Icons.account_balance;
      case LocketModule.notebook:
        return Icons.menu_book;
      case LocketModule.authenticator:
        return Icons.verified_user;
      case LocketModule.more:
        return Icons.more_horiz;
    }
  }
}
