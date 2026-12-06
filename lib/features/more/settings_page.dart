// More tab — the Settings page (R-105, R-121).
//
// A grouped premium list, not one flat card: Preferences
// (Language, Appearance), then single-row cards for Lock settings,
// Synchronization and Notifications & background, then the Data
// export card, then the installed version. No Support, Profile,
// Addresses or Payment rows — Locket has none of those. The old
// cobalt hero header card is gone (R-105): it duplicated the page
// title, which now lives in the PageHeader exactly once (R-052).
//
// Appearance is a radio sheet (System / Light / Dark) instead of
// the inline three-way segmented control: at 320 px the segments
// were only ~85 px wide and the labels wrapped to orphan letters
// (U-S02). The sheet also fixes a pre-existing bug — the old
// segments used l10n keys that did not exist ('system', 'english',
// 'persian'), so t() fell back to the raw Latin keys in both
// locales; the keys now exist (R-105).

import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/security/pin_setup_screen.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/utils/share_file.dart';
import '../../core/widgets/page_header.dart';
import '../sync/sync_page.dart';
import 'data_export.dart';
import 'notifications_settings_page.dart';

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
    this.exporter,
    this.shareFileFn,
  });

  final String locale;
  final ValueChanged<String> onLocaleChanged;

  /// The current theme choice; ThemeMode.system follows the device.
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  /// Present when the build has a sync configuration; null in tests
  /// and unconfigured builds, where the sync page explains itself.
  final SyncController? syncController;

  /// Builds the export file. Defaults to the real [DataExporter];
  /// tests inject a fake to control the bytes (or the failure).
  final DataExporter? exporter;

  /// Hands the built file to the platform share sheet. Defaults to
  /// [shareFile]; tests inject a recording fake so the real sheet is
  /// never opened.
  final ShareFileFunction? shareFileFn;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String _locale;
  late ThemeMode _themeMode;

  /// True while the export file is being built and shared. The
  /// export button is replaced by a progress row, so a second tap
  /// cannot start a second export while one is running.
  bool _exporting = false;

  /// The installed version, e.g. "0.9.0 (1)" (U-N9): when the owner
  /// reports a bug from his phone, the first question ("which
  /// version?") now has an in-app answer. Empty until the platform
  /// answers; a failed lookup simply leaves the version line hidden.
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
      // platform channel): the version line stays hidden.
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

  String _themeModeName(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => AppStrings.t('systemTheme', _locale),
      ThemeMode.light => AppStrings.t('lightTheme', _locale),
      ThemeMode.dark => AppStrings.t('darkTheme', _locale),
    };
  }

  /// The short mode name for the Appearance row value (R-105): the
  /// full name is too wide for the value slot at 400 px.
  String _themeModeShortName(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.system => AppStrings.t('systemShort', _locale),
      ThemeMode.light => AppStrings.t('lightShort', _locale),
      ThemeMode.dark => AppStrings.t('darkShort', _locale),
    };
  }

  /// Appearance as a radio sheet (R-105): three rows, one check,
  /// tap to choose and close. The sheet follows the app's sheet
  /// shell — drag handle, section-title heading, close button.
  void _openAppearanceSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        final colors = LocketTheme.colorsOf(sheetContext);
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              LocketSpacing.pagePadding,
              LocketSpacing.sm,
              LocketSpacing.pagePadding,
              LocketSpacing.xl,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: colors.outlineVariant,
                      borderRadius: BorderRadius.circular(LocketRadii.full),
                    ),
                  ),
                ),
                const SizedBox(height: LocketSpacing.md),
                Text(
                  AppStrings.t('appearance', _locale),
                  style: LocketTypography.sectionTitle.copyWith(
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: LocketSpacing.sm),
                for (final mode in <ThemeMode>[
                  ThemeMode.system,
                  ThemeMode.light,
                  ThemeMode.dark,
                ])
                  LocketListRow(
                    icon: switch (mode) {
                      ThemeMode.system =>
                        Icons.brightness_auto_outlined,
                      ThemeMode.light => Icons.light_mode_outlined,
                      ThemeMode.dark => Icons.dark_mode_outlined,
                    },
                    title: _themeModeName(mode),
                    trailing: mode == _themeMode
                        ? Icon(Icons.check, color: colors.primary)
                        : null,
                    onTap: () {
                      _setThemeMode(mode);
                      Navigator.of(sheetContext).pop();
                    },
                  ),
              ],
            ),
          ),
        );
      },
    );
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

  void _openNotificationsPage() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NotificationsSettingsPage(locale: _locale),
      ),
    );
  }

  /// Data export (R-090). The warning is shown in a confirmation
  /// dialog BEFORE anything is built or shared, so the owner knows
  /// exactly what the file contains before it exists. The file is
  /// built only after the explicit confirm tap, and handed to the
  /// platform share sheet — nothing is uploaded or saved anywhere by
  /// the app itself.
  Future<void> _exportData() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.file_download_outlined,
          size: 28,
          color: LocketTheme.colorsOf(context).onSurfaceVariant,
        ),
        title: Text(AppStrings.t('exportConfirmTitle', _locale)),
        content: Text(AppStrings.t('exportWarning', _locale)),
        actions: [
          LocketTextButton(
            label: AppStrings.t('cancel', _locale),
            onPressed: () => Navigator.of(context).pop(false),
          ),
          LocketPrimaryButton(
            label: AppStrings.t('exportConfirmAction', _locale),
            onPressed: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) {
      return;
    }
    setState(() {
      _exporting = true;
    });
    try {
      final bytes = await (widget.exporter ?? DataExporter()).build();
      final shared = await (widget.shareFileFn ?? shareFile)(
        fileName: DataExport.fileNameFor(DateTime.now()),
        bytes: bytes,
      );
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t(shared ? 'exportShared' : 'exportFailed', _locale),
      );
    } catch (_) {
      // A store read failed (corrupt data): no partial file is ever
      // shared, and the owner is told the export did not happen.
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('exportLoadFailed', _locale),
      );
    } finally {
      if (mounted) {
        setState(() {
          _exporting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final syncFailed = widget.syncController?.error != null;
    return Scaffold(
      // R-086 F-26: no AppBar title — the PageHeader below is the
      // page title, shown exactly once. The AppBar itself stays so
      // the back button is still there when the page is pushed.
      appBar: AppBar(),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxContentWidth,
            ),
            child: Padding(
              padding: EdgeInsets.all(
                LocketLayout.pagePaddingFor(
                  MediaQuery.of(context).size.width,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeader(title: AppStrings.t('settings', _locale)),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  LocketSectionHeader(
                    title: AppStrings.t('preferences', _locale),
                  ),
                  const SizedBox(height: LocketSpacing.sm),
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
                              // U-S21: the current language by name,
                              // with a check mark — not the code of
                              // the other one.
                              Text(
                                AppStrings.t(
                                  _locale == 'en' ? 'english' : 'persian',
                                  _locale,
                                ),
                                style: LocketTypography.labelLarge.copyWith(
                                  color: colors.onSurface,
                                ),
                              ),
                              const SizedBox(width: LocketSpacing.xs),
                              Icon(
                                Icons.check,
                                size: 18,
                                color: colors.primary,
                              ),
                            ],
                          ),
                          onTap: _toggleLocale,
                        ),
                        const Divider(height: 1),
                        LocketListRow(
                          icon: Icons.dark_mode_outlined,
                          title: AppStrings.t('appearance', _locale),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _themeModeShortName(_themeMode),
                                style: LocketTypography.labelLarge.copyWith(
                                  color: colors.onSurface,
                                ),
                              ),
                              const SizedBox(width: LocketSpacing.xs),
                              Icon(
                                Icons.chevron_right,
                                color: colors.onSurfaceVariant,
                              ),
                            ],
                          ),
                          onTap: _openAppearanceSheet,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: LocketListRow(
                      icon: Icons.lock_outline,
                      title: AppStrings.t('lockSettings', _locale),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: colors.onSurfaceVariant,
                      ),
                      onTap: _openLockSettings,
                    ),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: LocketListRow(
                      icon: syncFailed
                          ? Icons.cloud_off_outlined
                          : Icons.cloud_sync_outlined,
                      iconColor: syncFailed ? colors.error.color : null,
                      title: AppStrings.t('sync', _locale),
                      subtitle: syncFailed
                          ? AppStrings.t('syncNeedsAttention', _locale)
                          : AppStrings.t('syncSubtitle', _locale),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // R-105: a warning dot on the Sync row
                          // when the last run failed, so the failure
                          // is visible without opening the page. The
                          // subtitle carries the meaning in words
                          // too, never by colour alone.
                          if (syncFailed)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: colors.error.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                          if (syncFailed)
                            const SizedBox(width: LocketSpacing.sm),
                          Icon(
                            Icons.chevron_right,
                            color: colors.onSurfaceVariant,
                          ),
                        ],
                      ),
                      onTap: _openSyncPage,
                    ),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: LocketListRow(
                      icon: Icons.notifications_outlined,
                      title: AppStrings.t(
                        'notificationsBackground',
                        _locale,
                      ),
                      trailing: Icon(
                        Icons.chevron_right,
                        color: colors.onSurfaceVariant,
                      ),
                      onTap: _openNotificationsPage,
                    ),
                  ),
                  // Data export (R-090): one explicit tap builds a
                  // JSON copy of the owner's data and hands it to the
                  // platform share sheet. The warning is repeated
                  // here, on the page, and again in the confirmation
                  // dialog before the file is created.
                  const SizedBox(height: LocketSpacing.xl),
                  LocketSectionHeader(
                    title: AppStrings.t('dataSection', _locale),
                  ),
                  const SizedBox(height: LocketSpacing.sm),
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LocketListRow(
                          icon: Icons.file_download_outlined,
                          title: AppStrings.t('exportData', _locale),
                          subtitle:
                              AppStrings.t('exportSubtitle', _locale),
                          // U-N03: the subtitle is a full sentence
                          // (407 px at caption size) that needs three
                          // lines in the 200 px column at 320 px and
                          // at 1.3x text scale; two lines truncated
                          // it with "…". Three lines show it in full,
                          // and the cap keeps the row bounded. The
                          // same information is also in the warning
                          // paragraph directly below.
                          subtitleMaxLines: 3,
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(
                            LocketSpacing.lg,
                            0,
                            LocketSpacing.lg,
                            LocketSpacing.lg,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.t('exportWarning', _locale),
                                style: LocketTypography.bodySmall.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: LocketSpacing.md),
                              if (_exporting)
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: colors.primary,
                                      ),
                                    ),
                                    const SizedBox(
                                      width: LocketSpacing.md,
                                    ),
                                    Text(
                                      AppStrings.t(
                                        'exportPreparing',
                                        _locale,
                                      ),
                                      style: LocketTypography.bodyMedium
                                          .copyWith(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                )
                              else
                                LocketPrimaryButton(
                                  label: AppStrings.t(
                                    'exportData',
                                    _locale,
                                  ),
                                  onPressed: _exportData,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_version.isNotEmpty) ...[
                    const SizedBox(height: LocketSpacing.xl),
                    Center(
                      child: Text(
                        'Locket $_version',
                        style: LocketTypography.caption.copyWith(
                          color: colors.onSurfaceVariant,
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
