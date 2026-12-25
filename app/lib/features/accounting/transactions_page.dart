/// Real transaction list + detail (step 5.7, R-023/R-024/R-025).
///
/// Replaces the sample transactions surface: rows come from the
/// encrypted database, grouped by Jalali day, with search and
/// account/direction/category filters and paging. The detail
/// sheet shows amount, fee, balance after, bank/account tail,
/// Jalali date/time, type/channel/description, the category
/// picker (with the learning suggestion as an accept chip and
/// owner add/rename/hide), predefined + free-text reason, and
/// internal-transfer status with unmark. Amounts are integer
/// Toman; the eye hides them here too.
library;

import 'dart:async';

import 'package:drift/drift.dart' show BooleanExpressionOperators;
import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'accounts.dart';
import 'accounts_page.dart' show jalaliDateTimeLabel;
import 'banks.dart';
import '../notebook/link_suggestions_ui.dart';
import '../notebook/transaction_linking.dart';
import 'categories.dart';
import 'transactions.dart';

/// Standalone page (pushed from Home/search later).
class TransactionsPage extends StatelessWidget {
  const TransactionsPage({super.key, required this.database});

  final LocketDatabase database;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: LocketColors.canvas,
      appBar: AppBar(
        backgroundColor: LocketColors.canvas,
        title: const Text('تراکنش‌ها'),
      ),
      body: LocketWideCap(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
          children: [TransactionsView(database: database)],
        ),
      ),
    );
  }
}

/// Embeddable list used by the Accounts tab segment.
class TransactionsView extends StatefulWidget {
  const TransactionsView({super.key, required this.database});

  final LocketDatabase database;

  @override
  State<TransactionsView> createState() => _TransactionsViewState();
}

class _TransactionsViewState extends State<TransactionsView> {
  static const _pageSize = 50;

  TxFilter _filter = const TxFilter();
  List<TxRow> _rows = const [];
  List<BankAccount> _accounts = const [];
  List<TxCategory> _categories = const [];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  final _search = TextEditingController();
  Timer? _searchDebounce;
  int _loadGeneration = 0;
  bool _detectedTransfers = false;

  TransactionsService get _service => TransactionsService(widget.database);

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({required bool reset}) async {
    if (!reset && (_loadingMore || _rows.length >= _total)) return;
    final generation = ++_loadGeneration;
    setState(() {
      if (reset) {
        _loading = true;
      } else {
        _loadingMore = true;
      }
    });
    final service = _service;
    // A pair may have completed since the list last opened.
    // Step 10.2: once per view, not on every keystroke/page
    // (detection scans the transaction table).
    if (!_detectedTransfers) {
      _detectedTransfers = true;
      await service.detectInternalTransfers(
        enabled: transferDetectSetting.value,
      );
    }
    final (accounts, categories, total, page) = await (
      (widget.database.select(
        widget.database.bankAccounts,
      )..where((t) => t.deletedAt.isNull() & t.archived.equals(false))).get(),
      service.categories.all(),
      service.count(_filter),
      service.page(
        _filter,
        limit: _pageSize,
        offset: reset ? 0 : _rows.length,
        suggest: categorySuggestSetting.value,
      ),
    ).wait;
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _accounts = accounts;
      _categories = categories;
      _total = total;
      _rows = reset ? page : [..._rows, ...page];
      _loading = false;
      _loadingMore = false;
    });
  }

  void _apply(TxFilter filter) {
    setState(() => _filter = filter);
    _load(reset: true);
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _acceptSuggestion(TxRow row) async {
    final suggestion = row.suggestionCategory;
    if (suggestion == null) return;
    await _service.setCategory(row.tx.id, suggestion.id);
    _snack('دسته «${suggestion.name}» ثبت شد');
    await _load(reset: true);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) {
        final groups = _service.groupByDay(_rows);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: 'جست‌وجو در تراکنش‌ها',
                prefixIcon: const Icon(Icons.search),
                filled: true,
                fillColor: LocketColors.onColor.withValues(alpha: 0.72),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(LocketRadius.full),
                  borderSide: BorderSide(
                    color: LocketColors.onColor.withValues(alpha: 0.8),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(LocketRadius.full),
                  borderSide: BorderSide(
                    color: LocketColors.onColor.withValues(alpha: 0.8),
                  ),
                ),
              ),
              onChanged: (value) {
                _searchDebounce?.cancel();
                _searchDebounce = Timer(
                  const Duration(milliseconds: 250),
                  () => _apply(_filter.copyWith(query: value.trim())),
                );
              },
            ),
            const SizedBox(height: LocketSpace.x3),
            _filterChips(),
            if (_accounts.length > 1) ...[
              const SizedBox(height: LocketSpace.x2),
              _accountChips(),
            ],
            const SizedBox(height: LocketSpace.x2),
            if (_loading)
              const Padding(
                padding: EdgeInsets.only(top: LocketSpace.x4),
                child: LocketSkeleton(height: 220),
              )
            else if (_rows.isEmpty)
              const Padding(
                padding: EdgeInsets.only(top: LocketSpace.x6),
                child: LocketEmptyState(
                  icon: Icons.search_off_outlined,
                  message: 'تراکنشی با این فیلتر پیدا نشد',
                ),
              )
            else ...[
              for (final group in groups) ...[
                Padding(
                  padding: const EdgeInsets.only(
                    top: LocketSpace.x4,
                    bottom: LocketSpace.x2,
                  ),
                  child: Semantics(
                    header: true,
                    child: Text(
                      group.label,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: LocketColors.textSecondary,
                      ),
                    ),
                  ),
                ),
                LocketCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < group.rows.length; i++) ...[
                        _rowTile(group.rows[i], hidden),
                        if (i < group.rows.length - 1)
                          const Divider(height: 1, indent: 56),
                      ],
                    ],
                  ),
                ),
              ],
              if (_rows.length < _total) ...[
                const SizedBox(height: LocketSpace.x4),
                LocketButton(
                  label:
                      'نمایش بیشتر (${toPersianDigits('${_total - _rows.length}')} تراکنش دیگر)',
                  kind: LocketButtonKind.secondary,
                  loading: _loadingMore,
                  onPressed: () => _load(reset: false),
                ),
              ],
            ],
          ],
        );
      },
    );
  }

  Widget _filterChips() {
    final chips = <(String, bool, VoidCallback)>[
      (
        'همه',
        _filter.direction == null &&
            _filter.categoryId == null &&
            !_filter.onlyInternalTransfers,
        () => _apply(
          _filter.copyWith(
            clearDirection: true,
            clearCategory: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'واریز',
        _filter.direction == 'credit',
        () => _apply(
          _filter.copyWith(
            direction: 'credit',
            clearCategory: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'برداشت',
        _filter.direction == 'debit',
        () => _apply(
          _filter.copyWith(
            direction: 'debit',
            clearCategory: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'بدون دسته',
        _filter.categoryId == 'none',
        () => _apply(
          _filter.copyWith(
            categoryId: 'none',
            clearDirection: true,
            onlyInternalTransfers: false,
          ),
        ),
      ),
      (
        'انتقال داخلی',
        _filter.onlyInternalTransfers,
        () => _apply(
          _filter.copyWith(
            onlyInternalTransfers: true,
            clearDirection: true,
            clearCategory: true,
          ),
        ),
      ),
    ];
    final selectedCategory = _categories
        .where((c) => c.id == _filter.categoryId)
        .firstOrNull;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final (label, selected, onTap) in chips) ...[
            ChoiceChip(
              label: Text(label),
              selected: selected,
              onSelected: (_) => onTap(),
            ),
            const SizedBox(width: 8),
          ],
          ActionChip(
            avatar: const Icon(Icons.category_outlined, size: 18),
            label: Text(selectedCategory?.name ?? 'دسته'),
            onPressed: _pickCategoryFilter,
          ),
        ],
      ),
    );
  }

  Widget _accountChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          ChoiceChip(
            label: const Text('همه حساب‌ها'),
            selected: _filter.accountId == null,
            onSelected: (_) => _apply(_filter.copyWith(clearAccount: true)),
          ),
          const SizedBox(width: 8),
          for (final account in _accounts) ...[
            ChoiceChip(
              label: Text(
                AccountView(
                  account: account,
                  bank: bankInfoOf(account.bank),
                  recent: const [],
                  openDiscrepancies: 0,
                ).title,
              ),
              selected: _filter.accountId == account.id,
              onSelected: (_) =>
                  _apply(_filter.copyWith(accountId: account.id)),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }

  Future<void> _pickCategoryFilter() async {
    final picked = await showLocketSheet<String>(
      context,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.6,
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            const Text(
              'فیلتر دسته',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: LocketSpace.x2),
            for (final category in _categories)
              ListTile(
                title: Text(category.name),
                trailing: _filter.categoryId == category.id
                    ? const Icon(Icons.check, color: LocketColors.accent)
                    : null,
                onTap: () => Navigator.of(context).pop(category.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      _apply(
        _filter.copyWith(
          categoryId: picked,
          clearDirection: true,
          onlyInternalTransfers: false,
        ),
      );
    }
  }

  Widget _rowTile(TxRow row, bool hidden) {
    // Internal-transfer rows already say so in the title.
    final categoryName = row.isInternalTransfer ? null : row.category?.name;
    final reason = row.tx.reason?.trim();
    final subtitle = [
      '${row.bank.shortName}، ${jalaliDateTimeLabel(row.effectiveAt)}',
      ?categoryName,
      if (reason != null && reason.isNotEmpty) reason,
    ].join('\n');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: LocketIconChip(
            icon: row.isInternalTransfer
                ? Icons.swap_horiz
                : row.isCredit
                ? Icons.arrow_downward
                : Icons.arrow_upward,
            color: row.isInternalTransfer
                ? LocketColors.accent
                : row.isCredit
                ? LocketColors.positive
                : LocketColors.textSecondary,
          ),
          title: Text(
            row.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(subtitle),
          isThreeLine: subtitle.contains('\n'),
          trailing: TomanText(
            row.signedRial,
            hidden: hidden,
            showPlus: row.isCredit,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: row.isCredit && !row.isInternalTransfer
                  ? LocketColors.positive
                  : LocketColors.textPrimary,
            ),
          ),
          onTap: () => _detail(row),
        ),
        if (row.suggestionCategory != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: 72,
              end: 16,
              bottom: 10,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ActionChip(
                avatar: const Icon(Icons.auto_awesome_outlined, size: 18),
                label: Text('پیشنهاد: ${row.suggestionCategory!.name}'),
                onPressed: () => _acceptSuggestion(row),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _detail(TxRow row) async {
    await showTransactionDetail(context, database: widget.database, row: row);
    if (mounted) await _load(reset: true);
  }
}

/// Transaction detail sheet; also opened from Home recent rows.
Future<void> showTransactionDetail(
  BuildContext context, {
  required LocketDatabase database,
  required TxRow row,
}) {
  return showLocketSheet<void>(
    context,
    child: _TransactionDetail(database: database, initial: row),
  );
}

class _TransactionDetail extends StatefulWidget {
  const _TransactionDetail({required this.database, required this.initial});

  final LocketDatabase database;
  final TxRow initial;

  @override
  State<_TransactionDetail> createState() => _TransactionDetailState();
}

class _TransactionDetailState extends State<_TransactionDetail> {
  late BankTransaction _tx;
  List<TxCategory> _categories = const [];
  TxCategory? _suggestion;
  List<LinkSuggestion> _linkSuggestions = const [];
  LinkedTarget _linked = const LinkedTarget();
  final _reason = TextEditingController();
  bool _busy = false;

  TransactionsService get _service => TransactionsService(widget.database);
  bool get _isCredit => _tx.direction == 'credit';
  bool get _isInternal => _tx.transferGroupId != null;

  @override
  void initState() {
    super.initState();
    _tx = widget.initial.tx;
    _reason.text = _tx.reason ?? '';
    _suggestion = widget.initial.suggestionCategory;
    _loadCategories();
    _loadLinking();
  }

  TransactionLinkingService get _linking =>
      TransactionLinkingService(widget.database);

  Future<void> _loadLinking() async {
    final linked = await _linking.linkedTarget(_tx.id);
    final suggestions = linked.isLinked
        ? const <LinkSuggestion>[]
        : await _linking.suggestions(transactionId: _tx.id);
    if (!mounted) return;
    setState(() {
      _linked = linked;
      _linkSuggestions = suggestions;
    });
  }

  Future<void> _manualLink() async {
    final chosen = await showTxTargetPicker(
      context,
      database: widget.database,
      tx: _tx,
    );
    if (chosen == null || !mounted) return;
    final (kind, targetId) = chosen;
    try {
      if (kind == LinkTargetKind.obligation) {
        final targets = await _linking.targetsForTransaction(_tx);
        final entry = targets.obligations
            .where((e) => e.obligation.id == targetId)
            .firstOrNull;
        if (entry == null || !mounted) return;
        final payment = _tx.amountRial < entry.remainingRial
            ? _tx.amountRial
            : entry.remainingRial;
        final ok = await confirmManualLink(
          context,
          targetTitle: entry.obligation.title,
          paymentRial: payment,
          remainingRial: entry.remainingRial,
        );
        if (!ok || !mounted) return;
        await _linking.linkObligation(_tx.id, targetId);
      } else {
        await _linking.linkReminder(_tx.id, targetId);
      }
      if (mounted) _snack('پیوند ثبت شد');
    } on StateError {
      if (mounted) _snack('این تراکنش قبلاً پیوند خورده است');
    } on ArgumentError {
      if (mounted) _snack('جهت این تراکنش با آن مورد نمی‌خواند');
    }
    await _refreshTx();
    await _loadLinking();
  }

  Future<void> _unlink() async {
    final payment = _linked.payment;
    final reminder = _linked.reminder;
    if (payment != null) {
      await _linking.unlinkObligationPayment(payment.id);
    } else if (reminder != null) {
      await _linking.unlinkReminder(reminder.reminder.id);
    }
    if (mounted) _snack('پیوند برداشته شد');
    await _refreshTx();
    await _loadLinking();
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _loadCategories() async {
    final categories = await _service.categories.all();
    if (mounted) setState(() => _categories = categories);
  }

  Future<void> _refreshTx() async {
    final fresh = await _service.byId(_tx.id);
    if (fresh != null && mounted) setState(() => _tx = fresh);
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickCategory(TxCategory? category) async {
    setState(() => _busy = true);
    await _service.setCategory(_tx.id, category?.id);
    await _refreshTx();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (category != null) _suggestion = null;
    });
    _snack(
      category == null
          ? 'دسته حذف شد'
          : 'دسته «${category.name}» ثبت شد و برای پیشنهادهای بعدی یاد گرفته شد',
    );
  }

  Future<void> _addCategory() async {
    final controller = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('دسته تازه'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
          decoration: const InputDecoration(hintText: 'نام دسته'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('لغو'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: const Text('افزودن'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.isEmpty) return;
    final id = await _service.categories.add(
      name,
      _isCredit ? CategoryKind.income : CategoryKind.expense,
    );
    await _loadCategories();
    final created = await _service.categories.byId(id);
    if (created != null) await _pickCategory(created);
  }

  Future<void> _editCategory(TxCategory category) async {
    final controller = TextEditingController(text: category.name);
    final action = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(category.name),
        content: TextField(
          controller: controller,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => Navigator.of(context).pop('rename'),
          decoration: const InputDecoration(labelText: 'نام دسته'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop('hide'),
            child: const Text('پنهان کردن'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('لغو'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop('rename'),
            child: const Text('ذخیره نام'),
          ),
        ],
      ),
    );
    final newName = controller.text;
    controller.dispose();
    if (action == 'rename') {
      await _service.categories.rename(category.id, newName);
      _snack('نام دسته عوض شد');
    } else if (action == 'hide') {
      await _service.categories.setHidden(category.id, true);
      _snack('دسته پنهان شد؛ سابقه‌اش می‌ماند');
    } else {
      return;
    }
    await _loadCategories();
  }

  Future<void> _saveReason() async {
    await _service.setReason(_tx.id, _reason.text);
    await _refreshTx();
    if (mounted) _snack('دلیل ثبت شد');
  }

  Future<void> _unmarkTransfer() async {
    await _service.unmarkInternalTransfer(_tx.id);
    await _refreshTx();
    if (mounted) {
      _snack('دیگر انتقال داخلی نیست و در درآمد و هزینه شمرده می‌شود');
    }
  }

  String get _typeLabel => switch (_tx.typeHint) {
    'salary' => 'واریز حقوق',
    'pension' => 'واریز مستمری',
    'dividend' => 'سود سهام',
    'purchase' => 'خرید فروشگاهی',
    'internetPurchase' => 'خرید اینترنتی',
    'transfer' => 'انتقال',
    'fee' => 'کارمزد',
    'deposit' => 'واریز',
    'withdrawal' => 'برداشت',
    _ => _isCredit ? 'واریز بانکی' : 'برداشت بانکی',
  };

  @override
  Widget build(BuildContext context) {
    final hidden = hideAmountsSetting.value;
    final account = widget.initial.account;
    final tail = account.accountTail;
    final kinds = _isCredit
        ? [CategoryKind.income, CategoryKind.neutral]
        : [CategoryKind.expense, CategoryKind.neutral];
    final picker = [
      for (final category in _categories)
        if (kinds.contains(categoryKindOf(category.kind)) &&
            category.id != internalTransferCategoryId)
          category,
    ];
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isInternal ? 'انتقال داخلی' : transactionTitle(_tx),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: LocketSpace.x2),
            TomanText(
              _isCredit ? _tx.amountRial : -_tx.amountRial,
              hidden: hidden,
              showPlus: _isCredit,
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: _isCredit && !_isInternal
                    ? LocketColors.positive
                    : LocketColors.textPrimary,
              ),
            ),
            const SizedBox(height: LocketSpace.x4),
            _detailRow(
              'حساب',
              '${widget.initial.bank.name}${tail == null ? '' : '، •••• $tail'}',
            ),
            _detailRow(
              'تاریخ و ساعت',
              // RLM keeps the leading Jalali day first in RTL.
              '\u200f${jalaliDateTimeLabel(_tx.inTextAt ?? _tx.occurredAt)}',
            ),
            _detailRow('نوع', _typeLabel),
            if (_tx.merchant != null && _tx.merchant!.trim().isNotEmpty)
              _detailRow('فروشنده', _tx.merchant!.trim()),
            if (_tx.channel != null && _tx.channel!.trim().isNotEmpty)
              _detailRow('کانال', _tx.channel!.trim()),
            if (_tx.description != null && _tx.description!.trim().isNotEmpty)
              _detailRow('توضیح پیامک', _tx.description!.trim()),
            if ((_tx.feeRial ?? 0) > 0)
              _detailRow(
                'کارمزد',
                hidden ? '•••••• تومان' : '${formatToman(_tx.feeRial!)} تومان',
              ),
            if (_tx.balanceRial != null)
              _detailRow(
                'مانده پس از تراکنش',
                hidden
                    ? '•••••• تومان'
                    : '${formatToman(_tx.balanceRial!)} تومان',
              ),
            if (_isInternal) ...[
              const SizedBox(height: LocketSpace.x3),
              Container(
                padding: const EdgeInsets.all(LocketSpace.x3),
                decoration: BoxDecoration(
                  color: LocketColors.accentSoft,
                  borderRadius: BorderRadius.circular(LocketRadius.md),
                ),
                child: const Text(
                  'این جابه‌جایی بین حساب‌های خودتان است و در درآمد و هزینه شمرده نمی‌شود',
                ),
              ),
              const SizedBox(height: LocketSpace.x2),
              LocketButton(
                label: 'انتقال داخلی نیست',
                kind: LocketButtonKind.secondary,
                onPressed: _busy ? null : _unmarkTransfer,
              ),
            ],
            const SizedBox(height: LocketSpace.x5),
            const Text(
              'دسته',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            if (_suggestion != null && _tx.categoryId == null) ...[
              const SizedBox(height: LocketSpace.x2),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: ActionChip(
                  avatar: const Icon(Icons.auto_awesome_outlined, size: 18),
                  label: Text('پیشنهاد: ${_suggestion!.name}'),
                  onPressed: _busy ? null : () => _pickCategory(_suggestion),
                ),
              ),
            ],
            const SizedBox(height: LocketSpace.x2),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('بدون دسته'),
                  selected: _tx.categoryId == null,
                  onSelected: _busy ? null : (_) => _pickCategory(null),
                ),
                for (final category in picker)
                  Semantics(
                    // Step 10.2: rename/hide were long-press /
                    // right-click only; screen-reader and keyboard
                    // users get named custom actions.
                    customSemanticsActions: {
                      const CustomSemanticsAction(
                        label: 'تغییر نام یا پنهان کردن دسته',
                      ): () =>
                          _editCategory(category),
                    },
                    child: GestureDetector(
                      onLongPress: () => _editCategory(category),
                      // Phase-9 audit: right-click path on desktop.
                      onSecondaryTap: () => _editCategory(category),
                      child: ChoiceChip(
                        label: Text(category.name),
                        selected: _tx.categoryId == category.id,
                        onSelected: _busy
                            ? null
                            : (_) => _pickCategory(category),
                      ),
                    ),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: const Text('دسته تازه'),
                  onPressed: _busy ? null : _addCategory,
                ),
              ],
            ),
            const SizedBox(height: LocketSpace.x2),
            const Text(
              'با نگه داشتن یا کلیک راست روی هر دسته می‌توانید نامش را عوض یا پنهانش کنید',
              style: TextStyle(
                fontSize: 12.5,
                color: LocketColors.textSecondary,
              ),
            ),
            const SizedBox(height: LocketSpace.x5),
            const Text(
              'دلیل',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: LocketSpace.x2),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final reason in predefinedReasons)
                  ChoiceChip(
                    label: Text(reason),
                    selected: _reason.text.trim() == reason,
                    onSelected: (_) => setState(() => _reason.text = reason),
                  ),
              ],
            ),
            const SizedBox(height: LocketSpace.x3),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(
                hintText: 'دلیل خودتان را بنویسید',
                border: OutlineInputBorder(),
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: LocketSpace.x3),
            LocketButton(label: 'ثبت دلیل', onPressed: _saveReason),
            if (!_isInternal && _tx.source != 'adjustment') ...[
              const SizedBox(height: LocketSpace.x5),
              const Text(
                'پیوند دفترچه',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: LocketSpace.x2),
              if (_linked.isLinked) ...[
                Container(
                  padding: const EdgeInsets.all(LocketSpace.x3),
                  decoration: BoxDecoration(
                    color: LocketColors.accentSoft,
                    borderRadius: BorderRadius.circular(LocketRadius.md),
                  ),
                  child: Text(
                    'به ${_linked.kindLabel} «${_linked.title}» پیوند خورده است',
                  ),
                ),
                const SizedBox(height: LocketSpace.x2),
                LocketButton(
                  label: 'برداشتن پیوند',
                  kind: LocketButtonKind.secondary,
                  onPressed: _busy ? null : _unlink,
                ),
              ] else ...[
                for (final suggestion in _linkSuggestions) ...[
                  LinkSuggestionCard(
                    suggestion: suggestion,
                    onConfirm: () async {
                      await _linking.confirm(suggestion);
                      if (mounted) _snack('پیوند ثبت شد');
                      await _refreshTx();
                      await _loadLinking();
                    },
                    onReject: () async {
                      await _linking.reject(suggestion);
                      await _loadLinking();
                    },
                  ),
                  const SizedBox(height: LocketSpace.x3),
                ],
                LocketButton(
                  label: 'پیوند دستی به بدهی، قسط، چک یا قبض',
                  kind: LocketButtonKind.secondary,
                  onPressed: _busy ? null : _manualLink,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: LocketSpace.x2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 130,
            child: Text(
              label,
              style: const TextStyle(color: LocketColors.textSecondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
