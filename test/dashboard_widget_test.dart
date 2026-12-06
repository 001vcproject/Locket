import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/dashboard/daily_rates_card.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'test_channel_mocks.dart';

void main() {
  setUp(() {
    mockSecureStorageChannel();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpDashboard(WidgetTester tester) async {
    // A tall viewport so the whole page is visible without scrolling.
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

  testWidgets('shows total balance header and empty chart state',
      (WidgetTester tester) async {
    await pumpDashboard(tester);

    expect(find.text('Dashboard'), findsOneWidget);
    expect(find.text('Total Balance'), findsOneWidget);
    // The zero figure appears in the hero and, while every balance is
    // zero, in the bank-summary card as well. The non-zero case below
    // checks the exact distinct figures.
    expect(find.text('0 Toman'), findsWidgets);
    expect(find.text('Overview'), findsOneWidget);
    expect(find.text('Shortcuts'), findsOneWidget);
    expect(find.text('Charts'), findsWidgets);
    // Empty chart state explains that assets are needed.
    expect(
      find.text('No asset data yet. Add assets to see the chart.'),
      findsOneWidget,
    );
  });

  testWidgets('shows real totals and chart labels from local data',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'other_assets': jsonEncode([
        {'kind': 'cash', 'name': 'Wallet', 'amount': 50000},
        {'kind': 'dollar', 'name': 'USD', 'amount': 100},
      ]),
      'bank_accounts': jsonEncode([
        {
          'id': 'acc-mellat-1',
          'bankName': 'Mellat',
          'cardNumber': '6037991123456789',
          'accountNumber': '',
          'iban': '',
          'balanceToman': 1200000,
        },
      ]),
    });
    await pumpDashboard(tester);

    // Total: 1,200,000 bank + 50,000 cash (R-132 valued assets; the
    // cash value needs no rate).
    expect(find.text('1,250,000 Toman'), findsOneWidget);
    // Chart value labels: the cash category shows its Toman value;
    // the dollar asset has no rate in this test, so its category
    // contributes nothing (0) instead of a mixed-unit number.
    expect(find.text('50,000'), findsOneWidget);
    expect(find.text('100'), findsNothing);
    expect(find.text('Currency'), findsOneWidget);
  });

  testWidgets('rates card matches the summary cards (R-071)',
      (WidgetTester tester) async {
    await pumpDashboard(tester);

    // Phase 2 (R-072): cards are Design System LocketCards, which
    // paint a Container in the system's surface colour. The rates
    // card, the summary cards and the chart card all share it, and
    // none of them is the teal primary.
    // A Design System card paints its surface on its own top-level
    // Material (the first Material under the card). Deeper Materials
    // belong to the buttons inside the card and must not be counted.
    Color cardSurface(Finder finder) {
      final material = tester.widget<Material>(
        find.descendant(of: finder, matching: find.byType(Material)).first,
      );
      return material.color!;
    }

    final ratesSurface = cardSurface(find.byType(DailyRatesCard));
    // R-123: cards are the plain card surface now, not the old
    // surfaceContainerLowest panel.
    final surface = LocketColors.scheme(Brightness.light).cardSurface;
    expect(ratesSurface, surface);
    expect(ratesSurface, isNot(LocketColors.cobalt));
    // The summary and chart cards share the same surface.
    final summarySurfaces = tester
        .widgetList<Material>(
          find.descendant(
            of: find.byType(DashboardPage),
            matching: find.byType(Material),
          ),
        )
        .map((m) => m.color)
        .where((c) => c == surface)
        .toList();
    expect(summarySurfaces, isNotEmpty);
    // Bold (R-093): the hero is no longer a flat card at all — it
    // is the solid cobalt flood, so it does not share the card surface.
    expect(find.byType(LocketGradientHero), findsOneWidget);
  });

  testWidgets('shortcut tiles navigate', (WidgetTester tester) async {
    var navigatedTo = -1;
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
            onNavigate: (index) => navigatedTo = index,
            ratesService: offlineRatesService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The first 'Accounting' text is the shortcut tile; the second is
    // the empty-chart action button further down the page.
    await tester.tap(find.text('Accounting').first);
    expect(navigatedTo, 1);
    // The third section is labelled "Notebook" in English (R-051).
    // The Notebook lives inside the Vault tab since the R-121 nav
    // reshuffle, so the shortcut opens tab 3 (Vault, whose first
    // segment is the Notebook) — not tab 2, which is Reminders now.
    await tester.tap(find.text('Notebook'));
    expect(navigatedTo, 3);
  });
}
