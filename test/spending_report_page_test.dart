import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/accounting/accounting_page.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/spending_report_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'test_channel_mocks.dart';

/// Noon local time, so the day never shifts with the timezone the
/// test runs in.
int _millis(int year, int month, int day) {
  return DateTime(year, month, day, 12).millisecondsSinceEpoch;
}

LedgerDocument _doc({
  required String id,
  required String kind,
  required int amount,
  required int atMillis,
}) {
  return LedgerDocument(
    id: id,
    accountId: 'acc-1',
    kind: kind,
    amountToman: amount,
    description: 'Test',
    createdAtMillis: atMillis,
  );
}

/// October 2026 documents: two spending transactions and one deposit,
/// plus an opening and an adjustment document that must never count,
/// and a November transaction that belongs to another month.
Future<LedgerStore> _seededStore() async {
  final backend = MemoryBackend();
  final store = LedgerStore(backend: backend);
  await store.saveDocuments([
    _doc(
      id: 't1',
      kind: 'transaction',
      amount: -50000,
      atMillis: _millis(2026, 10, 5),
    ),
    _doc(
      id: 't2',
      kind: 'transaction',
      amount: -30000,
      atMillis: _millis(2026, 10, 6),
    ),
    _doc(
      id: 't3',
      kind: 'transaction',
      amount: 200000,
      atMillis: _millis(2026, 10, 7),
    ),
    _doc(
      id: 'o1',
      kind: 'opening',
      amount: 1000000,
      atMillis: _millis(2026, 10, 1),
    ),
    _doc(
      id: 'a1',
      kind: 'adjustment',
      amount: -700000,
      atMillis: _millis(2026, 10, 5),
    ),
    _doc(
      id: 't9',
      kind: 'transaction',
      amount: -90000,
      atMillis: _millis(2026, 11, 2),
    ),
  ]);
  return store;
}

Future<void> _pumpReport(
  WidgetTester tester,
  LedgerStore store, {
  String locale = 'en',
  DateTime? initialMonth,
}) async {
  tester.view.physicalSize = const Size(400, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: LocketTheme.lightTheme,
      home: Scaffold(
        body: SpendingReportPage(
          locale: locale,
          ledgerStore: store,
          initialMonth: initialMonth ?? DateTime(2026, 10, 1),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    mockSecureStorageChannel();
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows in/out totals and the no-reason group', (
    WidgetTester tester,
  ) async {
    final store = await _seededStore();
    await _pumpReport(tester, store);

    expect(find.text('2026/10'), findsOneWidget);
    expect(find.text('Money in'), findsOneWidget);
    expect(find.text('200,000 Toman'), findsOneWidget);
    expect(find.text('Money out'), findsOneWidget);
    // The opening (1,000,000) and adjustment (-700,000) documents
    // and the November transaction never reach any total.
    expect(find.text('80,000 Toman'), findsOneWidget);
    expect(find.text('Net: +120,000 Toman'), findsOneWidget);
    expect(find.text('Daily spending'), findsOneWidget);
    expect(find.text('By reason'), findsOneWidget);
    // The seeded documents carry no reason (saved before reasons
    // existed), so they group together under "No reason".
    expect(find.text('No reason'), findsOneWidget);
    expect(find.text('3 transactions'), findsOneWidget);
    expect(find.text('+120,000 Toman'), findsOneWidget);
  });

  testWidgets('month navigation moves months and This month returns',
      (WidgetTester tester) async {
    final store = await _seededStore();
    await _pumpReport(tester, store);

    expect(find.text('2026/10'), findsOneWidget);
    // October is not the current month, so the way back is offered.
    expect(find.text('This month'), findsOneWidget);

    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('2026/11'), findsOneWidget);
    // November holds only the one seeded transaction.
    expect(find.text('90,000 Toman'), findsOneWidget);
    expect(find.text('This month'), findsOneWidget);

    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(find.text('2026/09'), findsOneWidget);
    expect(find.text('No transactions this month.'), findsOneWidget);

    await tester.tap(find.text('This month'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    expect(find.text(formatMonthYear(now, 'en')), findsOneWidget);
    expect(find.text('This month'), findsNothing);
  });

  testWidgets('empty month keeps the navigator and explains itself',
      (WidgetTester tester) async {
    final store = LedgerStore(backend: MemoryBackend());
    await _pumpReport(
      tester,
      store,
      initialMonth: DateTime(2026, 2, 1),
    );

    expect(find.text('2026/02'), findsOneWidget);
    expect(find.text('No transactions this month.'), findsOneWidget);
    expect(find.text('Money in'), findsNothing);
    expect(find.text('Daily spending'), findsNothing);
  });

  testWidgets('Persian mode shows Persian digits and labels',
      (WidgetTester tester) async {
    final store = await _seededStore();
    await _pumpReport(tester, store, locale: 'fa');

    // October 2026 renders as the Jalali month of its first day
    // (9 Mehr 1405) in Persian mode (R-117); the report's own month
    // grouping switches to Jalali months in Phase 5.
    expect(find.text('۱۴۰۵/۰۷'), findsOneWidget);
    expect(find.text('ورود پول'), findsOneWidget);
    expect(find.text('۲۰۰٬۰۰۰ تومان'), findsOneWidget);
    expect(find.text('خروج پول'), findsOneWidget);
    expect(find.text('۸۰٬۰۰۰ تومان'), findsOneWidget);
    expect(find.text('بدون دلیل'), findsOneWidget);
    expect(find.text('۳ تراکنش'), findsOneWidget);
  });

  testWidgets('Dashboard has no Monthly report tile (R-D6, R-142)', (
    WidgetTester tester,
  ) async {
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

    // R-D6 cut the quick actions from 5 tiles to 3: the Monthly
    // report tile is gone — the report keeps its button in the Bank
    // Accounts section (R-149; see 'Accounting button opens the
    // report' below).
    expect(find.text('Monthly report'), findsNothing);
    expect(find.text('New transaction'), findsOneWidget);
    expect(find.text('New reminder'), findsOneWidget);
    // 'Check SMS' appears twice: the quick-action tile and the
    // full-width button R-D7 added under the hero.
    expect(find.text('Check SMS'), findsWidgets);
  });

  testWidgets('Accounting button opens the report',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    // R-149: the Monthly Report button moved from the Accounting tab
    // header into the Bank Accounts section, so the Bank page must
    // be populated for the button to exist.
    SharedPreferences.setMockInitialValues({
      'bank_accounts':
          '[{"id":"a1","bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"","balanceToman":1200000}]',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: const Scaffold(
          body: AccountingPage(locale: 'en'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Monthly report'), findsOneWidget);
    await tester.tap(find.text('Monthly report'));
    await tester.pumpAndSettle();
    expect(find.text('No transactions this month.'), findsOneWidget);
  });
}
