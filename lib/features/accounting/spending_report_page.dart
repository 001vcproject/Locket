import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/format.dart';
import 'ledger_store.dart';
import 'spending_report.dart';

/// Monthly spending report page (R-087).
///
/// Where the owner's money goes each month: totals in and out for the
/// month, a chart of daily spending, and the month's transactions
/// grouped by reason, each with its total and count. Only 'transaction'
/// documents count (see [spending_report.dart]); opening and
/// adjustment documents are excluded from every figure on this page.
///
/// The page loads the ledger once and re-summarizes locally when the
/// owner moves to another month, so month navigation never re-reads
/// storage.
class SpendingReportPage extends StatefulWidget {
  const SpendingReportPage({
    super.key,
    required this.locale,
    this.ledgerStore,
    this.initialMonth,
  });

  final String locale;

  /// Injectable for tests; defaults to the real store.
  final LedgerStore? ledgerStore;

  /// Month the page opens on, for tests. Production opens on the
  /// current month.
  final DateTime? initialMonth;

  @override
  State<SpendingReportPage> createState() => _SpendingReportPageState();
}

class _SpendingReportPageState extends State<SpendingReportPage> {
  late DateTime _month;
  List<LedgerDocument> _documents = [];
  bool _loading = true;

  DateTime get _currentMonth {
    final now = DateTime.now();
    return DateTime(now.year, now.month, 1);
  }

  @override
  void initState() {
    super.initState();
    final initial = widget.initialMonth ?? DateTime.now();
    _month = DateTime(initial.year, initial.month, 1);
    _load();
  }

  Future<void> _load() async {
    final store = widget.ledgerStore ?? LedgerStore();
    try {
      final docs = await store.loadDocuments();
      if (mounted) {
        setState(() {
          _documents = docs;
          _loading = false;
        });
      }
    } catch (_) {
      // C-01: a corrupt stored list throws; an empty report would
      // hide real transactions.
      if (mounted) {
        setState(() {
          _loading = false;
        });
        showLocketSnackBar(
          context,
          AppStrings.t('syncErrorLocalRead', widget.locale),
        );
      }
    }
  }

  void _stepMonth(int delta) {
    setState(() {
      _month = addMonths(_month, delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final colors = LocketTheme.colorsOf(context);
    final summary = summarizeMonthlySpending(
      _documents,
      year: _month.year,
      month: _month.month,
    );
    final width = MediaQuery.of(context).size.width;
    final pagePadding = LocketLayout.pagePaddingFor(width);
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('monthlyReport', locale)),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LocketLayout.maxContentWidth,
          ),
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(LocketSpacing.pagePadding),
                  child: LocketSkeletonList(),
                )
              : summary.transactionCount == 0
                  ? _emptyMonth(locale, pagePadding)
                  : ListView(
                      padding: EdgeInsets.all(pagePadding),
                      children: [
                        _monthNavigator(locale, colors),
                        const SizedBox(height: LocketSpacing.sectionGap),
                        _totalsRow(summary, locale, colors),
                        const SizedBox(height: LocketSpacing.sm),
                        Center(
                          child: Text(
                            '${AppStrings.t('reportNet', locale)}: '
                            '${_signedToman(summary.net, locale)}',
                            style: LocketTypography.bodyMedium.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: LocketSpacing.sectionGap),
                        LocketSectionHeader(
                          title: AppStrings.t('reportDailySpending', locale),
                          quiet: true,
                        ),
                        const SizedBox(height: LocketSpacing.md),
                        LocketCard(
                          child: summary.totalOut == 0
                              ? LocketEmptyState(
                                  icon: Icons.bar_chart,
                                  title: AppStrings.t(
                                    'reportDailySpending',
                                    locale,
                                  ),
                                  message: AppStrings.t(
                                    'reportChartEmpty',
                                    locale,
                                  ),
                                )
                              : Semantics(
                                  label:
                                      '${AppStrings.t('reportDailySpending', locale)}: '
                                      '${formatToman(summary.totalOut.abs(), locale)}',
                                  child: MonthlySpendingChart(
                                    dailyOut: summary.dailyOut,
                                    locale: locale,
                                  ),
                                ),
                        ),
                        const SizedBox(height: LocketSpacing.sectionGap),
                        LocketSectionHeader(
                          title: AppStrings.t('reportByReason', locale),
                          quiet: true,
                        ),
                        const SizedBox(height: LocketSpacing.md),
                        ...summary.groups.map(
                          (group) => Padding(
                            padding: const EdgeInsets.only(
                              bottom: LocketSpacing.cardGap,
                            ),
                            child: LocketCard(
                              child: LocketListRow(
                                icon: Icons.receipt_long_outlined,
                                title: group.reason.isEmpty
                                    ? AppStrings.t('reportNoReason', locale)
                                    : group.reason,
                                subtitle: AppStrings.t(
                                  'reportTransactions',
                                  locale,
                                ).replaceFirst(
                                  '{count}',
                                  formatNumber(group.count, locale),
                                ),
                                trailing: _signedAmountText(
                                  group.total,
                                  locale,
                                  colors,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: LocketSpacing.sm),
                      ],
                    ),
        ),
      ),
    );
  }

  /// Empty month: the month navigator stays, so the owner can move to
  /// a month that has transactions without going back.
  Widget _emptyMonth(String locale, double pagePadding) {
    return ListView(
      padding: EdgeInsets.all(pagePadding),
      children: [
        _monthNavigator(locale, LocketTheme.colorsOf(context)),
        const SizedBox(height: LocketSpacing.sectionGap),
        Center(
          child: SingleChildScrollView(
            child: LocketEmptyState(
              icon: Icons.receipt_long,
              title: AppStrings.t('monthlyReport', locale),
              message: AppStrings.t('reportNoTransactions', locale),
            ),
          ),
        ),
      ],
    );
  }

  /// Previous/next month controls with the month label between them.
  /// navigate_before/navigate_next mirror in RTL, so "previous" is
  /// always towards the start of the reading direction.
  Widget _monthNavigator(String locale, LocketColorScheme colors) {
    final isCurrentMonth = _month == _currentMonth;
    return LocketCard(
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.navigate_before),
                tooltip: AppStrings.t('reportPreviousMonth', locale),
                onPressed: () => _stepMonth(-1),
              ),
              Expanded(
                child: Text(
                  formatMonthYear(_month, locale),
                  textAlign: TextAlign.center,
                  style: LocketTypography.titleMedium,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.navigate_next),
                tooltip: AppStrings.t('reportNextMonth', locale),
                onPressed: () => _stepMonth(1),
              ),
            ],
          ),
          if (!isCurrentMonth)
            LocketTextButton(
              label: AppStrings.t('reportThisMonth', locale),
              onPressed: () {
                setState(() {
                  _month = _currentMonth;
                });
              },
            ),
        ],
      ),
    );
  }

  /// Money-in and money-out summary cards, side by side like the
  /// Dashboard summary cards; stacked on very narrow screens.
  Widget _totalsRow(
    MonthlySpending summary,
    String locale,
    LocketColorScheme colors,
  ) {
    final width = MediaQuery.of(context).size.width;
    final cards = [
      _totalCard(
        icon: Icons.arrow_downward,
        iconColor: colors.success.color,
        label: AppStrings.t('moneyIn', locale),
        value: formatToman(summary.totalIn, locale),
        colors: colors,
      ),
      _totalCard(
        icon: Icons.arrow_upward,
        iconColor: colors.error.color,
        label: AppStrings.t('moneyOut', locale),
        value: formatToman(summary.totalOut.abs(), locale),
        colors: colors,
      ),
    ];
    if (width < 360) {
      return Column(
        children: [
          cards[0],
          const SizedBox(height: LocketSpacing.cardGap),
          cards[1],
        ],
      );
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: cards[0]),
          const SizedBox(width: LocketSpacing.cardGap),
          Expanded(child: cards[1]),
        ],
      ),
    );
  }

  Widget _totalCard({
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
    required LocketColorScheme colors,
  }) {
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(LocketRadii.medium),
                ),
                alignment: Alignment.center,
                child: Icon(icon, size: 22, color: iconColor),
              ),
              const SizedBox(width: LocketSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: LocketTypography.bodyMedium.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.md),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: LocketTypography.balanceSmall,
              maxLines: 1,
            ),
          ),
        ],
      ),
    );
  }

  /// Signed Toman text, mirroring the history rows: an explicit sign
  /// character plus the full amount, so direction never depends on
  /// colour alone (the muted semantic colour is only a second cue).
  String _signedToman(int amount, String locale) {
    final sign = amount < 0 ? '−' : '+';
    return '$sign${formatToman(amount.abs(), locale)}';
  }

  Widget _signedAmountText(
    int amount,
    String locale,
    LocketColorScheme colors,
  ) {
    final color = amount < 0 ? colors.error.color : colors.success.color;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Text(
        _signedToman(amount, locale),
        style: LocketTypography.signedAmount.copyWith(color: color),
        maxLines: 1,
      ),
    );
  }
}

/// Bar chart of daily spending for one month, drawn with a
/// CustomPainter (no chart dependency) — the same pattern as the
/// Dashboard asset chart: value labels above the bars, a baseline,
/// rounded bars scaled to the largest value. One bar per day; the
/// day with the most spending uses the single accent, the other days
/// stay neutral. Day numbers are shown under every seventh day plus
/// the last day, so the labels never crowd each other.
class MonthlySpendingChart extends StatelessWidget {
  const MonthlySpendingChart({
    super.key,
    required this.dailyOut,
    required this.locale,
  });

  /// Money out per day, as positive magnitudes; one entry per day.
  final List<int> dailyOut;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final maxValue = dailyOut.fold<int>(0, math.max);
    final peakIndex = maxValue == 0
        ? -1
        : dailyOut.indexOf(maxValue);
    final days = dailyOut.length;
    final labelDays = <int>{1, 8, 15, 22, 29, days};
    return Column(
      children: [
        SizedBox(
          height: 150,
          child: CustomPaint(
            painter: _DailySpendingPainter(
              values: dailyOut.map((v) => v.toDouble()).toList(),
              maxValue: maxValue.toDouble(),
              peakIndex: peakIndex,
              barColor: colors.onSurfaceVariant,
              peakColor: colors.primary,
              axisColor: colors.outlineVariant,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: LocketSpacing.sm),
        Row(
          children: [
            for (var day = 1; day <= days; day++)
              Expanded(
                child: Text(
                  labelDays.contains(day)
                      ? formatNumber(day, locale)
                      : '',
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  style: LocketTypography.labelSmall.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _DailySpendingPainter extends CustomPainter {
  _DailySpendingPainter({
    required this.values,
    required this.maxValue,
    required this.peakIndex,
    required this.barColor,
    required this.peakColor,
    required this.axisColor,
  });

  final List<double> values;
  final double maxValue;
  final int peakIndex;
  final Color barColor;
  final Color peakColor;
  final Color axisColor;

  @override
  void paint(Canvas canvas, Size size) {
    final baselineY = size.height - 8;
    final axisPaint = Paint()
      ..color = axisColor
      ..strokeWidth = 1;
    canvas.drawLine(
      Offset(0, baselineY),
      Offset(size.width, baselineY),
      axisPaint,
    );
    if (values.isEmpty) {
      return;
    }
    final slotWidth = size.width / values.length;
    final barWidth = slotWidth * 0.52;
    for (var i = 0; i < values.length; i++) {
      final fraction = maxValue <= 0 ? 0 : (values[i] / maxValue).clamp(0, 1);
      final barHeight = (baselineY - 8) * fraction;
      final left = slotWidth * i + (slotWidth - barWidth) / 2;
      final barPaint = Paint()
        ..color = i == peakIndex ? peakColor : barColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, baselineY - barHeight, barWidth, barHeight),
          const Radius.circular(LocketRadii.small),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _DailySpendingPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.maxValue != maxValue ||
        oldDelegate.peakIndex != peakIndex;
  }
}
