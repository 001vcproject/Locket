import 'package:material_ui/material_ui.dart';

import '../../core/sync/sync_controller.dart';
import 'settings_page.dart';

/// More section (R-056): the fifth main navigation destination.
/// It is the settings page directly (U-S12): the old one-row
/// pass-through to Settings added a tap for nothing.
class MorePage extends StatelessWidget {
  const MorePage({
    super.key,
    required this.locale,
    required this.onLocaleChanged,
    required this.themeMode,
    required this.onThemeModeChanged,
    this.syncController,
  });

  final String locale;
  final ValueChanged<String> onLocaleChanged;

  /// The current theme choice; ThemeMode.system follows the device.
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  /// Present when the build has a sync configuration; null in tests
  /// and unconfigured builds, where the sync page explains itself.
  final SyncController? syncController;

  @override
  Widget build(BuildContext context) {
    // U-S12: More is not a one-row pass-through to Settings any more;
    // the destination IS the settings page.
    return SettingsPage(
      locale: locale,
      onLocaleChanged: onLocaleChanged,
      themeMode: themeMode,
      onThemeModeChanged: onThemeModeChanged,
      syncController: syncController,
    );
  }
}
