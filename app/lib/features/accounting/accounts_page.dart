import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/sample_state.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../../ui/motion.dart';
import 'accounts.dart';
import 'banks.dart';
import 'discrepancy_page.dart';
import 'notifications_page.dart';
import 'senders_page.dart';
import 'sms_inbox.dart';
import 'transactions_page.dart';

/// Real Accounts tab (step 5.6, R-051/R-052): accordion bank
/// cards from the encrypted database, exactly one expanded, eye
/// hides amounts app-wide, refresh re-runs reconciliation, and
/// per-card settings (rename, hide, counted in total, notify,
/// sender link) persist. Sample cards are gone from this surface;
/// with no approved sender yet the tab shows a Persian empty
/// state pointing at sender approval.
class AccountsPage extends StatefulWidget {
  const AccountsPage({super.key, this.database});

  final LocketDatabase? database;

  @override
  State<AccountsPage> createState() => _AccountsPageState();
}

class _AccountsPageState extends State<AccountsPage> {
  String? _openId; // Accordion: exactly one card expanded (R-051).
  bool _showTransactions = false;
  bool _refreshing = false;

  AccountsService? get _service =>
      widget.database == null ? null : AccountsService(widget.database!);

  // Step 10.2: stream created once, not in build -- every
  // rebuild resubscribed and re-ran the snapshot load.
  Stream<AccountingSnapshot>? _stream;

  @override
  void didUpdateWidget(AccountsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.database != widget.database) _stream = null;
  }

  bool get _hidden => hideAmountsSetting.value;

  Future<void> _refresh() async {
    final service = _service;
    if (service == null || _refreshing) return;
    setState(() => _refreshing = true);
    try {
      final open = await service.refresh();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            open == 0
                ? 'موجودی‌ها با پیامک‌های بانکی تطبیق داده شدند'
                : 'تطبیق انجام شد؛ ${toPersianDigits('$open')} مغایرت نیازمند بررسی است',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final service = _service;
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) {
        if (service == null) {
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
            ),
            children: [_header(), _emptyState(context)],
          );
        }
        return StreamBuilder<AccountingSnapshot>(
          stream: _stream ??= service.watch(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
                ),
                children: [
                  _header(),
                  LocketErrorState(
                    onRetry: () => setState(() => _stream = null),
                  ),
                ],
              );
            }
            final data = snapshot.data;
            if (data == null) {
              return ListView(
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
                ),
                children: [
                  _header(),
                  const SizedBox(height: LocketSpace.x4),
                  const LocketSkeleton(height: 180),
                  const SizedBox(height: LocketSpace.x3),
                  const LocketSkeleton(height: 76),
                ],
              );
            }
            return _content(context, data);
          },
        );
      },
    );
  }

  Widget _content(BuildContext context, AccountingSnapshot data) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;
    // Keep exactly one card expanded: the owner's choice while it
    // exists, otherwise the first card.
    final openId = data.visible.any((v) => v.account.id == _openId)
        ? _openId
        : (data.visible.isEmpty ? null : data.visible.first.account.id);
    // Step 10.2b: pull-to-refresh with the accent spinner,
    // same reconciliation the card refresh button runs.
    return RefreshIndicator(
      onRefresh: _refresh,
      color: LocketColors.accent,
      displacement: 28,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
        ),
        children: [
          _header(),
          const SizedBox(height: LocketSpace.x4),
          if (!data.hasAccounts)
            _emptyState(context, pending: data.pendingSenders)
          else ...[
            Row(
              children: [
                Expanded(
                  // One line even at 200% text (phase-5 audit): the
                  // label used to wrap into three stacked words.
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'مجموع موجودی ${toPersianDigits('${data.countedAccounts}')} حساب',
                      maxLines: 1,
                      style: const TextStyle(color: LocketColors.textSecondary),
                    ),
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: TomanText(
                      data.totalRial,
                      hidden: _hidden,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: LocketSpace.x3),
            if (_showTransactions)
              // Full real list (step 5.7): search, filters, Jalali
              // day groups, detail sheet, categories, suggestions.
              TransactionsView(database: widget.database!)
            else ...[
              for (final (index, view) in data.visible.indexed)
                LocketEntrance(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: LocketSpace.x3),
                    child: AnimatedSize(
                      // Step 10.2b: bank-card accordion opens on the
                      // iOS spring; content cross-fades with a rise.
                      duration: motionDuration(
                        context,
                        const Duration(milliseconds: 440),
                      ),
                      curve: LocketMotion.spring,
                      alignment: Alignment.topCenter,
                      child: AnimatedSwitcher(
                        duration: motionDuration(
                          context,
                          const Duration(milliseconds: 300),
                        ),
                        switchInCurve: LocketMotion.spring,
                        switchOutCurve: Curves.easeInCubic,
                        // R-087 card morph: fade + rise + settle
                        // from 98% scale, transform/opacity only.
                        transitionBuilder: (child, animation) => FadeTransition(
                          opacity: animation,
                          child: ScaleTransition(
                            scale: Tween<double>(
                              begin: 0.98,
                              end: 1,
                            ).animate(animation),
                            child: SlideTransition(
                              position: Tween<Offset>(
                                begin: const Offset(0, 0.03),
                                end: Offset.zero,
                              ).animate(animation),
                              child: child,
                            ),
                          ),
                        ),
                        child: openId == view.account.id
                            ? KeyedSubtree(
                                key: const ValueKey('open'),
                                child: _expandedCard(context, view),
                              )
                            : KeyedSubtree(
                                key: const ValueKey('closed'),
                                child: _collapsedCard(context, view, largeText),
                              ),
                      ),
                    ),
                  ),
                ),
              if (data.recent.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(
                    top: LocketSpace.x2,
                    bottom: LocketSpace.x3,
                  ),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'تراکنش‌های اخیر',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () =>
                            setState(() => _showTransactions = true),
                        child: const Text('همه'),
                      ),
                    ],
                  ),
                ),
                RecentTransactionsCard(
                  items: data.recent.take(3).toList(),
                  hidden: _hidden,
                  onTap: () => setState(() => _showTransactions = true),
                ),
              ],
              if (data.hidden.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.only(
                    top: LocketSpace.x5,
                    bottom: LocketSpace.x3,
                  ),
                  child: Text(
                    'حساب‌های پنهان',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                LocketCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      for (var i = 0; i < data.hidden.length; i++) ...[
                        ListTile(
                          leading: BankLogoMark(data.hidden[i].bank, size: 40),
                          title: Text(data.hidden[i].title),
                          subtitle: Text(data.hidden[i].tailLine),
                          trailing: TextButton(
                            onPressed: () => _service?.setHidden(
                              data.hidden[i].account.id,
                              false,
                            ),
                            child: const Text('نمایش'),
                          ),
                        ),
                        if (i < data.hidden.length - 1)
                          const Divider(height: 1, indent: 56),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ],
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context, {int pending = 0}) {
    return Padding(
      padding: const EdgeInsets.only(top: LocketSpace.x6),
      child: LocketCard(
        child: LocketEmptyState(
          icon: Icons.account_balance_wallet_outlined,
          message: pending > 0
              ? 'فرستنده پیامک تازه‌ای در انتظار تأیید است'
              : 'هنوز حسابی نیست',
          hint: pending > 0
              ? 'فرستنده را تأیید کنید تا حساب بانکی‌اش اینجا '
                    'ساخته شود و تراکنش‌هایش شمرده شوند.'
              : 'پیامک‌های بانکی سه ماه گذشته خوانده می‌شوند؛ '
                    'فرستنده هر بانک را یک بار تأیید می‌کنید و بعد '
                    'کارت حساب و تراکنش‌ها خودکار اینجا می‌آیند.',
          actionLabel: 'فرستنده‌های پیامک',
          onAction: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => SmsSendersPage(database: widget.database),
            ),
          ),
        ),
      ),
    );
  }

  /// Prototype header: segmented cards/transactions, eye and
  /// notifications glass circles at the end side. No repeated
  /// section title (R-051).
  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: LocketColors.onColor.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(LocketRadius.full),
              border: Border.all(
                color: LocketColors.onColor.withValues(alpha: 0.8),
              ),
            ),
            child: Row(
              children: [
                _segment('کارت‌ها', !_showTransactions, () {
                  setState(() => _showTransactions = false);
                }),
                _segment('تراکنش‌ها', _showTransactions, () {
                  setState(() => _showTransactions = true);
                }),
              ],
            ),
          ),
        ),
        const SizedBox(width: LocketSpace.x2),
        LocketFocusRing(
          radius: LocketRadius.full,
          child: IconButton(
            style: IconButton.styleFrom(
              backgroundColor: LocketColors.onColor.withValues(alpha: 0.72),
              side: BorderSide(
                color: LocketColors.onColor.withValues(alpha: 0.8),
              ),
            ),
            tooltip: _hidden ? 'نمایش مبالغ' : 'پنهان کردن مبالغ',
            icon: Icon(_hidden ? Icons.visibility_off : Icons.visibility),
            onPressed: () => hideAmountsSetting.value = !_hidden,
          ),
        ),
        const SizedBox(width: LocketSpace.x2),
        LocketFocusRing(
          radius: LocketRadius.full,
          child: IconButton(
            style: IconButton.styleFrom(
              backgroundColor: LocketColors.onColor.withValues(alpha: 0.72),
              side: BorderSide(
                color: LocketColors.onColor.withValues(alpha: 0.8),
              ),
            ),
            tooltip: accountingAlertCount > 0
                ? 'اعلان‌ها، ${toPersianDigits('$accountingAlertCount')} مورد'
                : 'اعلان‌ها',
            icon: Badge(
              isLabelVisible: accountingAlertCount > 0,
              label: Text(toPersianDigits('$accountingAlertCount')),
              child: const Icon(Icons.notifications_outlined),
            ),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => NotificationsPage(database: widget.database),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _segment(String label, bool selected, VoidCallback onTap) {
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: InkWell(
          borderRadius: BorderRadius.circular(LocketRadius.full),
          onTap: onTap,
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            constraints: const BoxConstraints(minHeight: 48),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 9),
            decoration: BoxDecoration(
              color: selected ? LocketColors.onColor : Colors.transparent,
              borderRadius: BorderRadius.circular(LocketRadius.full),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: LocketColors.shadowInk.withValues(alpha: 0.08),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: selected
                      ? LocketColors.textPrimary
                      : LocketColors.textSecondary,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Expanded card resembles a real bank card (R-051): bank-color
  /// gradient, glass logo mark, masked-tail number in Latin
  /// digits, balance with a smaller تومان, last-update time and
  /// glass action circles (eye, refresh, settings).
  Widget _expandedCard(BuildContext context, AccountView view) {
    // Step 10.2: gradient start darkened too -- white text on
    // the pure brand colour measured 1.97:1 (Post Bank) to
    // 4.44:1 (Shahr), below the 4.5:1 floor for small text.
    final grad = bankCardGradient(view.bank.color);
    final updated = view.account.lastBalanceAt;
    // No MergeSemantics (10.2): it swallowed the eye/refresh/
    // settings buttons and discrepancy pill into one node, so
    // screen-reader users could not reach them. Expanded state
    // is announced on the header row below.
    return LocketFocusRing(
      radius: LocketRadius.lg,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(LocketRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(LocketRadius.lg),
          onTap: () => setState(() => _openId = view.account.id),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(LocketRadius.lg),
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: grad,
              ),
              boxShadow: [
                BoxShadow(
                  color: view.bank.color.withValues(alpha: 0.38),
                  offset: const Offset(0, 14),
                  blurRadius: 28,
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(LocketRadius.lg),
              child: Stack(
                children: [
                  Positioned(
                    left: -70,
                    top: -90,
                    child: Container(
                      width: 220,
                      height: 220,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: LocketColors.onColor.withValues(alpha: 0.10),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 30,
                    bottom: -120,
                    child: Container(
                      width: 200,
                      height: 200,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: LocketColors.onColor.withValues(alpha: 0.07),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          expanded: true,
                          child: Row(
                            children: [
                              BankLogoMark(view.bank, onColor: true),
                              const SizedBox(width: LocketSpace.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      view.title,
                                      style: const TextStyle(
                                        color: LocketColors.onColor,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      view.account.displayName == null
                                          ? 'حساب بانکی'
                                          : view.bank.name,
                                      style: TextStyle(
                                        color: LocketColors.onColor.withValues(
                                          alpha: 0.75,
                                        ),
                                        fontSize: 12.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const _EmvChip(),
                            ],
                          ),
                        ),
                        const SizedBox(height: LocketSpace.x5),
                        SizedBox(
                          width: double.infinity,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Directionality(
                              textDirection: TextDirection.ltr,
                              child: Text(
                                _hidden
                                    ? '•••• •••• •••• ••••'
                                    : view.cardNumberLine,
                                maxLines: 1,
                                style: const TextStyle(
                                  color: LocketColors.onColor,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: LocketSpace.x4),
                        Text(
                          'موجودی',
                          style: TextStyle(
                            color: LocketColors.onColor.withValues(alpha: 0.92),
                            fontSize: 12.5,
                          ),
                        ),
                        if (view.hasBalance)
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: TomanText(
                              view.balanceRial,
                              hidden: _hidden,
                              style: const TextStyle(
                                color: LocketColors.onColor,
                                fontSize: 27,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          )
                        else
                          const Text(
                            'هنوز مانده‌ای از بانک نرسیده است',
                            style: TextStyle(
                              color: LocketColors.onColor,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        const SizedBox(height: 4),
                        Text(
                          updated == null
                              ? 'آخرین به‌روزرسانی: نامشخص'
                              : 'آخرین به‌روزرسانی: ${jalaliDateTimeLabel(updated)}',
                          style: TextStyle(
                            color: LocketColors.onColor.withValues(alpha: 0.92),
                            fontSize: 12,
                          ),
                        ),
                        if (view.openDiscrepancies > 0) ...[
                          const SizedBox(height: LocketSpace.x3),
                          InkWell(
                            borderRadius: BorderRadius.circular(
                              LocketRadius.full,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    DiscrepancyPage(database: widget.database),
                              ),
                            ),
                            child: Container(
                              constraints: const BoxConstraints(minHeight: 48),
                              alignment: Alignment.center,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: LocketColors.onColor.withValues(
                                  alpha: 0.22,
                                ),
                                borderRadius: BorderRadius.circular(
                                  LocketRadius.full,
                                ),
                              ),
                              child: Text(
                                '${toPersianDigits('${view.openDiscrepancies}')} مغایرت نیازمند بررسی',
                                style: const TextStyle(
                                  color: LocketColors.onColor,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: LocketSpace.x4),
                        Wrap(
                          spacing: LocketSpace.x2,
                          runSpacing: LocketSpace.x2,
                          children: [
                            _cardButton(
                              _hidden
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              _hidden ? 'نمایش موجودی' : 'پنهان کردن موجودی',
                              () => hideAmountsSetting.value = !_hidden,
                            ),
                            _cardButton(
                              Icons.refresh,
                              'به‌روزرسانی',
                              _refresh,
                              spinning: _refreshing,
                            ),
                            _cardButton(
                              Icons.settings_outlined,
                              'تنظیمات کارت',
                              () => _cardSettings(view),
                            ),
                          ],
                        ),
                        if (view.recent.isNotEmpty) ...[
                          const SizedBox(height: LocketSpace.x4),
                          for (final tx in view.recent.take(3))
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  Icon(
                                    tx.direction == 'credit'
                                        ? Icons.arrow_downward
                                        : Icons.arrow_upward,
                                    size: 16,
                                    color: LocketColors.onColor.withValues(
                                      alpha: 0.85,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      transactionTitle(tx),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: LocketColors.onColor.withValues(
                                          alpha: 0.9,
                                        ),
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                  Flexible(
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: TomanText(
                                        tx.direction == 'credit'
                                            ? tx.amountRial
                                            : -tx.amountRial,
                                        hidden: _hidden,
                                        showPlus: tx.direction == 'credit',
                                        style: const TextStyle(
                                          color: LocketColors.onColor,
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardButton(
    IconData icon,
    String tip,
    VoidCallback onPressed, {
    bool spinning = false,
  }) => Tooltip(
    message: tip,
    child: Semantics(
      button: true,
      label: tip,
      child: InkWell(
        borderRadius: BorderRadius.circular(LocketRadius.full),
        onTap: onPressed,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(LocketRadius.full),
            color: LocketColors.onColor.withValues(alpha: 0.18),
            border: Border.all(
              color: LocketColors.onColor.withValues(alpha: 0.26),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              spinning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: LocketColors.onColor,
                      ),
                    )
                  : Icon(icon, color: LocketColors.onColor, size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    tip
                        .replaceAll('پنهان کردن موجودی', 'پنهان')
                        .replaceAll('نمایش موجودی', 'نمایش')
                        .replaceAll('تنظیمات کارت', 'تنظیمات'),
                    style: const TextStyle(
                      color: LocketColors.onColor,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _collapsedCard(
    BuildContext context,
    AccountView view,
    bool largeText,
  ) {
    final grad = bankCardGradient(view.bank.color);
    return MergeSemantics(
      child: Semantics(
        button: true,
        expanded: false,
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(LocketRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(LocketRadius.lg),
            onTap: () => setState(() => _openId = view.account.id),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(LocketRadius.lg),
                gradient: LinearGradient(
                  begin: Alignment.topRight,
                  end: Alignment.bottomLeft,
                  colors: grad,
                ),
                boxShadow: [
                  BoxShadow(
                    color: view.bank.color.withValues(alpha: 0.32),
                    offset: const Offset(0, 12),
                    blurRadius: 24,
                    spreadRadius: -8,
                  ),
                ],
              ),
              child: Row(
                children: [
                  BankLogoMark(view.bank, onColor: true),
                  const SizedBox(width: LocketSpace.x3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          view.title,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: LocketColors.onColor,
                          ),
                        ),
                        Text(
                          _hidden ? 'حساب ••••' : view.tailLine,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: LocketColors.onColor.withValues(alpha: 0.88),
                          ),
                        ),
                        if (largeText && view.hasBalance)
                          TomanText(
                            view.balanceRial,
                            hidden: _hidden,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: LocketColors.onColor,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!largeText)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          !view.hasBalance
                              ? 'نامشخص'
                              : _hidden
                              ? '••••••'
                              : formatToman(view.balanceRial),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: LocketColors.onColor,
                          ),
                        ),
                        Text(
                          'تومان',
                          style: TextStyle(
                            fontSize: 12,
                            color: LocketColors.onColor.withValues(alpha: 0.88),
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(width: LocketSpace.x2),
                  const Icon(Icons.expand_more, color: LocketColors.onColor),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Per-card settings sheet; every change persists in the
  /// encrypted database at once (step 5.6).
  void _cardSettings(AccountView view) {
    final service = _service;
    if (service == null) return;
    var notify = view.account.notifyTransactions;
    var counted = view.account.countedInTotal;
    var hiddenCard = view.account.hidden;
    final nameController = TextEditingController(
      text: view.account.displayName ?? '',
    );
    showLocketSheet<void>(
      context,
      child: StatefulBuilder(
        builder: (context, setSheet) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'تنظیمات ${view.title}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: LocketSpace.x3),
            TextField(
              controller: nameController,
              decoration: InputDecoration(
                labelText: 'نام کارت',
                hintText: view.bank.name,
              ),
              onSubmitted: (value) => service.rename(view.account.id, value),
            ),
            const SizedBox(height: LocketSpace.x2),
            LocketButton(
              label: 'ذخیره نام',
              kind: LocketButtonKind.secondary,
              onPressed: () {
                service.rename(view.account.id, nameController.text);
                Navigator.of(context).pop();
              },
            ),
            ListTile(
              leading: const LocketIconChip(
                icon: Icons.account_balance_outlined,
              ),
              title: const Text('بانک این حساب'),
              subtitle: Text(view.bank.name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final picked = await showLocketSheet<String>(
                  context,
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      const Text(
                        'این حساب مال کدام بانک است؟',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: LocketSpace.x3),
                      for (final bank in bankRegistry.values)
                        ListTile(
                          title: Text(bank.name),
                          trailing: bank.id == view.account.bank
                              ? const Icon(Icons.check)
                              : null,
                          onTap: () => Navigator.of(context).pop(bank.id),
                        ),
                    ],
                  ),
                );
                if (picked != null && picked != view.account.bank) {
                  await service.assignBank(view.account.id, picked);
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
            ),
            SwitchListTile(
              secondary: const LocketIconChip(
                icon: Icons.notifications_outlined,
              ),
              title: const Text('اعلان تراکنش'),
              subtitle: const Text('برای هر پیامک تازه'),
              value: notify,
              onChanged: (v) {
                setSheet(() => notify = v);
                service
                    .setNotify(view.account.id, v)
                    .then((_) => syncReceiverPrefs(widget.database));
              },
            ),
            SwitchListTile(
              secondary: const LocketIconChip(icon: Icons.bar_chart_outlined),
              title: const Text('شمارش در موجودی کل'),
              value: counted,
              onChanged: (v) {
                setSheet(() => counted = v);
                service.setCountedInTotal(view.account.id, v);
              },
            ),
            SwitchListTile(
              secondary: const LocketIconChip(
                icon: Icons.visibility_off_outlined,
              ),
              title: const Text('پنهان کردن حساب'),
              subtitle: const Text('از فهرست و موجودی کل کنار می‌رود'),
              value: hiddenCard,
              onChanged: (v) {
                setSheet(() => hiddenCard = v);
                service.setHidden(view.account.id, v);
              },
            ),
            ListTile(
              leading: const LocketIconChip(icon: Icons.receipt_long_outlined),
              title: const Text('مشاهده تراکنش‌ها'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pop();
                setState(() => _showTransactions = true);
              },
            ),
            ListTile(
              leading: const LocketIconChip(icon: Icons.sms_outlined),
              title: const Text('فرستنده پیامک'),
              subtitle: Text(
                view.account.senderId == null
                    ? 'پیوند فرستنده ثبت نشده است'
                    : 'فرستنده: ${view.account.senderId}',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(context).pop();
                Navigator.of(this.context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SmsSendersPage(database: widget.database),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Recent real transactions list, shared by Accounts and Home.
class RecentTransactionsCard extends StatelessWidget {
  const RecentTransactionsCard({
    super.key,
    required this.items,
    required this.hidden,
    this.onTap,
  });

  final List<RecentTransaction> items;
  final bool hidden;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;
    return LocketCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            ListTile(
              leading: LocketIconChip(
                icon: items[i].isCredit
                    ? Icons.arrow_downward
                    : Icons.arrow_upward,
                color: items[i].isCredit
                    ? LocketColors.positive
                    : LocketColors.textSecondary,
              ),
              title: Text(items[i].title),
              subtitle: Text(
                '${items[i].account.bank.shortName}، '
                '${jalaliDateTimeLabel(items[i].transaction.inTextAt ?? items[i].transaction.occurredAt)}',
              ),
              trailing: largeText
                  ? null
                  : TomanText(
                      items[i].signedRial,
                      hidden: hidden,
                      showPlus: items[i].isCredit,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: items[i].isCredit
                            ? LocketColors.positive
                            : LocketColors.textPrimary,
                      ),
                    ),
              onTap: onTap,
            ),
            if (largeText)
              Padding(
                padding: const EdgeInsetsDirectional.only(
                  start: 72,
                  bottom: 12,
                ),
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TomanText(
                    items[i].signedRial,
                    hidden: hidden,
                    showPlus: items[i].isCredit,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: items[i].isCredit
                          ? LocketColors.positive
                          : LocketColors.textPrimary,
                    ),
                  ),
                ),
              ),
            if (i < items.length - 1) const Divider(height: 1, indent: 56),
          ],
        ],
      ),
    );
  }
}

/// «۳ دی، ۰۹:۴۱» in Asia/Tehran wall time from a UTC instant.
String jalaliDateTimeLabel(DateTime utc) {
  final wall = utc.toUtc().add(const Duration(hours: 3, minutes: 30));
  final jalali = jalaliFromGregorian(wall);
  final hh = wall.hour.toString().padLeft(2, '0');
  final mm = wall.minute.toString().padLeft(2, '0');
  return '${toPersianDigits('${jalali.day}')} ${jalali.monthName}، '
      '${toPersianDigits('$hh:$mm')}';
}

/// Metallic EMV chip drawn in code (R-088 prototype bank card).
class _EmvChip extends StatelessWidget {
  const _EmvChip();
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: 38,
      height: 28,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        color: const Color(0xFFFFF4D6).withValues(alpha: 0.28),
        border: Border.all(
          color: LocketColors.onColor.withValues(alpha: 0.45),
          width: 1.2,
        ),
      ),
      child: CustomPaint(painter: _EmvPainter()),
    ),
  );
}

class _EmvPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = LocketColors.onColor.withValues(alpha: 0.38)
      ..strokeWidth = 1;
    final w = size.width, h = size.height;
    canvas.drawLine(Offset(w / 3, 0), Offset(w / 3, h), paint);
    canvas.drawLine(Offset(2 * w / 3, 0), Offset(2 * w / 3, h), paint);
    canvas.drawLine(Offset(0, h * 0.38), Offset(w / 3, h * 0.38), paint);
    canvas.drawLine(Offset(2 * w / 3, h * 0.38), Offset(w, h * 0.38), paint);
    canvas.drawLine(Offset(0, h * 0.62), Offset(w / 3, h * 0.62), paint);
    canvas.drawLine(Offset(2 * w / 3, h * 0.62), Offset(w, h * 0.62), paint);
  }

  @override
  bool shouldRepaint(_EmvPainter old) => false;
}
