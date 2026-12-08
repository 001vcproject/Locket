import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/dashboard/daily_rates_card.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/rates/daily_rates.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'test_channel_mocks.dart';

/// One refresh per page (R-124): the Dashboard keeps its own refresh
/// and the rates card is a pure display fed by the shared load — it
/// has no refresh button of its own, and refetches when the
/// Dashboard's refresh signal fires.
void main() {
  setUp(() {
    mockSecureStorageChannel();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpDashboard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: DashboardPage(
            locale: 'en',
            onNavigate: (_) {},
            ratesService: offlineRatesService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the rates card has no refresh button of its own',
      (WidgetTester tester) async {
    await pumpDashboard(tester);

    // R-142 (R-D7): the Dashboard has no refresh button at all any
    // more — pull-to-refresh is the page's one refresh, and the
    // rates card refetches on the shared signal (R-124).
    expect(find.byTooltip('Refresh'), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
    // Pull-to-refresh is still the page's refresh.
    expect(find.byType(RefreshIndicator), findsOneWidget);
    // None of them lives inside the rates card.
    expect(
      find.descendant(
        of: find.byType(DailyRatesCard),
        matching: find.byTooltip('Refresh'),
      ),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byType(DailyRatesCard),
        matching: find.byIcon(Icons.refresh),
      ),
      findsNothing,
    );
  });

  testWidgets('the refresh signal refetches the rates card',
      (WidgetTester tester) async {
    var fetchCalls = 0;
    // The fetcher answers every TGJU profile URI with the same
    // canned body (1,000,000 Rial): the service parses one rate
    // per URI, so all five rates land at the same value — enough
    // to prove the refetch happened.
    String cannedBody() {
      return jsonEncode({
        'response': {
          'summary': {
            'price': {'title': 'x', 'value': '1000000', 'plain': '1000000'},
          },
          'info': {'datetime': '2026-12-02 21:09:00'},
        },
      });
    }

    final service = DailyRatesService(
      backend: MemoryBackend(),
      fetcher: (_) async {
        fetchCalls++;
        return cannedBody();
      },
    );
    final signal = ValueNotifier<int>(0);
    addTearDown(signal.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: DailyRatesCard(
            locale: 'en',
            service: service,
            refreshSignal: signal,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // One fetch per rate (five core + three coin variant URIs,
    // R-132) on first load.
    expect(fetchCalls, 8);
    expect(find.text('100,000 Toman'), findsWidgets);

    signal.value++;
    await tester.pumpAndSettle();
    expect(fetchCalls, 16);
  });
}
