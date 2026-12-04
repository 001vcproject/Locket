import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/security/pin_setup_screen.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/utils/share_file.dart';
import '../sync/sync_page.dart';
import 'data_export.dart';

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
    // BOLD (R-093, Sway / swiftbank / Deep Suthar): the page opens
    // with a colour-flooded header card — logo, bold title, version —
    // and the settings live in tinted cards below it. The title sits
    // in the hero exactly once (no AppBar title). The five list rows
    // stay LocketListRow, the language value keeps its pinned style,
    // and the theme choice stays the three-way segmented control
    // (its selected segment is the cobalt fill). The row icons stay
    // the neutral tile: cobalt on the pale tile fails 4.5:1 in light
    // mode, so the cobalt accent is the hero, the segmented control
    // and the export action, not the icons.
    const white = Color(0xFFFFFFFF);
    // U-S02: below ~360 px the theme segments are only ~85 px
    // wide, and at 12 px "Dark theme" wrapped as "Dark / them / e"
    // in English. Narrow widths use the 11 px label and drop the
    // selected check icon, so every label fits its segment without
    // an orphan letter. No string changes.
    final narrowThemeSegments =
        MediaQuery.of(context).size.width < 360;
    final themeSegmentLabelStyle = narrowThemeSegments
        ? LocketTypography.labelSmall
        : LocketTypography.labelMedium;
    return Scaffold(
      // R-086 F-26: no AppBar title — the hero below is the page
      // title, shown exactly once. The AppBar itself stays so the
      // back button is still there when the page is pushed.
      appBar: AppBar(),
      body: SingleChildScrollView(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxFormWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(LocketSpacing.pagePadding),
              child: Column(
                children: [
                  LocketGradientHero(
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius:
                              BorderRadius.circular(LocketRadii.medium),
                          child: SvgPicture.asset(
                            'assets/brand/locket-logo.svg',
                            width: 56,
                            height: 56,
                          ),
                        ),
                        const SizedBox(width: LocketSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                AppStrings.t('settings', _locale),
                                style: LocketTypography.pageTitle.copyWith(
                                  color: white,
                                ),
                              ),
                              // U-N9: the installed version, under the
                              // title — when the owner reports a bug
                              // from his phone, the first question
                              // ("which version?") has an in-app answer.
                              // Empty until the platform answers; a
                              // failed lookup simply leaves it hidden.
                              if (_version.isNotEmpty)
                                Text(
                                  'Locket $_version',
                                  style: LocketTypography.bodyMedium.copyWith(
                                    color: white,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: LocketSpacing.sectionGap),
                  // One flat card of Design System list rows, separated by
                  // hairlines. The language code is surface text, not the
                  // cobalt accent: it is a value, not an action.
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
                              SizedBox(
                                width: double.infinity,
                                child: SegmentedButton<ThemeMode>(
                                  showSelectedIcon: !narrowThemeSegments,
                                  segments: [
                                    ButtonSegment<ThemeMode>(
                                      value: ThemeMode.system,
                                      // R-095: the segment labels use
                                      // labelMedium (12 px) instead of
                                      // the theme's labelLarge: "Follow
                                      // system theme" wrapped to three
                                      // lines in a ~100 px segment, and
                                      // the Persian label wrapped to
                                      // two, at 14 px.
                                      label: Text(
                                        AppStrings.t('systemTheme', _locale),
                                        style: themeSegmentLabelStyle,
                                      ),
                                    ),
                                    ButtonSegment<ThemeMode>(
                                      value: ThemeMode.light,
                                      label: Text(
                                        AppStrings.t('lightTheme', _locale),
                                        style: themeSegmentLabelStyle,
                                      ),
                                    ),
                                    ButtonSegment<ThemeMode>(
                                      value: ThemeMode.dark,
                                      label: Text(
                                        AppStrings.t('darkTheme', _locale),
                                        style: themeSegmentLabelStyle,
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
                  // Data export (R-090): one explicit tap builds a
                  // JSON copy of the owner's data and hands it to the
                  // platform share sheet. The warning is repeated
                  // here, on the page, and again in the confirmation
                  // dialog before the file is created.
                  const SizedBox(height: LocketSpacing.xl),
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
                                  color: LocketTheme.colorsOf(
                                    context,
                                  ).onSurfaceVariant,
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
                                        color: LocketTheme.colorsOf(
                                          context,
                                        ).primary,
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
                                        color: LocketTheme.colorsOf(
                                          context,
                                        ).onSurfaceVariant,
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
                                  icon: Icons.ios_share_outlined,
                                  expanded: true,
                                  rounded: true,
                                  onPressed: _exportData,
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
