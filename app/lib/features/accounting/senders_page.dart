import 'dart:async' show unawaited;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../../ui/motion.dart';
import 'accounts_page.dart' show jalaliDateTimeLabel;
import 'sender_approval.dart';
import 'sms_inbox.dart';

/// Real SMS sender approval screen (step 5.3, R-010/R-021),
/// replacing the sample page. Pending senders wait here with a
/// parsed preview (amount in Toman + masked tail only, never raw
/// SMS); nothing is tracked until the owner approves. Rejected
/// senders live in their own section and can be approved or
/// restored from there; approved senders can be revoked.
class SmsSendersPage extends StatefulWidget {
  const SmsSendersPage({super.key, this.database});

  /// Encrypted database opened at unlock; null in sample tests.
  final LocketDatabase? database;

  @override
  State<SmsSendersPage> createState() => _SmsSendersPageState();
}

class _SmsSendersPageState extends State<SmsSendersPage> {
  Map<SenderStatus, List<SenderReview>>? _review;
  bool _busy = false;

  SenderApprovalService? get _service =>
      widget.database == null ? null : SenderApprovalService(widget.database!);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = _service;
    if (service == null) return;
    final review = await service.review();
    if (mounted) setState(() => _review = review);
  }

  Future<void> _act(
    Future<String> Function(SenderApprovalService) action,
  ) async {
    final service = _service;
    if (service == null || _busy) return;
    setState(() => _busy = true);
    try {
      final message = await action(service);
      // Approval state drives which senders may notify (audit);
      // best effort, never blocks the owner's tap feedback.
      unawaited(syncReceiverPrefs(widget.database));
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(message)));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final review = _review;
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: (56 * MediaQuery.textScalerOf(context).scale(1)).clamp(
            56,
            112,
          ),
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('فرستنده‌های پیامک'),
              Text(
                'تأیید و رد فرستنده‌های بانکی',
                style: TextStyle(
                  fontSize: 12,
                  color: LocketColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        body: widget.database == null
            ? const Center(
                child: LocketEmptyState(
                  icon: Icons.sms_outlined,
                  message: 'برای دیدن فرستنده‌ها، اول قفل برنامه را باز کنید.',
                ),
              )
            : review == null
            ? Center(
                child: Semantics(
                  label: 'در حال بارگذاری',
                  child: const CircularProgressIndicator(),
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  const Padding(
                    padding: EdgeInsets.only(bottom: 4),
                    child: Text(
                      'تا وقتی فرستنده‌ای را تأیید نکنید، پیامک‌هایش '
                      'به‌عنوان تراکنش ثبت نمی‌شوند.',
                      style: TextStyle(
                        color: LocketColors.textSecondary,
                        height: 1.7,
                      ),
                    ),
                  ),
                  _sectionTitle('در انتظار تأیید'),
                  if (review[SenderStatus.pending]!.isEmpty)
                    const LocketEmptyState(
                      icon: Icons.mark_email_read_outlined,
                      message: 'فرستنده‌ای در انتظار تأیید نیست.',
                    )
                  else
                    _card([
                      for (final item in review[SenderStatus.pending]!)
                        _pendingTile(item),
                    ]),
                  _sectionTitle('تأییدشده'),
                  if (review[SenderStatus.approved]!.isEmpty)
                    const LocketEmptyState(
                      icon: Icons.sms_outlined,
                      message: 'هنوز فرستنده‌ای تأیید نشده است.',
                    )
                  else
                    _card([
                      for (final item in review[SenderStatus.approved]!)
                        _approvedTile(item),
                    ]),
                  if (review[SenderStatus.rejected]!.isNotEmpty) ...[
                    _sectionTitle('ردشده'),
                    _card([
                      for (final item in review[SenderStatus.rejected]!)
                        _rejectedTile(item),
                    ]),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(
      title,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );

  Widget _card(List<Widget> tiles) => LocketCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < tiles.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 56),
          tiles[i],
        ],
      ],
    ),
  );

  String _subtitle(SenderReview item) => senderReviewDetails(item);

  Widget _senderTitle(SenderReview item) => Directionality(
    textDirection: TextDirection.ltr,
    child: Text(item.sender.senderId, textAlign: TextAlign.right),
  );

  // R-087: swipe shortcut (labelled buttons stay primary):
  // one side approves, the other rejects; card springs back.
  Widget _pendingTile(SenderReview item) => LocketSwipeAction(
    dismissKey: ValueKey('sender-swipe-${item.sender.senderId}'),
    startAction: _busy
        ? null
        : (
            icon: Icons.check_circle_outline,
            label: 'تأیید',
            color: LocketColors.positive,
            run: () => _act((s) async {
              final recorded = await s.approve(item.sender.senderId);
              return recorded == 0
                  ? 'فرستنده تأیید شد؛ ردیابی از حالا فعال است.'
                  : 'فرستنده تأیید شد و '
                        '${toPersianDigits('$recorded')} تراکنش ثبت شد.';
            }),
          ),
    endAction: _busy
        ? null
        : (
            icon: Icons.cancel_outlined,
            label: 'رد',
            color: LocketColors.danger,
            run: () => _act((s) async {
              await s.reject(item.sender.senderId);
              return 'فرستنده رد شد و در بخش ردشده می‌ماند.';
            }),
          ),
    child: ListTile(
      leading: const LocketIconChip(
        icon: Icons.sms_outlined,
        color: LocketColors.warning,
      ),
      title: _senderTitle(item),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_subtitle(item)),
          const SizedBox(height: 8),
          // Labeled buttons: bare check/cross icons left the owner
          // guessing which was which (R-068). They sit under the
          // text so the preview line keeps the full width.
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _act((s) async {
                        await s.reject(item.sender.senderId);
                        return 'فرستنده رد شد و در بخش ردشده می‌ماند.';
                      }),
                style: TextButton.styleFrom(
                  foregroundColor: LocketColors.danger,
                ),
                child: const Text('رد'),
              ),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => _act((s) async {
                        final recorded = await s.approve(item.sender.senderId);
                        return recorded == 0
                            ? 'فرستنده تأیید شد؛ ردیابی از حالا فعال است.'
                            : 'فرستنده تأیید شد و '
                                  '${toPersianDigits('$recorded')} تراکنش ثبت شد.';
                      }),
                style: FilledButton.styleFrom(
                  backgroundColor: LocketColors.positive,
                  foregroundColor: LocketColors.onColor,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                child: const Text('تأیید'),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _approvedTile(SenderReview item) => ListTile(
    leading: const LocketIconChip(
      icon: Icons.sms_outlined,
      color: LocketColors.positive,
    ),
    title: _senderTitle(item),
    subtitle: Text('ردیابی فعال است\n${senderReviewDetails(item)}'),
    trailing: TextButton(
      onPressed: _busy
          ? null
          : () => _act((s) async {
              await s.revoke(item.sender.senderId);
              return 'تأیید فرستنده لغو شد؛ ردیابی متوقف شد.';
            }),
      style: TextButton.styleFrom(foregroundColor: LocketColors.danger),
      child: const Text('لغو تأیید'),
    ),
  );

  Widget _rejectedTile(SenderReview item) => ListTile(
    leading: const LocketIconChip(
      icon: Icons.block_outlined,
      color: LocketColors.danger,
    ),
    title: _senderTitle(item),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('پیامک‌هایش ثبت نمی‌شوند\n${senderReviewDetails(item)}'),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _act((s) async {
                      await s.restore(item.sender.senderId);
                      return 'فرستنده به بخش در انتظار تأیید برگشت.';
                    }),
              child: const Text('بازگردانی'),
            ),
            FilledButton(
              onPressed: _busy
                  ? null
                  : () => _act((s) async {
                      final recorded = await s.approve(item.sender.senderId);
                      return recorded == 0
                          ? 'فرستنده تأیید شد؛ ردیابی از حالا فعال است.'
                          : 'فرستنده تأیید شد و '
                                '${toPersianDigits('$recorded')} تراکنش ثبت شد.';
                    }),
              style: FilledButton.styleFrom(
                backgroundColor: LocketColors.positive,
                foregroundColor: LocketColors.onColor,
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              child: const Text('تأیید'),
            ),
          ],
        ),
      ],
    ),
  );
}

/// Rich detected-bank details (R-082): last balance + its date,
/// latest transaction, count and masked tail, so the owner can
/// tell which bank a sender is. Hide-amounts masks money + tail.
String senderReviewDetails(SenderReview item) {
  final bank = bankDisplayName(item.sender.bank);
  final hidden = hideAmountsSetting.value;
  final lines = <String>[bank];
  if (item.lastBalanceRial != null) {
    final when = item.lastBalanceAt == null
        ? ''
        : ' (${jalaliDateTimeLabel(item.lastBalanceAt!)})';
    lines.add(
      hidden
          ? 'آخرین موجودی: •••• تومان$when'
          : 'آخرین موجودی: ${formatToman(item.lastBalanceRial!)} تومان$when',
    );
  }
  if (item.previewAmountRial != null && !hidden) {
    final dir = item.previewAmountRial! >= 0 ? 'واریز' : 'برداشت';
    lines.add(
      'آخرین تراکنش: $dir ${formatToman(item.previewAmountRial!.abs())} تومان',
    );
  }
  final meta = <String>[
    '${toPersianDigits('${item.transactionCount}')} تراکنش',
    if (item.latestAt != null)
      'آخرین پیامک: ${jalaliDateTimeLabel(item.latestAt!)}',
    if (item.previewTail != null && !hidden)
      'حساب ••••${toPersianDigits(item.previewTail!)}',
  ];
  lines.add(meta.join('، '));
  return lines.join('\n');
}
