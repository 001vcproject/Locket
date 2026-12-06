import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/asset_valuation.dart';
import 'package:locket/features/accounting/net_worth_snapshots.dart';
import 'package:locket/features/rates/daily_rates.dart';
import 'package:locket/features/rates/price_provider.dart';

import 'memory_backend.dart';

DailyRates _rates({
  int gold = 35000000,
  int dollar = 294000,
  int emami = 700000000,
  int bahar = 255260000,
  int half = 138350000,
  int quarter = 75120000,
  double btc = 97000,
  double sol = 58.9,
  int fetchedAt = 1700000000000,
}) {
  return DailyRates(
    goldPerGramToman: gold,
    dollarToman: dollar,
    emamiCoinToman: emami,
    baharCoinToman: bahar,
    halfCoinToman: half,
    quarterCoinToman: quarter,
    bitcoinUsd: btc,
    solanaUsd: sol,
    fetchedAtMillis: fetchedAt,
  );
}

OtherAsset _asset({
  String kind = 'cryptocurrency',
  String name = 'Solana',
  double amount = 10,
  String symbol = 'SOL',
  String unit = 'crypto',
  String rateKey = 'sol',
  int? purchasePriceToman,
}) {
  return OtherAsset(
    kind: kind,
    name: name,
    amount: amount,
    id: 'a1',
    updatedAtMillis: 1,
    symbol: symbol,
    unit: unit,
    rateKey: rateKey,
    purchasePriceToman: purchasePriceToman,
  );
}

void main() {
  group('asset valuation (R-112, R-132)', () {
    test('the spec example: 10 SOL x 58.9 USD x 294,000 = 173,166,000 Toman',
        () {
      final rates = _rates(sol: 58.9, dollar: 294000);
      final value = assetValuation(
        _asset(amount: 10),
        rates,
        nowMillis: rates.fetchedAtMillis,
      );
      expect(value.valueToman, 173166000);
      expect(value.hasRate, isTrue);
      expect(value.isStale, isFalse);
    });

    test('the unit price is rounded once; the product uses that price',
        () {
      // 0.5 SOL x 0.5 USD x 294,001 Toman/USD: the displayed unit
      // price is (0.5 x 294,001).round() = 147,001 Toman, and the
      // row shows quantity x displayed unit price = 73,500.5 ->
      // 73,501. The UI stays self-consistent (the unit price the
      // owner sees is the one the value is computed from).
      final rates = _rates(sol: 0.5, dollar: 294001);
      final value = assetValuation(
        _asset(amount: 0.5),
        rates,
        nowMillis: rates.fetchedAtMillis,
      );
      expect(value.valueToman, 73501);
    });

    test('gold values amount x gram price', () {
      final asset = _asset(
        kind: 'gold',
        name: 'Gold',
        amount: 2.5,
        unit: 'gram',
        rateKey: 'gold',
      );
      final value = assetValuation(asset, _rates(gold: 35000000));
      expect(value.valueToman, 87500000);
    });

    test('each coin variant prices by its own rate', () {
      final emami = _asset(
        kind: 'coin',
        amount: 2,
        unit: 'coin',
        rateKey: 'emami',
      );
      final bahar = _asset(
        kind: 'coin',
        amount: 2,
        unit: 'coin',
        rateKey: 'bahar',
      );
      final half = _asset(
        kind: 'coin',
        amount: 2,
        unit: 'coin',
        rateKey: 'half',
      );
      final quarter = _asset(
        kind: 'coin',
        amount: 2,
        unit: 'coin',
        rateKey: 'quarter',
      );
      final rates = _rates();
      expect(assetValuation(emami, rates).valueToman, 1400000000);
      expect(assetValuation(bahar, rates).valueToman, 510520000);
      expect(assetValuation(half, rates).valueToman, 276700000);
      expect(assetValuation(quarter, rates).valueToman, 150240000);
    });

    test('fiat values amount x dollar rate', () {
      final asset = _asset(
        kind: 'dollar',
        name: 'USD',
        amount: 100,
        symbol: 'USD',
        unit: 'fiat',
        rateKey: 'dollar',
      );
      expect(assetValuation(asset, _rates()).valueToman, 29400000);
    });

    test('cash is already Toman and never needs a rate', () {
      final asset = _asset(
        kind: 'cash',
        name: 'Wallet',
        amount: 50000,
        unit: 'toman',
        rateKey: '',
      );
      final value = assetValuation(asset, null);
      expect(value.valueToman, 50000);
      expect(value.hasRate, isTrue);
      expect(value.isStale, isFalse);
    });

    test('missing rates give null with hasRate false, never 0', () {
      final value = assetValuation(_asset(), null);
      expect(value.valueToman, isNull);
      expect(value.hasRate, isFalse);
    });

    test('a zero coin price reads as missing, not as a real price', () {
      final rates = _rates(bahar: 0);
      final asset = _asset(
        kind: 'coin',
        amount: 1,
        unit: 'coin',
        rateKey: 'bahar',
      );
      final value = assetValuation(asset, rates);
      expect(value.valueToman, isNull);
      expect(value.hasRate, isFalse);
    });

    test('a crypto asset with an unmapped symbol has no rate', () {
      final asset = _asset(symbol: 'DOGE', rateKey: '');
      final value = assetValuation(asset, _rates());
      expect(value.valueToman, isNull);
      expect(value.hasRate, isFalse);
    });

    test('stale cache still prices, with the stale flag on', () {
      final now = 1700000000000 + const Duration(hours: 25).inMilliseconds;
      final rates = _rates(fetchedAt: 1700000000000);
      final value = assetValuation(_asset(amount: 1), rates, nowMillis: now);
      expect(value.valueToman, (58.9 * 294000).round());
      expect(value.isStale, isTrue);
      // Fresh rates are not stale.
      final fresh = assetValuation(
        _asset(amount: 1),
        rates,
        nowMillis: 1700000000000 + const Duration(hours: 1).inMilliseconds,
      );
      expect(fresh.isStale, isFalse);
    });

    test('profit/loss versus the purchase price (amount and percent)', () {
      final asset = _asset(amount: 1, purchasePriceToman: 15000000);
      final rates = _rates(sol: 58.9, dollar: 294000);
      expect(assetProfitLoss(asset, rates), (17316600 - 15000000));
      final pct = assetProfitLossPct(asset, rates);
      expect(pct!, closeTo(15.44, 0.01));
      // No purchase price: no P/L, never a fake 0.
      expect(assetProfitLoss(_asset(amount: 1), rates), isNull);
      expect(assetProfitLossPct(_asset(amount: 1), rates), isNull);
      // Unknown value rate: no P/L either.
      expect(assetProfitLoss(_asset(symbol: 'DOGE', rateKey: '', purchasePriceToman: 1), rates), isNull);
    });
  });

  group('legacy asset migration (R-132)', () {
    test('legacy dollar row gains unit, symbol and rateKey', () {
      final asset = OtherAsset.fromJson({
        'kind': 'dollar',
        'name': 'Dollars',
        'amount': 100,
        'id': 'd1',
        'updatedAtMillis': 1,
      });
      expect(asset.unit, 'fiat');
      expect(asset.symbol, 'USD');
      expect(asset.rateKey, 'dollar');
    });

    test('legacy gold row gains gram and the gold rate', () {
      final asset = OtherAsset.fromJson({
        'kind': 'gold',
        'name': 'Gold',
        'amount': 2.5,
      });
      expect(asset.unit, 'gram');
      expect(asset.rateKey, 'gold');
    });

    test('legacy cash row gains toman and no rate', () {
      final asset = OtherAsset.fromJson({
        'kind': 'cash',
        'name': 'Wallet',
        'amount': 50000,
      });
      expect(asset.unit, 'toman');
      expect(asset.rateKey, '');
      expect(assetValuation(asset, null).valueToman, 50000);
    });

    test('legacy crypto row with a Solana name prices itself', () {
      final asset = OtherAsset.fromJson({
        'kind': 'cryptocurrency',
        'name': 'Solana wallet',
        'amount': 10,
      });
      expect(asset.unit, 'crypto');
      expect(asset.symbol, 'SOL');
      expect(asset.rateKey, 'sol');
      expect(
        assetValuation(asset, _rates()).valueToman,
        173166000,
      );
    });

    test('legacy crypto row with a Bitcoin name maps to btc', () {
      final asset = OtherAsset.fromJson({
        'kind': 'cryptocurrency',
        'name': 'My bitcoin savings',
        'amount': 0.1,
      });
      expect(asset.symbol, 'BTC');
      expect(asset.rateKey, 'btc');
    });

    test('legacy crypto row with an unknown name keeps empty symbol',
        () {
      final asset = OtherAsset.fromJson({
        'kind': 'cryptocurrency',
        'name': 'Shiny coins',
        'amount': 3,
      });
      expect(asset.symbol, '');
      expect(asset.rateKey, '');
      expect(assetValuation(asset, _rates()).hasRate, isFalse);
    });

    test('a stored new-format row round-trips without re-derivation', () {
      final asset = _asset(purchasePriceToman: 15000000);
      final roundTrip = OtherAsset.fromJson(asset.toJson());
      expect(roundTrip.symbol, 'SOL');
      expect(roundTrip.unit, 'crypto');
      expect(roundTrip.rateKey, 'sol');
      expect(roundTrip.purchasePriceToman, 15000000);
    });

    test('persian-digit free-text names still infer the symbol', () {
      expect(inferCryptoSymbol('سولانا (SOL)'), 'SOL');
      expect(inferCryptoSymbol('بیت کوین BTC'), 'BTC');
      expect(inferCryptoSymbol('چیز دیگر'), '');
    });
  });

  group('category totals and portfolio (R-112)', () {
    test('every category is converted to Toman before summing', () {
      final assets = [
        _asset(
          kind: 'cash',
          name: 'Wallet',
          amount: 1000000,
          unit: 'toman',
          rateKey: '',
        ),
        _asset(
          kind: 'dollar',
          name: 'USD',
          amount: 100,
          symbol: 'USD',
          unit: 'fiat',
          rateKey: 'dollar',
        ),
        _asset(amount: 1), // 1 SOL
      ];
      final totals = assetCategoryTotalsToman(assets, _rates());
      expect(totals['cash'], 1000000);
      expect(totals['currency'], 29400000);
      expect(totals['crypto'], 17316600);
      expect(totals['gold'], 0);
      expect(totals['coins'], 0);
    });

    test('unvalued assets contribute nothing to totals or the portfolio',
        () {
      final assets = [
        _asset(amount: 1),
        _asset(symbol: 'DOGE', rateKey: '', name: 'Doge', amount: 9999),
      ];
      final totals = assetCategoryTotalsToman(assets, _rates());
      expect(totals['crypto'], 17316600);
      expect(
        portfolioTotalToman(
          bankTotalToman: 2351491,
          assets: assets,
          rates: _rates(),
        ),
        2351491 + 17316600,
      );
    });

    test('the dashboard hero total is banks plus valued assets', () {
      final total = portfolioTotalToman(
        bankTotalToman: 2351491,
        assets: [
          _asset(
            kind: 'cash',
            name: 'Wallet',
            amount: 50000,
            unit: 'toman',
            rateKey: '',
          ),
        ],
        rates: null,
      );
      expect(total, 2401491);
    });
  });

  group('percentage change vs the previous fetch (R-132)', () {
    test('computes the percent change between two sets', () {
      final prev = _rates(dollar: 290000);
      final current = _rates(dollar: 294000);
      final pct = RateQuotes.changePct(current, prev, 'dollar');
      expect(pct, closeTo(1.379, 0.001));
    });

    test('negative change is negative, not absolute', () {
      final prev = _rates(dollar: 300000);
      final current = _rates(dollar: 294000);
      expect(RateQuotes.changePct(current, prev, 'dollar')!, lessThan(0));
    });

    test('a missing previous set gives null, never 0%', () {
      expect(RateQuotes.changePct(_rates(), null, 'dollar'), isNull);
    });

    test('a new coin absent from the previous fetch gives null', () {
      final prev = _rates(bahar: 0);
      final current = _rates(bahar: 255260000);
      expect(RateQuotes.changePct(current, prev, 'bahar'), isNull);
    });

    test('crypto change uses the Toman-converted price', () {
      final prev = _rates(sol: 50, dollar: 294000);
      final current = _rates(sol: 55, dollar: 294000);
      final pct = RateQuotes.changePct(current, prev, 'sol');
      expect(pct, closeTo(10.0, 0.001));
    });
  });

  group('TgjuPriceProvider wraps the service and publishes the notifier', () {
    test('fetchAll returns quotes keyed by rateKey', () async {
      Future<String> fakeFetcher(Uri uri) async {
        final slug = uri.pathSegments.last;
        const prices = {
          'geram18': '350,000,000',
          'price_dollar_rl': '2,940,000',
          'sekee': '7,000,000,000',
          'sekeb': '2,552,600,000',
          'nim': '1,383,500,000',
          'rob': '751,200,000',
          'crypto-bitcoin': '97000',
          'crypto-solana': '58.9',
        };
        return jsonEncode({
          'response': {
            'summary': {'price': {'plain': prices[slug]}},
          },
        });
      }

      final service = DailyRatesService(
        fetcher: fakeFetcher,
        backend: MemoryBackend(),
      );
      final provider = TgjuPriceProvider(service: service);
      final quotes = await provider.fetchAll();
      expect(quotes['dollar']!.priceToman, 294000);
      expect(quotes['gold']!.priceToman, 35000000);
      expect(quotes['emami']!.priceToman, 700000000);
      expect(quotes['bahar']!.priceToman, 255260000);
      expect(quotes['half']!.priceToman, 138350000);
      expect(quotes['quarter']!.priceToman, 75120000);
      expect(quotes['sol']!.priceUsd, 58.9);
      expect(quotes['sol']!.priceToman, (58.9 * 294000).round());
      expect(quotes['btc']!.priceToman, (97000 * 294000).round());
    });
  });

  group('net-worth snapshots (R-132)', () {
    final now = DateTime(2026, 12, 6, 15, 30).millisecondsSinceEpoch;

    test('one entry per day: a second record on the same day replaces it',
        () async {
      final store = NetWorthSnapshotStore(backend: MemoryBackend());
      await store.record(
        totalToman: 100,
        banksToman: 60,
        assetsToman: 40,
        nowMillis: now,
      );
      await store.record(
        totalToman: 200,
        banksToman: 150,
        assetsToman: 50,
        nowMillis: now + const Duration(hours: 2).inMilliseconds,
      );
      final entries = await store.load();
      expect(entries.length, 1);
      expect(entries.first.totalToman, 200);
    });

    test('entries sort by day and the list caps at 365', () async {
      final store = NetWorthSnapshotStore(backend: MemoryBackend());
      for (var i = 0; i < 400; i++) {
        await store.record(
          totalToman: i,
          banksToman: i,
          assetsToman: 0,
          nowMillis: now + i * const Duration(days: 1).inMilliseconds,
        );
      }
      final entries = await store.load();
      expect(entries.length, 365);
      expect(entries.first.totalToman, 35);
      expect(entries.last.totalToman, 399);
    });

    test('needsSnapshotFor is true for a fresh day, false after recording',
        () async {
      final store = NetWorthSnapshotStore(backend: MemoryBackend());
      expect(await store.needsSnapshotFor(now), isTrue);
      await store.record(
        totalToman: 100,
        banksToman: 100,
        assetsToman: 0,
        nowMillis: now,
      );
      expect(await store.needsSnapshotFor(now), isFalse);
      // The next day needs one again.
      expect(
        await store.needsSnapshotFor(now + const Duration(days: 1).inMilliseconds),
        isTrue,
      );
    });

    test('corrupt snapshot data throws, never reads as empty (C-01)',
        () async {
      final backend = MemoryBackend();
      await backend.saveString('net_worth_snapshots', 'not-json');
      final store = NetWorthSnapshotStore(backend: backend);
      await expectLater(
        store.load(),
        throwsA(isA<CorruptStoreException>()),
      );
    });
  });

  group('low-balance threshold field (R-111, D-143)', () {
    test('defaults to 1,000,000 when the card has none of its own', () {
      final account = BankAccount(
        bankName: 'Tejarat',
        cardNumber: '1',
        accountNumber: '',
        iban: '',
        balanceToman: 0,
      );
      expect(lowBalanceThresholdFor(account), 1000000);
      final custom = account.copyWith(lowBalanceThresholdToman: 5000000);
      expect(lowBalanceThresholdFor(custom), 5000000);
    });

    test('the threshold round-trips through the JSON store', () {
      final account = BankAccount(
        bankName: 'Tejarat',
        cardNumber: '6037991123456789',
        accountNumber: '123',
        iban: 'IR123456789012345678901234',
        balanceToman: 1200000,
        id: 'acc1',
        lowBalanceThresholdToman: 2500000,
      );
      final parsed = BankAccount.fromJson(account.toJson());
      expect(parsed.lowBalanceThresholdToman, 2500000);
      // A legacy row without the field reads as null (default applies).
      final legacy = BankAccount.fromJson({
        'bankName': 'Tejarat',
        'cardNumber': '1',
        'accountNumber': '',
        'iban': '',
        'balanceToman': 0,
      });
      expect(legacy.lowBalanceThresholdToman, isNull);
      expect(lowBalanceThresholdFor(legacy), 1000000);
      // copyWith can clear it back to the default.
      final cleared = account.copyWith(clearLowBalanceThreshold: true);
      expect(cleared.lowBalanceThresholdToman, isNull);
    });
  });

  group('DailyRates legacy caches and optional coin variants', () {
    test('an old cache without the new coins reads them as missing',
        () {
      final rates = DailyRates.fromJson({
        'goldPerGramToman': 35000000,
        'dollarToman': 294000,
        'emamiCoinToman': 700000000,
        'bitcoinUsd': 97000,
        'solanaUsd': 58.9,
        'fetchedAtMillis': 1700000000000,
      });
      expect(rates.baharCoinToman, 0);
      expect(rates.halfCoinToman, 0);
      expect(rates.quarterCoinToman, 0);
      expect(ratePriceToman(rates, 'bahar'), isNull);
    });

    test('a missing coin slug does not sink the fetch (R-132)', () async {
      Future<String> fakeFetcher(Uri uri) async {
        final slug = uri.pathSegments.last;
        const prices = {
          'geram18': '350,000,000',
          'price_dollar_rl': '2,940,000',
          'sekee': '7,000,000,000',
          'crypto-bitcoin': '97000',
          'crypto-solana': '58.9',
        };
        return jsonEncode({
          'response': {
            'summary': {'price': {'plain': prices[slug]}},
          },
        });
      }

      final service = DailyRatesService(
        fetcher: fakeFetcher,
        backend: MemoryBackend(),
      );
      // The three coin slugs are unmapped in the fake, so their
      // bodies carry no price: the core five must survive and the
      // variants must read as missing (0), never failing the fetch.
      final rates = await service.fetch();
      expect(rates.dollarToman, 294000);
      expect(rates.emamiCoinToman, 700000000);
      expect(rates.baharCoinToman, 0);
      expect(rates.halfCoinToman, 0);
      expect(rates.quarterCoinToman, 0);
    });

    test('a coin-variant failure does not sink the core rates', () {
      final rates = DailyRatesService.parseRates({
        'gold': jsonEncode({
          'response': {
            'summary': {'price': {'plain': '350,000,000'}},
          },
        }),
        'dollar': jsonEncode({
          'response': {
            'summary': {'price': {'plain': '2,940,000'}},
          },
        }),
        'coin': jsonEncode({
          'response': {
            'summary': {'price': {'plain': '7,000,000,000'}},
          },
        }),
        'bahar': 'not-json',
        'half': '',
        'quarter': jsonEncode({
          'response': {
            'summary': {'price': {'plain': '0'}},
          },
        }),
        'bitcoin': jsonEncode({
          'response': {
            'summary': {'price': {'plain': '97000'}},
          },
        }),
        'solana': jsonEncode({
          'response': {
            'summary': {'price': {'plain': '58.9'}},
          },
        }),
      }, fetchedAtMillis: 1700000000000);
      expect(rates, isNotNull);
      expect(rates!.emamiCoinToman, 700000000);
      expect(rates.baharCoinToman, 0);
      expect(rates.halfCoinToman, 0);
      expect(rates.quarterCoinToman, 0);
      expect(rates.dollarToman, 294000);
    });

    test('the previous cache is written on save and readable back',
        () async {
      final backend = MemoryBackend();
      final service = DailyRatesService(backend: backend);
      final first = _rates(dollar: 290000, fetchedAt: 1000);
      final second = _rates(dollar: 294000, fetchedAt: 2000);
      await service.saveCached(first);
      await service.saveCached(second);
      expect((await service.loadCached())!.dollarToman, 294000);
      expect((await service.loadCachedPrevious())!.dollarToman, 290000);
      // RateQuotes picks it up for the offline % change.
      final pct = RateQuotes.changePct(
        await service.loadCached(),
        await service.loadCachedPrevious(),
        'dollar',
      );
      expect(pct, closeTo(1.379, 0.001));
    });
  });
}
