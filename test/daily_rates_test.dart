import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/dashboard/daily_rates_card.dart';
import 'package:locket/features/rates/daily_rates.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';

/// Daily rates card (R-065): TGJU parsing, Rial-to-Toman conversion,
/// crypto in US dollars, cache fallback, empty state, refresh, and
/// locale digits. All network responses are canned fakes — the real
/// TGJU endpoint is never touched from tests.
void main() {
  const goldPlain = '263505000';
  const dollarPlain = '2950000';
  const coinPlain = '2655300000';
  const bitcoinPlain = '59572.49';
  const solanaPlain = '72.34';

  String profileBody(String plain) {
    return jsonEncode({
      'response': {
        'summary': {
          'price': {'title': 'x', 'value': plain, 'plain': plain},
        },
        'info': {'datetime': '2026-12-02 21:09:00'},
      },
    });
  }

  Map<String, String> cannedBodies() {
    return {
      'gold': profileBody(goldPlain),
      'dollar': profileBody(dollarPlain),
      'coin': profileBody(coinPlain),
      'bitcoin': profileBody(bitcoinPlain),
      'solana': profileBody(solanaPlain),
    };
  }

  group('parseProfilePrice', () {
    test('reads the plain price string', () {
      expect(DailyRatesService.parseProfilePrice(profileBody('12345')),
          12345.0);
    });

    test('reads a numeric plain price', () {
      final body = jsonEncode({
        'response': {
          'summary': {
            'price': {'plain': 59572.49},
          },
        },
      });
      expect(DailyRatesService.parseProfilePrice(body), 59572.49);
    });

    test('returns null for unreadable bodies', () {
      expect(DailyRatesService.parseProfilePrice('not json'), isNull);
      expect(DailyRatesService.parseProfilePrice('{}'), isNull);
      expect(
        DailyRatesService.parseProfilePrice(
          jsonEncode({
            'response': {
              'summary': {
                'price': {'plain': 'abc'},
              },
            },
          }),
        ),
        isNull,
      );
    });
  });

  group('parseRates', () {
    test('converts Rial prices to Toman and keeps crypto in USD', () {
      final rates = DailyRatesService.parseRates(
        cannedBodies(),
        fetchedAtMillis: 1000,
      );
      expect(rates, isNotNull);
      expect(rates!.goldPerGramToman, 26350500);
      expect(rates.dollarToman, 295000);
      expect(rates.emamiCoinToman, 265530000);
      expect(rates.bitcoinUsd, 59572.49);
      expect(rates.solanaUsd, 72.34);
    });

    test('returns null when any rate is missing or unreadable', () {
      final bodies = cannedBodies()..remove('coin');
      expect(
        DailyRatesService.parseRates(bodies, fetchedAtMillis: 1000),
        isNull,
      );
      final bad = cannedBodies()..['gold'] = 'garbage';
      expect(
        DailyRatesService.parseRates(bad, fetchedAtMillis: 1000),
        isNull,
      );
    });
  });

  group('DailyRatesService fetch and cache', () {
    test('fetch reads the five core profiles and tries the coins', () async {
      var calls = 0;
      final service = DailyRatesService(
        backend: MemoryBackend(),
        fetcher: (uri) async {
          calls++;
          final slug = uri.pathSegments.last;
          const bySlug = {
            'geram18': goldPlain,
            'price_dollar_rl': dollarPlain,
            'sekee': coinPlain,
            'crypto-bitcoin': bitcoinPlain,
            'crypto-solana': solanaPlain,
          };
          // The three coin slugs are unmapped: null triggers a null-
          // deref error inside the fake, exactly like a dead endpoint.
          return profileBody(bySlug[slug]!);
        },
      );
      final rates = await service.fetch();
      // Eight requests: five core + three optional coin variants.
      expect(calls, 8);
      // A coin variant failing (here: the fake throws for it) never
      // sinks the core rates (R-132).
      expect(rates.goldPerGramToman, 26350500);
      expect(rates.baharCoinToman, 0);
      expect(rates.bitcoinUsd, 59572.49);
    });

    test('fetch throws when the network fails', () async {
      final service = DailyRatesService(
        backend: MemoryBackend(),
        fetcher: (_) async => throw Exception('offline'),
      );
      expect(
        service.fetch(),
        throwsA(isA<RatesFetchException>()),
      );
    });

    test('cache round-trips and survives corrupt data', () async {
      final backend = MemoryBackend();
      final service = DailyRatesService(backend: backend);
      expect(await service.loadCached(), isNull);

      final rates = DailyRatesService.parseRates(
        cannedBodies(),
        fetchedAtMillis: 1700000000000,
      )!;
      await service.saveCached(rates);
      final loaded = await service.loadCached();
      expect(loaded, isNotNull);
      expect(loaded!.goldPerGramToman, 26350500);
      expect(loaded.fetchedAtMillis, 1700000000000);

      backend.strings[DailyRatesService.cacheKey] = 'corrupt{';
      expect(await service.loadCached(), isNull);
    });
  });

  group('DailyRatesCard widget', () {
    Future<DailyRatesService> serviceWithFakeNetwork({
      required MemoryBackend backend,
      bool Function()? fail,
      int Function()? onCall,
    }) async {
      return DailyRatesService(
        backend: backend,
        fetcher: (uri) async {
          onCall?.call();
          if (fail != null && fail()) {
            throw Exception('offline');
          }
          final slug = uri.pathSegments.last;
          const bySlug = {
            'geram18': goldPlain,
            'price_dollar_rl': dollarPlain,
            'sekee': coinPlain,
            'crypto-bitcoin': bitcoinPlain,
            'crypto-solana': solanaPlain,
          };
          return profileBody(bySlug[slug]!);
        },
      );
    }

    Future<void> pumpCard(
      WidgetTester tester,
      String locale,
      DailyRatesService service, {
      ValueNotifier<int>? refreshSignal,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: DailyRatesCard(
                locale: locale,
                service: service,
                refreshSignal: refreshSignal,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('shows all rates in Persian digits in fa mode',
        (WidgetTester tester) async {
      final service = await serviceWithFakeNetwork(
        backend: MemoryBackend(),
      );
      await pumpCard(tester, 'fa', service);

      expect(find.text('نرخ روز'), findsOneWidget);
      expect(find.textContaining('ساعت'), findsOneWidget);
      expect(find.text('۲۶٬۳۵۰٬۵۰۰ تومان'), findsOneWidget);
      expect(find.text('۲۹۵٬۰۰۰ تومان'), findsOneWidget);
      expect(find.text('۲۶۵٬۵۳۰٬۰۰۰ تومان'), findsOneWidget);
      // Crypto reads in Toman first (R-132), the USD price secondary:
      // 59,572.49 x 295,000 = 17,573,884,550 Toman for Bitcoin and
      // 72.34 x 295,000 = 21,340,300 Toman for Solana.
      expect(find.text('۱۷٬۵۷۳٬۸۸۴٬۵۵۰ تومان'), findsOneWidget);
      expect(find.text('۲۱٬۳۴۰٬۳۰۰ تومان'), findsOneWidget);
      expect(find.text('\$۵۹٬۵۷۲٫۴۹'), findsOneWidget);
      expect(find.text('\$۷۲٫۳۴'), findsOneWidget);
      expect(find.text('26,350,500 Toman'), findsNothing);
    });

    testWidgets('shows Latin digits and Toman in en mode',
        (WidgetTester tester) async {
      final service = await serviceWithFakeNetwork(
        backend: MemoryBackend(),
      );
      await pumpCard(tester, 'en', service);

      expect(find.text('Daily rates'), findsOneWidget);
      expect(find.text('26,350,500 Toman'), findsOneWidget);
      expect(find.text('295,000 Toman'), findsOneWidget);
      // Crypto in Toman with the USD price secondary (R-132).
      expect(find.text('17,573,884,550 Toman'), findsOneWidget);
      expect(find.text('21,340,300 Toman'), findsOneWidget);
      expect(find.text('\$59,572.49'), findsOneWidget);
      expect(find.text('\$72.34'), findsOneWidget);
    });

    testWidgets('offline with a cache shows cached rates and a note',
        (WidgetTester tester) async {
      final backend = MemoryBackend();
      final seeder = DailyRatesService(backend: backend);
      final cached = DailyRatesService.parseRates(
        cannedBodies(),
        fetchedAtMillis: 1700000000000,
      )!;
      await seeder.saveCached(cached);

      final service = await serviceWithFakeNetwork(
        backend: backend,
        fail: () => true,
      );
      await pumpCard(tester, 'fa', service);

      // Cached rates are still on screen, with the update-failed note.
      expect(find.text('۲۶٬۳۵۰٬۵۰۰ تومان'), findsOneWidget);
      expect(find.text('به‌روز نشد'), findsOneWidget);
    });

    testWidgets('offline with no cache shows the empty state and retries',
        (WidgetTester tester) async {
      final backend = MemoryBackend();
      var offline = true;
      final service = await serviceWithFakeNetwork(
        backend: backend,
        fail: () => offline,
      );
      await pumpCard(tester, 'fa', service);

      expect(find.text('هنوز نرخی نیست'), findsOneWidget);
      expect(find.textContaining('نرخ‌ها بارگذاری نشدند'), findsOneWidget);

      offline = false;
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.text('۲۶٬۳۵۰٬۵۰۰ تومان'), findsOneWidget);
      expect(find.text('هنوز نرخی نیست'), findsNothing);
    });

    testWidgets('the refresh signal fetches again (R-124)',
        (WidgetTester tester) async {
      final backend = MemoryBackend();
      var calls = 0;
      final service = await serviceWithFakeNetwork(
        backend: backend,
        onCall: () => calls++,
      );
      // R-124: the card has no own refresh button; the Dashboard's
      // refresh signal drives its refetch.
      final signal = ValueNotifier<int>(0);
      addTearDown(signal.dispose);
      await pumpCard(tester, 'en', service, refreshSignal: signal);
      expect(calls, 8);
      expect(find.byIcon(Icons.refresh), findsNothing);

      signal.value++;
      await tester.pumpAndSettle();
      expect(calls, 16);
      expect(find.text('26,350,500 Toman'), findsOneWidget);
    });

    testWidgets(
        'rates stack vertically, one row per rate, no horizontal scroll (R-145)',
        (WidgetTester tester) async {
      final service = await serviceWithFakeNetwork(
        backend: MemoryBackend(),
      );
      await pumpCard(tester, 'fa', service);

      // No horizontal scrolling strip inside the card: the rates
      // are rows, not chips. (The test harness itself wraps the
      // card in a vertical scroll view, so the finder is scoped
      // to the card.)
      expect(
        find.descendant(
          of: find.byType(DailyRatesCard),
          matching: find.byType(SingleChildScrollView),
        ),
        findsNothing,
      );
      // The rows stack top to bottom: gold above dollar above
      // Emami above Bitcoin above Solana.
      double y(String text) => tester.getCenter(find.text(text)).dy;
      expect(y('۲۶٬۳۵۰٬۵۰۰ تومان'), lessThan(y('۲۹۵٬۰۰۰ تومان')));
      expect(y('۲۹۵٬۰۰۰ تومان'), lessThan(y('۲۶۵٬۵۳۰٬۰۰۰ تومان')));
      expect(
        y('۲۶۵٬۵۳۰٬۰۰۰ تومان'),
        lessThan(y('۱۷٬۵۷۳٬۸۸۴٬۵۵۰ تومان')),
      );
      expect(
        y('۱۷٬۵۷۳٬۸۸۴٬۵۵۰ تومان'),
        lessThan(y('۲۱٬۳۴۰٬۳۰۰ تومان')),
      );
    });

    testWidgets('coin variants show as rows when the source prices them',
        (WidgetTester tester) async {
      final service = DailyRatesService(
        backend: MemoryBackend(),
        fetcher: (uri) async {
          final slug = uri.pathSegments.last;
          const bySlug = {
            'geram18': goldPlain,
            'price_dollar_rl': dollarPlain,
            'sekee': coinPlain,
            'sekeb': '2562100000',
            'nim': '1374500000',
            'rob': '745800000',
            'crypto-bitcoin': bitcoinPlain,
            'crypto-solana': solanaPlain,
          };
          return profileBody(bySlug[slug]!);
        },
      );
      await pumpCard(tester, 'fa', service);

      // Bahar 2,562,100,000 Rial = 256,210,000 Toman; half
      // 137,450,000 Toman; quarter 74,580,000 Toman — each its own
      // row, between the Emami row and the Bitcoin row.
      expect(find.text('سکه بهار آزادی'), findsOneWidget);
      expect(find.text('۲۵۶٬۲۱۰٬۰۰۰ تومان'), findsOneWidget);
      expect(find.text('نیم سکه'), findsOneWidget);
      expect(find.text('۱۳۷٬۴۵۰٬۰۰۰ تومان'), findsOneWidget);
      expect(find.text('ربع سکه'), findsOneWidget);
      expect(find.text('۷۴٬۵۸۰٬۰۰۰ تومان'), findsOneWidget);
      double y(String text) => tester.getCenter(find.text(text)).dy;
      expect(
        y('۲۵۶٬۲۱۰٬۰۰۰ تومان'),
        lessThan(y('۱۳۷٬۴۵۰٬۰۰۰ تومان')),
      );
      expect(
        y('۱۳۷٬۴۵۰٬۰۰۰ تومان'),
        lessThan(y('۷۴٬۵۸۰٬۰۰۰ تومان')),
      );
    });

    testWidgets('the card has a subtle Ocean Blue gradient (R-145)',
        (WidgetTester tester) async {
      Future<void> pumpWith(ThemeData theme) async {
        final service = await serviceWithFakeNetwork(
          backend: MemoryBackend(),
        );
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: SingleChildScrollView(
                child: DailyRatesCard(locale: 'fa', service: service),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      // The one gradient painted inside the card, and its stops.
      List<LinearGradient> cardGradients() {
        return tester
            .widgetList<Ink>(
              find.descendant(
                of: find.byType(DailyRatesCard),
                matching: find.byType(Ink),
              ),
            )
            .map((ink) => ink.decoration)
            .whereType<BoxDecoration>()
            .map((decoration) => decoration.gradient)
            .whereType<LinearGradient>()
            .toList();
      }

      await pumpWith(LocketTheme.lightTheme);
      var gradients = cardGradients();
      expect(gradients, hasLength(1));
      expect(gradients.first.colors, [
        LocketColorScheme.light.cardSurface,
        LocketColorScheme.light.surfaceContainer,
      ]);

      await pumpWith(LocketTheme.darkTheme);
      gradients = cardGradients();
      expect(gradients, hasLength(1));
      expect(gradients.first.colors, [
        LocketColorScheme.dark.cardSurface,
        LocketColorScheme.dark.surfaceContainer,
      ]);
    });
  });
}
