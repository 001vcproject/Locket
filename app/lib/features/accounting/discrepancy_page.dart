import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'reconciliation.dart';
import 'sender_approval.dart';

/// Real discrepancy review screen (step 5.5, R-022/R-041),
/// replacing the sample page. A discrepancy means the balance
/// chain expected one balance and the bank SMS reported another
/// (usually a missing SMS). Nothing is fixed silently: the owner
/// confirms the system-computed adjustment, marks it reviewed,
/// or rejects it -- and every decision can be undone.
class DiscrepancyPage extends StatefulWidget {
  const DiscrepancyPage({super.key, this.database});

  /// Encrypted database opened at unlock; null in sample tests.
  final LocketDatabase? database;

  @override
  State<DiscrepancyPage> createState() => _DiscrepancyPageState();
}

class _DiscrepancyPageState extends State<DiscrepancyPage> {
  List<DiscrepancyReview>? _reviews;
  bool _busy = false;

  ReconciliationService? get _service =>
      widget.database == null ? null : ReconciliationService(widget.database!);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final service = _service;
    if (service == null) return;
    final reviews = await service.review();
    if (mounted) setState(() => _reviews = reviews);
  }

  Future<void> _act(
    Future<String> Function(ReconciliationService) action,
  ) async {
    final service = _service;
    if (service == null || _busy) return;
    setState(() => _busy = true);
    try {
      final message = await action(service);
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

  Future<void> _confirmAdjustment(DiscrepancyReview review) async {
    final diff = review.discrepancy.diffRial;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تأیید اصلاح موجودی'),
        content: Text(
          'یک تراکنش اصلاحی به اندازه اختلاف ثبت می‌شود تا زنجیره '
          'موجودی کامل شود. مبلغ را لاکت حساب کرده و شما چیزی وارد '
          'نمی‌کنید. هر وقت بخواهید می‌توانید واگردانی کنید.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تأیید اصلاح'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _act((service) async {
      final done = await service.acceptAdjustment(review.discrepancy.id);
      return done
          ? 'موجودی اصلاح شد'
          : 'اصلاح انجام نشد؛ مغایرت را دوباره بررسی کنید';
    });
    // diff is shown on the card itself; keep the dialog amount-free
    // when amounts are hidden.
    assert(diff != 0);
  }

  String _statusLabel(String status) => switch (status) {
    'reviewed' => 'بررسی شد',
    'rejected' => 'اصلاح رد شد',
    'adjusted' => 'اصلاح شد',
    'resolved' => 'با پیامک تازه کامل شد',
    _ => 'در انتظار بررسی',
  };

  @override
  Widget build(BuildContext context) {
    final reviews = _reviews;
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
              Text('بازبینی مغایرت‌ها'),
              Text(
                'اصلاح موجودی فقط با تأیید شما',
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
                  icon: Icons.fact_check_outlined,
                  message: 'برای دیدن مغایرت‌ها، اول قفل برنامه را باز کنید.',
                ),
              )
            : reviews == null
            ? Center(
                child: Semantics(
                  label: 'در حال بارگذاری',
                  child: const CircularProgressIndicator(),
                ),
              )
            : reviews.isEmpty
            ? const Center(
                child: LocketEmptyState(
                  icon: Icons.verified_outlined,
                  message: 'مغایرتی برای بازبینی نیست. زنجیره موجودی کامل است.',
                ),
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(
                  LocketSpace.x4,
                  LocketSpace.x4,
                  LocketSpace.x4,
                  96,
                ),
                children: [
                  for (final review in reviews) ...[
                    _card(review),
                    const SizedBox(height: LocketSpace.x3),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _card(DiscrepancyReview review) {
    final disc = review.discrepancy;
    final status = discrepancyStatusOf(disc.status);
    final bank = bankDisplayName(review.account.bank);
    final tail = review.account.accountTail;
    final hidden = hideAmountsSetting.value;
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'مغایرت موجودی $bank${tail == null ? '' : ' ••••$tail'}',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                _statusLabel(disc.status),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: status == DiscrepancyStatus.open
                      ? LocketColors.warning
                      : LocketColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x2),
          Text(
            disc.kind == DiscrepancyKind.duplicate.name
                ? 'این تراکنش شبیه تراکنش قبلی است و شاید تکراری باشد.'
                : 'احتمالاً یک پیامک بانکی نرسیده یا خوانده نشده است.',
            style: const TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x3),
          _amountRow('موجودی مورد انتظار', disc.expectedRial, hidden),
          _amountRow('موجودی اعلام‌شده بانک', disc.actualRial, hidden),
          _amountRow('اختلاف', disc.diffRial, hidden, emphasize: true),
          const SizedBox(height: LocketSpace.x4),
          if (status == DiscrepancyStatus.open) ...[
            LocketButton(
              label: 'تأیید اصلاح',
              onPressed: _busy ? null : () => _confirmAdjustment(review),
            ),
            const SizedBox(height: LocketSpace.x2),
            Row(
              children: [
                Expanded(
                  child: LocketButton(
                    label: 'بررسی شد',
                    kind: LocketButtonKind.secondary,
                    onPressed: _busy
                        ? null
                        : () => _act((service) async {
                            await service.markReviewed(disc.id);
                            return 'به‌عنوان بررسی‌شده ثبت شد';
                          }),
                  ),
                ),
                const SizedBox(width: LocketSpace.x3),
                Expanded(
                  child: LocketButton(
                    label: 'رد اصلاح',
                    kind: LocketButtonKind.secondary,
                    onPressed: _busy
                        ? null
                        : () => _act((service) async {
                            await service.rejectAdjustment(disc.id);
                            return 'اصلاح رد شد';
                          }),
                  ),
                ),
              ],
            ),
          ] else if (status != DiscrepancyStatus.resolved)
            LocketButton(
              label: 'واگردانی',
              kind: LocketButtonKind.secondary,
              onPressed: _busy
                  ? null
                  : () => _act((service) async {
                      final done = await service.undo(disc.id);
                      return done ? 'واگردانی شد' : 'واگردانی انجام نشد';
                    }),
            ),
        ],
      ),
    );
  }

  Widget _amountRow(
    String label,
    int rial,
    bool hidden, {
    bool emphasize = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: LocketColors.textSecondary,
                fontWeight: emphasize ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          TomanText(
            rial,
            hidden: hidden,
            showPlus: emphasize,
            style: TextStyle(
              fontSize: emphasize ? 18 : 15,
              fontWeight: emphasize ? FontWeight.w800 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
