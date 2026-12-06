import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../../core/storage/local_store.dart';

/// Daily market rates for the Dashboard card (R-065).
///
/// Source: the TGJU website's own read-only JSON endpoint, the same one
/// the tgju.org pages use for their live prices — no credentials, no
/// third-party proxy, one plain GET per rate:
///
///   GET https://api.tgju.org/v1/market/indicator/profile/{slug}
///
/// Each response carries `response.summary.price.plain` (the current
/// price as a string) and `response.info.datetime`. Gold, dollar and
/// coin prices come in Rials and are converted to Toman (divided by
/// 10); Bitcoin and Solana come in US dollars and are shown as TGJU
/// shows them, with a dollar sign and no Toman conversion.
///
/// The fetch is all-or-nothing: when any of the five rates cannot be
/// read, the whole fetch fails and the caller falls back to the cached
/// rates. Fetches are rare by design — once when the Dashboard opens
/// and once per manual refresh tap — never on a timer and never
/// retried in a loop.

/// One fetched set of daily rates.
///
/// The three Azadi-coin variants (R-132) were added in Phase 2 of the
/// v0.11.0 redesign; caches written by older builds store none of
/// them, so [fromJson] defaults them to 0 and every reader treats 0
/// as "rate missing", never as a real price.
class DailyRates {
  DailyRates({
    required this.goldPerGramToman,
    required this.dollarToman,
    required this.emamiCoinToman,
    this.baharCoinToman = 0,
    this.halfCoinToman = 0,
    this.quarterCoinToman = 0,
    required this.bitcoinUsd,
    required this.solanaUsd,
    required this.fetchedAtMillis,
  });

  /// 18-karat gold, one gram, in Toman.
  final int goldPerGramToman;

  /// US dollar, in Toman.
  final int dollarToman;

  /// Emami coin, in Toman.
  final int emamiCoinToman;

  /// Bahar Azadi coin, in Toman. 0 when the source gave no price.
  final int baharCoinToman;

  /// Half Azadi coin, in Toman. 0 when the source gave no price.
  final int halfCoinToman;

  /// Quarter Azadi coin, in Toman. 0 when the source gave no price.
  final int quarterCoinToman;

  /// Bitcoin, in US dollars, as TGJU lists it.
  final double bitcoinUsd;

  /// Solana, in US dollars, as TGJU lists it.
  final double solanaUsd;

  /// When this set was fetched, epoch milliseconds, local time.
  final int fetchedAtMillis;

  Map<String, dynamic> toJson() {
    return {
      'goldPerGramToman': goldPerGramToman,
      'dollarToman': dollarToman,
      'emamiCoinToman': emamiCoinToman,
      'baharCoinToman': baharCoinToman,
      'halfCoinToman': halfCoinToman,
      'quarterCoinToman': quarterCoinToman,
      'bitcoinUsd': bitcoinUsd,
      'solanaUsd': solanaUsd,
      'fetchedAtMillis': fetchedAtMillis,
    };
  }

  factory DailyRates.fromJson(Map<String, dynamic> json) {
    return DailyRates(
      goldPerGramToman: (json['goldPerGramToman'] as num).toInt(),
      dollarToman: (json['dollarToman'] as num).toInt(),
      emamiCoinToman: (json['emamiCoinToman'] as num).toInt(),
      // Absent in caches written before the Phase 2 rates extension:
      // a missing coin price reads as 0, which every reader treats as
      // "missing", never as a real price.
      baharCoinToman: (json['baharCoinToman'] as num?)?.toInt() ?? 0,
      halfCoinToman: (json['halfCoinToman'] as num?)?.toInt() ?? 0,
      quarterCoinToman: (json['quarterCoinToman'] as num?)?.toInt() ?? 0,
      bitcoinUsd: (json['bitcoinUsd'] as num).toDouble(),
      solanaUsd: (json['solanaUsd'] as num).toDouble(),
      fetchedAtMillis: (json['fetchedAtMillis'] as num).toInt(),
    );
  }
}

/// A single TGJU profile fetch: the raw response body for one URL.
/// Injectable so tests use canned responses instead of the network.
typedef RatesFetcher = Future<String> Function(Uri uri);

/// Thrown when the rates could not be fetched or parsed. The message
/// never contains response bodies or prices.
class RatesFetchException implements Exception {
  RatesFetchException(this.message);

  final String message;

  @override
  String toString() => 'RatesFetchException: $message';
}

class DailyRatesService {
  DailyRatesService({
    RatesFetcher? fetcher,
    LedgerBackend? backend,
  })  : _fetcher = fetcher ?? _defaultFetcher,
        _backend = backend ?? JsonStore();

  final RatesFetcher _fetcher;
  final LedgerBackend _backend;

  /// Local cache keys (plain device cache, never synchronized: the
  /// sync engine only syncs its own entities, and these keys are not
  /// among them). [prevCacheKey] keeps the previous fetch so the
  /// percentage change works offline and across restarts (R-132).
  static const String cacheKey = 'daily_rates';
  static const String prevCacheKey = 'daily_rates_prev';

  static const String _profileBase =
      'https://api.tgju.org/v1/market/indicator/profile';

  /// TGJU profile slugs. Note the coin slugs: on TGJU "sekee" is the
  /// Emami coin and "sekeb" is the Bahar Azadi coin — the names are
  /// the other way round from the English labels. "nim" and "rob" are
  /// the half and quarter Azadi coins (all three verified live on
  /// 2026-12-06 against the real endpoint, R-132).
  static const Map<String, String> _slugs = {
    'gold': 'geram18',
    'dollar': 'price_dollar_rl',
    'coin': 'sekee',
    'bahar': 'sekeb',
    'half': 'nim',
    'quarter': 'rob',
    'bitcoin': 'crypto-bitcoin',
    'solana': 'crypto-solana',
  };

  /// The coin variants are optional (R-132): a variant whose slug
  /// fails degrades to a missing price instead of failing the whole
  /// fetch. The five core rates stay all-or-nothing.
  static const Set<String> _optionalSlugs = {'bahar', 'half', 'quarter'};

  static const Duration _timeout = Duration(seconds: 10);

  /// Largest response body accepted from TGJU (256 KB). A TGJU
  /// profile response is a few KB; without a cap a hostile or
  /// compromised endpoint could make the app buffer an unbounded
  /// body in memory on every app open (docs/audits/AUDIT_R077.md S-S9).
  static const int _maxBodyBytes = 256 * 1024;

  static const Map<String, String> _headers = {
    'User-Agent':
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
            '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36',
    'Accept': 'application/json',
    'Accept-Language': 'fa,en;q=0.9',
  };

  /// Reads a response body with the 256 KB cap (S-S9). The declared
  /// Content-Length is checked first; a chunked body is capped while
  /// it streams, so neither form can buffer unboundedly. Static so
  /// tests can pin it against a local server.
  ///
  /// The bytes are accumulated first and decoded once at the end:
  /// decoding each chunk separately throws when a multi-byte UTF-8
  /// character is split across a chunk boundary, even though the
  /// response is valid (R-096 S-S03). The cap keeps the buffer
  /// bounded at 256 KB, so the single decode costs nothing extra.
  static Future<String> _readCappedBody(HttpClientResponse response) async {
    final contentLength = response.contentLength;
    if (contentLength > _maxBodyBytes) {
      throw RatesFetchException('response too large');
    }
    final bytes = BytesBuilder(copy: false);
    var total = 0;
    // No Stream.timeout() here on purpose: it never completes under
    // flutter_test's fake async (the timeout wrapper stalls even
    // when the source stream is already done), which left the rates
    // card loading forever and broke every pumpAndSettle in the
    // suite. The read is bounded in time by the timeout on the
    // joined future in [_defaultFetcher] instead, and in size by
    // the 256 KB cap below; the request itself has the 10 s close
    // timeout.
    await response.fold<void>(null, (_, chunk) {
      total += chunk.length;
      if (total > _maxBodyBytes) {
        throw RatesFetchException('response too large');
      }
      bytes.add(chunk);
    });
    try {
      return utf8.decode(bytes.takeBytes());
    } on FormatException {
      throw RatesFetchException('unreadable response');
    }
  }

  /// Test-only entry point to [_readCappedBody]: the production
  /// fetcher is the only other caller.
  static Future<String> readCappedBodyForTest(
    HttpClientResponse response,
  ) =>
      _readCappedBody(response);

  static Future<String> _defaultFetcher(Uri uri) async {
    final client = HttpClient();
    client.connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(uri);
      _headers.forEach(request.headers.set);
      final response = await request.close().timeout(_timeout);
      // The body read is bounded in time here, on the joined
      // future: a stalled chunked response cannot hang the rates
      // load on every Dashboard open (R-096 S-S03). The timeout
      // sits on the future rather than on the stream itself, so it
      // works under flutter_test's fake async, where Stream.timeout()
      // never completes (see _readCappedBody).
      final body = await _readCappedBody(response).timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw RatesFetchException('HTTP ${response.statusCode}');
      }
      return body;
    } on TimeoutException {
      throw RatesFetchException('request timed out');
    } finally {
      client.close();
    }
  }

  /// Parses one TGJU profile response body into its current price.
  /// Returns null when the body is not a readable profile response.
  /// Pure and fully unit-testable: [parseProfilePrice] is the whole
  /// parsing contract.
  static double? parseProfilePrice(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final response = decoded['response'];
      if (response is! Map<String, dynamic>) {
        return null;
      }
      final summary = response['summary'];
      if (summary is! Map<String, dynamic>) {
        return null;
      }
      final price = summary['price'];
      if (price is! Map<String, dynamic>) {
        return null;
      }
      final plain = price['plain'];
      if (plain is num) {
        return plain.toDouble();
      }
      if (plain is String) {
        final cleaned = plain.replaceAll(RegExp(r'[\s,]'), '');
        return double.tryParse(cleaned);
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Builds a [DailyRates] set from the fetched profile bodies,
  /// keyed by rate id ('gold', 'dollar', 'coin', 'bahar', 'half',
  /// 'quarter', 'bitcoin', 'solana'). Returns null when any core
  /// rate is missing or unreadable. Rial prices are converted to
  /// Toman (divided by 10, rounded down); crypto prices stay in US
  /// dollars.
  ///
  /// The three coin variants are optional: a response that carries
  /// the five core rates but no (or an unreadable) variant price
  /// still succeeds, and the missing variant reads as 0 — "rate
  /// missing" for the UI — so one flaky TGJU slug can never fail the
  /// whole fetch.
  static DailyRates? parseRates(
    Map<String, String> bodies, {
    required int fetchedAtMillis,
  }) {
    final values = <String, double>{};
    for (final entry in bodies.entries) {
      final value = parseProfilePrice(entry.value);
      if (value != null && value > 0) {
        values[entry.key] = value;
      }
    }
    final gold = values['gold'];
    final dollar = values['dollar'];
    final coin = values['coin'];
    final bitcoin = values['bitcoin'];
    final solana = values['solana'];
    if (gold == null ||
        dollar == null ||
        coin == null ||
        bitcoin == null ||
        solana == null) {
      return null;
    }
    return DailyRates(
      goldPerGramToman: (gold / 10).floor(),
      dollarToman: (dollar / 10).floor(),
      emamiCoinToman: (coin / 10).floor(),
      baharCoinToman: values['bahar'] != null
          ? (values['bahar']! / 10).floor()
          : 0,
      halfCoinToman: values['half'] != null
          ? (values['half']! / 10).floor()
          : 0,
      quarterCoinToman: values['quarter'] != null
          ? (values['quarter']! / 10).floor()
          : 0,
      bitcoinUsd: bitcoin,
      solanaUsd: solana,
      fetchedAtMillis: fetchedAtMillis,
    );
  }

  /// Fetches all rates from TGJU (five core + three coin variants).
  /// Throws [RatesFetchException] when the network fails or any core
  /// rate cannot be read. A coin variant is optional: its slug failing
  /// (network error or unreadable body) degrades to a missing price,
  /// so one flaky variant can never sink the core rates the whole
  /// valuation depends on. The caller decides what to show on a
  /// failure (cached rates, or the empty state).
  Future<DailyRates> fetch() async {
    final bodies = <String, String>{};
    // Core slugs first, all-or-nothing: a failure here is a failure
    // of the fetch.
    try {
      final coreEntries = _slugs.entries
          .where((entry) => !_optionalSlugs.contains(entry.key))
          .toList();
      final results = await Future.wait(
        coreEntries.map((entry) async {
          final uri = Uri.parse('$_profileBase/${entry.value}');
          final body = await _fetcher(uri);
          return MapEntry(entry.key, body);
        }),
      );
      for (final result in results) {
        bodies[result.key] = result.value;
      }
    } on RatesFetchException {
      rethrow;
    } catch (_) {
      throw RatesFetchException('fetch failed');
    }
    // Optional coin variants, each on its own: any failure degrades
    // to a missing price (0), never a failed fetch (R-132).
    for (final entry in _slugs.entries) {
      if (!_optionalSlugs.contains(entry.key)) {
        continue;
      }
      try {
        bodies[entry.key] = await _fetcher(
          Uri.parse('$_profileBase/${entry.value}'),
        );
      } catch (_) {
        // Left absent: parseRates reads the variant as missing.
      }
    }
    final rates = parseRates(
      bodies,
      fetchedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    if (rates == null) {
      throw RatesFetchException('unreadable response');
    }
    return rates;
  }

  /// Loads the last fetched rates from the device cache, or null when
  /// nothing was ever cached or the cache is unreadable.
  Future<DailyRates?> loadCached() async {
    final raw = await _backend.loadString(cacheKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return DailyRates.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }

  /// Saves a fetched set to the device cache. The previously cached
  /// set moves to [prevCacheKey] first (so the % change survives
  /// offline), then the new set replaces [cacheKey]. A cache failure
  /// never throws: the rates are already on screen, and a lost cache
  /// only means the next cold start shows the empty state instead.
  Future<void> saveCached(DailyRates rates) async {
    try {
      final old = await loadCached();
      if (old != null) {
        await _backend.saveString(prevCacheKey, jsonEncode(old.toJson()));
      }
      await _backend.saveString(cacheKey, jsonEncode(rates.toJson()));
    } catch (_) {
      // Cache failures are silent by design; see above.
    }
  }

  /// Loads the previous cached fetch, or null when none was saved
  /// yet (first fetch ever) or the value is unreadable.
  Future<DailyRates?> loadCachedPrevious() async {
    final raw = await _backend.loadString(prevCacheKey);
    if (raw == null || raw.isEmpty) {
      return null;
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return DailyRates.fromJson(decoded);
    } catch (_) {
      return null;
    }
  }
}
