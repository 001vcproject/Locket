/// The Dashboard charts (R-131, Phase 4): the category DONUT with its
/// legend, and the net-worth trend sparkline on the hero.
///
/// Both are hand-painted with CustomPainter, the pattern the bank
/// card sparkline and the old asset bar chart already use (D-152):
/// the donut needs six slices, rounded ends and a centre total —
/// one small painter does that with no new dependency, and zero new
/// packages keeps the CI budget and the dependency list untouched.
/// `fl_chart` stays out (the plan named it as the alternative and
/// left the choice to build time).
///
/// The donut breaks the portfolio down into bank + the five valued
/// asset categories, all in Toman (R-131). Every slice clears the
/// 3:1 graphics bar on the card surface by reusing the pinned
/// `dashboardBarColors` steps (C-S04); the bank slice is the theme
/// primary itself. Zero-value categories paint no slice and no
/// legend row — a missing asset is never a 0% slice.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/balance_visibility.dart';
import '../../core/utils/format.dart';
import '../accounting/net_worth_snapshots.dart';

/// The donut's categories in slice order: bank first, then the five
/// valued-asset categories (R-131). The asset categories match the
/// keys [assetCategoryTotalsToman] returns.
const List<String> donutCategories = [
  'bank',
  'cash',
  'gold',
  'coins',
  'currency',
  'crypto',
];

/// The asset categories and their labels (R-132): the five valued
/// asset categories, no per-kind units anywhere. Kept here from the
/// old bar chart so the tests and the semantics labels keep one
/// vocabulary for "category".
const List<String> dashboardChartCategories = [
  'cash',
  'gold',
  'coins',
  'currency',
  'crypto',
];

String dashboardCategoryLabel(String category, String locale) {
  switch (category) {
    case 'cash':
      return AppStrings.t('categoryCash', locale);
    case 'gold':
      return AppStrings.t('categoryGold', locale);
    case 'coins':
      return AppStrings.t('categoryCoins', locale);
    case 'currency':
      return AppStrings.t('categoryCurrency', locale);
    case 'crypto':
      return AppStrings.t('categoryCrypto', locale);
    default:
      return category;
  }
}

/// The chart colour ramp (C-S04), carried over from the bar chart:
/// one step per asset category, each clearing the 3:1 graphics bar
/// on its card surface (`cardSurface`, R-123) in both themes.
/// Stepping down in opacity failed the bar — in dark mode the
/// faintest bar was 1.50:1 — because a fainter cobalt on the dark
/// card is still dark. So the steps move toward a darker cobalt in
/// light mode (toward black) and toward the lighter accent text
/// colour in dark mode (toward `primaryText`). The order matches
/// [dashboardChartCategories] (cash, gold, coins, currency, crypto).
/// The exact ratios are pinned by
/// `dashboard_hero_contrast_r096_test.dart`.
List<Color> dashboardBarColors(LocketColorScheme scheme) {
  final isDark = scheme.brightness == Brightness.dark;
  final target = isDark ? scheme.primaryText : Colors.black;
  final steps = isDark
      ? const [0.0, 0.25, 0.5, 0.75, 0.9]
      : const [0.0, 0.2, 0.4, 0.6, 0.75];
  return [
    for (final step in steps) Color.lerp(scheme.primary, target, step)!,
  ];
}

/// Plain-text summary of the asset categories for screen readers:
/// one "label: value Toman" entry per category (kept from the old
/// bar chart; the donut's own label is [donutSemanticsLabel]).
String displayKindsLabel(Map<String, int> totals, String locale) {
  return dashboardChartCategories
      .map(
        (category) =>
            '${dashboardCategoryLabel(category, locale)}: '
            '${formatNumber(totals[category] ?? 0, locale)} ${AppStrings.t('toman', locale)}',
      )
      .join(', ');
}

String donutCategoryLabel(String category, String locale) {
  if (category == 'bank') {
    return AppStrings.t('bankAccounts', locale);
  }
  return dashboardCategoryLabel(category, locale);
}

/// The donut slice colours (C-S04): the bank slice is the theme
/// primary, the asset categories reuse the pinned five-step ramp
/// that already clears 3:1 on the card surface in both themes. The
/// exact ratios of the ramp are pinned by
/// `dashboard_hero_contrast_r096_test.dart`.
List<Color> donutSliceColors(LocketColorScheme scheme) {
  return [scheme.primary, ...dashboardBarColors(scheme)];
}

/// One donut slice: category key, Toman value, and the fraction of
/// the whole ring it covers. [fraction] values across a segment list
/// always sum to exactly 1.0 (the last live segment absorbs the
/// rounding remainder), so the ring never shows a gap.
class DonutSegment {
  const DonutSegment({
    required this.category,
    required this.valueToman,
    required this.fraction,
    required this.color,
  });

  final String category;
  final int valueToman;
  final double fraction;
  final Color color;
}

/// Builds the donut segments from the bank total and the category
/// totals (all Toman). Zero-value categories are dropped; when the
/// whole portfolio is zero the list is empty and the caller shows
/// the empty state instead of an empty ring. Pure math, no clock.
List<DonutSegment> donutSegments({
  required int bankToman,
  required Map<String, int> categoryTotals,
  required List<Color> colors,
}) {
  final entries = <(String, int)>[
    ('bank', bankToman),
    for (final category in donutCategories.skip(1))
      (category, categoryTotals[category] ?? 0),
  ].where((entry) => entry.$2 > 0).toList();
  final total = entries.fold<int>(0, (sum, e) => sum + e.$2);
  if (total <= 0 || entries.isEmpty) {
    return [];
  }
  final segments = <DonutSegment>[];
  var assigned = 0.0;
  for (var i = 0; i < entries.length; i++) {
    final (category, value) = entries[i];
    final isLast = i == entries.length - 1;
    // The last live segment takes the remainder, so the fractions
    // sum to exactly 1.0 — the painter can trust the sum.
    final fraction = isLast ? 1.0 - assigned : value / total;
    assigned += fraction;
    segments.add(DonutSegment(
      category: category,
      valueToman: value,
      fraction: fraction,
      color: colors[i % colors.length],
    ));
  }
  return segments;
}

/// The plain-text summary of the donut for screen readers (U-S24):
/// one "label: value Toman" entry per slice, bank included.
String donutSemanticsLabel(
  List<DonutSegment> segments,
  String locale,
) {
  return segments
      .map(
        (s) =>
            '${donutCategoryLabel(s.category, locale)}: '
            '${formatNumber(s.valueToman, locale)} ${AppStrings.t('toman', locale)}',
      )
      .join(', ');
}

/// The donut chart card body (R-131): the ring with the portfolio
/// total in its centre, and a legend below it — one dot, label and
/// Toman value per slice. Balance-hide masks the centre total and
/// the legend values like every other amount (R-122); the ring
/// itself stays, it is a shape, not a number.
class CategoryDonutChart extends StatelessWidget {
  const CategoryDonutChart({
    super.key,
    required this.segments,
    required this.totalToman,
    required this.locale,
  });

  final List<DonutSegment> segments;
  final int totalToman;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final scheme = LocketTheme.colorsOf(context);
    return Column(
      children: [
        Semantics(
          label: donutSemanticsLabel(segments, locale),
          child: SizedBox(
            width: 180,
            height: 180,
            child: CustomPaint(
              painter: _DonutPainter(segments: segments),
              child: Center(
                child: ValueListenableBuilder<bool>(
                  valueListenable: BalanceVisibility.hidden,
                  builder: (context, hidden, child) {
                    return Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // FittedBox: a huge total must scale down
                        // inside the 180 px ring, never wrap or
                        // overflow it.
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            hidden
                                ? BalanceVisibility.maskedText
                                : formatToman(totalToman, locale),
                            maxLines: 1,
                            style: LocketTypography.balanceMedium,
                            textAlign: TextAlign.center,
                          ),
                        ),
                        Text(
                          AppStrings.t('toman', locale),
                          style: LocketTypography.labelSmall.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: LocketSpacing.md),
        // Wrap, not Column: six legend rows would push the card tall
        // on a phone; the wrap uses two per row at phone width.
        Wrap(
          spacing: LocketSpacing.lg,
          runSpacing: LocketSpacing.sm,
          alignment: WrapAlignment.center,
          children: [
            for (final segment in segments)
              _legendRow(segment, scheme),
          ],
        ),
      ],
    );
  }

  Widget _legendRow(DonutSegment segment, LocketColorScheme scheme) {
    // Flexible + FittedBox: at 320 px a huge Toman value plus a long
    // label can exceed the whole row width (the 320 px overflow test
    // caught exactly that), so both texts scale down instead of
    // overflowing.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: segment.color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: LocketSpacing.xs),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              donutCategoryLabel(segment.category, locale),
              maxLines: 1,
              style: LocketTypography.labelLarge.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
        const SizedBox(width: LocketSpacing.xs),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ValueListenableBuilder<bool>(
              valueListenable: BalanceVisibility.hidden,
              builder: (context, hidden, child) {
                return Text(
                  hidden
                      ? BalanceVisibility.maskedText
                      : formatNumber(segment.valueToman, locale),
                  maxLines: 1,
                  // The legend values keep the heavy chart numerals
                  // the old bar chart used (R-093: chart values are
                  // w700).
                  style: LocketTypography.titleMedium.copyWith(
                    color: scheme.onSurface,
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.segments});

  final List<DonutSegment> segments;

  @override
  void paint(Canvas canvas, Size size) {
    if (segments.isEmpty) {
      return;
    }
    const stroke = 22.0;
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    final center = Offset(size.width / 2, size.height / 2);
    final rect = Rect.fromCircle(center: center, radius: radius);
    // Start at the top (-90°) and sweep clockwise; the slices stay
    // tied to their legend dots by colour.
    var startAngle = -math.pi / 2;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;
    const gap = 0.03; // radians of breathing room between slices.
    for (final segment in segments) {
      final sweep = segment.fraction * 2 * math.pi;
      final visible = math.max(0.0, sweep - gap);
      paint.color = segment.color;
      canvas.drawArc(rect, startAngle, visible, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) {
    return oldDelegate.segments != segments;
  }
}

/// The hero's net-worth trend sparkline (R-131): the last
/// [maxPoints] daily snapshots as a thin white polyline over the
/// solid cobalt hero. Paints nothing under two points — one day has
/// no trend yet. White on the hero cobalt is the same pair the
/// balance itself uses (6.06:1 light / 4.69:1 dark), so the line is
/// as readable as the number above it. The area under the line gets
/// a faint white fill so the shape reads at a glance.
class NetWorthSparkline extends StatelessWidget {
  const NetWorthSparkline({super.key, required this.snapshots});

  /// The stored history, oldest first; the painter uses the newest
  /// [maxPoints] entries.
  final List<NetWorthSnapshot> snapshots;

  /// How many days the trend shows: a month fits the hero without
  /// turning it into a chart page.
  static const int maxPoints = 30;

  /// The points to paint, oldest first. Pure and testable — the
  /// painter itself only maps these to the canvas.
  static List<double> trendValues(List<NetWorthSnapshot> snapshots) {
    final recent = snapshots.length > maxPoints
        ? snapshots.sublist(snapshots.length - maxPoints)
        : snapshots;
    return [for (final s in recent) s.totalToman.toDouble()];
  }

  @override
  Widget build(BuildContext context) {
    final values = trendValues(snapshots);
    if (values.length < 2) {
      return const SizedBox.shrink();
    }
    return SizedBox(
      height: 36,
      child: CustomPaint(
        painter: _TrendPainter(values: values),
        child: const SizedBox.expand(),
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  _TrendPainter({required this.values});

  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2) {
      return;
    }
    final minV = values.fold<double>(values.first, math.min);
    final maxV = values.fold<double>(values.first, math.max);
    final span = maxV - minV;
    // Flat history (two equal days): centre the line instead of
    // dividing by zero.
    Offset pointAt(int i) {
      final x = size.width * i / (values.length - 1);
      final y = span <= 0
          ? size.height / 2
          : size.height -
              4 -
              (size.height - 8) * ((values[i] - minV) / span);
      return Offset(x, y);
    }

    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.9)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final fillPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.14)
      ..style = PaintingStyle.fill;
    final path = Path()..moveTo(pointAt(0).dx, pointAt(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(pointAt(i).dx, pointAt(i).dy);
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, fillPaint);
    canvas.drawPath(path, linePaint);
    // A dot on the newest point: the trend's "now" is findable.
    canvas.drawCircle(pointAt(values.length - 1), 3, linePaint);
  }

  @override
  bool shouldRepaint(covariant _TrendPainter oldDelegate) {
    return oldDelegate.values != values;
  }
}
