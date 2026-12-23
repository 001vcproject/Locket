import 'package:material_ui/material_ui.dart';

import '../core/money.dart';
import '../core/theme.dart';
import '../ui/components.dart';

/// Home screen with sample data (step 3.4, R-053, R-054).
/// Layout: profile top-right (RTL start), search + notifications
/// top-left, total balance below header, quick actions, sections that
/// need attention, monthly summary. Amounts are exact Rial; display is
/// integer Toman (R-031). Real data arrives in Phases 4-5.
class HomePage extends StatelessWidget {
  const HomePage({super.key, required this.onGoToTab, required this.totalRial});

  /// Switches the shell tab (1 accounts, 2 notebook, 3 vault, 4 more).
  final ValueChanged<int> onGoToTab;
  final int totalRial;

  static const _monthIncomeRial = 185000000;
  static const _monthExpenseRial = 64200000;

  void _soon(BuildContext context, String label) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$label در مرحله بعد کامل می‌شود.')));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Row(
          children: [
            const CircleAvatar(
              radius: 22,
              backgroundColor: LocketColors.accentSoft,
              child: Text(
                'م',
                style: TextStyle(
                  color: LocketColors.accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: LocketSpace.x3),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'سلام، میلاد',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
                Text(
                  'پنجشنبه ۴ دی',
                  style: TextStyle(
                    fontSize: 13,
                    color: LocketColors.textSecondary,
                  ),
                ),
              ],
            ),
            const Spacer(),
            IconButton(
              tooltip: 'جست‌وجو',
              icon: const Icon(Icons.search),
              onPressed: () => _soon(context, 'جست‌وجوی سراسری'),
            ),
            IconButton(
              tooltip: 'اعلان‌ها',
              icon: const Badge(
                label: Text('۲'),
                child: Icon(Icons.notifications_outlined),
              ),
              onPressed: () => _soon(context, 'مرکز اعلان‌ها'),
            ),
          ],
        ),
        const SizedBox(height: LocketSpace.x5),
        LocketCard(
          padding: const EdgeInsets.all(LocketSpace.x5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'موجودی کل',
                style: TextStyle(color: LocketColors.textSecondary),
              ),
              const SizedBox(height: LocketSpace.x2),
              Text(
                '${formatToman(totalRial)} تومان',
                style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: LocketSpace.x2),
              const Text(
                'مجموع ۳ حساب • داده نمونه',
                style: TextStyle(color: LocketColors.textSecondary),
              ),
            ],
          ),
        ),
        const SizedBox(height: LocketSpace.x4),
        Row(
          children: [
            _QuickAction(
              icon: Icons.note_add_outlined,
              label: 'یادداشت جدید',
              onTap: () => onGoToTab(2),
            ),
            _QuickAction(
              icon: Icons.alarm_add_outlined,
              label: 'یادآوری',
              onTap: () => onGoToTab(2),
            ),
            _QuickAction(
              icon: Icons.key_outlined,
              label: 'رمز جدید',
              onTap: () => onGoToTab(3),
            ),
            _QuickAction(
              icon: Icons.bar_chart_outlined,
              label: 'گزارش ماهانه',
              onTap: () => onGoToTab(1),
            ),
          ],
        ),
        const _Title('نیازمند توجه'),
        LocketCard(
          onTap: () => onGoToTab(1),
          child: const Row(
            children: [
              Icon(
                Icons.mark_email_unread_outlined,
                color: LocketColors.danger,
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
                      'برای شروع ردیابی، تأیید شما لازم است.',
                      style: TextStyle(color: LocketColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left),
            ],
          ),
        ),
        const SizedBox(height: LocketSpace.x3),
        LocketCard(
          onTap: () => onGoToTab(2),
          child: const Row(
            children: [
              Icon(Icons.event_outlined, color: LocketColors.accent),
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
                      '۱۵ دی • قسط ششم از دوازده',
                      style: TextStyle(color: LocketColors.textSecondary),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left),
            ],
          ),
        ),
        const _Title('خلاصه این ماه'),
        LocketCard(
          child: Column(
            children: [
              _SummaryRow(
                label: 'واریز دی',
                rial: _monthIncomeRial,
                color: LocketColors.positive,
                sign: '+',
              ),
              const Divider(height: LocketSpace.x5),
              _SummaryRow(
                label: 'برداشت دی',
                rial: _monthExpenseRial,
                color: LocketColors.danger,
                sign: '-',
              ),
              const Divider(height: LocketSpace.x5),
              _SummaryRow(
                label: 'مانده ماه',
                rial: _monthIncomeRial - _monthExpenseRial,
                color: LocketColors.textPrimary,
                sign: '',
                bold: true,
              ),
            ],
          ),
        ),
        const _Title('تراکنش‌های اخیر'),
        LocketCard(
          child: Column(
            children: [
              for (final tx in const [
                ('واریز حقوق', 'امروز', 150000000, true),
                ('خرید فروشگاهی', 'دیروز', 12500000, false),
                ('انتقال داخلی', '۲ دی', 20000000, false),
              ]) ...[
                Row(
                  children: [
                    Icon(
                      tx.$4 ? Icons.arrow_downward : Icons.arrow_upward,
                      size: 20,
                      color: tx.$4
                          ? LocketColors.positive
                          : LocketColors.danger,
                    ),
                    const SizedBox(width: LocketSpace.x3),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tx.$1,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            tx.$2,
                            style: const TextStyle(
                              fontSize: 13,
                              color: LocketColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${tx.$4 ? '+' : '-'}${formatToman(tx.$3)} تومان',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: tx.$4
                            ? LocketColors.positive
                            : LocketColors.danger,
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
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 4),
          child: Column(
            children: [
              Icon(icon, color: LocketColors.accent),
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
    required this.sign,
    this.bold = false,
  });
  final String label;
  final int rial;
  final Color color;
  final String sign;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Text(
          label,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        const Spacer(),
        Text(
          '$sign${formatToman(rial)} تومان',
          style: TextStyle(color: color, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}
