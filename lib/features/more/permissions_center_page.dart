import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/widgets/page_header.dart';
import '../notifications/notification_service.dart';

/// The Permissions Center (R-114, R-129): one row per background
/// need, its live status, and a Fix button that opens the right
/// settings surface or requests the permission in context — never
/// all at first launch. The autostart row is deliberately honest
/// (R-114): Android has no API to query it, so the row says "Can't
/// be checked" and offers to open the OEM screen; it never shows a
/// green tick. The OEM guide (Xiaomi/MIUI etc.) gives step-by-step
/// help with deep links to Autostart and Battery saver.
class PermissionsCenterPage extends StatefulWidget {
  const PermissionsCenterPage({super.key, required this.locale});

  final String locale;

  @override
  State<PermissionsCenterPage> createState() => _PermissionsCenterPageState();
}

class _PermissionsCenterPageState extends State<PermissionsCenterPage> {
  bool _notificationsGranted = false;
  bool _exactAlarmsGranted = false;
  bool _smsGranted = false;
  bool _batteryExempt = false;
  bool _loading = true;

  // The native side registers this name in MainActivity
  // ("locket/android/permissions", slashes). A dotted name here used
  // to make every call throw MissingPluginException, so all seven
  // buttons silently did nothing (owner report 2026-12-07).
  static const MethodChannel _channel =
      MethodChannel('locket/android/permissions');

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    // The statuses read through the platform channel on Android; on
    // Windows the rows stay in their "not needed" state (the app has
    // no background work there).
    var notifications = false;
    var exact = false;
    var sms = false;
    var battery = false;
    try {
      final result = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'status',
      );
      final map = result?.cast<String, dynamic>() ?? const {};
      notifications = map['notifications'] as bool? ?? false;
      exact = map['exactAlarms'] as bool? ?? false;
      sms = map['sms'] as bool? ?? false;
      battery = map['batteryExempt'] as bool? ?? false;
    } catch (_) {
      // Windows (or a channel failure): rows report unknown -> the
      // UI shows the not-needed state instead of false alarms.
    }
    // The notification permission comes from the plugin itself when
    // the channel did not answer (Windows tests). This is a read-only
    // check: requesting the permission is the Fix button's job, never
    // a side effect of opening this page.
    if (!notifications && supported) {
      notifications = await notificationsEnabled();
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _notificationsGranted = notifications;
      _exactAlarmsGranted = exact;
      _smsGranted = sms;
      _batteryExempt = battery;
      _loading = false;
    });
  }

  Future<void> _fix(String what) async {
    var opened = false;
    try {
      opened = await _channel.invokeMethod<bool>('fix', {'target': what}) ??
          false;
    } catch (_) {
      opened = false;
    }
    if (!opened && supported) {
      // A failed open used to fail silently: the button did nothing
      // and the page gave no hint. Say so, so the owner can open the
      // app-info screen from the phone settings instead. Windows has
      // no such screen, so it stays silent there.
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('permFixFailed', widget.locale),
        );
      }
      return;
    }
    // Give the system settings a moment, then re-read the states.
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    return Scaffold(
      // R-142: the bare AppBar restores the system back affordance
      // on this pushed page (same form as the Settings tab, R-086
      // F-26); the PageHeader below stays the title.
      appBar: AppBar(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: ListView(
            padding: EdgeInsets.all(
              LocketLayout.pagePaddingFor(
                MediaQuery.of(context).size.width,
              ),
            ),
            children: [
              PageHeader(
                title: AppStrings.t('permissionsCenter', locale),
                subtitle: AppStrings.t('permissionsCenterHint', locale),
              ),
              const SizedBox(height: LocketSpacing.md),
              if (_loading)
                const LocketSkeletonList()
              else ...[
                _row(
                  icon: Icons.notifications_active_outlined,
                  title: AppStrings.t('permNotifications', locale),
                  status: _notificationsGranted
                      ? AppStrings.t('permGranted', locale)
                      : AppStrings.t('permDenied', locale),
                  granted: _notificationsGranted,
                  onFix: () async {
                    if (_notificationsGranted) {
                      // Already granted: Open goes to the app-info
                      // screen, where the notification settings live.
                      // Requesting again would do nothing visible.
                      await _fix('notifications');
                    } else {
                      await requestPermission();
                      await _refresh();
                    }
                  },
                ),
                _row(
                  icon: Icons.alarm,
                  title: AppStrings.t('permExactAlarms', locale),
                  status: _exactAlarmsGranted
                      ? AppStrings.t('permGranted', locale)
                      : AppStrings.t('permFallbackInexact', locale),
                  granted: _exactAlarmsGranted,
                  onFix: () => _fix('exactAlarms'),
                ),
                _row(
                  icon: Icons.sms_outlined,
                  title: AppStrings.t('permSms', locale),
                  status: _smsGranted
                      ? AppStrings.t('permGranted', locale)
                      : AppStrings.t('permDenied', locale),
                  granted: _smsGranted,
                  onFix: () => _fix('sms'),
                ),
                _row(
                  icon: Icons.battery_saver_outlined,
                  title: AppStrings.t('permBattery', locale),
                  status: _batteryExempt
                      ? AppStrings.t('permGranted', locale)
                      : AppStrings.t('permDenied', locale),
                  granted: _batteryExempt,
                  onFix: () => _fix('battery'),
                ),
                // The honest row (R-114): autostart cannot be checked
                // through any Android API — "Can't be checked" and an
                // open-settings button, never a green tick.
                _row(
                  icon: Icons.rocket_launch_outlined,
                  title: AppStrings.t('permAutostart', locale),
                  status: AppStrings.t('permCannotCheck', locale),
                  granted: false,
                  neverGreen: true,
                  onFix: () => _fix('autostart'),
                ),
                const SizedBox(height: LocketSpacing.md),
                // The OEM guide (R-129): Xiaomi/MIUI steps with deep
                // links; other OEMs fall back to the app-info screen.
                LocketCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.t('oemGuideTitle', locale),
                        style: LocketTypography.cardTitle,
                      ),
                      const SizedBox(height: LocketSpacing.sm),
                      Text(
                        AppStrings.t('oemGuideBody', locale),
                        style: LocketTypography.bodyMedium.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: LocketSpacing.sm),
                      LocketSecondaryButton(
                        label: AppStrings.t('oemGuideAutostart', locale),
                        icon: Icons.settings,
                        expanded: true,
                        onPressed: () => _fix('autostart'),
                      ),
                      const SizedBox(height: LocketSpacing.sm),
                      LocketSecondaryButton(
                        label: AppStrings.t('oemGuideBattery', locale),
                        icon: Icons.battery_saver,
                        expanded: true,
                        onPressed: () => _fix('battery'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: LocketSpacing.md),
                Text(
                  AppStrings.t('permNote', locale),
                  style: LocketTypography.caption.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _row({
    required IconData icon,
    required String title,
    required String status,
    required bool granted,
    required VoidCallback onFix,
    bool neverGreen = false,
  }) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: LocketSpacing.cardGap),
      child: LocketCard(
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(LocketRadii.medium),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 22, color: scheme.primaryText),
            ),
            const SizedBox(width: LocketSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: LocketTypography.cardTitle),
                  const SizedBox(height: LocketSpacing.hairline),
                  Row(
                    children: [
                      Icon(
                        neverGreen
                            ? Icons.help_outline
                            : (granted
                                ? Icons.check_circle_outline
                                : Icons.error_outline),
                        size: 14,
                        color: neverGreen
                            ? scheme.onSurfaceVariant
                            : (granted
                                ? scheme.success.color
                                : scheme.warning.color),
                      ),
                      const SizedBox(width: LocketSpacing.xs),
                      Expanded(
                        child: Text(
                          status,
                          style: LocketTypography.caption.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            LocketSecondaryButton(
              label: granted
                  ? AppStrings.t('permOpen', locale)
                  : AppStrings.t('permFix', locale),
              onPressed: onFix,
            ),
          ],
        ),
      ),
    );
  }
}
