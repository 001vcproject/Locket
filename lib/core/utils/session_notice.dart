/// Session-scoped notice gate (R-142, R-D5).
///
/// The corrupt-store error is raised independently by every tab that
/// loads, so without a gate the same message stacks once per tab in
/// one session. This keeps one in-memory flag per notice key for the
/// app run: the first call shows the snackbar, later calls in the
/// same run are no-ops. A fresh app start re-arms the gate — a
/// corrupt store on the next run deserves one notice again. Follows
/// the BalanceVisibility static-notifier precedent (D-144).
library;

import 'package:material_ui/material_ui.dart';

import '../design_system/components/banners.dart';

class SessionNotice {
  static final Set<String> _shown = {};

  /// Shows [message] once per app run for [key]; later calls with
  /// the same key in the same run do nothing.
  static void showOnce(BuildContext context, String key, String message) {
    if (!_shown.add(key)) {
      return;
    }
    showLocketSnackBar(context, message);
  }

  @visibleForTesting
  static void reset() {
    _shown.clear();
  }
}
