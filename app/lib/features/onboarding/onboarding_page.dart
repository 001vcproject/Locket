import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart' show toPersianDigits;
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../../ui/motion.dart';
import '../account/auth_page.dart';
import '../account/auth_service.dart';
import '../accounting/sender_approval.dart';
import '../accounting/senders_page.dart'
    show SmsSendersPage, senderReviewDetails;
import '../accounting/sms_import.dart';
import '../accounting/sms_inbox.dart';
import 'permissions.dart';

/// Mandatory onboarding gate (R-072): permissions, then account
/// creation/sign-in + encryption, then bank-SMS discovery. The
/// owner installed v1.1.0 and landed in an empty app with no
/// account and no SMS permission ever requested, so bank SMS
/// were never identified; this gate runs before the tabs for
/// fresh installs and for existing PIN installs with no account,
/// without wiping local data.
class OnboardingPage extends StatefulWidget {
  const OnboardingPage({
    super.key,
    required this.database,
    required this.onDone,
    this.permissions,
    this.authService,
    this.smsPlatform,
    this.importProvider,
    this.startStep = 0,
  });

  final LocketDatabase database;
  final VoidCallback onDone;

  /// Injectable for tests.
  final PermissionsPlatform? permissions;
  final AuthService? authService;
  final SmsPlatform? smsPlatform;
  final SmsInboxProvider? importProvider;

  /// 0 permissions, 1 account, 2 SMS discovery. The lock page
  /// skips steps already satisfied (e.g. permissions granted).
  final int startStep;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with WidgetsBindingObserver {
  late final PermissionsPlatform _permissions =
      widget.permissions ?? MethodChannelPermissions();
  late int _step = widget.startStep;
  PermissionStatus? _status;
  bool _autostartConfirmed = false;
  bool _busy = false;
  String? _message;

  // SMS discovery state.
  bool _importing = false;
  SmsImportResult? _importResult;
  List<SenderReview> _pendingSenders = const [];

  static const _stepTitles = [
    'دسترسی‌های لازم',
    'ساختن حساب',
    'شناسایی پیامک‌های بانکی',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatus();
    _loadAutostartConfirmed();
    // R-080 root cause: resuming at step 3 (account ready,
    // onboarding unfinished, e.g. after auto-lock/restart) never
    // started the import, leaving a blank step with no controls.
    if (_step == 2) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _runImport());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Returning from a system settings screen (exact alarm,
    // battery, autostart) re-checks every grant (R-072).
    if (state == AppLifecycleState.resumed) _refreshStatus();
  }

  Future<void> _refreshStatus() async {
    final status = await _permissions.status();
    if (!mounted) return;
    setState(() => _status = status);
    if (status.sms) {
      // Permission in hand means tracking on: the receiver prefs
      // mirror is what the background receiver checks (R-074).
      smsTrackingSetting.value = true;
      unawaited(_permissions.setPersistentNotification(true));
      final platform = widget.smsPlatform ?? SmsPlatform();
      await platform.setReceiverPrefs(
        trackingEnabled: true,
        silentNotifications: silentNotificationsSetting.value,
      );
    }
  }

  Future<void> _loadAutostartConfirmed() async {
    final row =
        await (widget.database.select(widget.database.appMeta)
              ..where((t) => t.key.equals('onboarding.autostartConfirmed.v1')))
            .getSingleOrNull();
    if (!mounted || row == null) return;
    setState(() => _autostartConfirmed = row.value == 'true');
  }

  Future<void> _setAutostartConfirmed(bool value) async {
    setState(() => _autostartConfirmed = value);
    await widget.database
        .into(widget.database.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: 'onboarding.autostartConfirmed.v1',
            value: '$value',
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  Future<void> _finish() async {
    await widget.database
        .into(widget.database.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: 'onboarding.done.v1',
            value: 'true',
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    widget.onDone();
  }

  bool get _permissionsDone {
    final status = _status;
    if (status == null) return false;
    if (!status.supported) return true;
    return status.requiredGranted &&
        status.exactAlarm &&
        (status.batteryExempt || _batterySkipped) &&
        (!status.isXiaomi || _autostartConfirmed || _autostartSkipped);
  }

  bool _batterySkipped = false;
  bool _autostartSkipped = false;

  @override
  Widget build(BuildContext context) {
    return LocketWideCap(
      child: Scaffold(
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'به لاکت خوش آمدید',
                      style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: LocketSpace.x1),
                    Text(
                      'گام ${toPersianDigits('${_step + 1}')} از '
                      '${toPersianDigits('3')}: ${_stepTitles[_step]}',
                      style: const TextStyle(color: LocketColors.textSecondary),
                    ),
                    const SizedBox(height: LocketSpace.x3),
                    Row(
                      children: [
                        for (var i = 0; i < 3; i++) ...[
                          Expanded(
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 350),
                              height: 5,
                              decoration: BoxDecoration(
                                color: i <= _step
                                    ? LocketColors.accent
                                    : LocketColors.accentSoft,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                          if (i < 2) const SizedBox(width: LocketSpace.x2),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              Expanded(
                child: switch (_step) {
                  0 => _permissionsStep(),
                  1 => AuthPage(
                    database: widget.database,
                    service: widget.authService,
                    gateMode: true,
                    onReady: () {
                      if (!mounted) return;
                      setState(() => _step = 2);
                      _runImport();
                    },
                  ),
                  _ => _smsStep(),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _permissionsStep() {
    final status = _status;
    if (status == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (!status.supported) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const LocketCard(
            child: Text(
              'دسترسی پیامک و اعلان فقط روی گوشی اندروید است؛ '
              'تراکنش‌ها از گوشی شما همگام می‌شوند و اینجا دیده '
              'می‌شوند. برای ادامه حساب بسازید.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          ),
          const SizedBox(height: LocketSpace.x4),
          FilledButton(
            onPressed: () => setState(() => _step = 1),
            child: const Text('ادامه: ساختن حساب'),
          ),
        ],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        const Text(
          'برای اینکه لاکت درست کار کند، این دسترسی‌ها لازم‌اند. '
          'بدون دسترسی پیامک، تراکنش‌های بانکی شناسایی نمی‌شوند.',
          style: TextStyle(color: LocketColors.textSecondary),
        ),
        const SizedBox(height: LocketSpace.x4),
        _permissionRow(
          icon: Icons.sms_outlined,
          title: 'پیامک‌های بانکی',
          why:
              'خواندن پیامک بانک برای ثبت تراکنش و موجودی. '
              'متن پیامک از گوشی بیرون نمی‌رود.',
          granted: status.sms,
          required: true,
          onTap: () async {
            setState(() => _busy = true);
            final granted = await _permissions.requestSms();
            if (!mounted) return;
            setState(() => _busy = false);
            if (!granted) {
              setState(
                () => _message =
                    'دسترسی پیامک داده نشد؛ بدون آن حساب‌ها کار '
                    'نمی‌کنند. اگر پنجره‌ای نیامد، از تنظیمات برنامه '
                    'دسترسی پیامک را روشن کنید.',
              );
            }
            await _refreshStatus();
          },
        ),
        _permissionRow(
          icon: Icons.notifications_outlined,
          title: 'اعلان‌ها',
          why: 'خبر بی‌صدای تراکنش تازه و یادآوری‌ها.',
          granted: status.notifications,
          required: true,
          onTap: () async {
            await _permissions.requestNotifications();
            await _refreshStatus();
          },
        ),
        _permissionRow(
          icon: Icons.alarm_outlined,
          title: 'زنگ دقیق یادآوری',
          why: 'یادآوری‌ها دقیقاً سر وقت برسند، حتی وقتی برنامه بسته است.',
          granted: status.exactAlarm,
          required: true,
          onTap: () async {
            await _permissions.openExactAlarmSettings();
          },
        ),
        _permissionRow(
          icon: Icons.battery_charging_full_outlined,
          title: 'بدون محدودیت باتری',
          why:
              'شیائومی برنامه را برای صرفه‌جویی باتری می‌بندد و '
              'پیامک بانکی از دست می‌رود؛ این گزینه جلویش را می‌گیرد.',
          granted: status.batteryExempt,
          required: false,
          skipped: _batterySkipped,
          onTap: () async {
            await _permissions.requestBatteryExemption();
          },
          onSkip: () => setState(() => _batterySkipped = true),
        ),
        if (status.isXiaomi)
          _permissionRow(
            icon: Icons.rocket_launch_outlined,
            title: 'شروع خودکار (اتواستارت)',
            why:
                'در تنظیمات شیائومی، «شروع خودکار» لاکت را روشن '
                'کنید تا بعد از روشن شدن گوشی هم پیامک‌ها ثبت شوند.',
            granted: _autostartConfirmed,
            required: false,
            skipped: _autostartSkipped,
            actionLabel: 'باز کردن تنظیمات شیائومی',
            onTap: () async {
              final opened = await _permissions.openAutostartSettings();
              if (!mounted) return;
              if (!opened) {
                setState(
                  () => _message =
                      'صفحه شروع خودکار باز نشد؛ دستی بروید: تنظیمات '
                      'گوشی ← برنامه‌ها ← لاکت ← شروع خودکار را روشن کنید.',
                );
              }
            },
            confirmLabel: 'روشنش کردم',
            onConfirm: () => _setAutostartConfirmed(true),
            onSkip: () => setState(() => _autostartSkipped = true),
          ),
        if (_message != null) ...[
          const SizedBox(height: LocketSpace.x3),
          Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              style: const TextStyle(color: LocketColors.danger),
            ),
          ),
          TextButton(
            onPressed: () => _permissions.openAppSettings(),
            child: const Text('باز کردن تنظیمات برنامه'),
          ),
        ],
        const SizedBox(height: LocketSpace.x4),
        FilledButton(
          onPressed: _permissionsDone && !_busy
              ? () => setState(() => _step = 1)
              : null,
          child: const Text('ادامه: ساختن حساب'),
        ),
        if (!_permissionsDone)
          const Padding(
            padding: EdgeInsets.only(top: LocketSpace.x2),
            child: Text(
              'اول دسترسی‌های لازم را بدهید؛ دکمه ادامه بعد از آن روشن می‌شود.',
              textAlign: TextAlign.center,
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          ),
      ],
    );
  }

  Widget _permissionRow({
    required IconData icon,
    required String title,
    required String why,
    required bool granted,
    required bool required,
    required VoidCallback onTap,
    bool skipped = false,
    String actionLabel = 'دادن دسترسی',
    String? confirmLabel,
    VoidCallback? onConfirm,
    VoidCallback? onSkip,
  }) {
    final done = granted || skipped;
    return Padding(
      padding: const EdgeInsets.only(bottom: LocketSpace.x3),
      child: LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                LocketIconChip(icon: icon),
                const SizedBox(width: LocketSpace.x3),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  granted
                      ? Icons.check_circle
                      : skipped
                      ? Icons.schedule_outlined
                      : Icons.error_outline,
                  color: granted
                      ? LocketColors.positive
                      : LocketColors.textSecondary,
                ),
                const SizedBox(width: LocketSpace.x1),
                Text(
                  granted
                      ? 'داده شده'
                      : skipped
                      ? 'بعداً'
                      : required
                      ? 'لازم است'
                      : 'پیشنهادی',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: granted
                        ? LocketColors.positive
                        : LocketColors.textSecondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: LocketSpace.x2),
            Text(
              why,
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
            if (!done) ...[
              const SizedBox(height: LocketSpace.x3),
              FilledButton(
                onPressed: _busy ? null : onTap,
                child: Text(actionLabel),
              ),
              if (confirmLabel != null && onConfirm != null)
                TextButton(onPressed: onConfirm, child: Text(confirmLabel)),
              if (onSkip != null)
                TextButton(
                  onPressed: onSkip,
                  child: const Text('بعداً انجام می‌دهم'),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _runImport() async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _message = null;
    });
    final status = _status ?? await _permissions.status();
    if (!status.supported) {
      // Windows: transactions arrive by sync from the phone.
      if (mounted) setState(() => _importing = false);
      await _finish();
      return;
    }
    try {
      final provider =
          widget.importProvider ??
          PlatformSmsInboxProvider(widget.smsPlatform ?? SmsPlatform());
      final result = await SmsImportService(widget.database, provider)
          .run(
            onProgress: (progress) {
              if (mounted) setState(() => _importResult = progress);
            },
          )
          .timeout(const Duration(minutes: 3));
      final review = await SenderApprovalService(widget.database).review();
      final pending = review[SenderStatus.pending] ?? const <SenderReview>[];
      if (!mounted) return;
      setState(() {
        _importResult = result;
        _pendingSenders = pending;
        _importing = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _importing = false;
        _message =
            'خواندن پیامک‌ها انجام نشد؛ دسترسی پیامک را بررسی '
            'کنید و دوباره تلاش کنید.';
      });
    }
  }

  Widget _smsStep() {
    final result = _importResult;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        const Text(
          'پیامک‌های بانکی سه ماه اخیر خوانده می‌شوند تا حساب‌ها '
          'و تراکنش‌ها ساخته شوند. متن پیامک از گوشی بیرون نمی‌رود.',
          style: TextStyle(color: LocketColors.textSecondary),
        ),
        const SizedBox(height: LocketSpace.x4),
        if (_importing) ...[
          const Center(child: CircularProgressIndicator()),
          const SizedBox(height: LocketSpace.x3),
          Text(
            result == null
                ? 'در حال خواندن پیامک‌ها…'
                : result.total == null
                ? 'تا اینجا ${toPersianDigits('${result.scanned}')} '
                      'پیامک بررسی شد…'
                : '${toPersianDigits('${result.scanned}')} از '
                      '${toPersianDigits('${result.total}')} پیامک '
                      'بررسی شد'
                      '${result.fraction == null ? '…' : ' '
                                '(${toPersianDigits('${(result.fraction! * 100).round()}')}٪)…'}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x3),
          // R-087 Finma-style import progress: bar glides to each
          // new fraction instead of jumping (instant if reduced).
          if (result?.fraction == null)
            const LinearProgressIndicator()
          else
            TweenAnimationBuilder<double>(
              tween: Tween(end: result!.fraction),
              duration: motionDuration(
                context,
                const Duration(milliseconds: 420),
              ),
              curve: LocketMotion.spring,
              builder: (context, value, _) =>
                  LinearProgressIndicator(value: value),
            ),
          TextButton(
            onPressed: _finish,
            child: const Text('فعلاً رد کردن و ورود به لاکت'),
          ),
        ] else if (result != null) ...[
          LocketCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${toPersianDigits('${result.scanned}')} پیامک بررسی شد؛ '
                  '${toPersianDigits('${result.imported}')} تراکنش ثبت شد.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (_pendingSenders.isNotEmpty) ...[
                  const SizedBox(height: LocketSpace.x2),
                  Text(
                    '${toPersianDigits('${_pendingSenders.length}')} '
                    'فرستنده بانکی پیدا شد. برای اینکه تراکنش‌هایشان '
                    'ثبت شود، هر کدام را که می‌شناسید تأیید کنید:',
                    style: const TextStyle(color: LocketColors.textSecondary),
                  ),
                ] else if (result.scanned == 0) ...[
                  const SizedBox(height: LocketSpace.x2),
                  const Text(
                    'پیامک بانکی در سه ماه اخیر پیدا نشد. وقتی پیامک '
                    'بانک برسد، فرستنده‌اش برای تأیید اینجا و در '
                    'بخش حساب‌ها نشان داده می‌شود.',
                    style: TextStyle(color: LocketColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          for (final sender in _pendingSenders) ...[
            const SizedBox(height: LocketSpace.x3),
            LocketCard(
              child: Row(
                children: [
                  const LocketIconChip(icon: Icons.sms_outlined),
                  const SizedBox(width: LocketSpace.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          bankDisplayName(sender.sender.bank),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            sender.sender.senderId,
                            style: const TextStyle(
                              color: LocketColors.textSecondary,
                            ),
                          ),
                        ),
                        Text(
                          senderReviewDetails(sender),
                          style: const TextStyle(
                            color: LocketColors.textSecondary,
                            height: 1.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton(
                    onPressed: () async {
                      await SenderApprovalService(widget.database)
                          .approve(sender.sender.senderId);
                      if (!mounted) return;
                      setState(
                        () => _pendingSenders = [
                          for (final s in _pendingSenders)
                            if (s.sender.senderId != sender.sender.senderId) s,
                        ],
                      );
                    },
                    child: const Text('تأیید'),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: LocketSpace.x4),
          OutlinedButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SmsSendersPage(database: widget.database),
              ),
            ),
            child: const Text('دیدن همه فرستنده‌های پیامک'),
          ),
          const SizedBox(height: LocketSpace.x3),
          FilledButton(onPressed: _finish, child: const Text('ورود به لاکت')),
        ],
        if (!_importing && result == null && _message == null) ...[
          const LocketCard(
            child: Text(
              'برای شناسایی حساب‌ها، پیامک‌های بانکی سه ماه اخیر '
              'خوانده می‌شوند.',
              style: TextStyle(color: LocketColors.textSecondary),
            ),
          ),
          const SizedBox(height: LocketSpace.x4),
          FilledButton(
            onPressed: _runImport,
            child: const Text('شروع شناسایی پیامک‌ها'),
          ),
          TextButton(
            onPressed: _finish,
            child: const Text('فعلاً رد کردن و ورود به لاکت'),
          ),
        ],
        if (_message != null) ...[
          const SizedBox(height: LocketSpace.x3),
          Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              style: const TextStyle(color: LocketColors.danger),
            ),
          ),
          const SizedBox(height: LocketSpace.x3),
          OutlinedButton(
            onPressed: _runImport,
            child: const Text('تلاش دوباره'),
          ),
          TextButton(
            onPressed: _finish,
            child: const Text('فعلاً رد کردن و ورود به لاکت'),
          ),
        ],
      ],
    );
  }
}

/// Whether onboarding already finished on this device.
Future<bool> onboardingDone(LocketDatabase database) async {
  final row = await (database.select(
    database.appMeta,
  )..where((t) => t.key.equals('onboarding.done.v1'))).getSingleOrNull();
  return row?.value == 'true';
}
