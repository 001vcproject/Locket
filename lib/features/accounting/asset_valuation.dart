/// Asset valuation in Toman (R-112, R-132, D-146).
///
/// Every asset kind with a known rate shows its current value in
/// Toman:
/// - gold/coin/fiat: amount × Toman price
/// - crypto: amount × USD price × USD→Toman rate (the spec example:
///   10 SOL × 58.9 × 294,000 = 173,166,000 Toman)
/// - plain cash: the amount itself (it already is Toman)
///
/// The Toman value is computed at display time only — it is never
/// stored and never synchronized (R-112: no derived values travel).
/// A missing or zero rate yields a [AssetValuation] with a null
/// value, never a number built from mixed times.
library;

import '../../../core/utils/format.dart';
import '../rates/daily_rates.dart';
import 'accounting_models.dart';

/// The dashboard category breakdown vocabulary (R-131 donut in Phase
/// 4 uses the same buckets): bank, cash, gold, coins, currency
/// (fiat), crypto. The dashboard hero total is bank balances plus
/// every valued asset.
const List<String> assetCategories = [
  'bank',
  'cash',
  'gold',
  'coins',
  'currency',
  'crypto',
];

/// One asset's computed value at one moment.
class AssetValuation {
  const AssetValuation({
    required this.valueToman,
    required this.hasRate,
    required this.isStale,
  });

  /// The value in whole Toman, or null when no usable rate exists
  /// (missing, zero, or a crypto asset whose symbol the source does
  /// not price). Null is "cannot price right now", never 0.
  final int? valueToman;

  /// False when no rate exists at all (show "–" and, for a crypto
  /// asset with no symbol, prompt the edit sheet once).
  final bool hasRate;

  /// True when the rates used are stale (older than 24 h): the UI
  /// shows a stale badge with the cached timestamp (R-132).
  final bool isStale;
}

/// True when [rates] are older than 24 hours at [nowMillis].
bool ratesAreStale(DailyRates? rates, int nowMillis) {
  if (rates == null) {
    return false;
  }
  return nowMillis - rates.fetchedAtMillis > const Duration(hours: 24).inMilliseconds;
}

/// The Toman price of one unit of [rateKey] from [rates], or null
/// when the rate is missing/zero. Crypto prices are converted to
/// Toman through the dollar rate; a zero dollar rate means "cannot
/// price", never 0.
int? ratePriceToman(DailyRates? rates, String rateKey) {
  if (rates == null) {
    return null;
  }
  switch (rateKey) {
    case 'gold':
      return rates.goldPerGramToman > 0 ? rates.goldPerGramToman : null;
    case 'dollar':
      return rates.dollarToman > 0 ? rates.dollarToman : null;
    case 'emami':
      return rates.emamiCoinToman > 0 ? rates.emamiCoinToman : null;
    case 'bahar':
      return rates.baharCoinToman > 0 ? rates.baharCoinToman : null;
    case 'half':
      return rates.halfCoinToman > 0 ? rates.halfCoinToman : null;
    case 'quarter':
      return rates.quarterCoinToman > 0 ? rates.quarterCoinToman : null;
    case 'btc':
      if (rates.bitcoinUsd <= 0 || rates.dollarToman <= 0) {
        return null;
      }
      return (rates.bitcoinUsd * rates.dollarToman).round();
    case 'sol':
      if (rates.solanaUsd <= 0 || rates.dollarToman <= 0) {
        return null;
      }
      return (rates.solanaUsd * rates.dollarToman).round();
    default:
      return null;
  }
}

/// Computes one asset's current value in Toman. Pure and fully
/// unit-tested: rounding (final product rounded once, half away from
/// zero via [num.round]), missing price (null, hasRate false), stale
/// cache (hasRate true + isStale true), and the spec example
/// (10 SOL × 58.9 × 294,000 = 173,166,000) are all covered.
AssetValuation assetValuation(
  OtherAsset asset,
  DailyRates? rates, {
  int? nowMillis,
}) {
  final stale = ratesAreStale(rates, nowMillis ?? DateTime.now().millisecondsSinceEpoch);
  final rateKey = asset.rateKey;
  switch (asset.unit) {
    case 'toman':
      // Plain cash: already Toman, no rate involved.
      return AssetValuation(
        valueToman: asset.amount.round(),
        hasRate: true,
        isStale: false,
      );
    case 'gram':
    case 'coin':
    case 'fiat':
      final price = ratePriceToman(rates, rateKey);
      if (price == null) {
        return AssetValuation(valueToman: null, hasRate: false, isStale: stale);
      }
      return AssetValuation(
        valueToman: (asset.amount * price).round(),
        hasRate: true,
        isStale: stale,
      );
    case 'crypto':
      final price = ratePriceToman(rates, rateKey);
      if (price == null) {
        return AssetValuation(valueToman: null, hasRate: false, isStale: stale);
      }
      return AssetValuation(
        valueToman: (asset.amount * price).round(),
        hasRate: true,
        isStale: stale,
      );
    default:
      // An unknown unit (a hand-edited row): cannot price.
      return AssetValuation(valueToman: null, hasRate: false, isStale: stale);
  }
}

/// Profit/loss in Toman versus the purchase price: null when no
/// purchase price is known. Positive = profit, negative = loss.
int? assetProfitLoss(OtherAsset asset, DailyRates? rates, {int? nowMillis}) {
  final purchase = asset.purchasePriceToman;
  if (purchase == null) {
    return null;
  }
  final value = assetValuation(asset, rates, nowMillis: nowMillis).valueToman;
  if (value == null) {
    return null;
  }
  return value - purchase;
}

/// Profit/loss as a percentage of the purchase price, or null when
/// either side is unknown or the purchase price is zero.
double? assetProfitLossPct(
  OtherAsset asset,
  DailyRates? rates, {
  int? nowMillis,
}) {
  final purchase = asset.purchasePriceToman;
  if (purchase == null || purchase == 0) {
    return null;
  }
  final pl = assetProfitLoss(asset, rates, nowMillis: nowMillis);
  if (pl == null) {
    return null;
  }
  return pl / purchase * 100;
}

/// The dashboard category an asset belongs to (R-131 breakdown).
String assetCategory(OtherAsset asset) {
  switch (asset.unit) {
    case 'toman':
      return 'cash';
    case 'gram':
      return 'gold';
    case 'coin':
      return 'coins';
    case 'fiat':
      return 'currency';
    case 'crypto':
      return 'crypto';
    default:
      return 'cash';
  }
}

/// Every asset valued and summed per category, all in Toman (the
/// fix for the old mixed-unit chart: kinds are never summed across
/// units — each is converted to Toman first, and unvalued assets
/// contribute nothing). Bank totals are added by the caller.
Map<String, int> assetCategoryTotalsToman(
  List<OtherAsset> assets,
  DailyRates? rates, {
  int? nowMillis,
}) {
  final totals = {for (final c in assetCategories) c: 0};
  for (final asset in assets) {
    final value = assetValuation(asset, rates, nowMillis: nowMillis).valueToman;
    if (value == null) {
      continue;
    }
    final category = assetCategory(asset);
    totals[category] = (totals[category] ?? 0) + value;
  }
  return totals;
}

/// The whole portfolio in Toman: bank balances plus every valued
/// asset (R-112). This is the dashboard hero total.
int portfolioTotalToman({
  required int bankTotalToman,
  required List<OtherAsset> assets,
  required DailyRates? rates,
  int? nowMillis,
}) {
  final assetTotal = assetCategoryTotalsToman(
    assets,
    rates,
    nowMillis: nowMillis,
  ).values.fold<int>(0, (sum, value) => sum + value);
  return bankTotalToman + assetTotal;
}

/// Display text for one asset row: the localized value, or "–" when
/// the rate is missing (never a number built from mixed times,
/// R-112). The unit rides along for unvalued display.
String assetValueText(OtherAsset asset, DailyRates? rates, String locale,
    {int? nowMillis}) {
  final value = assetValuation(asset, rates, nowMillis: nowMillis).valueToman;
  if (value == null) {
    return '–';
  }
  return formatNumber(value, locale);
}
