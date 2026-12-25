/// Import page (step 5.4, R-026): scans the last 3 months of the
/// phone SMS inbox, shows live progress and the result counts.
/// Approved senders become transactions; unknown senders are
/// discovered for approval and create nothing until approved
/// (R-010). Cancelling is safe: re-running merges duplicates.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'sms_import.dart';
import 'sms_inbox.dart';

class SmsImportPage extends StatefulWidget {
  const SmsImportPage({super.key, this.database, this.provider, this.platform});

  final LocketDatabase? database;

  /// Injectable for tests.
  final SmsInboxProvider? provider;

  /// Injectable for tests; defaults to the real platform check.
  final SmsPlatform? platform;

  @override
  State<SmsImportPage> createState() => _SmsImportPageState();
}

class _SmsImportPageState extends State<SmsImportPage> {
  SmsImportResult? _progress;
  SmsImportResult? _result;
  SmsImportCancel? _cancel;
  bool _running = false;
  bool? _granted;

  /// Import reads the phone inbox, so it is Android-only
  /// (step 9.3). An injected provider (tests) counts as supported
  /// unless a platform override says otherwise.
  bool get _supported =>
      widget.platform?.isSupported ??
      (widget.provider != null || SmsPlatform().isSupported);

  @override
  void initState() {
    super.initState();
    (widget.platform ?? SmsPlatform()).hasPermission().then((granted) {
      if (mounted) setState(() => _granted = granted);
    });
  }

  Future<void> _start() async {
    final db = widget.database;
    if (db == null || _running) return;
    final cancel = SmsImportCancel();
    setState(() {
      _running = true;
      _cancel = cancel;
      _result = null;
      _progress = const SmsImportResult();
    });
    final service = SmsImportService(
      db,
      widget.provider ?? PlatformSmsInboxProvider(),
    );
    final result = await service.run(
      cancel: cancel,
      onProgress: (progress) {
        if (mounted) setState(() => _progress = progress);
      },
    );
    if (!mounted) return;
    setState(() {
      _running = false;
      _result = result;
      _progress = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final counts = _result ?? _progress;
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('وارد کردن پیامک‌های بانکی')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            const Align(
              alignment: AlignmentDirectional.centerStart,
              child: LocketIconChip(icon: Icons.download_outlined),
            ),
            const SizedBox(height: LocketSpace.x4),
            const Text(
              'پیامک‌های سه ماه اخیر',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'لاکت پیامک‌های بانکی سه ماه اخیر گوشی را بررسی می‌کند. '
              'فرستنده‌های تأییدشده به تراکنش تبدیل می‌شوند و '
              'فرستنده‌های تازه برای تأیید شما می‌آیند؛ تا تأیید '
              'نکنید تراکنشی ساخته نمی‌شود. متن خام پیامک ذخیره '
              'نمی‌شود و از گوشی خارج نمی‌شود. وارد کردن دوباره '
              'بی‌خطر است؛ پیامک‌های تکراری دوباره ثبت نمی‌شوند.',
              style: TextStyle(
                fontSize: 15,
                height: 1.8,
                color: LocketColors.textSecondary,
              ),
            ),
            const SizedBox(height: LocketSpace.x5),
            if (!_supported)
              const LocketCard(
                child: Row(
                  children: [
                    LocketIconChip(icon: Icons.phone_android_outlined),
                    SizedBox(width: LocketSpace.x3),
                    Expanded(
                      child: Text(
                        'وارد کردن پیامک فقط روی گوشی اندروید ممکن '
                        'است. در ویندوز تراکنش‌ها از راه '
                        'همگام‌سازی می‌رسند.',
                      ),
                    ),
                  ],
                ),
              )
            else if (widget.database == null)
              const Text(
                'وارد کردن پیامک فقط روی گوشی اندروید ممکن است',
                style: TextStyle(color: LocketColors.textSecondary),
              )
            else if (_granted == false && !smsTrackingSetting.value)
              const Text(
                'اول از «پیامک‌های بانکی» اجازه خواندن پیامک را بدهید',
                style: TextStyle(color: LocketColors.danger),
              )
            else if (_running) ...[
              LinearProgressIndicator(value: counts?.fraction),
              const SizedBox(height: LocketSpace.x4),
              OutlinedButton(
                onPressed: () => _cancel?.cancel(),
                child: const Text('لغو وارد کردن'),
              ),
            ] else
              FilledButton(
                onPressed: _start,
                child: Text(
                  _result == null
                      ? 'شروع وارد کردن سه ماه اخیر'
                      : 'وارد کردن دوباره',
                ),
              ),
            if (counts != null) ...[
              const SizedBox(height: LocketSpace.x5),
              Text(
                _running
                    ? 'در حال بررسی پیامک‌ها'
                    : counts.cancelled
                    ? 'وارد کردن لغو شد؛ ادامه‌اش با اجرای دوباره ممکن است'
                    : 'وارد کردن تمام شد',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: LocketSpace.x3),
              LocketCard(
                child: Column(
                  children: [
                    _countRow(
                      counts.total == null
                          ? 'پیامک بررسی‌شده'
                          : 'پیامک بررسی‌شده از ${counts.total}',
                      counts.scanned,
                    ),
                    _countRow('تراکنش ثبت‌شده', counts.imported),
                    _countRow('تکراری ردشده', counts.duplicates),
                    _countRow(
                      'فرستنده تازه برای تأیید',
                      counts.newPendingSenders,
                    ),
                    _countRow('در انتظار تأیید فرستنده', counts.pendingItems),
                    _countRow('خوانده‌نشده در بازبینی', counts.unparsed),
                    _countRow('فرستنده ردشده ردشده', counts.rejectedSkipped),
                  ],
                ),
              ),
              if (counts.newPendingSenders > 0) ...[
                const SizedBox(height: LocketSpace.x3),
                const Text(
                  'فرستنده‌های تازه را در «فرستنده‌های پیامک» تأیید کنید '
                  'تا تراکنش‌هایشان ثبت شود',
                  style: TextStyle(color: LocketColors.textSecondary),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _countRow(String label, int value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          toPersianDigits('$value'),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}
