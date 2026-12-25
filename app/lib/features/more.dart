import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../core/app_lock.dart';
import '../core/biometric.dart';
import '../core/db/database.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import 'account/auth_page.dart';
import 'account/devices_page.dart';
import 'account/auth_service.dart';
import 'accounting/discrepancy_page.dart';
import 'accounting/monthly_report_page.dart';
import 'accounting/notifications_page.dart';
import 'accounting/senders_page.dart';
import 'accounting/sms_import_page.dart';
import 'accounting/sms_inbox.dart' show SmsPlatform;
import 'accounting/sms_tracking_page.dart';
import 'backup.dart';
import 'gallery.dart';
import 'sample_pages.dart';
import 'notebook/obligations_page.dart';
import 'notebook/reminders_page.dart';

/// More tab + grouped Settings (step 3.5, R-055). Every row opens
/// its screen or a clear placeholder; settings persist in the
/// encrypted database (step 4.5), account/sync in Phase 8.

class PlaceholderPage extends StatelessWidget {
  const PlaceholderPage({super.key, required this.title, this.message});
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: LocketEmptyState(
            icon: Icons.info_outline,
            message:
                message ?? '$title با داده نمونه؛ در فاز مربوط کامل می‌شود.',
          ),
        ),
      ),
    );
  }
}

/// Legacy entry point: now routes to the prototype-like sample
/// screen for [title] instead of the wrench placeholder (R-067).
void openPlaceholder(BuildContext context, String title) =>
    openSamplePage(context, title);

class _Row {
  const _Row(
    this.icon,
    this.title, {
    this.subtitle,
    this.badge,
    this.badgeDanger = false,
    this.page,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? badge;

  /// Notifications badge is danger-toned, attention badges warning
  /// (prototype); a grey outlined chip read as a disabled control.
  final bool badgeDanger;
  final Widget? page;
}

/// Soft filled badge pill (prototype / design system soft fills).
class _Badge extends StatelessWidget {
  const _Badge(this.text, {this.danger = false});
  final String text;
  final bool danger;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: danger ? LocketColors.dangerSoft : LocketColors.warningSoft,
        borderRadius: BorderRadius.circular(LocketRadius.full),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: danger ? LocketColors.danger : LocketColors.warning,
        ),
      ),
    );
  }
}

/// Large-text reflow threshold (design system section 12).
bool _largeText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;

class MorePage extends StatelessWidget {
  const MorePage({
    super.key,
    this.onLock,
    this.lockService,
    this.database,
    this.authService,
  });
  final VoidCallback? onLock;
  final AppLockService? lockService;

  /// Invite-only account (step 8.2); injectable for tests.
  final AuthService? authService;

  /// Encrypted database opened at unlock; backup (step 4.4) reads
  /// and restores it. Null in sample tests.
  final LocketDatabase? database;

  @override
  Widget build(BuildContext context) {
    // Phase-9 audit: badges were read once at build; the
    // per-minute refresh never repainted this page.
    return ListenableBuilder(
      listenable: Listenable.merge([
        pendingSmsSenders,
        openDiscrepancies,
        dueReminders,
        dueObligations,
        linkSuggestions,
      ]),
      builder: (context, _) => _buildList(context),
    );
  }

  Widget _buildList(BuildContext context) {
    final groups = <List<_Row>>[
      [
        _Row(
          Icons.settings_outlined,
          'تنظیمات',
          subtitle: 'همه تنظیمات برنامه',
          page: SettingsPage(lockService: lockService, database: database),
        ),
        _Row(
          Icons.notifications_outlined,
          'اعلان‌ها',
          page: NotificationsPage(database: database),
          badge: accountingAlertCount == 0
              ? null
              : '${toPersianDigits('$accountingAlertCount')} مورد',
          badgeDanger: true,
        ),
        _Row(
          Icons.search,
          'جست‌وجوی سراسری',
          page: SearchPage(database: database),
        ),
        _Row(
          Icons.bar_chart_outlined,
          'گزارش ماهانه',
          subtitle: 'بر اساس ماه شمسی',
          page: MonthlyReportPage(database: database),
        ),
      ],
      [
        _Row(
          Icons.sms_outlined,
          'فرستنده‌های پیامک',
          subtitle: 'تأیید و رد فرستنده‌های بانکی',
          page: SmsSendersPage(database: database),
          badge: pendingSmsSenders.value == 0
              ? null
              : '${toPersianDigits('${pendingSmsSenders.value}')} در انتظار',
        ),
        _Row(
          Icons.info_outline,
          'بازبینی مغایرت‌ها',
          subtitle: 'اصلاح موجودی با تأیید شما',
          page: DiscrepancyPage(database: database),
          badge: openDiscrepancies.value == 0
              ? null
              : toPersianDigits('${openDiscrepancies.value}'),
        ),
        _Row(
          Icons.alarm_outlined,
          'یادآوری‌ها',
          subtitle: 'تولد، قرار، سررسید و بقیه',
          page: RemindersPage(database: database),
          badge: dueReminders.value == 0
              ? null
              : '${toPersianDigits('${dueReminders.value}')} سررسید',
        ),
        _Row(
          Icons.people_outline,
          'بدهی‌ها و چک‌ها',
          subtitle: 'اقساط، بدهی، طلب و چک',
          page: ObligationsPage(database: database),
          badge: dueObligations.value == 0
              ? null
              : '${toPersianDigits('${dueObligations.value}')} سررسید',
        ),
      ],
      [
        _Row(
          Icons.cloud_outlined,
          'پشتیبان‌گیری و خروجی',
          page: BackupPage(database: database),
        ),
        const _Row(Icons.key_outlined, 'کلید بازیابی'),
        _Row(
          Icons.smartphone_outlined,
          'دستگاه‌ها و نشست‌ها',
          subtitle: 'مدیریت نشست‌های واردشده',
          page: DevicesPage(service: authService, database: database),
        ),
        const _Row(
          Icons.widgets_outlined,
          'گالری کامپوننت‌ها',
          page: ComponentGalleryPage(),
        ),
      ],
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
      ),
      children: [
        _AccountCard(service: authService, database: database),
        for (final group in groups) ...[
          const SizedBox(height: LocketSpace.x4),
          LocketCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (var i = 0; i < group.length; i++) ...[
                  ListTile(
                    leading: LocketIconChip(icon: group[i].icon),
                    title: Text(group[i].title),
                    // At large text scales the badge moves under the
                    // title; trailing, it squeezed the title into
                    // one-word lines (audit).
                    subtitle: _largeText(context) && group[i].badge != null
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (group[i].subtitle != null)
                                Text(group[i].subtitle!),
                              _Badge(
                                group[i].badge!,
                                danger: group[i].badgeDanger,
                              ),
                            ],
                          )
                        : group[i].subtitle == null
                        ? null
                        : Text(group[i].subtitle!),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (group[i].badge != null && !_largeText(context))
                          _Badge(group[i].badge!, danger: group[i].badgeDanger),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () => group[i].page != null
                        ? Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => group[i].page!,
                            ),
                          )
                        : openPlaceholder(context, group[i].title),
                  ),
                  if (i < group.length - 1)
                    const Divider(height: 1, indent: 56),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: LocketSpace.x4),
        LocketCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              ListTile(
                leading: const LocketIconChip(
                  icon: Icons.lock_outline,
                  color: LocketColors.textSecondary,
                ),
                title: const Text('قفل کردن'),
                trailing: const Icon(Icons.chevron_right),
                onTap: onLock,
              ),
              const Divider(height: 1, indent: 56),
              ListTile(
                leading: const LocketIconChip(
                  icon: Icons.logout_outlined,
                  color: LocketColors.danger,
                ),
                title: const Text(
                  'خروج از حساب',
                  style: TextStyle(color: LocketColors.danger),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        AuthPage(service: authService, database: database),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, this.lockService, this.database});
  final LocketDatabase? database;

  /// When present, the PIN-length row shows the real chosen length
  /// read-only: changing it needs a change-PIN flow, so the control
  /// must not pretend to work (step 4.2).
  final AppLockService? lockService;
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  // Choices live in shared settings notifiers persisted by
  // SettingsPersistence (step 4.5); as local state every toggle
  // reset on re-entry (audit).
  int _pinLength = pinLengthFallbackSetting.value;
  bool? _fingerprintEnabled;
  BiometricAvailability? _fingerprintAvailability;
  bool _fingerprintBusy = false;

  @override
  void initState() {
    super.initState();
    widget.lockService?.state().then((state) {
      if (mounted && state is AppLockLocked) {
        setState(() => _pinLength = state.pinLength);
      }
    });
    _loadFingerprint();
    // Auto-lock choice is persisted (step 4.3); show the real value.
    widget.lockService?.autoLockOption().then((option) {
      autoLockSetting.value = option.label;
    });
  }

  int _textScale = textScalePercentSetting.value ?? 100;
  bool _textScaleInit = textScalePercentSetting.value != null;

  /// Effective large-text state inside Settings, where the chosen
  /// text size is applied (see build). The state context sits above
  /// that override, so _largeText(context) would read the system
  /// scale instead of the selected one.
  bool get _large => _textScale >= 130;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_textScaleInit) return;
    _textScaleInit = true;
    // Start from the system text scale so opening Settings does not
    // suddenly shrink text on a large-text phone (audit). A size
    // the owner already chose wins over the system scale.
    final system = MediaQuery.textScalerOf(context).scale(100);
    _textScale = [
      100,
      130,
      160,
      200,
    ].reduce((a, b) => (system - a).abs() <= (system - b).abs() ? a : b);
  }

  Future<void> _loadFingerprint() async {
    final service = widget.lockService;
    if (service == null) return;
    final enabled = await service.biometricEnabled();
    final availability = await service.biometricAvailability();
    if (!mounted) return;
    setState(() {
      _fingerprintEnabled = enabled;
      _fingerprintAvailability = availability;
    });
  }

  /// Real fingerprint toggle (step 4.3): turning it on requires PIN
  /// confirmation first, then the system finger prompt while the
  /// slot is written. Turning it off deletes the slot.
  Widget _fingerprintToggle() {
    if (widget.lockService == null) {
      return _sharedToggle(
        fingerprintFallbackSetting,
        Icons.fingerprint,
        'ورود با اثر انگشت',
        subtitle: 'در کنار رمز قفل',
      );
    }
    final available =
        _fingerprintAvailability == BiometricAvailability.available;
    final subtitle = switch (_fingerprintAvailability) {
      null => 'در حال بررسی',
      BiometricAvailability.available =>
        _fingerprintEnabled == true
            ? 'در کنار رمز قفل'
            : 'با تأیید رمز فعال می‌شود',
      BiometricAvailability.notEnrolled => 'اثر انگشتی روی گوشی ثبت نشده است',
      BiometricAvailability.windowsHelloUnsupported =>
        'Windows Hello در این نسخه پشتیبانی نمی‌شود؛ ورود فقط با رمز قفل است',
      _ => 'روی این دستگاه در دسترس نیست',
    };
    return SwitchListTile(
      secondary: const LocketIconChip(icon: Icons.fingerprint),
      title: const Text('ورود با اثر انگشت'),
      subtitle: Text(subtitle),
      value: _fingerprintEnabled ?? false,
      onChanged: !available || _fingerprintBusy
          ? null
          : (v) => v ? _enableFingerprint() : _disableFingerprint(),
    );
  }

  Future<void> _disableFingerprint() async {
    setState(() => _fingerprintBusy = true);
    await widget.lockService!.disableBiometric();
    if (!mounted) return;
    setState(() {
      _fingerprintEnabled = false;
      _fingerprintBusy = false;
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('ورود با اثر انگشت خاموش شد')));
  }

  Future<void> _enableFingerprint() async {
    final pin = await showLocketSheet<String>(
      context,
      child: const _PinConfirmSheet(),
    );
    if (pin == null || !mounted) return;
    setState(() => _fingerprintBusy = true);
    try {
      await widget.lockService!.enableBiometric(pin);
      if (!mounted) return;
      setState(() => _fingerprintEnabled = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ورود با اثر انگشت روشن شد')),
      );
    } on WrongPinException {
      _fingerprintSnack('رمز نادرست است');
    } on PinLockoutException {
      _fingerprintSnack('کمی صبر کنید و دوباره تلاش کنید');
    } on BiometricCancelledException {
      _fingerprintSnack('اثر انگشت لغو شد');
    } catch (_) {
      _fingerprintSnack('روشن کردن اثر انگشت انجام نشد');
    } finally {
      if (mounted) setState(() => _fingerprintBusy = false);
    }
  }

  void _fingerprintSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Widget _group(String title, List<Widget> rows) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(
            top: LocketSpace.x5,
            bottom: LocketSpace.x2,
          ),
          child: Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        LocketCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < rows.length; i++) ...[
                rows[i],
                if (i < rows.length - 1) const Divider(height: 1, indent: 56),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _nav(
    IconData icon,
    String title, {
    String? subtitle,
    String? value,
    Widget? page,
  }) {
    // At large text scales the value joins the subtitle line instead
    // of squeezing the title from the trailing side (audit).
    final stackValue = value != null && _large;
    final effectiveSubtitle = stackValue
        ? (subtitle == null ? value : '$subtitle، $value')
        : subtitle;
    return ListTile(
      leading: LocketIconChip(icon: icon),
      title: Text(title),
      subtitle: effectiveSubtitle == null
          ? null
          : Text(
              effectiveSubtitle,
              // Two lines at large text: one-line ellipsis cut the
              // privacy subtitle mid-sentence at 200% (audit).
              maxLines: _large ? 2 : 1,
              overflow: TextOverflow.ellipsis,
            ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (value != null && !stackValue)
            Text(value, style: const TextStyle(color: LocketColors.accent)),
          const Icon(Icons.chevron_right),
        ],
      ),
      onTap: page == null
          ? () => openPlaceholder(context, title)
          : () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(builder: (_) => page)),
    );
  }

  /// Appearance toggles drive shared settings so they take
  /// effect immediately and survive leaving Settings; as local
  /// state they changed nothing at all (audit).
  Widget _sharedToggle(
    ValueNotifier<bool> setting,
    IconData icon,
    String title, {
    String? subtitle,
  }) {
    return ValueListenableBuilder<bool>(
      valueListenable: setting,
      builder: (context, value, _) => SwitchListTile(
        secondary: LocketIconChip(icon: icon),
        title: Text(title),
        subtitle: subtitle == null ? null : Text(subtitle),
        value: value,
        onChanged: (v) => setting.value = v,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The text-size choice applies immediately here as a preview
    // and app-wide via main.dart once chosen (step 4.5); selecting
    // 200% used to change nothing at all (audit).
    return MediaQuery(
      data: MediaQuery.of(context)
          .copyWith(textScaler: TextScaler.linear(_textScale / 100)),
      child: LocketWideCap(
        child: Scaffold(
          appBar: AppBar(
            // Title + subtitle must fit at large text: in the fixed
            // 56 bar the subtitle was clipped and overlapped the
            // first group at 200% (audit).
            toolbarHeight: (46 * _textScale / 100 + 10).clamp(56, 120),
            title: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('تنظیمات'),
                Text(
                  'همه تنظیمات برنامه',
                  style: TextStyle(
                    fontSize: 12,
                    color: LocketColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          body: ListView(
            // App bar and body share the 720 cap (LocketWideCap).
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              _group('حساب', [
                _nav(
                  Icons.person_outline,
                  'پروفایل',
                  // LTR isolate keeps the email one unbroken token.
                  subtitle: 'حساب کاربری و همگام‌سازی',
                  page: AuthPage(database: widget.database),
                ),
                _nav(
                  Icons.smartphone_outlined,
                  'دستگاه‌ها و نشست‌ها',
                  subtitle: 'مدیریت نشست‌های واردشده',
                  page: DevicesPage(database: widget.database),
                ),
              ]),
              _group('امنیت و قفل', [
                _fingerprintToggle(),
                // At large text scales the segmented control stacks below
                // the title full-width (design system section 12); trailing,
                // it squeezed the title and broke the subtitle mid-word
                // (audit).
                if (_large)
                  Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.lock_outline,
                          color: LocketColors.accent,
                        ),
                        title: const Text('طول رمز قفل'),
                        subtitle: Text(
                          widget.lockService == null
                              ? 'به انتخاب شما'
                              : 'هنگام ساخت رمز انتخاب شده است',
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: SegmentedButton<int>(
                          showSelectedIcon: false,
                          segments: const [
                            ButtonSegment(value: 4, label: Text('۴ رقم')),
                            ButtonSegment(value: 6, label: Text('۶ رقم')),
                          ],
                          selected: {_pinLength},
                          onSelectionChanged: widget.lockService == null
                              ? (s) => setState(() {
                                  _pinLength = s.first;
                                  pinLengthFallbackSetting.value = s.first;
                                })
                              : null,
                        ),
                      ),
                    ],
                  )
                else
                  ListTile(
                    leading: const LocketIconChip(icon: Icons.lock_outline),
                    title: const Text('طول رمز قفل'),
                    subtitle: Text(
                      widget.lockService == null
                          ? 'به انتخاب شما'
                          : 'هنگام ساخت رمز انتخاب شده است',
                    ),
                    trailing: SegmentedButton<int>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 4, label: Text('۴ رقم')),
                        ButtonSegment(value: 6, label: Text('۶ رقم')),
                      ],
                      selected: {_pinLength},
                      onSelectionChanged: widget.lockService == null
                          ? (s) => setState(() {
                              _pinLength = s.first;
                              pinLengthFallbackSetting.value = s.first;
                            })
                          : null,
                    ),
                  ),
                ValueListenableBuilder<String>(
                  valueListenable: autoLockSetting,
                  builder: (context, v, _) =>
                      _nav(Icons.schedule_outlined, 'قفل خودکار', value: v),
                ),
                ValueListenableBuilder<String>(
                  valueListenable: clipboardClearSetting,
                  builder: (context, v, _) => _nav(
                    Icons.content_paste_off_outlined,
                    'پاک‌سازی کلیپ‌بورد',
                    // Step 9.3 honest limit: clearing cannot
                    // reach Windows clipboard history/cloud.
                    subtitle: defaultTargetPlatform == TargetPlatform.windows
                        ? 'تاریخچه کلیپ‌بورد ویندوز ممکن است نسخه نگه دارد'
                        : null,
                    value: v,
                  ),
                ),
                _nav(
                  Icons.key_outlined,
                  'کلید بازیابی',
                  subtitle: 'فقط هنگام راه‌اندازی نشان داده می‌شود',
                ),
              ]),
              _group('حسابداری', [
                ValueListenableBuilder<bool>(
                  valueListenable: smsTrackingSetting,
                  // Step 9.3: SMS reading is phone-only; on
                  // Windows say so instead of showing a synced
                  // on/off that means nothing here.
                  builder: (context, on, _) => _nav(
                    Icons.mark_chat_read_outlined,
                    'پیامک‌های بانکی',
                    subtitle: SmsPlatform().isSupported
                        ? 'ثبت خودکار تراکنش از پیامک بانک'
                        : 'فقط روی گوشی اندروید؛ اینجا از همگام‌سازی می‌رسد',
                    value: SmsPlatform().isSupported
                        ? (on ? 'روشن' : 'خاموش')
                        : null,
                    page: const SmsTrackingPage(),
                  ),
                ),
                _sharedToggle(
                  categorySuggestSetting,
                  Icons.sell_outlined,
                  'پیشنهاد خودکار دسته',
                  subtitle: 'یادگیری از انتخاب‌های قبلی',
                ),
                _sharedToggle(
                  transferDetectSetting,
                  Icons.swap_horiz,
                  'شناسایی انتقال بین حساب‌ها',
                  subtitle: 'بر اساس مبلغ و زمان',
                ),
                ValueListenableBuilder<int>(
                  valueListenable: pendingSmsSenders,
                  builder: (context, v, _) => _nav(
                    Icons.sms_outlined,
                    'فرستنده‌های پیامک',
                    value: v == 0 ? null : '${toPersianDigits('$v')} تازه',
                    page: SmsSendersPage(database: widget.database),
                  ),
                ),
                _nav(
                  Icons.download_outlined,
                  'وارد کردن سه ماه اخیر',
                  subtitle: SmsPlatform().isSupported
                      ? 'پیامک‌های بانکی گذشته گوشی'
                      : 'فقط روی گوشی اندروید',
                  page: SmsImportPage(database: widget.database),
                ),
              ]),
              _group('اعلان‌ها', [
                _sharedToggle(
                  silentNotificationsSetting,
                  Icons.notifications_off_outlined,
                  'اعلان بی‌صدا برای تراکنش‌ها',
                  subtitle: SmsPlatform().isSupported
                      ? null
                      : 'فقط روی گوشی اندروید',
                ),
                _nav(
                  Icons.nightlight_outlined,
                  'ساعت سکوت',
                  subtitle: SmsPlatform().isSupported
                      ? null
                      : 'فقط روی گوشی اندروید',
                  value: '۲۳:۰۰ تا ۰۷:۰۰',
                ),
              ]),
              _group('همگام‌سازی و پشتیبان', [
                _sharedToggle(
                  autoSyncSetting,
                  Icons.cloud_outlined,
                  'همگام‌سازی خودکار',
                  subtitle: 'با Supabase',
                ),
                _sharedToggle(
                  wifiOnlySetting,
                  Icons.bolt_outlined,
                  'فقط با وای‌فای',
                ),
                _sharedToggle(
                  offlineSimulationSetting,
                  Icons.wifi_off_outlined,
                  'شبیه‌سازی آفلاین',
                  subtitle: 'برای آزمودن حالت بدون اینترنت',
                ),
                _nav(
                  Icons.download_outlined,
                  'پشتیبان‌گیری و خروجی',
                  subtitle: 'فایل رمزنگاری‌شده',
                  page: BackupPage(database: widget.database),
                ),
              ]),
              _group('ظاهر و دسترسی‌پذیری', [
                _sharedToggle(
                  reduceTransparencySetting,
                  Icons.tune_outlined,
                  'کاهش شفافیت',
                  subtitle: 'سطح‌های شیشه‌ای کدر می‌شوند',
                ),
                _sharedToggle(
                  reduceMotionSetting,
                  Icons.accessibility_new_outlined,
                  'کاهش حرکت',
                  subtitle: 'فقط محو شدن ساده',
                ),
                ListTile(
                  leading: const LocketIconChip(
                    icon: Icons.text_fields_outlined,
                  ),
                  title: const Text('اندازه متن'),
                  subtitle: const Text('تا ۲۰۰٪'),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: SegmentedButton<int>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 100, label: Text('۱۰۰٪')),
                      ButtonSegment(value: 130, label: Text('۱۳۰٪')),
                      ButtonSegment(value: 160, label: Text('۱۶۰٪')),
                      ButtonSegment(value: 200, label: Text('۲۰۰٪')),
                    ],
                    selected: {_textScale},
                    onSelectionChanged: (s) => setState(() {
                      _textScale = s.first;
                      textScalePercentSetting.value = s.first;
                    }),
                  ),
                ),
              ]),
              _group('درباره', [
                const ListTile(
                  leading: LocketIconChip(icon: Icons.info_outline),
                  title: Text('نسخه'),
                  trailing: Text('۱٫۱٫۰'),
                ),
                _nav(
                  Icons.shield_outlined,
                  'حریم خصوصی و داده‌ها',
                  subtitle: 'داده‌ها روی دستگاه رمزنگاری می‌شوند',
                ),
              ]),
            ],
          ),
        ),
      ),
    );
  }
}

/// PIN confirmation sheet for enabling fingerprint (step 4.3).
/// Returns the entered PIN; verification happens in the lock
/// service, which also enforces the wrong-PIN backoff.
class _PinConfirmSheet extends StatefulWidget {
  const _PinConfirmSheet();
  @override
  State<_PinConfirmSheet> createState() => _PinConfirmSheetState();
}

class _PinConfirmSheetState extends State<_PinConfirmSheet> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        20,
        20,
        20 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'رمز قفل را وارد کنید',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          const Text(
            'برای روشن کردن ورود با اثر انگشت',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            textDirection: TextDirection.ltr,
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              counterText: '',
              hintText: '••••',
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _submit, child: const Text('تأیید')),
        ],
      ),
    );
  }

  void _submit() {
    final pin = _controller.text.trim();
    if (pin.length == 4 || pin.length == 6) {
      Navigator.of(context).pop(pin);
    }
  }
}

/// Profile/account card at the top of More (step 8.2): shows the real
/// signed-in email, or invites sign-in. Tapping opens the account page.
class _AccountCard extends StatefulWidget {
  const _AccountCard({this.service, this.database});
  final AuthService? service;
  final LocketDatabase? database;
  @override
  State<_AccountCard> createState() => _AccountCardState();
}

class _AccountCardState extends State<_AccountCard> {
  AuthSession? _session;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final session = await (widget.service ?? AuthService()).restoreSession();
      if (mounted) setState(() => _session = session);
    } catch (_) {
      // Secure storage unavailable: show the signed-out card.
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = _session?.email;
    return LocketCard(
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                AuthPage(service: widget.service, database: widget.database),
          ),
        );
        await _load();
      },
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: LocketColors.accent,
            ),
            alignment: Alignment.center,
            child: Text(
              email == null || email.isEmpty ? 'م' : email[0].toUpperCase(),
              style: const TextStyle(
                color: LocketColors.onColor,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  email == null ? 'میلاد' : 'حساب لاکت',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (email == null)
                  const Text(
                    'برای همگام‌سازی وارد حساب شوید',
                    style: TextStyle(color: LocketColors.textSecondary),
                  )
                else
                  // Email is an LTR identifier: one line, ellipsis
                  // instead of breaking mid-token at large text.
                  Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: LocketColors.textSecondary),
                    ),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
