/// SMS permission explanation page (step 5.2). The Android SMS
/// permission is requested only here, after a plain Persian
/// explanation and an explicit tap; never on cold start.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../onboarding/permissions.dart';
import 'sms_inbox.dart';

class SmsTrackingPage extends StatefulWidget {
  const SmsTrackingPage({super.key, this.platform});

  /// Injectable for tests.
  final SmsPlatform? platform;

  @override
  State<SmsTrackingPage> createState() => _SmsTrackingPageState();
}

class _SmsTrackingPageState extends State<SmsTrackingPage> {
  late final SmsPlatform _platform = widget.platform ?? SmsPlatform();
  bool? _granted;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _platform.hasPermission().then((granted) {
      if (mounted) setState(() => _granted = granted);
    });
  }

  Future<void> _enable() async {
    setState(() => _busy = true);
    final granted = await _platform.requestPermission();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _granted = granted;
    });
    if (granted) {
      smsTrackingSetting.value = true;
      await MethodChannelPermissions().setPersistentNotification(true);
      await _platform.setReceiverPrefs(
        trackingEnabled: true,
        silentNotifications: silentNotificationsSetting.value,
      );
    }
  }

  Future<void> _disable() async {
    smsTrackingSetting.value = false;
    await MethodChannelPermissions().setPersistentNotification(false);
    await _platform.setReceiverPrefs(
      trackingEnabled: false,
      silentNotifications: silentNotificationsSetting.value,
    );
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enabled = smsTrackingSetting.value && (_granted ?? false);
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('پیامک‌های بانکی')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: LocketIconChip(icon: Icons.sms_outlined),
            ),
            const SizedBox(height: LocketSpace.x4),
            const Text(
              'لاکت تراکنش‌ها را از پیامک بانک می‌خواند',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'برای اینکه موجودی و تراکنش‌ها خودکار ثبت شوند، لاکت به '
              'اجازه خواندن پیامک نیاز دارد. پیامک‌ها فقط روی همین '
              'گوشی پردازش می‌شوند؛ متن خام پیامک هیچ‌وقت از گوشی '
              'خارج نمی‌شود و رمز یکبارمصرف هم ذخیره نمی‌شود. هر '
              'فرستنده تازه اول برای تأیید شما می‌آید و تا تأیید '
              'نکنید تراکنشی ساخته نمی‌شود.',
              style: TextStyle(
                fontSize: 15,
                height: 1.8,
                color: LocketColors.textSecondary,
              ),
            ),
            const SizedBox(height: LocketSpace.x5),
            if (!_platform.isSupported) ...[
              // Step 9.3: honest phone-only state on Windows --
              // no dead permission button.
              const LocketCard(
                child: Row(
                  children: [
                    LocketIconChip(icon: Icons.phone_android_outlined),
                    SizedBox(width: LocketSpace.x3),
                    Expanded(
                      child: Text(
                        'خواندن پیامک بانکی فقط روی گوشی اندروید '
                        'ممکن است. در ویندوز تراکنش‌ها از راه '
                        'همگام‌سازی می‌رسند و متن خام پیامک '
                        'هیچ‌وقت از گوشی خارج نمی‌شود.',
                      ),
                    ),
                  ],
                ),
              ),
            ] else if (enabled) ...[
              const Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: LocketColors.positive,
                  ),
                  SizedBox(width: LocketSpace.x2),
                  Text('پیگیری پیامک بانکی روشن است'),
                ],
              ),
              const SizedBox(height: LocketSpace.x4),
              OutlinedButton(
                onPressed: _busy ? null : _disable,
                child: const Text('خاموش کردن پیگیری پیامک'),
              ),
            ] else ...[
              FilledButton(
                onPressed: _busy ? null : _enable,
                child: Text(
                  _busy ? 'در حال درخواست اجازه' : 'روشن کردن و دادن اجازه',
                ),
              ),
              if (_granted == false && smsTrackingSetting.value) ...[
                const SizedBox(height: LocketSpace.x3),
                const Text(
                  'اجازه پیامک داده نشده است؛ بدون آن تراکنشی ثبت نمی‌شود',
                  style: TextStyle(color: LocketColors.danger),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
