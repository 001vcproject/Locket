import 'package:material_ui/material_ui.dart';

import '../core/db/database.dart';
import '../core/jalali.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import '../ui/motion.dart';
import 'accounting/accounts.dart';
import 'accounting/accounts_page.dart';
import 'accounting/discrepancy_page.dart';
import 'accounting/monthly_report_page.dart';
import 'accounting/notifications_page.dart';
import 'accounting/senders_page.dart';
import 'notebook/notes.dart';
import 'notebook/notebook_page.dart';
import 'notebook/reminders.dart';
import 'notebook/obligations_page.dart';
import 'notebook/reminders_page.dart';
import 'account/auth_page.dart';
import 'sample_pages.dart';
import 'vault/vault.dart';
import 'vault/vault_page.dart';

/// Home screen (R-053, R-054). Layout: profile top-right (RTL
/// start), search + notifications top-left, total balance below
/// header, quick actions, sections that need attention, monthly
/// summary. Total, monthly summary and recent transactions are
/// real database values since step 5.6: exact Rial summed first,
/// integer Toman at display (R-031/R-045).
class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.onGoToTab, this.database});

  /// Switches the shell tab (1 accounts, 2 notebook, 3 vault, 4 more).
  final ValueChanged<int> onGoToTab;

  /// Encrypted database; null only in isolated widget tests, where
  /// Home shows the honest empty state instead of sample money.
  final LocketDatabase? database;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  // Step 10.2: stream created once, not in build (every rebuild
  // resubscribed and re-ran the snapshot load).
  Stream<AccountingSnapshot>? _stream;

  @override
  void didUpdateWidget(HomePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.database != widget.database) _stream = null;
  }

  static AccountingSnapshot get _empty {
    final bounds = jalaliMonthBounds(DateTime.now().toUtc());
    return AccountingSnapshot(
      visible: const [],
      hidden: const [],
      totalRial: 0,
      countedAccounts: 0,
      month: MonthSummary(
        monthName: bounds.monthName,
        incomeRial: 0,
        expenseRial: 0,
      ),
      recent: const [],
      pendingSenders: 0,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Amounts hidden on Accounts stay hidden here (audit): total,
    // monthly summary and recent transactions included.
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => StreamBuilder<AccountingSnapshot>(
        stream: widget.database == null
            ? null
            : _stream ??= AccountsService(widget.database!).watch(),
        initialData: _empty,
        builder: (context, snapshot) {
          final data = snapshot.data ?? _empty;
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              MediaQuery.sizeOf(context).width >= 600 ? 32 : 110,
            ),
            children: [
              Row(
                children: [
                  // Profile header opens the profile placeholder like the
                  // More-tab profile card; it was a dead control (audit).
                  Expanded(
                    child: MergeSemantics(
                      child: Semantics(
                        button: true,
                        child: LocketFocusRing(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              LocketRadius.md,
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    AuthPage(database: widget.database),
                              ),
                            ),
                            child: Row(
                              children: [
                                // Solid accent avatar (R-065: no gradient tile).
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    gradient: const LinearGradient(
                                      begin: Alignment.topRight,
                                      end: Alignment.bottomLeft,
                                      colors: [
                                        Color(0xFF2E5FF2),
                                        Color(0xFF163BA8),
                                      ],
                                    ),
                                    boxShadow: [
                                      BoxShadow(
                                        color: LocketColors.accent.withValues(
                                          alpha: 0.45,
                                        ),
                                        offset: const Offset(0, 8),
                                        blurRadius: 18,
                                        spreadRadius: -6,
                                      ),
                                    ],
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'م',
                                    style: TextStyle(
                                      color: LocketColors.onColor,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                SizedBox(width: LocketSpace.x3),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      // Prototype: greeting+date small
                                      // above the name.
                                      Text(
                                        jalaliFromGregorian(DateTime.now())
                                            .header(DateTime.now()),
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: LocketColors.textSecondary,
                                        ),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment:
                                            AlignmentDirectional.centerStart,
                                        child: Text(
                                          'سلام، میلاد',
                                          style: TextStyle(
                                            fontSize: 19,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  LocketFocusRing(
                    radius: LocketRadius.full,
                    child: IconButton(
                      style: IconButton.styleFrom(
                        backgroundColor: LocketColors.onColor.withValues(
                          alpha: 0.72,
                        ),
                        side: BorderSide(
                          color: LocketColors.onColor.withValues(alpha: 0.8),
                        ),
                      ),
                      tooltip: 'جست‌وجو',
                      icon: const Icon(Icons.search),
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SearchPage(database: widget.database),
                        ),
                      ),
                    ),
                  ),
                  LocketFocusRing(
                    radius: LocketRadius.full,
                    // Rebuild when the real alert counters change
                    // (unlock drain finishes after first frame).
                    child: AnimatedBuilder(
                      animation: Listenable.merge([
                        pendingSmsSenders,
                        openDiscrepancies,
                        dueReminders,
                        dueObligations,
                        linkSuggestions,
                      ]),
                      builder: (context, _) => IconButton(
                        style: IconButton.styleFrom(
                          backgroundColor: LocketColors.onColor.withValues(
                            alpha: 0.72,
                          ),
                          side: BorderSide(
                            color: LocketColors.onColor.withValues(alpha: 0.8),
                          ),
                        ),
                        // Count in the label: the badge alone was announced
                        // as a bare «۳» with no context (audit).
                        tooltip:
                            'اعلان‌ها، ${toPersianDigits('$accountingAlertCount')} مورد نیازمند توجه',
                        icon: Badge(
                          isLabelVisible: accountingAlertCount > 0,
                          label: Text(toPersianDigits('$accountingAlertCount')),
                          child: const Icon(Icons.notifications_outlined),
                        ),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                NotificationsPage(database: widget.database),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LocketSpace.x5),
              // Hero balance sits directly on the ambient mesh like
              // the prototype; a white card here was the biggest
              // fidelity gap (R-064).
              LocketEntrance(
                index: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Container(
                                constraints: const BoxConstraints(
                                  minHeight: 48,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: LocketColors.onColor.withValues(
                                    alpha: 0.65,
                                  ),
                                  borderRadius: BorderRadius.circular(
                                    LocketRadius.full,
                                  ),
                                  border: Border.all(
                                    color: LocketColors.onColor.withValues(
                                      alpha: 0.8,
                                    ),
                                  ),
                                ),
                                child: Semantics(
                                  button: true,
                                  toggled: hidden,
                                  label: hidden
                                      ? 'موجودی کل، مبالغ پنهان است؛ نمایش مبالغ'
                                      : 'موجودی کل؛ پنهان کردن مبالغ',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(
                                      LocketRadius.full,
                                    ),
                                    onTap: () =>
                                        hideAmountsSetting.value = !hidden,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          hidden
                                              ? Icons.visibility_off_outlined
                                              : Icons.visibility_outlined,
                                          size: 18,
                                          color: LocketColors.textSecondary,
                                        ),
                                        const SizedBox(width: 6),
                                        const Text(
                                          'موجودی کل',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: LocketColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: LocketSpace.x3),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: TomanText(
                          data.totalRial,
                          hidden: hidden,
                          style: const TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: LocketSpace.x2),
                      Text(
                        data.hasAccounts
                            ? 'مجموع ${toPersianDigits('${data.countedAccounts}')} حساب بانکی'
                            : 'هنوز حسابی تأیید نشده است',
                        style: const TextStyle(
                          fontSize: 13,
                          color: LocketColors.textSecondary,
                        ),
                      ),
                      if (data.balanceTrendRial.length >= 2) ...[
                        const SizedBox(height: LocketSpace.x2),
                        _BalanceSparkline(
                          points: data.balanceTrendRial,
                          hidden: hidden,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: LocketSpace.x4),
              // Quick actions reflow to 2x2 at large text scales instead of
              // breaking labels mid-word (design system section 12, audit).
              Builder(
                builder: (context) {
                  final actions = [
                    // Creation actions open their creation placeholder,
                    // not just the module list: «یادداشت جدید» landing on
                    // the notebook list promised an editor (audit).
                    _QuickAction(
                      icon: Icons.note_add_outlined,
                      color: LocketColors.teal,
                      label: 'یادداشت',
                      // Phase-9 audit: this opened a sample form
                      // that saved nothing; open the real editor.
                      onTap: () async {
                        if (widget.database == null) {
                          widget.onGoToTab(2);
                          return;
                        }
                        final service = NotesService(widget.database!);
                        final entry = await service.create();
                        if (!context.mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                NoteEditorPage(service: service, entry: entry),
                          ),
                        );
                      },
                    ),
                    _QuickAction(
                      icon: Icons.alarm_add_outlined,
                      color: LocketColors.warning,
                      label: 'یادآوری',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => widget.database == null
                              ? const RemindersPage()
                              : ReminderEditorPage(
                                  service: RemindersService(widget.database!),
                                ),
                        ),
                      ),
                    ),
                    _QuickAction(
                      icon: Icons.key_outlined,
                      color: LocketColors.plum,
                      label: 'رمز جدید',
                      // Real vault editor since step 7.1; sample
                      // mode (no database) opens the vault tab.
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => widget.database == null
                              ? const VaultPage()
                              : VaultEditorPage(
                                  service: VaultService(widget.database!),
                                ),
                        ),
                      ),
                    ),
                    _QuickAction(
                      icon: Icons.bar_chart_outlined,
                      color: LocketColors.accent,
                      label: 'گزارش ماه',
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              MonthlyReportPage(database: widget.database),
                        ),
                      ),
                    ),
                  ];
                  final largeText =
                      MediaQuery.textScalerOf(context).scale(12) / 12 >= 1.3;
                  if (!largeText) return Row(children: actions);
                  return Column(
                    children: [
                      Row(children: actions.sublist(0, 2)),
                      const SizedBox(height: LocketSpace.x2),
                      Row(children: actions.sublist(2)),
                    ],
                  );
                },
              ),
              AnimatedBuilder(
                animation: Listenable.merge([
                  pendingSmsSenders,
                  openDiscrepancies,
                  dueReminders,
                  dueObligations,
                  linkSuggestions,
                ]),
                builder: (context, _) {
                  // R-090 Smart Attention Deck: one calm peekable
                  // priority card instead of stacked warnings.
                  final items = <_AttentionItem>[
                    if (pendingSmsSenders.value > 0)
                      _AttentionItem(
                        icon: Icons.mark_email_unread_outlined,
                        color: LocketColors.warning,
                        title: 'فرستنده پیامک جدید',
                        subtitle: 'برای شروع ردیابی، تأیید شما لازم است',
                        count: pendingSmsSenders.value,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SmsSendersPage(database: widget.database),
                          ),
                        ),
                      ),
                    if (openDiscrepancies.value > 0)
                      _AttentionItem(
                        icon: Icons.info_outline,
                        color: LocketColors.danger,
                        title: 'مغایرت موجودی',
                        subtitle:
                            '${toPersianDigits('${openDiscrepancies.value}')} مورد نیازمند بررسی شماست',
                        count: openDiscrepancies.value,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                DiscrepancyPage(database: widget.database),
                          ),
                        ),
                      ),
                    if (dueReminders.value > 0)
                      _AttentionItem(
                        icon: Icons.alarm_outlined,
                        color: LocketColors.warning,
                        title: 'یادآوری سررسیدشده',
                        subtitle:
                            '${toPersianDigits('${dueReminders.value}')} یادآوری امروز یا عقب‌افتاده داری',
                        count: dueReminders.value,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                RemindersPage(database: widget.database),
                          ),
                        ),
                      ),
                    if (linkSuggestions.value > 0)
                      _AttentionItem(
                        icon: Icons.link_outlined,
                        color: LocketColors.accent,
                        title: 'پیشنهاد پیوند تراکنش',
                        subtitle:
                            '${toPersianDigits('${linkSuggestions.value}')} تراکنش شبیه قسط یا بدهی است؛ تأیید شما لازم است',
                        count: linkSuggestions.value,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                NotificationsPage(database: widget.database),
                          ),
                        ),
                      ),
                    if (dueObligations.value > 0)
                      _AttentionItem(
                        icon: Icons.receipt_long_outlined,
                        color: LocketColors.plum,
                        title: 'سررسید بدهی و چک',
                        subtitle:
                            '${toPersianDigits('${dueObligations.value}')} مورد عقب‌افتاده یا نزدیک سررسید داری',
                        count: dueObligations.value,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ObligationsPage(database: widget.database),
                          ),
                        ),
                      ),
                  ];
                  if (items.isEmpty) return const SizedBox.shrink();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _Title(
                        'نیازمند توجه · ${toPersianDigits('${items.length}')}',
                      ),
                      _AttentionDeck(items: items),
                    ],
                  );
                },
              ),
              const _Title('خلاصه این ماه'),
              // R-088 prototype cashflow split pill: income and
              // expense side by side with a hairline divider.
              LocketCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _CashflowHalf(
                            icon: Icons.arrow_downward,
                            label: 'واریز ${data.month.monthName}',
                            rial: data.month.incomeRial,
                            color: LocketColors.positive,
                            soft: LocketColors.positiveSoft,
                            hidden: hidden,
                            showPlus: true,
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 36,
                          margin: const EdgeInsets.symmetric(horizontal: 14),
                          color: LocketColors.separator,
                        ),
                        Expanded(
                          child: _CashflowHalf(
                            icon: Icons.arrow_upward,
                            label: 'برداشت ${data.month.monthName}',
                            rial: -data.month.expenseRial,
                            color: LocketColors.textPrimary,
                            soft: LocketColors.sunken,
                            hidden: hidden,
                          ),
                        ),
                      ],
                    ),
                    const Divider(height: 24),
                    _SummaryRow(
                      hidden: hidden,
                      label: 'مانده ماه',
                      rial: data.month.netRial,
                      color: LocketColors.textPrimary,
                      bold: true,
                    ),
                  ],
                ),
              ),
              const _Title('تراکنش‌های اخیر'),
              if (data.recent.isEmpty)
                LocketCard(
                  child: LocketEmptyState(
                    icon: Icons.receipt_long_outlined,
                    message: 'هنوز تراکنشی ثبت نشده است',
                    hint:
                        'وقتی پیامک بانکی برسد و فرستنده‌اش را تأیید '
                        'کنید، تراکنش‌ها خودکار اینجا می‌آیند.',
                    actionLabel: 'دیدن حساب‌ها و فرستنده‌ها',
                    onAction: () => widget.onGoToTab(1),
                  ),
                )
              else
                RecentTransactionsCard(
                  items: data.recent.take(3).toList(),
                  hidden: hidden,
                  onTap: () => widget.onGoToTab(1),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = LocketColors.accent,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    // R-088 prototype: bare tinted squircle, no white card.
    return Expanded(
      child: Semantics(
        button: true,
        label: label,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
            child: Column(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: [
                      BoxShadow(
                        color: LocketColors.shadowInk.withValues(alpha: 0.08),
                        offset: const Offset(0, 4),
                        blurRadius: 12,
                        spreadRadius: -4,
                      ),
                    ],
                  ),
                  child: Icon(icon, color: color, size: 24),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: LocketColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: LocketSpace.x5, bottom: LocketSpace.x3),
    child: Text(
      text,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
  );
}

class _CashflowHalf extends StatelessWidget {
  const _CashflowHalf({
    required this.icon,
    required this.label,
    required this.rial,
    required this.color,
    required this.soft,
    required this.hidden,
    this.showPlus = false,
  });
  final IconData icon;
  final String label;
  final int rial;
  final Color color;
  final Color soft;
  final bool hidden;
  final bool showPlus;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: soft,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(icon, size: 17, color: color),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                color: LocketColors.textSecondary,
              ),
            ),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: TomanText(
                rial,
                hidden: hidden,
                showPlus: showPlus,
                style: TextStyle(
                  color: color,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.rial,
    required this.color,
    this.hidden = false,
    this.bold = false,
  });
  final bool hidden;
  final String label;
  final int rial;
  final Color color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final labelText = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: LocketSpace.x2),
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
    final amountText = TomanText(
      rial,
      hidden: hidden,
      style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w700),
    );
    // At large text scales the amount moves below the label (design
    // system section 12); side by side they touched with no gap (audit).
    final largeText = MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;
    if (largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [labelText, amountText],
      );
    }
    return Row(
      children: [
        Expanded(child: labelText),
        const SizedBox(width: LocketSpace.x3),
        amountText,
      ],
    );
  }
}

class _AttentionItem {
  const _AttentionItem({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.count,
    required this.onTap,
  });
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final int count;
  final VoidCallback onTap;
}

/// Peekable swipeable deck (R-090): next card peeks behind,
/// dots + «مورد بعدی» affordance, tap navigates.
class _AttentionDeck extends StatefulWidget {
  const _AttentionDeck({required this.items});
  final List<_AttentionItem> items;
  @override
  State<_AttentionDeck> createState() => _AttentionDeckState();
}

class _AttentionDeckState extends State<_AttentionDeck> {
  final _controller = PageController(viewportFraction: 0.94);
  int _page = 0;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Column(
      children: [
        SizedBox(
          height: 120,
          child: PageView.builder(
            controller: _controller,
            itemCount: items.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, i) {
              final item = items[i];
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: LocketCard(
                  onTap: item.onTap,
                  child: Row(
                    children: [
                      LocketIconChip(icon: item.icon, color: item.color),
                      const SizedBox(width: LocketSpace.x3),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              item.subtitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: LocketColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (items.length > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < items.length; i++)
                AnimatedContainer(
                  duration: motionDuration(
                    context,
                    const Duration(milliseconds: 240),
                  ),
                  width: i == _page ? 18 : 6,
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: i == _page
                        ? LocketColors.accent
                        : LocketColors.separator,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: () => _controller.animateToPage(
                  (_page + 1) % items.length,
                  duration: motionDuration(
                    context,
                    const Duration(milliseconds: 360),
                  ),
                  curve: LocketMotion.spring,
                ),
                child: const Text('مورد بعدی'),
              ),
            ],
          ),
      ],
    );
  }
}

/// Mini balance trend (R-090) from real daily totals; hidden
/// amounts draw a flat dotted line with no values.
class _BalanceSparkline extends StatelessWidget {
  const _BalanceSparkline({required this.points, required this.hidden});
  final List<int> points;
  final bool hidden;
  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: hidden
          ? 'روند موجودی، مبالغ پنهان است'
          : 'روند موجودی ۳۰ روز گذشته',
      child: SizedBox(
        height: 44,
        width: 220,
        child: CustomPaint(
          painter: _SparklinePainter(points: points, hidden: hidden),
        ),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  _SparklinePainter({required this.points, required this.hidden});
  final List<int> points;
  final bool hidden;
  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final min = points.reduce((a, b) => a < b ? a : b);
    final max = points.reduce((a, b) => a > b ? a : b);
    final range = (max - min).abs() < 1 ? 1 : max - min;
    Offset at(int i) {
      // Time flows to the newest point at the right edge.
      final x = size.width * i / (points.length - 1);
      final y = hidden
          ? size.height / 2
          : size.height - 4 - (points[i] - min) / range * (size.height - 8);
      return Offset(x, y);
    }

    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(at(i).dx, at(i).dy);
    }
    final fill = Path.from(path)
      ..lineTo(at(points.length - 1).dx, size.height)
      ..lineTo(at(0).dx, size.height)
      ..close();
    canvas.drawPath(
      fill,
      Paint()..color = LocketColors.accent.withValues(alpha: 0.10),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = LocketColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.drawCircle(
      at(points.length - 1),
      3.4,
      Paint()..color = LocketColors.accent,
    );
  }

  @override
  bool shouldRepaint(_SparklinePainter old) =>
      old.points != points || old.hidden != hidden;
}
