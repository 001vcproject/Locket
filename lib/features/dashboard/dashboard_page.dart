import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/page_header.dart';
import '../accounting/bank_account_card.dart';
import '../accounting/other_assets_page.dart';
import '../rates/daily_rates.dart';
import 'daily_rates_card.dart';

/// Dashboard overview: a prominent scoped total-balance panel, summary
/// cards, shortcut tiles, and a bar chart of asset totals per category.
/// Every value comes from local data (starting at 0); nothing is
/// invented (R-021, R-022, R-052 section B).
///
/// Scope note (R-052): the total adds bank balances and cash only, and
/// the panel says so explicitly. Dollars, gold and crypto are shown in
/// their own units in the chart and are never merged into the total.
class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.locale,
    required this.onNavigate,
    this.ratesService,
  });

  final String locale;
  final ValueChanged<int> onNavigate;

  /// Injectable so tests use a fake rates fetcher instead of the
  /// live TGJU endpoint; production passes nothing and the card
  /// creates the real service.
  final DailyRatesService? ratesService;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  final JsonStore _store = JsonStore();
  List<OtherAsset> _assets = [];
  List<BankAccount> _accounts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final assets = await _store.loadList('other_assets');
    final accounts = await _store.loadList('bank_accounts');
    if (mounted) {
      setState(() {
        _assets = assets.map(OtherAsset.fromJson).toList();
        _accounts = accounts.map(BankAccount.fromJson).toList();
      });
    }
  }

  /// Bank balances plus cash, in Toman. This is the only combined
  /// figure on the page and the hero panel states that scope.
  int get _totalBalance {
    var total = _accounts.fold<int>(0, (sum, a) => sum + a.balanceToman);
    total += _assets
        .where((a) => a.kind == 'cash')
        .fold<int>(0, (sum, a) => sum + a.amount.round());
    return total;
  }

  int get _bankTotal {
    return _accounts.fold<int>(0, (sum, a) => sum + a.balanceToman);
  }

  Map<String, double> get _categoryTotals {
    final totals = <String, double>{
      'cash': 0,
      'dollar': 0,
      'gold': 0,
      'cryptocurrency': 0,
    };
    for (final asset in _assets) {
      totals[asset.kind] = (totals[asset.kind] ?? 0) + asset.amount;
    }
    return totals;
  }

  /// Summary card for one group: label, main value, supporting line.
  Widget _summaryCard({
    required IconData icon,
    required String label,
    required String value,
    required String support,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadii.medium),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    icon,
                    size: 22,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.bodyMedium.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            // FittedBox: a long value scales down instead of
            // overflowing the narrow card.
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: AppTypography.balanceSmall,
                maxLines: 1,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              support,
              style: AppTypography.caption.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Shortcut tile: icon, label, chevron. Shortcuts stay secondary to
  /// the financial information above (R-052 section B).
  Widget _shortcutTile(String label, IconData icon, VoidCallback onTap) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.cardPadding),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(AppRadii.medium),
                ),
                alignment: Alignment.center,
                child: Icon(
                  icon,
                  size: 22,
                  color: scheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  label,
                  style: AppTypography.cardTitle,
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    final totals = _categoryTotals;
    final hasChartData = totals.values.any((value) => value > 0);
    final width = MediaQuery.of(context).size.width;
    final pagePadding = AppLayout.pagePaddingFor(width);
    final isWide = width >= AppLayout.expanded;
    return RefreshIndicator(
      onRefresh: _load,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppLayout.maxContentWidth,
          ),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.all(pagePadding),
            children: [
              PageHeader(
                title: AppStrings.t('dashboard', locale),
                subtitle: AppStrings.t('dashboardSubtitle', locale),
              ),
              const SizedBox(height: AppSpacing.xl),
              // Scoped total-balance hero.
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AppSpacing.xl),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadii.extraLarge),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.account_balance_wallet,
                          size: 20,
                          color: scheme.onPrimaryContainer,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          AppStrings.t('totalBalance', locale),
                          style: AppTypography.overlineLabel.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    // FittedBox: a very large total scales down instead
                    // of overflowing the hero panel.
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Text(
                        formatToman(_totalBalance, locale),
                        style: AppTypography.balanceHero.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                        maxLines: 1,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      AppStrings.t('totalBalanceScope', locale),
                      style: AppTypography.bodyMedium.copyWith(
                        color: scheme.onPrimaryContainer.withValues(
                          alpha: 0.85,
                        ),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    // Wrap, not Row: the chips must never overflow on
                    // narrow phones or large text scales.
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: AppSpacing.sm,
                      children: [
                        _heroChip(
                          AppStrings.t('bankAccounts', locale),
                          formatNumber(_accounts.length, locale),
                          scheme,
                        ),
                        _heroChip(
                          AppStrings.t('otherAssets', locale),
                          formatNumber(_assets.length, locale),
                          scheme,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.sectionGap),
              // Daily market rates (R-065): fetched from TGJU when the
              // Dashboard opens and on manual refresh; the card handles
              // its own loading, cache and error states.
              DailyRatesCard(
                locale: locale,
                service: widget.ratesService,
              ),
              const SizedBox(height: AppSpacing.sectionGap),
              Text(
                AppStrings.t('overview', locale),
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: AppSpacing.md),
              // Below ~360px the two cards would each be under 140px
              // wide, so they stack full-width instead of sitting
              // side by side. IntrinsicHeight keeps the side-by-side
              // cards equal in height; the unbounded ListView height
              // itself is never imposed on them.
              if (width < 360)
                ...[
                  _summaryCard(
                    icon: Icons.account_balance,
                    label: AppStrings.t('bankTotal', locale),
                    value: formatToman(_bankTotal, locale),
                    support:
                        '${formatNumber(_accounts.length, locale)} '
                        '${AppStrings.t('bankAccounts', locale)}',
                  ),
                  const SizedBox(height: AppSpacing.cardGap),
                  _summaryCard(
                    icon: Icons.pie_chart,
                    label: AppStrings.t('assetsCount', locale),
                    value: formatNumber(_assets.length, locale),
                    support: AppStrings.t('multipleUnits', locale),
                  ),
                ]
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: _summaryCard(
                          icon: Icons.account_balance,
                          label: AppStrings.t('bankTotal', locale),
                          value: formatToman(_bankTotal, locale),
                          support:
                              '${formatNumber(_accounts.length, locale)} '
                              '${AppStrings.t('bankAccounts', locale)}',
                        ),
                      ),
                      const SizedBox(width: AppSpacing.cardGap),
                      Expanded(
                        child: _summaryCard(
                          icon: Icons.pie_chart,
                          label: AppStrings.t('assetsCount', locale),
                          value: formatNumber(_assets.length, locale),
                          support: AppStrings.t('multipleUnits', locale),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.sectionGap),
              Text(
                AppStrings.t('shortcuts', locale),
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: AppSpacing.md),
              if (isWide)
                Row(
                  children: [
                    Expanded(
                      child: _shortcutTile(
                        AppStrings.t('accounting', locale),
                        Icons.account_balance,
                        () => widget.onNavigate(1),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.cardGap),
                    Expanded(
                      child: _shortcutTile(
                        AppStrings.t('daftarche', locale),
                        Icons.menu_book,
                        () => widget.onNavigate(2),
                      ),
                    ),
                  ],
                )
              else ...[
                _shortcutTile(
                  AppStrings.t('accounting', locale),
                  Icons.account_balance,
                  () => widget.onNavigate(1),
                ),
                const SizedBox(height: AppSpacing.cardGap),
                _shortcutTile(
                  AppStrings.t('daftarche', locale),
                  Icons.menu_book,
                  () => widget.onNavigate(2),
                ),
              ],
              const SizedBox(height: AppSpacing.sectionGap),
              Text(
                AppStrings.t('charts', locale),
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: AppSpacing.md),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.cardPadding),
                  child: hasChartData
                      ? Column(
                          children: [
                            AssetBarChart(totals: totals, locale: locale),
                            const SizedBox(height: AppSpacing.md),
                            Text(
                              AppStrings.t('chartUnitsNote', locale),
                              style: AppTypography.caption.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        )
                      : EmptyState(
                          icon: Icons.bar_chart,
                          title: AppStrings.t('charts', locale),
                          message: AppStrings.t('chartEmpty', locale),
                          actionLabel: AppStrings.t('accounting', locale),
                          onAction: () => widget.onNavigate(1),
                        ),
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heroChip(String label, String count, ColorScheme scheme) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: scheme.onPrimaryContainer.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.full),
      ),
      child: Text(
        '$count $label',
        style: AppTypography.labelMedium.copyWith(
          color: scheme.onPrimaryContainer,
        ),
      ),
    );
  }
}

/// Bar chart drawn with a CustomPainter (no chart dependency).
/// Shows the asset totals per category with a value label above each
/// bar, the category's own unit under the value, and the category name
/// below it. In Persian the order is reversed so the first category
/// sits on the right, matching RTL reading. Values are never combined
/// across units (R-052 section B).
class AssetBarChart extends StatelessWidget {
  const AssetBarChart({
    super.key,
    required this.totals,
    required this.locale,
  });

  final Map<String, double> totals;
  final String locale;

  String _valueLabel(String kind, double value) {
    // All chart values go through the central formatter (D-031);
    // the chart itself only reverses the category order in Persian.
    if (kind == 'cash') {
      return formatNumber(value.round(), locale);
    }
    return formatDecimal(value, locale);
  }

  @override
  Widget build(BuildContext context) {
    const kinds = ['cash', 'dollar', 'gold', 'cryptocurrency'];
    // Reverse in Persian so the chart reads right to left.
    final displayKinds =
        locale == 'fa' ? kinds.reversed.toList() : kinds;
    final maxValue = totals.values.fold<double>(0, math.max);
    final scheme = Theme.of(context).colorScheme;
    final barColors = [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      scheme.primary.withValues(alpha: 0.55),
    ];
    return Column(
      children: [
        Row(
          children: displayKinds.map((kind) {
            return Expanded(
              child: Column(
                children: [
                  Text(
                    _valueLabel(kind, totals[kind] ?? 0),
                    textAlign: TextAlign.center,
                    // Two lines: on a phone each column is only ~80px
                    // wide, so a long value wraps instead of clipping.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelMedium.copyWith(
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    assetUnitLabel(kind, locale),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.labelSmall.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 150,
          child: CustomPaint(
            painter: _BarChartPainter(
              values:
                  displayKinds.map((k) => totals[k] ?? 0).toList(),
              maxValue: maxValue,
              barColors: displayKinds.map((k) {
                return barColors[kinds.indexOf(k)];
              }).toList(),
              axisColor: scheme.outlineVariant,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: displayKinds.map((kind) {
            return Expanded(
              child: Text(
                assetKindLabel(kind, locale),
                textAlign: TextAlign.center,
                // Two lines: Persian names such as "ارز دیجیتال" need
                // the room on a phone-width chart.
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelMedium.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _BarChartPainter extends CustomPainter {
  _BarChartPainter({
    required this.values,
    required this.maxValue,
    required this.barColors,
    required this.axisColor,
  });

  final List<double> values;
  final double maxValue;
  final List<Color> barColors;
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
      final barPaint = Paint()..color = barColors[i % barColors.length];
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, baselineY - barHeight, barWidth, barHeight),
          const Radius.circular(AppRadii.small),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.maxValue != maxValue ||
        oldDelegate.barColors != barColors;
  }
}
