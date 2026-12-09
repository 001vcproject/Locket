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
    tester.view.physicalSize = const Size(400, 2000); // R-131: the quick actions stack, so the page grew; everything must build at once.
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
    // R-142 (R-D6): the Overview fold starts collapsed, so the
    // zero figure shows only in the hero on the first paint.
    expect(find.text('0 Toman'), findsOneWidget);
    expect(find.text('Overview'), findsOneWidget);
    // R-131: the shortcut section is "Quick actions" now, and the
    // three spec actions come first.
    expect(find.text('Quick actions'), findsOneWidget);
    expect(find.text('New transaction'), findsOneWidget);
    expect(find.text('New reminder'), findsOneWidget);
    // The folded chart state is hidden until the Overview opens.
    expect(find.text('Charts'), findsNothing);
    expect(
      find.text('No asset data yet. Add assets to see the chart.'),
      findsNothing,
    );
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();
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

    // R-142 (R-D6): the donut centre only shows once the Overview
    // fold opens; before that the hero is the only total on screen.
    expect(find.text('1,250,000 Toman'), findsOneWidget);
    await tester.tap(find.text('Overview'));
    await tester.pumpAndSettle();

    // Total: 1,200,000 bank + 50,000 cash (R-132 valued assets; the
    // cash value needs no rate).
    // The hero AND the donut centre both show the total (R-131).
    expect(find.text('1,250,000 Toman'), findsNWidgets(2));
    // Donut legend values (R-131): the cash category shows its Toman
    // value as a live slice; the dollar asset has no rate in this
    // test, so its category contributes no slice at all instead of a
    // mixed-unit number.
    expect(find.text('50,000'), findsOneWidget);
    expect(find.text('100'), findsNothing);
    expect(find.text('Currency'), findsNothing);
  });

  testWidgets('rates card gradient starts at the summary-card surface (R-071, R-145)',
      (WidgetTester tester) async {
    await pumpDashboard(tester);

    // Phase 2 (R-072): cards are Design System LocketCards, which
    // paint a Container in the system's surface colour. The summary
    // cards and the chart card still share that flat surface, and
    // none of them is the teal primary. R-145 makes the rates card
    // the one exception: it keeps the same surface as its gradient's
    // first stop and fades into surfaceContainer, so it still reads
    // as a sibling of the summary cards, never as a loud primary
    // card — the R-071 flat-surface expectation no longer applies
    // to this one card.
    final surface = LocketColors.scheme(Brightness.light).cardSurface;
    final container =
        LocketColors.scheme(Brightness.light).surfaceContainer;
    final gradients = tester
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
    expect(gradients, hasLength(1));
    expect(gradients.first.colors, [surface, container]);
    expect(surface, isNot(LocketColors.accent));
    // The summary and chart cards share the same flat surface.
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
    // Bold (R-093, D-156): the hero is no longer a flat card at all —
    // it is the deep navy hero fill, so it does not share the card
    // surface.
    expect(find.byType(LocketGradientHero), findsOneWidget);
  });

  testWidgets('shortcut tiles navigate', (WidgetTester tester) async {
    var navigatedTo = -1;
    tester.view.physicalSize = const Size(400, 2000); // R-131: the quick actions stack, so the page grew; everything must build at once.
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

    // R-131: the quick actions own the first tiles. "Check SMS" has
    // no scan callback in this harness, so it falls back to tab 1
    // (Accounting) — the documented fallback. The hero button and
    // the tile both take it. R-142 (R-D6): the Notebook tile is
    // gone; the Notebook lives in the Vault tab.
    await tester.tap(find.text('Check SMS').first);
    expect(navigatedTo, 1);
    await tester.tap(find.text('Check SMS').last);
    expect(navigatedTo, 1);
  });
}
