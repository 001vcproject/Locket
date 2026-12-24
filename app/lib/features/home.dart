import 'package:material_ui/material_ui.dart';

import '../core/db/database.dart';
import '../core/jalali.dart';
import '../core/money.dart';
import '../core/sample_state.dart';
import '../core/settings.dart';
import '../core/theme.dart';
import '../ui/components.dart';
import 'accounting/senders_page.dart';
import 'sample_pages.dart';

/// Home screen with sample data (step 3.4, R-053, R-054).
/// Layout: profile top-right (RTL start), search + notifications
/// top-left, total balance below header, quick actions, sections that
/// need attention, monthly summary. Amounts are exact Rial; display is
/// integer Toman (R-031). Real data arrives in Phases 4-5.
class HomePage extends StatelessWidget {
  const HomePage({
    super.key,
    required this.onGoToTab,
    required this.totalRial,
    this.database,
  });

  /// Switches the shell tab (1 accounts, 2 notebook, 3 vault, 4 more).
  final ValueChanged<int> onGoToTab;
  final int totalRial;

  /// Encrypted database for real module pages (sender approval,
  /// step 5.3); null in sample tests.
  final LocketDatabase? database;

  static const _monthIncomeRial = 185000000;
  static const _monthExpenseRial = 64200000;

  @override
  Widget build(BuildContext context) {
    final largeText = MediaQuery.textScalerOf(context).scale(14) / 14 >= 1.3;
    // Amounts hidden on Accounts stay hidden here (audit): total,
    // monthly summary and recent transactions included.
    return ValueListenableBuilder<bool>(
      valueListenable: hideAmountsSetting,
      builder: (context, hidden, _) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 110),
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
                        borderRadius: BorderRadius.circular(LocketRadius.md),
                        onTap: () => openSamplePage(context, 'پروفایل'),
                        child: Row(
                          children: [
                            // Solid accent avatar (R-065: no gradient tile).
                            Container(
                              width: 52,
                              height: 52,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                color: LocketColors.accent,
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
                                crossAxisAlignment: CrossAxisAlignment.start,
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
                                    alignment: AlignmentDirectional.centerStart,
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
                  onPressed: () => openSamplePage(context, 'جست‌وجوی سراسری'),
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
                  // Count in the label: the badge alone was announced
                  // as a bare «۳» with no context (audit).
                  tooltip:
                      'اعلان‌ها، ${toPersianDigits('${sampleUnreadNotifications.value}')} تازه',
                  icon: Badge(
                    isLabelVisible: sampleUnreadNotifications.value > 0,
                    label: Text(
                      toPersianDigits('${sampleUnreadNotifications.value}'),
                    ),
                    child: const Icon(Icons.notifications_outlined),
                  ),
                  onPressed: () => openSamplePage(context, 'اعلان‌ها'),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x5),
          // Hero balance sits directly on the ambient mesh like
          // the prototype; a white card here was the biggest
          // fidelity gap (R-064).
          Padding(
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
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: LocketColors.onColor.withValues(alpha: 0.65),
                            borderRadius: BorderRadius.circular(
                              LocketRadius.full,
                            ),
                            border: Border.all(
                              color: LocketColors.onColor.withValues(
                                alpha: 0.8,
                              ),
                            ),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(
                              LocketRadius.full,
                            ),
                            onTap: () => hideAmountsSetting.value = !hidden,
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
                  ],
                ),
                const SizedBox(height: LocketSpace.x3),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: TomanText(
                    totalRial,
                    hidden: hidden,
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
                const SizedBox(height: LocketSpace.x2),
                const Text(
                  'مجموع ۳ حساب بانکی (داده نمونه)',
                  style: TextStyle(
                    fontSize: 13,
                    color: LocketColors.textSecondary,
                  ),
                ),
              ],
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
                  label: 'یادداشت جدید',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreationPage(
                        title: 'یادداشت جدید',
                        hint: 'عنوان یادداشت',
                        secondHint: 'متن یادداشت',
                      ),
                    ),
                  ),
                ),
                _QuickAction(
                  icon: Icons.alarm_add_outlined,
                  label: 'یادآوری',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreationPage(
                        title: 'یادآوری جدید',
                        hint: 'عنوان یادآوری',
                        secondHint: 'تاریخ و ساعت',
                      ),
                    ),
                  ),
                ),
                _QuickAction(
                  icon: Icons.key_outlined,
                  label: 'رمز جدید',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const CreationPage(
                        title: 'رمز جدید',
                        hint: 'نام سرویس',
                        secondHint: 'رمز عبور',
                      ),
                    ),
                  ),
                ),
                _QuickAction(
                  icon: Icons.bar_chart_outlined,
                  label: 'گزارش ماهانه',
                  onTap: () => openSamplePage(context, 'گزارش ماهانه'),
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
          ValueListenableBuilder<int>(
            valueListenable: pendingSmsSenders,
            builder: (context, pending, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const _Title('نیازمند توجه'),
                if (pending > 0) ...[
                  LocketCard(
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SmsSendersPage(database: database),
                      ),
                    ),
                    child: Row(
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
                                style: TextStyle(fontWeight: FontWeight.w700),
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
              ],
            ),
          ),
          LocketCard(
            onTap: () => openSamplePage(context, 'یادآوری‌ها'),
            child: Row(
              children: [
                LocketIconChip(icon: Icons.event_outlined),
                SizedBox(width: LocketSpace.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'سررسید قسط',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        '۱۵ دی، قسط ششم از دوازده',
                        style: TextStyle(color: LocketColors.textSecondary),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right),
              ],
            ),
          ),
          const _Title('خلاصه این ماه'),
          LocketCard(
            child: Column(
              children: [
                _SummaryRow(
                  hidden: hidden,
                  label:
                      'واریز ${jalaliFromGregorian(DateTime.now()).monthName}',
                  rial: _monthIncomeRial,
                  color: LocketColors.positive,
                  showPlus: true,
                ),
                const Divider(height: LocketSpace.x5),
                // Expenses are textPrimary with a minus, never danger
                // red (design system section 2).
                _SummaryRow(
                  hidden: hidden,
                  label:
                      'برداشت ${jalaliFromGregorian(DateTime.now()).monthName}',
                  rial: -_monthExpenseRial,
                  color: LocketColors.textPrimary,
                ),
                const Divider(height: LocketSpace.x5),
                _SummaryRow(
                  hidden: hidden,
                  label: 'مانده ماه',
                  rial: _monthIncomeRial - _monthExpenseRial,
                  color: LocketColors.textPrimary,
                  bold: true,
                ),
              ],
            ),
          ),
          const _Title('تراکنش‌های اخیر'),
          LocketCard(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const TransactionsView()),
            ),
            child: Column(
              children: [
                for (final tx in const [
                  ('واریز حقوق', 'امروز', 150000000, true),
                  ('خرید فروشگاهی', 'دیروز', 12500000, false),
                  ('انتقال داخلی', '۲ دی', 20000000, false),
                ]) ...[
                  Row(
                    children: [
                      LocketIconChip(
                        icon: tx.$4 ? Icons.arrow_downward : Icons.arrow_upward,
                        size: 38,
                        color: tx.$4
                            ? LocketColors.positive
                            : LocketColors.textSecondary,
                      ),
                      const SizedBox(width: LocketSpace.x3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tx.$1,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              tx.$2,
                              style: const TextStyle(
                                fontSize: 13,
                                color: LocketColors.textSecondary,
                              ),
                            ),
                            // Large text: amount below the title instead
                            // of squeezing it from the side (audit).
                            if (largeText)
                              TomanText(
                                tx.$4 ? tx.$3 : -tx.$3,
                                hidden: hidden,
                                showPlus: tx.$4,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: tx.$4
                                      ? LocketColors.positive
                                      : LocketColors.textPrimary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (!largeText)
                        TomanText(
                          tx.$4 ? tx.$3 : -tx.$3,
                          hidden: hidden,
                          showPlus: tx.$4,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: tx.$4
                                ? LocketColors.positive
                                : LocketColors.textPrimary,
                          ),
                        ),
                    ],
                  ),
                  if (tx.$1 != 'انتقال داخلی')
                    const Divider(height: LocketSpace.x5),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: LocketCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 4),
          child: Column(
            children: [
              LocketIconChip(icon: icon, size: 46),
              const SizedBox(height: LocketSpace.x2),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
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

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.rial,
    required this.color,
    this.hidden = false,
    this.showPlus = false,
    this.bold = false,
  });
  final bool hidden;
  final String label;
  final int rial;
  final Color color;
  final bool showPlus;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final labelText = Text(
      label,
      style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500),
    );
    final amountText = TomanText(
      rial,
      hidden: hidden,
      showPlus: showPlus,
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
