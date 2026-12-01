import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/utils/format.dart';
import '../accounting/bank_account_card.dart';
import '../accounting/other_assets_page.dart';

/// Dashboard overview: total balance, bank account count and asset count,
/// all computed from local data (starting at 0), shortcuts to Accounting
/// and Daftarche, and a simple custom bar chart of asset totals per
/// category (cash, dollar, gold, cryptocurrency).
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon),
            const SizedBox(height: 8),
            Text(label, style: Theme.of(context).textTheme.bodyMedium),
            const SizedBox(height: 4),
            Text(value, style: Theme.of(context).textTheme.titleLarge),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final totals = _categoryTotals;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          AppStrings.t('dashboard', locale),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 16),
        _overviewCard(
          AppStrings.t('totalBalance', locale),
          formatToman(_totalBalance),
          Icons.account_balance_wallet,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _overviewCard(
                AppStrings.t('bankAccounts', locale),
                toPersianDigits(_accounts.length.toString()),
                Icons.account_balance,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _overviewCard(
                AppStrings.t('assetsCount', locale),
                toPersianDigits(_assets.length.toString()),
                Icons.pie_chart,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          AppStrings.t('shortcuts', locale),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => widget.onNavigate(1),
                icon: const Icon(Icons.account_balance),
                label: Text(AppStrings.t('accounting', locale)),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: () => widget.onNavigate(2),
                icon: const Icon(Icons.book),
                label: Text(AppStrings.t('daftarche', locale)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Text(
          AppStrings.t('charts', locale),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: AssetBarChart(totals: totals, locale: locale),
          ),
        ),
      ],
    );
  }
}

/// Simple bar chart drawn with a CustomPainter (no chart dependency).
/// Shows the asset totals per category; all bars are zero at first.
class AssetBarChart extends StatelessWidget {
  const AssetBarChart({
    super.key,
    required this.totals,
    required this.locale,
  });

  final Map<String, double> totals;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final kinds = ['cash', 'dollar', 'gold', 'cryptocurrency'];
    final maxValue = totals.values.fold<double>(0, math.max);
    return Column(
      children: [
        SizedBox(
          height: 160,
          child: CustomPaint(
            painter: _BarChartPainter(
              values: kinds.map((k) => totals[k] ?? 0).toList(),
              maxValue: maxValue,
              barColor: Theme.of(context).colorScheme.primary,
            ),
            child: const SizedBox.expand(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: kinds.map((kind) {
            return Expanded(
              child: Text(
                assetKindLabel(kind, locale),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium,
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
    required this.barColor,
  });

  final List<double> values;
  final double maxValue;
  final Color barColor;

  @override
  void paint(Canvas canvas, Size size) {
    final baselineY = size.height - 8;
    final axisPaint = Paint()
      ..color = barColor.withValues(alpha: 0.3)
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
    final barPaint = Paint()..color = barColor;
    for (var i = 0; i < values.length; i++) {
      final fraction = maxValue <= 0 ? 0 : (values[i] / maxValue).clamp(0, 1);
      final barHeight = (baselineY - 8) * fraction;
      final left = slotWidth * i + (slotWidth - barWidth) / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, baselineY - barHeight, barWidth, barHeight),
          const Radius.circular(4),
        ),
        barPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _BarChartPainter oldDelegate) {
    return oldDelegate.values != values ||
        oldDelegate.maxValue != maxValue ||
        oldDelegate.barColor != barColor;
  }
}
