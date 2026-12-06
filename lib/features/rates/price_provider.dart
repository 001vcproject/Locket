/// Price source abstraction and the shared reactive rates state
/// (R-112/R-132, D-146).
///
/// The TGJU website endpoint stays the real source, but it now sits
/// behind one interface ([PriceProvider]) so it can be swapped for
/// another source without touching the valuation or the UI. The
/// [RatesNotifier] is the one shared, reactive copy of the latest
/// rates: whenever the rates refresh, every listener (Dashboard
/// total, asset values, snapshots) recomputes at once — no manual
/// refresh anywhere (R-132). It follows the same static-notifier
/// pattern as BalanceVisibility (D-144): the pages stay mounted in
/// the shell's IndexedStack, so a per-page copy would drift.
library;

import 'package:flutter/foundation.dart';

import 'daily_rates.dart';

/// One priced rate, keyed by the asset [rateKey] vocabulary:
/// 'gold', 'dollar', 'emami', 'bahar', 'half', 'quarter' (Toman
/// prices) and 'btc', 'sol' (US-dollar prices, converted to Toman
/// through the 'dollar' quote at display time).
class RateQuote {
  const RateQuote({
    required this.rateKey,
    required this.priceToman,
    this.priceUsd,
    required this.fetchedAtMillis,
  });

  final String rateKey;

  /// The price in Toman. For crypto quotes this is already the Toman
  /// value of one unit (USD price × dollar rate), so a valuation never
  /// multiplies twice.
  final int priceToman;

  /// The raw US-dollar price when the source lists the rate in USD
  /// (crypto), null for Toman-native rates.
  final double? priceUsd;

  final int fetchedAtMillis;
}

/// Where the app gets its prices. One method, one flat map keyed by
/// rateKey. Throw [RatesFetchException] on failure; callers fall back
/// to the cached rates.
abstract class PriceProvider {
  Future<Map<String, RateQuote>> fetchAll();
}

/// The real source: wraps the existing [DailyRatesService] (TGJU
/// profile endpoint, same slugs, same cache) so the old fetch path,
/// its tests and its hardening stay in use.
class TgjuPriceProvider implements PriceProvider {
  TgjuPriceProvider({DailyRatesService? service}) : _service = service ?? DailyRatesService();

  final DailyRatesService _service;

  @override
  Future<Map<String, RateQuote>> fetchAll() async {
    final rates = await _service.fetch();
    await _service.saveCached(rates);
    RatesNotifier.update(rates);
    return RateQuotes.fromRates(rates);
  }
}

/// Builds the quote map from one [DailyRates] set.
class RateQuotes {
  const RateQuotes._();

  static Map<String, RateQuote> fromRates(DailyRates rates) {
    final quotes = <String, RateQuote>{
      'gold': RateQuote(
        rateKey: 'gold',
        priceToman: rates.goldPerGramToman,
        fetchedAtMillis: rates.fetchedAtMillis,
      ),
      'dollar': RateQuote(
        rateKey: 'dollar',
        priceToman: rates.dollarToman,
        fetchedAtMillis: rates.fetchedAtMillis,
      ),
      'emami': RateQuote(
        rateKey: 'emami',
        priceToman: rates.emamiCoinToman,
        fetchedAtMillis: rates.fetchedAtMillis,
      ),
      if (rates.baharCoinToman > 0)
        'bahar': RateQuote(
          rateKey: 'bahar',
          priceToman: rates.baharCoinToman,
          fetchedAtMillis: rates.fetchedAtMillis,
        ),
      if (rates.halfCoinToman > 0)
        'half': RateQuote(
          rateKey: 'half',
          priceToman: rates.halfCoinToman,
          fetchedAtMillis: rates.fetchedAtMillis,
        ),
      if (rates.quarterCoinToman > 0)
        'quarter': RateQuote(
          rateKey: 'quarter',
          priceToman: rates.quarterCoinToman,
          fetchedAtMillis: rates.fetchedAtMillis,
        ),
      'btc': RateQuote(
        rateKey: 'btc',
        priceToman: (rates.bitcoinUsd * rates.dollarToman).round(),
        priceUsd: rates.bitcoinUsd,
        fetchedAtMillis: rates.fetchedAtMillis,
      ),
      'sol': RateQuote(
        rateKey: 'sol',
        priceToman: (rates.solanaUsd * rates.dollarToman).round(),
        priceUsd: rates.solanaUsd,
        fetchedAtMillis: rates.fetchedAtMillis,
      ),
    };
    return quotes;
  }

  /// Percentage change between two sets for one rateKey, computed
  /// against the previous cached fetch (the TGJU profile response
  /// carries no change field, verified 2026-12-06). Null when the
  /// previous price is missing or zero — never a made-up 0%.
  static double? changePct(DailyRates? current, DailyRates? previous, String rateKey) {
    if (current == null || previous == null) {
      return null;
    }
    final now = _priceOf(current, rateKey);
    final before = _priceOf(previous, rateKey);
    if (now == null || before == null || before <= 0) {
      return null;
    }
    return (now - before) / before * 100;
  }

  /// One rate's price in Toman from a [DailyRates] set: crypto is
  /// converted through the dollar rate; an absent (0) new-coin field
  /// counts as missing.
  static int? _priceOf(DailyRates rates, String rateKey) {
    switch (rateKey) {
      case 'gold':
        return rates.goldPerGramToman;
      case 'dollar':
        return rates.dollarToman;
      case 'emami':
        return rates.emamiCoinToman;
      case 'bahar':
        return rates.baharCoinToman > 0 ? rates.baharCoinToman : null;
      case 'half':
        return rates.halfCoinToman > 0 ? rates.halfCoinToman : null;
      case 'quarter':
        return rates.quarterCoinToman > 0 ? rates.quarterCoinToman : null;
      case 'btc':
        return rates.dollarToman > 0
            ? (rates.bitcoinUsd * rates.dollarToman).round()
            : null;
      case 'sol':
        return rates.dollarToman > 0
            ? (rates.solanaUsd * rates.dollarToman).round()
            : null;
      default:
        return null;
    }
  }
}

/// Test double with canned quotes.
class FakePriceProvider implements PriceProvider {
  FakePriceProvider(this.quotes);

  Map<String, RateQuote> quotes;

  @override
  Future<Map<String, RateQuote>> fetchAll() async => quotes;
}

/// The shared reactive rates state (R-132): one notifier, updated by
/// the rates card after every fetch and seeded from the device cache
/// once per app run. Valuation listeners recompute on every change.
/// The rates themselves are a device cache and never synchronize.
class RatesNotifier {
  const RatesNotifier._();

  /// The latest known rates, cached or fetched. Null until the first
  /// load finishes.
  static final ValueNotifier<DailyRates?> latest = ValueNotifier<DailyRates?>(null);

  /// The previous cached fetch, when one exists, for the % change.
  static final ValueNotifier<DailyRates?> previous = ValueNotifier<DailyRates?>(null);

  static bool _seeded = false;

  /// Seeds the notifier from the device cache once per app run (at
  /// the first Dashboard load). Later fetches overwrite [latest];
  /// the value that was there before moves to [previous].
  static Future<void> ensureSeeded([DailyRatesService? service]) async {
    if (_seeded) {
      return;
    }
    _seeded = true;
    final store = service ?? DailyRatesService();
    final cached = await store.loadCached();
    if (cached != null) {
      previous.value = await store.loadCachedPrevious();
      latest.value = cached;
    }
  }

  /// Publishes a freshly fetched set: the old latest becomes
  /// [previous] (so the % change survives offline too) and [latest]
  /// is replaced.
  static void update(DailyRates rates) {
    final old = latest.value;
    if (old != null) {
      previous.value = old;
    }
    latest.value = rates;
  }

  /// True when the latest set is older than [maxAge]: the UI shows
  /// the stale badge next to values computed from it (R-132). A null
  /// set is not stale — it is missing, a different state.
  static bool isStale({Duration maxAge = const Duration(hours: 24), int? nowMillis}) {
    final rates = latest.value;
    if (rates == null) {
      return false;
    }
    final now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
    return now - rates.fetchedAtMillis > maxAge.inMilliseconds;
  }
}
