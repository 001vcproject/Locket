import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/page_header.dart';
import 'permissions_center_page.dart';
import '../notifications/notification_settings.dart';

/// Notifications & background settings (R-113, R-128): per-category
/// on/off, quiet hours, and the Permissions Center link. No master
/// switch — the OS permission is the switch (D-131). The settings
/// are device-local and never synchronize.
class NotificationsSettingsPage extends StatefulWidget {
  const NotificationsSettingsPage({super.key, required this.locale});

  final String locale;

  @override
  State<NotificationsSettingsPage> createState() =>
      _NotificationsSettingsPageState();
}

class _NotificationsSettingsPageState extends State<NotificationsSettingsPage> {
  NotificationSettings _settings = const NotificationSettings();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final settings = await NotificationSettingsStore().load();
    if (!mounted) {
      return;
    }
    setState(() {
      _settings = settings;
      _loading = false;
    });
  }

  Future<void> _update(NotificationSettings settings) async {
    setState(() {
      _settings = settings;
    });
    await NotificationSettingsStore().save(settings);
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
                title: AppStrings.t('notificationsTitle', locale),
                subtitle: AppStrings.t('notificationsHint', locale),
              ),
              const SizedBox(height: LocketSpacing.md),
              if (_loading)
                const LocketSkeletonList()
              else ...[
                _toggleRow(
                  icon: Icons.notifications_active_outlined,
                  label: AppStrings.t('notifCategoryDues', locale),
                  value: _settings.duesEnabled,
                  onChanged: (v) => _update(_settings.copyWith(duesEnabled: v)),
                ),
                _toggleRow(
                  icon: Icons.sms_outlined,
                  label: AppStrings.t('notifCategoryTransactions', locale),
                  value: _settings.transactionsEnabled,
                  onChanged: (v) =>
                      _update(_settings.copyWith(transactionsEnabled: v)),
                ),
                // R-142: the Price-alerts row is hidden until Phase 5
                // ships a real producer (D-143, price alert ±5%): the
                // channel and toggle exist with nothing behind them,
                // so showing the row promises an alert that never
                // comes. The priceAlertsEnabled field stays in the
                // model and JSON (a stored value is kept; Phase 5
                // re-shows the row with no migration). The
                // price_alerts Android channel is likewise left in
                // place: once created it persists on the device, and
                // Phase 5 re-creates it anyway.
                // R-142: the label stays plain "Security" — the
                // low-balance alert it used to name has no producer
                // yet (notifyLowBalance is unwired until Phase 5),
                // so the row must not promise it. The toggle itself
                // stays: it gates that alert once Phase 5 wires it.
                _toggleRow(
                  icon: Icons.security_outlined,
                  label: AppStrings.t('notifCategorySecurity', locale),
                  value: _settings.securityEnabled,
                  onChanged: (v) =>
                      _update(_settings.copyWith(securityEnabled: v)),
                ),
                const SizedBox(height: LocketSpacing.md),
                LocketCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        AppStrings.t('notifQuietHours', locale),
                        style: LocketTypography.cardTitle,
                      ),
                      const SizedBox(height: LocketSpacing.sm),
                      Row(
                        children: [
                          Text(
                            AppStrings.t('notifQuietFrom', locale),
                            style: LocketTypography.bodyMedium,
                          ),
                          const SizedBox(width: LocketSpacing.sm),
                          for (var hour = 0; hour < 24; hour += 1)
                            if (_settings.quietStartHour == hour)
                              _hourChip(hour, true),
                          const Spacer(),
                          Text(
                            AppStrings.t('notifQuietTo', locale),
                            style: LocketTypography.bodyMedium,
                          ),
                          const SizedBox(width: LocketSpacing.sm),
                          for (var hour = 0; hour < 24; hour += 1)
                            if (_settings.quietEndHour == hour)
                              _hourChip(hour, false),
                        ],
                      ),
                      const SizedBox(height: LocketSpacing.xs),
                      Text(
                        AppStrings.t('notifQuietNote', locale),
                        style: LocketTypography.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      // A compact picker: two dropdowns instead of 48
                      // chips. The hour list is stable; the values are
                      // whole hours (R-128).
                      const SizedBox(height: LocketSpacing.sm),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: _settings.quietStartHour,
                              decoration: InputDecoration(
                                labelText: AppStrings.t('notifQuietFrom', locale),
                              ),
                              items: [
                                for (var h = 0; h < 24; h++)
                                  DropdownMenuItem(
                                    value: h,
                                    child: Text(
                                      toLocalizedDigits(
                                        '$h:00',
                                        locale,
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  _update(
                                    _settings.copyWith(quietStartHour: v),
                                  );
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: LocketSpacing.md),
                          Expanded(
                            child: DropdownButtonFormField<int>(
                              initialValue: _settings.quietEndHour,
                              decoration: InputDecoration(
                                labelText: AppStrings.t('notifQuietTo', locale),
                              ),
                              items: [
                                for (var h = 0; h < 24; h++)
                                  DropdownMenuItem(
                                    value: h,
                                    child: Text(
                                      toLocalizedDigits(
                                        '$h:00',
                                        locale,
                                      ),
                                    ),
                                  ),
                              ],
                              onChanged: (v) {
                                if (v != null) {
                                  _update(
                                    _settings.copyWith(quietEndHour: v),
                                  );
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: LocketSpacing.md),
                LocketCard(
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => PermissionsCenterPage(locale: locale),
                      ),
                    );
                  },
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius:
                              BorderRadius.circular(LocketRadii.medium),
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.verified_user_outlined,
                          size: 22,
                          color: scheme.primaryText,
                        ),
                      ),
                      const SizedBox(width: LocketSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              AppStrings.t('permissionsCenter', locale),
                              style: LocketTypography.cardTitle,
                            ),
                            const SizedBox(height: LocketSpacing.hairline),
                            Text(
                              AppStrings.t('permissionsCenterHint', locale),
                              style: LocketTypography.caption.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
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

  Widget _toggleRow({
    required IconData icon,
    required String label,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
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
            Expanded(child: Text(label, style: LocketTypography.cardTitle)),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }

  Widget _hourChip(int hour, bool start) {
    return const SizedBox.shrink();
  }
}
