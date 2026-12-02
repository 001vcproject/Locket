import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme/app_theme.dart';
import 'package:locket/features/dashboard/daily_rates_card.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';

void main() {
  setUp(() {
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
        theme: AppTheme.lightTheme,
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
          'bankName': 'Mellat',
          'cardNumber': '6037991123456789',
          'accountNumber': '',
          'iban': '',
          'balanceToman': 1200000,
        },
      ]),
    });
    await pumpDashboard(tester);

    // Total: 1,200,000 bank + 50,000 cash.
    expect(find.text('1,250,000 Toman'), findsOneWidget);
    // Chart value labels: cash grouped, dollar as a plain number.
    expect(find.text('50,000'), findsOneWidget);
    expect(find.text('100'), findsOneWidget);
    expect(find.text('US Dollar'), findsOneWidget);
  });

  testWidgets('rates card matches the summary cards (R-071)',
      (WidgetTester tester) async {
    await pumpDashboard(tester);

    Color cardBackground(Finder finder) {
      final card = tester.widget<Card>(finder);
      return card.color ?? Theme.of(tester.element(finder)).cardColor;
    }

    // On the Dashboard the rates card is the first Card, followed by
    // the summary cards, shortcut tiles and the chart card — all plain
    // Cards with no colour override.
    final ratesCard = find.descendant(
      of: find.byType(DailyRatesCard),
      matching: find.byType(Card),
    );
    final summaryCard = find.byType(Card).at(1);
    expect(cardBackground(ratesCard), cardBackground(summaryCard));
    expect(
      cardBackground(ratesCard),
      isNot(AppTheme.lightTheme.colorScheme.primary),
    );
  });

  testWidgets('shortcut tiles navigate', (WidgetTester tester) async {
    var navigatedTo = -1;
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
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
    await tester.tap(find.text('Notebook'));
    expect(navigatedTo, 2);
  });
}
