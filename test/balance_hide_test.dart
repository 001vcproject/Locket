import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/balance_visibility.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Balance-hide (R-122, D-144): one eye hides every amount behind
/// `•••` — Dashboard hero and bank summary, bank card balances — and
/// the choice is local-only and persisted across restarts.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // The eye writes through a default JsonStore, whose save asks the
    // secure vault for its key. The Windows flutter_tester never
    // answers an unmocked platform channel, so the vault read hung and
    // the save's 2-second Future.timeout left a pending fake timer at
    // teardown ("A Timer is still pending even after the widget tree
    // was disposed" on Windows CI, run 47640306523). The Linux
    // flutter_tester answers with MissingPluginException, which is why
    // this only failed on Windows. Answering the channel here (the
    // locale_format_test.dart pattern) makes the vault read resolve on
    // every platform and the timer is cancelled as soon as the read
    // completes.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  tearDown(() {
    // The hide state is a static notifier: reset it so no test leaks
    // a hidden state into the next one.
    BalanceVisibility.hidden.value = false;
  });

  test('the choice persists through the memory backend', () async {
    final backend = MemoryBackend();
    await backend.saveString(BalanceVisibility.storageKey, '1');
    await BalanceVisibility.load(backend);
    expect(BalanceVisibility.hidden.value, isTrue);

    await BalanceVisibility.setHidden(false, backend);
    expect(BalanceVisibility.hidden.value, isFalse);
    expect(
      await backend.loadString(BalanceVisibility.storageKey),
      '0',
    );
  });

  Future<void> pumpDashboard(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'dashboard_overview_expanded': '1',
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
      'other_assets': jsonEncode([
        {'kind': 'cash', 'name': 'Wallet', 'amount': 50000},
      ]),
    });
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

  testWidgets('the Dashboard eye hides the hero and the bank total',
      (WidgetTester tester) async {
    await pumpDashboard(tester);

    // The hero AND the donut centre both show the total (R-131).
    expect(find.text('1,250,000 Toman'), findsNWidgets(2));
    expect(find.text('1,200,000 Toman'), findsOneWidget);

    await tester.tap(find.byTooltip('Hide balances'));
    await tester.pumpAndSettle();

    // Every amount is three dots in the same styles: hero, bank
    // total, the donut's centre total, and the donut's two legend
    // values (bank + cash — the donut has one slice per non-zero
    // category since R-131). The eye flips to the "show" icon.
    expect(find.text('•••'), findsNWidgets(5));
    expect(find.text('1,250,000 Toman'), findsNothing);
    expect(find.text('1,200,000 Toman'), findsNothing);
    expect(find.text('50,000'), findsNothing);
    expect(find.byTooltip('Show balances'), findsOneWidget);

    await tester.tap(find.byTooltip('Show balances'));
    await tester.pumpAndSettle();

    // The hero AND the donut centre both show the total (R-131).
    expect(find.text('1,250,000 Toman'), findsNWidgets(2));
    expect(find.text('1,200,000 Toman'), findsOneWidget);
    expect(find.text('•••'), findsNothing);
  });

  testWidgets('a saved hidden choice hides the amounts on first paint',
      (WidgetTester tester) async {
    BalanceVisibility.hidden.value = true;

    await pumpDashboard(tester);

    expect(find.text('•••'), findsNWidgets(5));
    expect(find.text('1,250,000 Toman'), findsNothing);
  });

  testWidgets('the Other Assets amounts hide too (R-122)',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'other_assets': jsonEncode([
        {'kind': 'cash', 'name': 'Wallet', 'amount': 50000},
        {'kind': 'dollar', 'name': 'USD', 'amount': 100},
      ]),
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: const Scaffold(
          body: OtherAssetsPage(locale: 'en'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // R-132: the cash row shows its Toman value, the totals card's
    // cash row and the grand total repeat it (three places). The
    // dollar asset has no rate in this test (no cached rates), so it
    // shows the no-rate dash plus its quantity line — never a number
    // built from a missing rate.
    expect(find.text('50,000 Toman'), findsNWidgets(3));
    expect(find.text('–'), findsOneWidget);
    expect(find.textContaining('100 USD'), findsOneWidget);

    await BalanceVisibility.setHidden(true);
    await tester.pumpAndSettle();

    // Three value slots on the cash asset (row, totals row, grand
    // total) plus the quantity line and the no-rate dash on the
    // dollar row all hide behind the mask.
    expect(find.text('50,000 Toman'), findsNothing);
    expect(find.text('•••'), findsNWidgets(5));
  });

  testWidgets('the bank card follows the hero toggle (R-142 R-D14)',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: BankAccount(
                bankName: 'Mellat',
                cardNumber: '6037991123456789',
                accountNumber: '1234567890',
                iban: 'IR123456789012345678901234',
                balanceToman: 1200000,
                sender: 'Mellat',
              ),
              locale: 'en',
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1,200,000 Toman'), findsOneWidget);
    // R-D14: the card has no eye of its own — the Dashboard hero is
    // the only toggle. The card shows the masked state passively.
    expect(find.byTooltip('Hide balances'), findsNothing);
    expect(find.byTooltip('Show balances'), findsNothing);

    await BalanceVisibility.setHidden(true);
    await tester.pumpAndSettle();

    expect(find.text('•••'), findsOneWidget);
    expect(find.text('1,200,000 Toman'), findsNothing);
    // The card number is masked by default too (D-143): its own mask
    // and the balance mask are distinct texts.
    expect(find.text('•••• •••• •••• 6789'), findsOneWidget);
    expect(find.text('6037 9911 2345 6789'), findsNothing);
  });
}
