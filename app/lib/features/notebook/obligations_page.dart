import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'link_suggestions_ui.dart';
import 'obligations.dart';
import 'reminders.dart';
import 'transaction_linking.dart';

/// Debts, installments and checks (step 6.3): list with filters,
/// remaining totals and per-person net positions, detail with
/// the installment schedule and recorded payments, and an
/// editor. Amounts are integer Toman in the UI, exact Rial in
/// storage; the eye toggle hides every amount.
class ObligationsPage extends StatefulWidget {
  const ObligationsPage({super.key, this.database, this.scheduler, this.clock});

  final LocketDatabase? database;
  final ReminderScheduler? scheduler;
  final DateTime Function()? clock;

  @override
  State<ObligationsPage> createState() => _ObligationsPageState();
}

IconData obligationKindIcon(ObligationKind kind) => switch (kind) {
  ObligationKind.debt => Icons.people_outline,
  ObligationKind.installment => Icons.receipt_long_outlined,
  ObligationKind.check => Icons.description_outlined,
};

class _ObligationsPageState extends State<ObligationsPage> {
  ObligationFilter _filter = ObligationFilter.all;
  List<ObligationEntry> _entries = const [];
  List<PersonTotals> _people = const [];
  ({int iOweRial, int owedToMeRial, int netRial}) _totals = (
    iOweRial: 0,
    owedToMeRial: 0,
    netRial: 0,
  );
  bool _loading = true;

  ObligationsService? get _service => widget.database == null
      ? null
      : ObligationsService(
          widget.database!,
          clock: widget.clock,
          scheduler: widget.scheduler,
        );

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final service = _service;
    if (service == null) {
      if (mounted) setState(() => _loading = false);
      return;
    }
    final entries = await service.list(filter: _filter);
    final totals = await service.totals();
    final people = await service.perPersonTotals();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _totals = totals;
      _people = people;
      _loading = false;
    });
  }

  Future<void> _openEditor(ObligationEntry? entry) async {
    final service = _service;
    if (service == null) return;
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ObligationEditorPage(
          service: service,
          entry: entry,
          clock: widget.clock,
        ),
      ),
    );
    if (saved == true) await _reload();
  }

  Future<void> _openDetail(ObligationEntry entry) async {
    final service = _service;
    if (service == null) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ObligationDetailPage(
          service: service,
          obligationId: entry.obligation.id,
          clock: widget.clock,
        ),
      ),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: const Text('بدهی‌ها و چک‌ها')),
        body: ValueListenableBuilder<bool>(
          valueListenable: hideAmountsSetting,
          builder: (context, hidden, _) => ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              _summaryCard(hidden),
              const SizedBox(height: LocketSpace.x4),
              Wrap(
                spacing: LocketSpace.x2,
                runSpacing: LocketSpace.x2,
                children: [
                  for (final filter in ObligationFilter.values)
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: _filter == filter,
                      onSelected: (_) {
                        setState(() => _filter = filter);
                        _reload();
                      },
                    ),
                ],
              ),
              const SizedBox(height: LocketSpace.x4),
              if (_loading)
                const LocketSkeleton(height: 96)
              else if (_entries.isEmpty)
                const LocketEmptyState(
                  icon: Icons.receipt_long_outlined,
                  message:
                      'هنوز بدهی، قسط یا چکی ثبت نشده است. با دکمه '
                      'زیر اولین مورد را اضافه کن تا مانده و '
                      'سررسیدش را دنبال کنم.',
                )
              else
                for (final entry in _entries) ...[
                  _entryCard(entry, hidden),
                  const SizedBox(height: LocketSpace.x3),
                ],
              if (_people.isNotEmpty) ...[
                const SizedBox(height: LocketSpace.x2),
                const Text(
                  'حساب هر شخص',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: LocketSpace.x3),
                LocketCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < _people.length; i++) ...[
                        if (i > 0) const Divider(height: 1, indent: 16),
                        _personRow(_people[i], hidden),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: LocketSpace.x4),
              LocketButton(
                label: 'مورد جدید',
                onPressed: service == null ? null : () => _openEditor(null),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _summaryCard(bool hidden) {
    Widget row(String label, int rial, {bool bold = false}) => Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        TomanText(
          rial,
          hidden: hidden,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: bold && rial < 0 ? LocketColors.danger : null,
          ),
        ),
      ],
    );
    return LocketCard(
      child: Column(
        children: [
          row('بدهی من', _totals.iOweRial),
          const Divider(height: LocketSpace.x5),
          row('طلب من', _totals.owedToMeRial),
          const Divider(height: LocketSpace.x5),
          row(
            _totals.netRial >= 0 ? 'خالص طلب' : 'خالص بدهی',
            _totals.netRial.abs(),
            bold: true,
          ),
        ],
      ),
    );
  }

  Widget _personRow(PersonTotals person, bool hidden) {
    final net = person.netRial;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          LocketIconChip(icon: Icons.person_outline, size: 36),
          const SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  person.personName,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  net > 0
                      ? 'در مجموع طلبکارم'
                      : net < 0
                      ? 'در مجموع بدهکارم'
                      : 'حسابمان صاف است',
                  style: const TextStyle(
                    fontSize: 12,
                    color: LocketColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TomanText(
            net.abs(),
            hidden: hidden,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 4),
          const Text(
            'تومان',
            style: TextStyle(fontSize: 12, color: LocketColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _entryCard(ObligationEntry entry, bool hidden) {
    final status = entry.status;
    final danger =
        status == ObligationStatus.overdue ||
        status == ObligationStatus.bounced;
    final settled = entry.isSettled;
    return LocketCard(
      onTap: () => _openDetail(entry),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LocketIconChip(
            icon: obligationKindIcon(entry.kind),
            color: danger
                ? LocketColors.danger
                : settled
                ? LocketColors.textSecondary
                : LocketColors.accent,
          ),
          const SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.obligation.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    decoration: settled ? TextDecoration.lineThrough : null,
                    color: settled ? LocketColors.textSecondary : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  hidden ? entry.subtitleWithoutAmount : entry.subtitle,
                  style: TextStyle(
                    color: danger
                        ? LocketColors.danger
                        : LocketColors.textSecondary,
                  ),
                ),
                if (!settled && entry.paidRial > 0) ...[
                  const SizedBox(height: LocketSpace.x2),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(LocketRadius.full),
                    child: LinearProgressIndicator(
                      value: entry.totalRial == 0
                          ? 0
                          : entry.paidRial / entry.totalRial,
                      minHeight: 6,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}

/// Detail: amounts, schedule (installments), recorded payments,
/// record-payment sheet, check bounced/returned marks, edit and
/// delete.
class ObligationDetailPage extends StatefulWidget {
  const ObligationDetailPage({
    super.key,
    required this.service,
    required this.obligationId,
    this.clock,
  });

  final ObligationsService service;
  final String obligationId;
  final DateTime Function()? clock;

  @override
  State<ObligationDetailPage> createState() => _ObligationDetailPageState();
}

class _ObligationDetailPageState extends State<ObligationDetailPage> {
  ObligationEntry? _entry;
  List<LinkSuggestion> _suggestions = const [];
  bool _loading = true;

  TransactionLinkingService get _linking => TransactionLinkingService(
    widget.service.db,
    scheduler: widget.service.scheduler,
  );

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final entry = await widget.service.get(widget.obligationId);
    final suggestions = entry == null || entry.isSettled || entry.isReturned
        ? const <LinkSuggestion>[]
        : await _linking.suggestions(obligationId: widget.obligationId);
    if (!mounted) return;
    setState(() {
      _entry = entry;
      _suggestions = suggestions;
      _loading = false;
    });
  }

  /// Manual link (step 6.4): pick a bank transaction, see the
  /// effect on the remaining amount, then confirm. Different
  /// amounts are allowed; the remainder stays open.
  Future<void> _manualLink(ObligationEntry entry) async {
    final txId = await showObligationTxPicker(
      context,
      database: widget.service.db,
      entry: entry,
    );
    if (txId == null || !mounted) return;
    final candidates = await _linking.transactionsForObligation(entry);
    final chosen = candidates.where((c) => c.tx.id == txId).firstOrNull;
    if (chosen == null || !mounted) return;
    final ok = await confirmManualLink(
      context,
      targetTitle: entry.obligation.title,
      paymentRial: chosen.paymentRial,
      remainingRial: entry.remainingRial,
    );
    if (!ok || !mounted) return;
    try {
      await _linking.linkObligation(txId, entry.obligation.id);
      if (mounted) _snack('پیوند ثبت شد');
    } on StateError {
      if (mounted) _snack('این تراکنش قبلاً پیوند خورده است');
    } on ArgumentError {
      if (mounted) _snack('جهت این تراکنش با این مورد نمی‌خواند');
    }
    await _reload();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  /// Cash settlement (step 6.5, R-046): full or partial, with
  /// a Jalali payment date and optional note. Clearly labelled
  /// نقدی; no bank transaction is created.
  Future<void> _recordPayment(ObligationEntry entry) async {
    final amountController = TextEditingController(
      text: '${rialToToman(entry.nextDueRial)}',
    );
    final noteController = TextEditingController();
    var paidDate = jalaliMonthOf(entry.nowUtc);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              24 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تسویه نقدی',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: LocketSpace.x2),
                Text(
                  'مانده: ${formatToman(entry.remainingRial)} تومان. '
                  'پرداخت جزئی هم می‌شود؛ مانده باز می‌ماند. '
                  'بدون تراکنش بانکی ثبت می‌شود و موجودی بانک‌ها '
                  'تغییر نمی‌کند.',
                  style: const TextStyle(color: LocketColors.textSecondary),
                ),
                const SizedBox(height: LocketSpace.x3),
                TextField(
                  controller: amountController,
                  keyboardType: TextInputType.number,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'مبلغ پرداختی به تومان',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: LocketSpace.x3),
                OutlinedButton.icon(
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: Text(
                    'تاریخ پرداخت: '
                    '${toPersianDigits('${paidDate.day}')} '
                    '${paidDate.monthName} '
                    '${toPersianDigits('${paidDate.year}')}',
                  ),
                  onPressed: () async {
                    final picked = await showJalaliDateSheet(context, paidDate);
                    if (picked != null) {
                      setSheetState(() => paidDate = picked);
                    }
                  },
                ),
                const SizedBox(height: LocketSpace.x3),
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'توضیح (اختیاری)',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: LocketSpace.x4),
                LocketButton(
                  label: 'ثبت تسویه نقدی',
                  onPressed: () => Navigator.of(context).pop(true),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (confirmed != true) return;
    final amount = parsePersianNumber(amountController.text);
    if (amount == null) {
      if (mounted) _snack('مبلغ را درست وارد کن');
      return;
    }
    try {
      await widget.service.recordCashPayment(
        entry.obligation.id,
        amountToman: amount,
        // Noon Tehran on the picked Jalali day.
        paidAt: gregorianFromJalali(paidDate)
            .add(const Duration(hours: 12))
            .subtract(tehranOffset),
        note: noteController.text,
      );
      if (mounted) _snack('تسویه نقدی ثبت شد');
    } on ArgumentError {
      if (mounted) {
        _snack('مبلغ باید مثبت و حداکثر به اندازه مانده باشد');
      }
    }
    await _reload();
  }

  Future<void> _confirmDelete(ObligationEntry entry) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف این مورد؟'),
        content: Text('«${entry.obligation.title}» و پرداخت‌هایش حذف می‌شوند.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('انصراف'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text(
              'حذف',
              style: TextStyle(color: LocketColors.danger),
            ),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.service.delete(entry.obligation.id);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final entry = _entry;
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(
          title: Text(entry?.obligation.title ?? 'جزئیات'),
          actions: [
            if (entry != null) ...[
              IconButton(
                tooltip: 'ویرایش',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () async {
                  final saved = await Navigator.of(context).push<bool>(
                    MaterialPageRoute<bool>(
                      builder: (_) => ObligationEditorPage(
                        service: widget.service,
                        entry: entry,
                        clock: widget.clock,
                      ),
                    ),
                  );
                  if (saved == true) await _reload();
                },
              ),
              IconButton(
                tooltip: 'حذف',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => _confirmDelete(entry),
              ),
            ],
          ],
        ),
        body: ValueListenableBuilder<bool>(
          valueListenable: hideAmountsSetting,
          builder: (context, hidden, _) {
            if (_loading) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: LocketSkeleton(height: 96),
              );
            }
            if (entry == null) {
              return const LocketEmptyState(
                icon: Icons.receipt_long_outlined,
                message: 'این مورد پیدا نشد.',
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
              children: [
                _amountCard(entry, hidden),
                if (entry.kind == ObligationKind.check && !entry.isSettled) ...[
                  const SizedBox(height: LocketSpace.x3),
                  Wrap(
                    spacing: LocketSpace.x2,
                    runSpacing: LocketSpace.x2,
                    children: [
                      if (!entry.isBounced)
                        ChoiceChip(
                          label: const Text('برگشت خورد'),
                          selected: false,
                          onSelected: (_) async {
                            await widget.service.setCheckStatus(
                              entry.obligation.id,
                              'bounced',
                            );
                            await _reload();
                          },
                        ),
                      if (!entry.isReturned)
                        ChoiceChip(
                          label: const Text('برگشت داده شد'),
                          selected: false,
                          onSelected: (_) async {
                            await widget.service.setCheckStatus(
                              entry.obligation.id,
                              'returned',
                            );
                            await _reload();
                          },
                        ),
                      if (entry.isBounced || entry.isReturned)
                        ChoiceChip(
                          label: const Text('رفع برگشت'),
                          selected: false,
                          onSelected: (_) async {
                            await widget.service.setCheckStatus(
                              entry.obligation.id,
                              null,
                            );
                            await _reload();
                          },
                        ),
                    ],
                  ),
                ],
                if (_suggestions.isNotEmpty) ...[
                  const SizedBox(height: LocketSpace.x5),
                  const Text(
                    'پیشنهاد پیوند',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: LocketSpace.x3),
                  for (final suggestion in _suggestions) ...[
                    LinkSuggestionCard(
                      suggestion: suggestion,
                      onConfirm: () async {
                        await _linking.confirm(suggestion);
                        if (mounted) _snack('پیوند ثبت شد');
                        await _reload();
                      },
                      onReject: () async {
                        await _linking.reject(suggestion);
                        await _reload();
                      },
                    ),
                    const SizedBox(height: LocketSpace.x3),
                  ],
                ],
                if (entry.schedule.isNotEmpty) ...[
                  const SizedBox(height: LocketSpace.x5),
                  const Text(
                    'جدول اقساط',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: LocketSpace.x3),
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.schedule.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 16),
                          _slotRow(entry, entry.schedule[i], hidden),
                        ],
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: LocketSpace.x5),
                const Text(
                  'پرداخت‌های ثبت‌شده',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: LocketSpace.x3),
                if (entry.payments.isEmpty)
                  const Text(
                    'هنوز پرداختی ثبت نشده است.',
                    style: TextStyle(color: LocketColors.textSecondary),
                  )
                else
                  LocketCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      children: [
                        for (var i = 0; i < entry.payments.length; i++) ...[
                          if (i > 0) const Divider(height: 1, indent: 16),
                          _paymentRow(entry.payments[i], hidden),
                        ],
                      ],
                    ),
                  ),
                if (!entry.isSettled && !entry.isReturned) ...[
                  const SizedBox(height: LocketSpace.x4),
                  LocketButton(
                    label: 'تسویه نقدی',
                    onPressed: () => _recordPayment(entry),
                  ),
                  const SizedBox(height: LocketSpace.x3),
                  LocketButton(
                    label: 'پیوند با تراکنش بانکی',
                    kind: LocketButtonKind.secondary,
                    onPressed: () => _manualLink(entry),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _amountCard(ObligationEntry entry, bool hidden) {
    Widget row(String label, int rial, {bool bold = false}) => Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
        TomanText(
          rial,
          hidden: hidden,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: bold && entry.isOverdue ? LocketColors.danger : null,
          ),
        ),
      ],
    );
    final due = entry.nextDue;
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            hidden ? entry.subtitleWithoutAmount : entry.subtitle,
            style: const TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x3),
          row('مبلغ کل', entry.totalRial),
          const Divider(height: LocketSpace.x5),
          row('پرداخت‌شده', entry.paidRial),
          const Divider(height: LocketSpace.x5),
          row('مانده', entry.remainingRial, bold: true),
          if (due != null) ...[
            const SizedBox(height: LocketSpace.x3),
            Text(
              'سررسید بعدی: ${toPersianDigits('${due.day}')} '
              '${due.monthName} ${toPersianDigits('${due.year}')}',
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ],
          if (entry.obligation.bankName != null) ...[
            const SizedBox(height: 4),
            Text(
              'بانک یا وام‌دهنده: ${entry.obligation.bankName}',
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ],
          if (entry.obligation.serialTail != null) ...[
            const SizedBox(height: 4),
            Text(
              'شماره چک: …${toPersianDigits(entry.obligation.serialTail!)}',
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ],
          if (entry.obligation.note != null) ...[
            const SizedBox(height: 4),
            Text(
              entry.obligation.note!,
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ],
        ],
      ),
    );
  }

  Widget _slotRow(ObligationEntry entry, InstallmentSlot slot, bool hidden) {
    final today = jalaliMonthOf(entry.nowUtc);
    final overdue =
        !slot.isPaid && jalaliDayNumber(slot.due) < jalaliDayNumber(today);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(
            slot.isPaid
                ? Icons.check_circle_outline
                : overdue
                ? Icons.error_outline
                : Icons.schedule_outlined,
            color: slot.isPaid
                ? LocketColors.positive
                : overdue
                ? LocketColors.danger
                : LocketColors.textSecondary,
          ),
          const SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '\u200fقسط ${toPersianDigits('${slot.index + 1}')} از '
                  '${toPersianDigits('${entry.schedule.length}')}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    decoration: slot.isPaid ? TextDecoration.lineThrough : null,
                  ),
                ),
                Text(
                  '\u200f${toPersianDigits('${slot.due.day}')} '
                  '${slot.due.monthName} '
                  '${toPersianDigits('${slot.due.year}')}'
                  '${slot.isPartial ? '، بخشی پرداخت شده' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: overdue
                        ? LocketColors.danger
                        : LocketColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          TomanText(
            slot.isPaid ? slot.amountRial : slot.remainingRial,
            hidden: hidden,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 4),
          const Text(
            'تومان',
            style: TextStyle(fontSize: 12, color: LocketColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _paymentRow(ObligationPayment payment, bool hidden) {
    final local = payment.paidAt.toUtc().add(tehranOffset);
    final j = jalaliFromGregorian(local);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          const LocketIconChip(icon: Icons.payments_outlined, size: 36),
          const SizedBox(width: LocketSpace.x3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TomanText(
                  payment.amountRial,
                  hidden: hidden,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '\u200f${toPersianDigits('${j.day}')} ${j.monthName} '
                  '${toPersianDigits('${j.year}')}، '
                  '${payment.settleKind == 'bank' ? 'بانکی' : 'نقدی'}'
                  '${payment.note != null ? '، ${payment.note}' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: LocketColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: payment.linkedTransactionId != null
                ? 'برداشتن پیوند'
                : 'واگردانی پرداخت',
            icon: const Icon(Icons.undo_outlined),
            onPressed: () async {
              if (payment.linkedTransactionId != null) {
                await _linking.unlinkObligationPayment(payment.id);
                if (mounted) _snack('پیوند برداشته شد و مانده برگشت');
              } else {
                await widget.service.deletePayment(payment.id);
                if (mounted) _snack('پرداخت واگردانده شد');
              }
              await _reload();
            },
          ),
        ],
      ),
    );
  }
}

/// Parses an owner-typed number in Persian, Arabic or Latin
/// digits, ignoring thousand separators.
int? parsePersianNumber(String text) {
  var s = text.trim().replaceAll('٬', '').replaceAll(',', '');
  s = s.replaceAllMapped(RegExp(r'[۰-۹]'), (m) {
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    return '${fa.indexOf(m.group(0)!)}';
  });
  s = s.replaceAllMapped(RegExp(r'[٠-٩]'), (m) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    return '${ar.indexOf(m.group(0)!)}';
  });
  return int.tryParse(s);
}

/// Jalali date picker sheet (year stepper, month/day grids),
/// shared by the obligation editor and the cash-settlement
/// sheet (step 6.5).
Future<JalaliDate?> showJalaliDateSheet(
  BuildContext context,
  JalaliDate initial,
) {
  var year = initial.year;
  var month = initial.month;
  var day = initial.day;
  return showModalBottomSheet<JalaliDate>(
    context: context,
    isScrollControlled: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setSheetState) {
        final days = jalaliMonthDays(year, month);
        if (day > days) day = days;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تاریخ شمسی',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: LocketSpace.x3),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'سال قبل',
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => setSheetState(() => year--),
                    ),
                    Text(
                      toPersianDigits('$year'),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    IconButton(
                      tooltip: 'سال بعد',
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setSheetState(() => year++),
                    ),
                  ],
                ),
                Wrap(
                  spacing: LocketSpace.x2,
                  runSpacing: LocketSpace.x2,
                  children: [
                    for (var m = 1; m <= 12; m++)
                      ChoiceChip(
                        label: Text(JalaliDate.monthNames[m - 1]),
                        selected: month == m,
                        onSelected: (_) => setSheetState(() => month = m),
                      ),
                  ],
                ),
                const SizedBox(height: LocketSpace.x3),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (var d = 1; d <= days; d++)
                      ChoiceChip(
                        label: Text(toPersianDigits('$d')),
                        selected: day == d,
                        onSelected: (_) => setSheetState(() => day = d),
                      ),
                  ],
                ),
                const SizedBox(height: LocketSpace.x4),
                LocketButton(
                  label: 'تأیید تاریخ',
                  onPressed: () =>
                      Navigator.of(context).pop(JalaliDate(year, month, day)),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Create/edit one obligation. The five type chips map to
/// kind + direction; installment plans add count and interval,
/// checks add bank and serial tail.
class ObligationEditorPage extends StatefulWidget {
  const ObligationEditorPage({
    super.key,
    required this.service,
    this.entry,
    this.clock,
  });

  final ObligationsService service;
  final ObligationEntry? entry;
  final DateTime Function()? clock;

  @override
  State<ObligationEditorPage> createState() => _ObligationEditorPageState();
}

enum _EditorType {
  debt('بدهی من', ObligationKind.debt, ObligationDirection.owe),
  claim('طلب من', ObligationKind.debt, ObligationDirection.owed),
  installment('اقساط', ObligationKind.installment, ObligationDirection.owe),
  checkIssued('چک صادره', ObligationKind.check, ObligationDirection.owe),
  checkReceived('چک دریافتی', ObligationKind.check, ObligationDirection.owed);

  const _EditorType(this.label, this.kind, this.direction);
  final String label;
  final ObligationKind kind;
  final ObligationDirection direction;
}

class _ObligationEditorPageState extends State<ObligationEditorPage> {
  late _EditorType _type;
  late final TextEditingController _title;
  late final TextEditingController _person;
  late final TextEditingController _amount;
  late final TextEditingController _count;
  late final TextEditingController _bank;
  late final TextEditingController _serial;
  late final TextEditingController _note;
  late int _year;
  late int _month;
  late int _day;
  late int _intervalMonths;
  bool _saving = false;

  bool get _isNew => widget.entry == null;

  @override
  void initState() {
    super.initState();
    final o = widget.entry?.obligation;
    final now = (widget.clock?.call() ?? DateTime.now().toUtc()).add(
      tehranOffset,
    );
    final nextMonth = jalaliFromGregorian(now.add(const Duration(days: 30)));
    _type = o == null
        ? _EditorType.debt
        : _EditorType.values.firstWhere(
            (t) => t.kind.name == o.kind && t.direction.name == o.direction,
            orElse: () => _EditorType.debt,
          );
    _title = TextEditingController(text: o?.title ?? '');
    _person = TextEditingController(text: o?.personName ?? '');
    _amount = TextEditingController(
      text: o == null ? '' : '${rialToToman(o.totalRial)}',
    );
    _count = TextEditingController(text: '${o?.installmentCount ?? 12}');
    _bank = TextEditingController(text: o?.bankName ?? '');
    _serial = TextEditingController(text: o?.serialTail ?? '');
    _note = TextEditingController(text: o?.note ?? '');
    _year = o?.dueYear ?? nextMonth.year;
    _month = o?.dueMonth ?? nextMonth.month;
    _day = o?.dueDay ?? nextMonth.day;
    _intervalMonths = o?.intervalMonths ?? 1;
  }

  @override
  void dispose() {
    _title.dispose();
    _person.dispose();
    _amount.dispose();
    _count.dispose();
    _bank.dispose();
    _serial.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = parsePersianNumber(_amount.text);
    if (_title.text.trim().isEmpty) {
      _snack('عنوان را بنویس');
      return;
    }
    if (amount == null || amount <= 0) {
      _snack('مبلغ به تومان را درست وارد کن');
      return;
    }
    final count = parsePersianNumber(_count.text);
    if (_type.kind == ObligationKind.installment &&
        (count == null || count < 1)) {
      _snack('تعداد اقساط را درست وارد کن');
      return;
    }
    setState(() => _saving = true);
    final draft = ObligationDraft(
      kind: _type.kind,
      direction: _type.direction,
      title: _title.text,
      personName: _person.text,
      totalToman: amount,
      dueYear: _year,
      dueMonth: _month,
      dueDay: _day,
      installmentCount: count,
      intervalMonths: _intervalMonths,
      bankName: _bank.text,
      serialTail: _serial.text,
      note: _note.text,
    );
    try {
      if (_isNew) {
        await widget.service.create(draft);
      } else {
        await widget.service.update(widget.entry!.obligation.id, draft);
      }
    } on ArgumentError {
      if (mounted) {
        setState(() => _saving = false);
        _snack('مبلغ کل نمی‌تواند از پرداخت‌شده کمتر شود');
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickDate() async {
    final picked = await showJalaliDateSheet(
      context,
      JalaliDate(_year, _month, _day),
    );
    if (picked != null && mounted) {
      setState(() {
        _year = picked.year;
        _month = picked.month;
        _day = picked.day;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateLabel =
        '\u200f${toPersianDigits('$_day')} '
        '${JalaliDate.monthNames[_month - 1]} '
        '${toPersianDigits('$_year')}';
    final isInstallment = _type.kind == ObligationKind.installment;
    final isCheck = _type.kind == ObligationKind.check;
    return LocketWideCap(
      child: Scaffold(
        appBar: AppBar(title: Text(_isNew ? 'مورد جدید' : 'ویرایش مورد')),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: LocketButton(
              label: 'ذخیره',
              loading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [
            const Text(
              'نوع مورد',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x2),
            Wrap(
              spacing: LocketSpace.x2,
              runSpacing: LocketSpace.x2,
              children: [
                for (final type in _EditorType.values)
                  ChoiceChip(
                    avatar: Icon(obligationKindIcon(type.kind), size: 18),
                    label: Text(type.label),
                    selected: _type == type,
                    onSelected: (_) => setState(() => _type = type),
                  ),
              ],
            ),
            const SizedBox(height: LocketSpace.x4),
            TextField(
              controller: _title,
              decoration: const InputDecoration(
                labelText: 'عنوان',
                hintText: 'مثلاً وام خودرو یا بدهی به علی',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: LocketSpace.x3),
            TextField(
              controller: _person,
              decoration: const InputDecoration(
                labelText: 'نام شخص (اختیاری)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: LocketSpace.x3),
            TextField(
              controller: _amount,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: isInstallment
                    ? 'مبلغ کل اقساط به تومان'
                    : 'مبلغ به تومان',
                border: const OutlineInputBorder(),
              ),
            ),
            if (isInstallment) ...[
              const SizedBox(height: LocketSpace.x3),
              TextField(
                controller: _count,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'تعداد اقساط',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: LocketSpace.x3),
              const Text(
                'فاصله اقساط',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: LocketSpace.x2),
              Wrap(
                spacing: LocketSpace.x2,
                runSpacing: LocketSpace.x2,
                children: [
                  for (final (months, label) in const [
                    (1, 'هر ماه'),
                    (2, 'هر دو ماه'),
                    (3, 'هر سه ماه'),
                    (6, 'هر شش ماه'),
                  ])
                    ChoiceChip(
                      label: Text(label),
                      selected: _intervalMonths == months,
                      onSelected: (_) =>
                          setState(() => _intervalMonths = months),
                    ),
                ],
              ),
            ],
            if (isCheck || isInstallment) ...[
              const SizedBox(height: LocketSpace.x3),
              TextField(
                controller: _bank,
                decoration: InputDecoration(
                  labelText: isCheck
                      ? 'بانک چک (اختیاری)'
                      : 'بانک یا وام‌دهنده (اختیاری)',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
            if (isCheck) ...[
              const SizedBox(height: LocketSpace.x3),
              TextField(
                controller: _serial,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'چند رقم آخر شماره چک (اختیاری)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: LocketSpace.x4),
            LocketCard(
              onTap: _pickDate,
              child: Row(
                children: [
                  const LocketIconChip(icon: Icons.calendar_month_outlined),
                  const SizedBox(width: LocketSpace.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isInstallment ? 'سررسید قسط اول' : 'تاریخ سررسید',
                          style: const TextStyle(
                            color: LocketColors.textSecondary,
                          ),
                        ),
                        Text(
                          dateLabel,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
            const SizedBox(height: LocketSpace.x3),
            TextField(
              controller: _note,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'توضیح (اختیاری)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: LocketSpace.x3),
            const Text(
              'برای سررسید، خودکار یک یادآوری یک روز قبل ساخته '
              'می‌شود. مبلغ‌ها به تومان وارد می‌شوند.',
              style: TextStyle(fontSize: 12, color: LocketColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
