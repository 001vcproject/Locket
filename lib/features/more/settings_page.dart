import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/security/pin_setup_screen.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/design_system/design_system.dart';
import '../sync/sync_page.dart';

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

  /// The installed version, e.g. "0.9.0 (1)" (U-N9): when the owner
  /// reports a bug from his phone, the first question ("which
  /// version?") now has an in-app answer. Empty until the platform
  /// answers; a failed lookup simply leaves the row hidden.
  String _version = '';

  @override
  void initState() {
    super.initState();
    _locale = widget.locale;
    _themeMode = widget.themeMode;
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() {
          _version = '${info.version} (${info.buildNumber})';
        });
      }
    } catch (_) {
      // No version available (for example in tests without the
      // platform channel): the row stays hidden.
    }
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

  // U-S2/U-S3: a single three-way choice instead of a Switch plus a
  // row tap that could fire twice, and "follow system" is a real
  // choice again instead of an unreachable state.
  void _setThemeMode(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });
    widget.onThemeModeChanged(mode);
  }

  void _openLockSettings() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => PinSetupScreen(locale: _locale)));
  }

  void _openSyncPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            SyncPage(controller: widget.syncController, locale: _locale),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('settings', _locale))),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxFormWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(LocketSpacing.pagePadding),
              // One flat card of Design System list rows, separated by
              // hairlines. The language code is surface text, not the
              // teal accent: it is a value, not an action.
              child: Column(
                children: [
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        LocketListRow(
                          icon: Icons.language_outlined,
                          title: AppStrings.t('language', _locale),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // U-S21: the current language by name, with a
                              // check mark — not the code of the other one.
                              Text(
                                _locale == 'en' ? 'English' : 'فارسی',
                                style: LocketTypography.labelLarge.copyWith(
                                  color: LocketTheme.colorsOf(context)
                                      .onSurface,
                                ),
                              ),
                              const SizedBox(width: LocketSpacing.xs),
                              Icon(
                                Icons.check,
                                size: 18,
                                color: LocketTheme.colorsOf(context).primary,
                              ),
                            ],
                          ),
                          onTap: _toggleLocale,
                        ),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.all(LocketSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LocketListRow(
                                icon: Icons.dark_mode_outlined,
                                title: AppStrings.t('theme', _locale),
                              ),
                              const SizedBox(height: LocketSpacing.md),
                              SegmentedButton<ThemeMode>(
                                segments: [
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.system,
                                    label: Text(
                                      AppStrings.t('systemTheme', _locale),
                                    ),
                                  ),
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.light,
                                    label: Text(
                                      AppStrings.t('lightTheme', _locale),
                                    ),
                                  ),
                                  ButtonSegment<ThemeMode>(
                                    value: ThemeMode.dark,
                                    label: Text(
                                      AppStrings.t('darkTheme', _locale),
                                    ),
                                  ),
                                ],
                                selected: {_themeMode},
                                onSelectionChanged: (selected) {
                                  if (selected.isNotEmpty) {
                                    _setThemeMode(selected.first);
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        const Divider(height: 1),
                        LocketListRow(
                          icon: Icons.lock_outline,
                          title: AppStrings.t('lockSettings', _locale),
                          trailing: Icon(
                            Icons.chevron_right,
                            color: LocketTheme.colorsOf(context)
                                .onSurfaceVariant,
                          ),
                          onTap: _openLockSettings,
                        ),
                        const Divider(height: 1),
                        LocketListRow(
                          icon: widget.syncController?.error != null
                              ? Icons.cloud_off_outlined
                              : Icons.cloud_sync_outlined,
                          iconColor: widget.syncController?.error != null
                              ? LocketTheme.colorsOf(context).error.color
                              : null,
                          title: AppStrings.t('sync', _locale),
                          subtitle: AppStrings.t('syncSubtitle', _locale),
                          trailing: Icon(
                            Icons.chevron_right,
                            color: LocketTheme.colorsOf(context)
                                .onSurfaceVariant,
                          ),
                          onTap: _openSyncPage,
                        ),
                      ],
                    ),
                  ),
                  // U-N9: the installed version, under the card.
                  if (_version.isNotEmpty) ...[
                    const SizedBox(height: LocketSpacing.xl),
                    Center(
                      child: Text(
                        'Locket $_version',
                        style: LocketTypography.bodySmall.copyWith(
                          color: LocketTheme.colorsOf(context).onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
