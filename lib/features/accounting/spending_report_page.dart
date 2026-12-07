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
                            // Bold (R-093): the net is a heavy
                            // numeral, colour-blocked like the
                            // history rows — green when the month
                            // ends up, red when it ends down — with
                            // the explicit sign carrying the meaning.
                            style: LocketTypography.signedAmount.copyWith(
                              color: summary.net < 0
                                  ? colors.error.color
                                  : colors.success.color,
                            ),
                          ),
                        ),
                        const SizedBox(height: LocketSpacing.sectionGap),
                        LocketSectionHeader(
                          title: AppStrings.t('reportDailySpending', locale),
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
                        // R-118: own-account transfers are reported
                        // as their own quiet line, never inside the
                        // in/out totals or the reason groups.
                        if (summary.ownTransferCount > 0) ...[
                          const SizedBox(height: LocketSpacing.sm),
                          Center(
                            child: Text(
                              AppStrings.t('ownTransfersSummary', locale)
                                  .replaceFirst(
                                    '{count}',
                                    formatNumber(
                                      summary.ownTransferCount,
                                      locale,
                                    ),
                                  )
                                  .replaceFirst(
                                    '{net}',
                                    formatNumber(
                                      summary.ownTransferNet,
                                      locale,
                                    ),
                                  ),
                              style: LocketTypography.caption.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: LocketSpacing.sectionGap),
                        LocketSectionHeader(
                          title: AppStrings.t('reportByReason', locale),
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
                icon: Icon(
                  Icons.navigate_before,
                  color: colors.primaryText,
                ),
                tooltip: AppStrings.t('reportPreviousMonth', locale),
                onPressed: () => _stepMonth(-1),
              ),
              Expanded(
                child: Text(
                  formatMonthYear(_month, locale),
                  textAlign: TextAlign.center,
                  // Bold (R-093): the month is a heavy 20 px title,
                  // the page's focal label.
                  style: LocketTypography.sectionTitle,
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.navigate_next,
                  color: colors.primaryText,
                ),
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
        // Colour-blocked (R-093, Money Management reference):
        // money in sits on its green container with a dark-green
        // icon, money out on its red container with a dark-red
        // icon — the two totals read as coloured blocks, not
        // identical rows.
        tileColor: colors.success.container,
        iconColor: colors.success.onContainer,
        label: AppStrings.t('moneyIn', locale),
        value: formatToman(summary.totalIn, locale),
        colors: colors,
      ),
      _totalCard(
        icon: Icons.arrow_upward,
        tileColor: colors.error.container,
        iconColor: colors.error.onContainer,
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
    required Color tileColor,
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
                  color: tileColor,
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
              // Bold (R-093): the totals are heavy 24 px numerals.
              style: LocketTypography.balanceMedium,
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
/// rounded bars scaled to the largest value. One bar per day; every
/// bar is the token chart colour (`--chart-1`, R-139) — the peak day
/// reads from the bar heights, not from a second colour. Day numbers
/// are shown under every seventh day plus the last day, so the labels
/// never crowd each other.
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
              // Chart colours (R-139, D-156): the bars use the first
              // token chart colour (`--chart-1`), and the peak day
              // keeps the same colour, so every bar is the one chart
              // colour — never the primary action fill.
              barColor: colors.charts.categorical[0],
              peakColor: colors.charts.categorical[0],
              axisColor: colors.outlineVariant,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: LocketSpacing.sm),
        // R-095: the day labels are positioned under their own bars
        // instead of one Expanded per day. A 31-day month gives each
        // label an ~11 px slot, so "15", "22", "29" and "31" were
        // clipped to their first digit; and the Row mirrors in RTL
        // while the painted bars do not, so the labels sat under
        // the wrong bars in Persian mode. The labels are placed at
        // the same physical x as the bars (clamped to stay on
        // screen), so they line up in both locales.
        _DayLabels(
          days: days,
          labelDays: labelDays,
          locale: locale,
        ),
      ],
    );
  }
}

/// The x-axis labels for [MonthlySpendingChart]: one label per entry
/// of [labelDays], centred under its day's bar. Days past the end of
/// the month never appear (February has no day 29), and an empty
/// month renders nothing instead of dividing by zero.
class _DayLabels extends StatelessWidget {
  const _DayLabels({
    required this.days,
    required this.labelDays,
    required this.locale,
  });

  final int days;
  final Set<int> labelDays;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    if (days <= 0) {
      return const SizedBox(height: 16);
    }
    final labels = labelDays.where((day) => day <= days).toList()..sort();
    const labelWidth = 36.0;
    const labelGap = 4.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final slot = width / days;
        // Each label's box, centred under its bar and clamped to
        // stay on screen. Boxes that would collide are dropped
        // from the left: the last day (the month end) always
        // wins, so a 31-day month shows 1, 8, 15, 22, 31 — the
        // 29 and 31 boxes are only two slots apart and would
        // print on top of each other.
        final boxes = <({double left, int day})>[];
        for (final day in labels) {
          final left = (slot * (day - 1) + slot / 2 - labelWidth / 2)
              .clamp(0.0, width - labelWidth);
          boxes.add((left: left, day: day));
        }
        final kept = <({double left, int day})>[];
        for (final box in boxes.reversed) {
          if (kept.isEmpty ||
              box.left + labelWidth + labelGap <= kept.last.left) {
            kept.add(box);
          }
        }
        final visible = kept.reversed.toList();
        return SizedBox(
          height: 16,
          child: Stack(
            children: [
              for (final box in visible)
                Positioned(
                  left: box.left,
                  width: labelWidth,
                  child: Text(
                    formatNumber(box.day, locale),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: LocketTypography.labelSmall.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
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
