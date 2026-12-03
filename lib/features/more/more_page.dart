import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/design_system/design_system.dart';import '../../core/widgets/page_header.dart';
import 'settings_page.dart';

/// More section (R-056): the fourth main navigation destination. It is
/// a simple settings-style list. Settings lives here, not in the top
/// app bar, so the top of the page stays clean.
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

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsPage(
          locale: locale,
          onLocaleChanged: onLocaleChanged,
          themeMode: themeMode,
          onThemeModeChanged: onThemeModeChanged,
          syncController: syncController,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final pagePadding = LocketLayout.pagePaddingFor(width);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: LocketLayout.maxContentWidth,
        ),
        child: ListView(
          padding: EdgeInsets.all(pagePadding),
          children: [
            PageHeader(
              title: AppStrings.t('more', locale),
              subtitle: AppStrings.t('moreSubtitle', locale),
              module: LocketModule.more,
            ),
            const SizedBox(height: LocketSpacing.xl),
            LocketCard(
              module: LocketModule.more,
              padding: EdgeInsets.zero,
              child: LocketListRow(
                icon: Icons.settings_outlined,
                title: AppStrings.t('settings', locale),
                subtitle: AppStrings.t('settingsSubtitle', locale),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _openSettings(context),
                module: LocketModule.more,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
