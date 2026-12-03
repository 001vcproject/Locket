import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/security/pin_lock.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/design_system/design_system.dart';import '../sync/sync_page.dart';

/// Settings area (R-056): everything that used to sit in the top app
/// bar — language, lock settings, synchronization — now lives here,
/// reached from the More section. Nothing was removed, only moved:
/// the language toggle still switches en <-> fa, the lock row opens
/// the same PIN/fingerprint settings screen, and the sync row opens
/// the same sync page. The theme switch (R-061) lives here too:
/// dark or light, applied immediately and remembered across restarts.
class SettingsPage extends StatefulWidget {
  const SettingsPage({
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
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String _locale;
  late ThemeMode _themeMode;

  @override
  void initState() {
    super.initState();
    _locale = widget.locale;
    _themeMode = widget.themeMode;
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.locale != oldWidget.locale) {
      _locale = widget.locale;
    }
    if (widget.themeMode != oldWidget.themeMode) {
      _themeMode = widget.themeMode;
    }
  }

  void _toggleLocale() {
    final next = _locale == 'en' ? 'fa' : 'en';
    setState(() {
      _locale = next;
    });
    widget.onLocaleChanged(next);
  }

  /// Whether the dark theme is in effect right now: an explicit dark
  /// choice, or the system theme when no choice was saved yet.
  bool get _isDark {
    if (_themeMode == ThemeMode.dark) {
      return true;
    }
    if (_themeMode == ThemeMode.light) {
      return false;
    }
    return MediaQuery.of(context).platformBrightness == Brightness.dark;
  }

  void _toggleTheme(bool dark) {
    final next = dark ? ThemeMode.dark : ThemeMode.light;
    setState(() {
      _themeMode = next;
    });
    widget.onThemeModeChanged(next);
  }

  void _openLockSettings() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PinSetupScreen(locale: _locale),
      ),
    );
  }

  void _openSyncPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SyncPage(
          controller: widget.syncController,
          locale: _locale,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('settings', _locale)),
      ),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxFormWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(LocketSpacing.pagePadding),
              child: LocketCard(
                module: LocketModule.more,
                padding: EdgeInsets.zero,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(
                        Icons.language_outlined,
                        color: LocketTheme.colorsOf(context)
                            .module(LocketModule.more)
                            .accent,
                      ),
                      title: Text(AppStrings.t('language', _locale)),
                      trailing: Text(
                        // The code of the language this switches to,
                        // as the old top-bar toggle showed it.
                        _locale == 'en' ? 'FA' : 'EN',
                        style: LocketTypography.labelLarge.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: _toggleLocale,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.dark_mode_outlined,
                        color: LocketTheme.colorsOf(context)
                            .module(LocketModule.more)
                            .accent,
                      ),
                      title: Text(AppStrings.t('darkTheme', _locale)),
                      trailing: Switch(
                        value: _isDark,
                        onChanged: _toggleTheme,
                      ),
                      onTap: () => _toggleTheme(!_isDark),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        Icons.lock_outline,
                        color: LocketTheme.colorsOf(context)
                            .module(LocketModule.more)
                            .accent,
                      ),
                      title: Text(AppStrings.t('lockSettings', _locale)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openLockSettings,
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: Icon(
                        widget.syncController?.error != null
                            ? Icons.cloud_off_outlined
                            : Icons.cloud_sync_outlined,
                        color: widget.syncController?.error != null
                            ? LocketTheme.colorsOf(context).error.color
                            : LocketTheme.colorsOf(context)
                                .module(LocketModule.more)
                                .accent,
                      ),
                      title: Text(AppStrings.t('sync', _locale)),
                      subtitle: Text(AppStrings.t('syncSubtitle', _locale)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: _openSyncPage,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
