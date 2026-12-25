import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import 'banks.dart';
import 'monthly_report.dart';

/// Real monthly Jalali report (step 5.8, R-029/R-045), replacing
/// the sample page. Totals are exact-Rial sums shown as integer
/// Toman; the eye hides every amount; internal transfers and
/// system adjustments are shown separately, never inside
/// income/expense.
class MonthlyReportPage extends StatefulWidget {
  const MonthlyReportPage({super.key, this.database, this.initialMonth});

  /// Encrypted database opened at unlock; null in sample tests.
  final LocketDatabase? database;

  /// Month to open on; defaults to the current Jalali month.
  final ReportMonth? initialMonth;

  @override
  State<MonthlyReportPage> createState() => _MonthlyReportPageState();
}

class _MonthlyReportPageState extends State<MonthlyReportPage> {
  late ReportMonth _month;
  MonthlyReport? _report;

  @override
  void initState() {
    super.initState();
    _month = widget.initialMonth ?? ReportMonth.current();
    _load();
  }

  Future<void> _load() async {
    final db = widget.database;
    if (db == null) return;
    final report = await MonthlyReportService(db).load(_month);
    if (mounted && report.month == _month) {
      setState(() => _report = report);
    }
  }

  void _move(ReportMonth month) {
    setState(() {
      _month = month;
      _report = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final isCurrent = !_month.isAfter(ReportMonth.current());
    final canNext = _month != ReportMonth.current() && isCurrent;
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
              Text('گزارش ماهانه'),
              Text(
                'بر اساس ماه شمسی و ساعت تهران',
                style: TextStyle(
                  fontSize: 12,
                  color: LocketColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        body: ValueListenableBuilder<bool>(
          valueListenable: hideAmountsSetting,
          builder: (context, hidden, _) => ListView(
            padding: const EdgeInsets.fromLTRB(
              LocketSpace.x4,
              LocketSpace.x4,
              LocketSpace.x4,
              96,
            ),
            children: [
              _monthPicker(canNext: canNext),
              const SizedBox(height: LocketSpace.x4),
              if (widget.database == null)
                const LocketEmptyState(
                  icon: Icons.bar_chart_outlined,
                  message: 'برای دیدن گزارش، اول قفل برنامه را باز کنید.',
                )
              else if (report == null)
                Padding(
                  padding: const EdgeInsets.only(top: 64),
                  child: Center(
                    child: Semantics(
                      label: 'در حال بارگذاری',
                      child: CircularProgressIndicator(),
                    ),
                  ),
                )
              else if (report.isEmpty)
                LocketEmptyState(
                  icon: Icons.bar_chart_outlined,
                  message:
                      'در ${_month.label} تراکنشی ثبت نشده است. '
                      'با تأیید فرستنده‌های بانکی، گزارش این ماه '
                      'اینجا ساخته می‌شود.',
                )
              else
                ..._sections(report, hidden),
            ],
          ),
        ),
      ),
    );
  }

  Widget _monthPicker({required bool canNext}) => LocketCard(
    padding: const EdgeInsets.symmetric(
      horizontal: LocketSpace.x2,
      vertical: 4,
    ),
    child: Row(
      children: [
        // RTL: the previous month sits on the right.
        IconButton(
          tooltip: 'ماه قبل',
          onPressed: () => _move(_month.previous),
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: Text(
            _month.label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(
          tooltip: 'ماه بعد',
          onPressed: canNext ? () => _move(_month.next) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    ),
  );

  List<Widget> _sections(MonthlyReport report, bool hidden) => [
    _summaryCard(report, hidden),
    const SizedBox(height: LocketSpace.x5),
    _sectionTitle('روند روزانه'),
    _dailyCard(report, hidden),
    if (report.expenseCategories.isNotEmpty) ...[
      const SizedBox(height: LocketSpace.x5),
      _sectionTitle('هزینه‌ها به تفکیک دسته'),
      _categoryCard(report.expenseCategories, hidden, LocketColors.accent),
    ],
    if (report.incomeCategories.isNotEmpty) ...[
      const SizedBox(height: LocketSpace.x5),
      _sectionTitle('درآمدها به تفکیک دسته'),
      _categoryCard(report.incomeCategories, hidden, LocketColors.positive),
    ],
    if (report.accounts.isNotEmpty) ...[
      const SizedBox(height: LocketSpace.x5),
      _sectionTitle('به تفکیک حساب'),
      _accountsCard(report, hidden),
    ],
    if (report.topMerchants.isNotEmpty) ...[
      const SizedBox(height: LocketSpace.x5),
      _sectionTitle('فروشنده‌های پرخرج'),
      _merchantsCard(report, hidden),
    ],
    const SizedBox(height: LocketSpace.x5),
    _separateCard(report, hidden),
    const SizedBox(height: LocketSpace.x4),
    const Text(
      'جمع‌ها از مبلغ دقیق ریالی پیامک‌ها حساب می‌شوند و فقط '
      'برای نمایش به تومان تبدیل می‌شوند؛ برای همین ممکن است '
      'با جمع ردیف‌های نمایشی چند تومان اختلاف داشته باشند.',
      style: TextStyle(fontSize: 12, color: LocketColors.textSecondary),
    ),
  ];

  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.only(bottom: LocketSpace.x2, right: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
    ),
  );

  Widget _summaryCard(MonthlyReport report, bool hidden) {
    final maxAmount = math.max(report.incomeRial, report.expenseRial);
    double fraction(int rial) =>
        maxAmount == 0 ? 0 : (rial / maxAmount).clamp(0.02, 1);
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _totalBar(
            'درآمد',
            report.incomeRial,
            LocketColors.positive,
            fraction(report.incomeRial),
            hidden,
            report.incomeChangePercent,
            goodWhenUp: true,
          ),
          const SizedBox(height: LocketSpace.x4),
          _totalBar(
            'هزینه',
            -report.expenseRial,
            LocketColors.accent,
            fraction(report.expenseRial),
            hidden,
            report.expenseChangePercent,
            goodWhenUp: false,
          ),
          const Divider(height: LocketSpace.x6),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'مانده ماه',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              TomanText(
                report.netRial,
                hidden: hidden,
                showPlus: true,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: report.netRial < 0
                      ? LocketColors.danger
                      : LocketColors.positive,
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${toPersianDigits('${report.transactionCount}')} تراکنش در این ماه',
            style: const TextStyle(
              fontSize: 12,
              color: LocketColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _totalBar(
    String label,
    int signedRial,
    Color color,
    double fraction,
    bool hidden,
    double? changePercent, {
    required bool goodWhenUp,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (changePercent != null) ...[
                  const SizedBox(height: 4),
                  _changeChip(changePercent, goodWhenUp: goodWhenUp),
                ],
              ],
            ),
          ),
          const SizedBox(width: LocketSpace.x2),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: TomanText(
                signedRial,
                hidden: hidden,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      ExcludeSemantics(
        child: ClipRRect(
          borderRadius: BorderRadius.circular(LocketRadius.full),
          child: LinearProgressIndicator(
            value: fraction,
            minHeight: 10,
            color: color,
            backgroundColor: LocketColors.sunken,
          ),
        ),
      ),
    ],
  );

  Widget _changeChip(double percent, {required bool goodWhenUp}) {
    final up = percent >= 0;
    final good = up == goodWhenUp;
    final rounded = percent.abs().round();
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: good ? LocketColors.positiveSoft : LocketColors.dangerSoft,
          borderRadius: BorderRadius.circular(LocketRadius.full),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              up ? Icons.arrow_upward : Icons.arrow_downward,
              size: 12,
              color: good ? LocketColors.positive : LocketColors.danger,
            ),
            const SizedBox(width: 2),
            Text(
              '${up ? 'افزایش' : 'کاهش'} '
              '${toPersianDigits('$rounded')}٪ نسبت به ماه قبل',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: good ? LocketColors.positive : LocketColors.danger,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dailyCard(MonthlyReport report, bool hidden) => LocketCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _legendDot(LocketColors.positive, 'درآمد'),
            const SizedBox(width: LocketSpace.x4),
            _legendDot(LocketColors.accent, 'هزینه'),
          ],
        ),
        const SizedBox(height: LocketSpace.x3),
        Semantics(
          label:
              'نمودار درآمد و هزینه روزانه ماه ${report.month.label}. '
              '${hidden ? 'مبالغ پنهان است' : 'مجموع درآمد ${formatToman(report.incomeRial)} تومان، '
                        'مجموع هزینه ${formatToman(report.expenseRial)} تومان'}',
          child: SizedBox(
            height: 120,
            child: CustomPaint(
              painter: _DailyChartPainter(report.daily, hidden: hidden),
              size: Size.infinite,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Day 1 is rightmost in RTL reading order.
            Text(toPersianDigits('۱'), style: _axisStyle),
            Text(toPersianDigits('۱۰'), style: _axisStyle),
            Text(toPersianDigits('۲۰'), style: _axisStyle),
            Text(toPersianDigits('${report.month.days}'), style: _axisStyle),
          ],
        ),
      ],
    ),
  );

  static const _axisStyle = TextStyle(
    fontSize: 11,
    color: LocketColors.textSecondary,
  );

  Widget _legendDot(Color color, String label) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 6),
      Text(label, style: const TextStyle(fontSize: 12)),
    ],
  );

  Widget _categoryCard(List<CategorySlice> slices, bool hidden, Color color) =>
      LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < slices.length; i++) ...[
              if (i > 0) const SizedBox(height: LocketSpace.x4),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      slices[i].name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Text(
                    '${toPersianDigits('${(slices[i].share * 100).round()}')}٪',
                    style: const TextStyle(
                      fontSize: 12,
                      color: LocketColors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: LocketSpace.x2),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: TomanText(
                        slices[i].amountRial,
                        hidden: hidden,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ExcludeSemantics(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(LocketRadius.full),
                  child: LinearProgressIndicator(
                    value: slices[i].share.clamp(0.02, 1),
                    minHeight: 8,
                    color: color,
                    backgroundColor: LocketColors.sunken,
                  ),
                ),
              ),
            ],
          ],
        ),
      );

  Widget _accountsCard(MonthlyReport report, bool hidden) => LocketCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < report.accounts.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 68),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: LocketSpace.x4,
              vertical: LocketSpace.x3,
            ),
            child: Row(
              children: [
                BankLogoMark(report.accounts[i].bank, size: 40),
                const SizedBox(width: LocketSpace.x3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        report.accounts[i].title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        report.accounts[i].account.accountTail == null
                            ? 'حساب بانکی'
                            : 'حساب •••• ${report.accounts[i].account.accountTail}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: LocketColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        TomanText(
                          report.accounts[i].netRial,
                          hidden: hidden,
                          showPlus: true,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Semantics(
                          label: hidden ? 'درآمد و هزینه پنهان است' : null,
                          child: ExcludeSemantics(
                            excluding: hidden,
                            child: Text(
                              'درآمد ${hidden ? '••••••' : formatToman(report.accounts[i].incomeRial)}، '
                              'هزینه ${hidden ? '••••••' : formatToman(report.accounts[i].expenseRial)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: LocketColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );

  Widget _merchantsCard(MonthlyReport report, bool hidden) => LocketCard(
    padding: EdgeInsets.zero,
    child: Column(
      children: [
        for (var i = 0; i < report.topMerchants.length; i++) ...[
          if (i > 0) const Divider(height: 1, indent: 56),
          ListTile(
            leading: const LocketIconChip(icon: Icons.storefront_outlined),
            title: Text(report.topMerchants[i].name),
            subtitle: Text(
              '${toPersianDigits('${report.topMerchants[i].count}')} خرید',
            ),
            trailing: TomanText(
              report.topMerchants[i].amountRial,
              hidden: hidden,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _separateCard(MonthlyReport report, bool hidden) => LocketCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'جداگانه حساب شده‌اند',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          'این‌ها جزو درآمد و هزینه ماه نیستند.',
          style: TextStyle(fontSize: 12, color: LocketColors.textSecondary),
        ),
        const SizedBox(height: LocketSpace.x3),
        _separateRow(
          'کارمزدها',
          report.feesRial,
          hidden,
          'داخل هزینه ماه آمده‌اند',
        ),
        _separateRow(
          'انتقال داخلی',
          report.internalTransferRial,
          hidden,
          report.internalTransferCount == 0
              ? 'بدون انتقال بین حساب‌های خودتان'
              : '${toPersianDigits('${report.internalTransferCount}')} جابه‌جایی بین حساب‌های خودتان',
        ),
        _separateRow(
          'اصلاح موجودی',
          report.adjustmentNetRial,
          hidden,
          report.adjustmentCount == 0
              ? 'بدون اصلاح سیستمی'
              : '${toPersianDigits('${report.adjustmentCount}')} اصلاح با تأیید شما',
          signed: true,
        ),
      ],
    ),
  );

  Widget _separateRow(
    String label,
    int rial,
    bool hidden,
    String subtitle, {
    bool signed = false,
  }) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                subtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: LocketColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        TomanText(
          rial,
          hidden: hidden,
          showPlus: signed,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ],
    ),
  );
}

/// Daily income/expense bars, drawn in code. Day 1 is rightmost
/// (RTL reading order); income and expense sit side by side per
/// day. When amounts are hidden the bars flatten to a neutral
/// baseline so no shape leaks the money.
class _DailyChartPainter extends CustomPainter {
  const _DailyChartPainter(this.daily, {required this.hidden});

  final List<DaySlice> daily;
  final bool hidden;

  @override
  void paint(Canvas canvas, Size size) {
    final baseline = Paint()..color = LocketColors.separator;
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1, size.width, 1), baseline);
    if (daily.isEmpty) return;
    var maxAmount = 0;
    for (final day in daily) {
      maxAmount = math.max(
        maxAmount,
        math.max(day.incomeRial, day.expenseRial),
      );
    }
    final slot = size.width / daily.length;
    final barWidth = math.max(1.5, slot * 0.32);
    final incomePaint = Paint()..color = LocketColors.positive;
    final expensePaint = Paint()..color = LocketColors.accent;
    final flatPaint = Paint()..color = LocketColors.sunken;
    for (var i = 0; i < daily.length; i++) {
      // RTL: day 1 at the right edge.
      final slotRight = size.width - i * slot;
      void bar(int rial, double right, Paint paint) {
        final fraction = hidden || maxAmount == 0 ? 0.04 : rial / maxAmount;
        final height = math.max(2.0, fraction * (size.height - 8));
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(
            right - barWidth,
            size.height - height,
            barWidth,
            height,
          ),
          topLeft: const Radius.circular(2),
          topRight: const Radius.circular(2),
        );
        canvas.drawRRect(rect, hidden ? flatPaint : paint);
      }

      bar(daily[i].incomeRial, slotRight - slot * 0.08, incomePaint);
      bar(
        daily[i].expenseRial,
        slotRight - slot * 0.08 - barWidth - 1,
        expensePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_DailyChartPainter old) =>
      old.daily != daily || old.hidden != hidden;
}
