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
                  final pending = pendingSmsSenders.value;
                  final discrepancies = openDiscrepancies.value;
                  final due = dueReminders.value;
                  final dueObligationCount = dueObligations.value;
                  final linkCount = linkSuggestions.value;
                  if (pending == 0 &&
                      discrepancies == 0 &&
                      due == 0 &&
                      dueObligationCount == 0 &&
                      linkCount == 0) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const _Title('نیازمند توجه'),
                      if (pending > 0) ...[
                        LocketCard(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  SmsSendersPage(database: widget.database),
                            ),
                          ),
                          child: const Row(
                            children: [
                              LocketIconChip(
                                icon: Icons.mark_email_unread_outlined,
                                color: LocketColors.warning,
                              ),
                              SizedBox(width: LocketSpace.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'فرستنده پیامک جدید',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      'برای شروع ردیابی، تأیید شما لازم است',
                                      style: TextStyle(
                                        color: LocketColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right),
                            ],
                          ),
                        ),
                        const SizedBox(height: LocketSpace.x3),
                      ],
                      if (discrepancies > 0)
                        LocketCard(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  DiscrepancyPage(database: widget.database),
                            ),
                          ),
                          child: Row(
                            children: [
                              const LocketIconChip(
                                icon: Icons.info_outline,
                                color: LocketColors.warning,
                              ),
                              const SizedBox(width: LocketSpace.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'مغایرت موجودی',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${toPersianDigits('$discrepancies')} '
                                      'مورد نیازمند بررسی شماست',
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
                      if (due > 0) ...[
                        const SizedBox(height: LocketSpace.x3),
                        LocketCard(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  RemindersPage(database: widget.database),
                            ),
                          ),
                          child: Row(
                            children: [
                              const LocketIconChip(
                                icon: Icons.alarm_outlined,
                                color: LocketColors.warning,
                              ),
                              const SizedBox(width: LocketSpace.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'یادآوری سررسیدشده',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${toPersianDigits('$due')} '
                                      'یادآوری امروز یا عقب‌افتاده داری',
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
                      ],
                      if (linkCount > 0) ...[
                        const SizedBox(height: LocketSpace.x3),
                        LocketCard(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  NotificationsPage(database: widget.database),
                            ),
                          ),
                          child: Row(
                            children: [
                              const LocketIconChip(
                                icon: Icons.link_outlined,
                                color: LocketColors.warning,
                              ),
                              const SizedBox(width: LocketSpace.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'پیشنهاد پیوند تراکنش',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${toPersianDigits('$linkCount')} '
                                      'تراکنش شبیه قسط یا بدهی است؛ '
                                      'تأیید شما لازم است',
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
                      ],
                      if (dueObligationCount > 0) ...[
                        const SizedBox(height: LocketSpace.x3),
                        LocketCard(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) =>
                                  ObligationsPage(database: widget.database),
                            ),
                          ),
                          child: Row(
                            children: [
                              const LocketIconChip(
                                icon: Icons.receipt_long_outlined,
                                color: LocketColors.warning,
                              ),
                              const SizedBox(width: LocketSpace.x3),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'سررسید بدهی و چک',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Text(
                                      '${toPersianDigits('$dueObligationCount')} '
                                      'مورد عقب‌افتاده یا نزدیک سررسید داری',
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
                      ],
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
