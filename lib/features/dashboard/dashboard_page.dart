import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/utils/format.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/empty_state.dart';
import '../accounting/bank_account_card.dart';
import '../accounting/other_assets_page.dart';

/// Dashboard overview: a prominent total-balance header, overview cards,
/// shortcut tiles, and a bar chart of asset totals per category. Every
/// value comes from local data (starting at 0); nothing is invented.
class DashboardPage extends StatefulWidget {
  const DashboardPage({
    super.key,
    required this.locale,
    required this.onNavigate,
  });

  final String locale;
  final ValueChanged<int> onNavigate;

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

  int get _totalBalance {
    var total = _accounts.fold<int>(0, (sum, a) => sum + a.balanceToman);
    total += _assets
        .where((a) => a.kind == 'cash')
        .fold<int>(0, (sum, a) => sum + a.amount.round());
    return total;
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

  Widget _overviewCard(String label, String value, IconData icon) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: scheme.primaryContainer,
              child: Icon(icon, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(height: AppSpacing.md),
            Text(
              label,
              style: AppTypography.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(value, style: AppTypography.balanceMedium),
          ],
        ),
      ),
    );
  }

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
              CircleAvatar(
                radius: 20,
                backgroundColor: scheme.secondaryContainer,
                child: Icon(icon, color: scheme.onSecondaryContainer),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(label, style: AppTypography.titleMedium),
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
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(AppSpacing.pagePadding),
        children: [
          Text(
            AppStrings.t('dashboard', locale),
            style: AppTypography.pageTitle,
          ),
          const SizedBox(height: AppSpacing.lg),
          // Total balance header.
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
                Text(
                  formatToman(_totalBalance),
                  style: AppTypography.balanceLarge.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  '${toPersianDigits(_accounts.length.toString())} '
                  '${AppStrings.t('bankAccounts', locale)}'
                  ' · ${toPersianDigits(_assets.length.toString())} '
                  '${AppStrings.t('otherAssets', locale)}',
                  style: AppTypography.bodyMedium.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sectionGap),
          Text(
            AppStrings.t('overview', locale),
            style: AppTypography.sectionTitle,
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: _overviewCard(
                  AppStrings.t('bankAccounts', locale),
                  toPersianDigits(_accounts.length.toString()),
                  Icons.account_balance,
                ),
              ),
              const SizedBox(width: AppSpacing.cardGap),
              Expanded(
                child: _overviewCard(
                  AppStrings.t('assetsCount', locale),
                  toPersianDigits(_assets.length.toString()),
                  Icons.pie_chart,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sectionGap),
          Text(
            AppStrings.t('shortcuts', locale),
            style: AppTypography.sectionTitle,
          ),
          const SizedBox(height: AppSpacing.md),
          _shortcutTile(
            AppStrings.t('accounting', locale),
            Icons.account_balance,
            () => widget.onNavigate(1),
          ),
          const SizedBox(height: AppSpacing.cardGap),
          _shortcutTile(
            AppStrings.t('daftarche', locale),
            Icons.book,
            () => widget.onNavigate(2),
          ),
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
                  ? AssetBarChart(totals: totals, locale: locale)
                  : EmptyState(
                      icon: Icons.bar_chart,
                      title: AppStrings.t('charts', locale),
                      message: AppStrings.t('chartEmpty', locale),
                      actionLabel: AppStrings.t('accounting', locale),
                      onAction: () => widget.onNavigate(1),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bar chart drawn with a CustomPainter (no chart dependency).
/// Shows the asset totals per category with a value label above each
/// bar and the category name below it. In Persian the order is reversed
/// so the first category sits on the right, matching RTL reading.
class AssetBarChart extends StatelessWidget {
  const AssetBarChart({
    super.key,
    required this.totals,
    required this.locale,
  });

  final Map<String, double> totals;
  final String locale;

  String _valueLabel(String kind, double value) {
    if (kind == 'cash') {
      final separator = locale == 'fa' ? '٬' : ',';
      final grouped = value.round().toString().replaceAllMapped(
            RegExp(r'\B(?=(\d{3})+(?!\d))'),
            (_) => separator,
          );
      return locale == 'fa' ? toPersianDigits(grouped) : grouped;
    }
    final text = value
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'\.?0+$'), '');
    return locale == 'fa' ? toPersianDigits(text) : text;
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
              child: Text(
                _valueLabel(kind, totals[kind] ?? 0),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.labelMedium.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            );
          }).toList(),
        ),
        const SizedBox(height: AppSpacing.sm),
        SizedBox(
          height: 160,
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
                maxLines: 1,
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
    final barWidth = slotWidth * 0.5;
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
