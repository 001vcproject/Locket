import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/accounting_page.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/daftarche/profile_detail_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'vault_mock.dart';

/// Regression tests for the UI audit fixes: locale persistence across
/// cold starts, overflow protection for large balances and long
/// secrets, two-line chart labels on phones, stacked summary cards
/// below ~360px, and the capped Accounting header on wide windows.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // A persisting vault fake (see vault_mock.dart): PinLock.hasPin()
    // resolves to "no PIN set" and the shell gets past its PIN
    // check, and the JsonStore encryption key survives across store
    // instances.
    fakeVault.clear();
    installPersistingVaultMock();
  });

  Future<void> pumpPage(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(body: page),
      ),
    );
    await tester.pumpAndSettle();
  }

  void setSurface(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('locale persistence', () {
    testWidgets('saved fa locale restores RTL on a cold start',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MyApp(initialLocale: 'fa'));
      await tester.pumpAndSettle();
      expect(find.text('داشبورد'), findsWidgets);
      expect(find.text('Dashboard'), findsNothing);
      expect(
        Directionality.of(tester.element(find.byType(DashboardPage))),
        TextDirection.rtl,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('no saved locale defaults to English',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('داشبورد'), findsNothing);
      expect(
        Directionality.of(tester.element(find.byType(DashboardPage))),
        TextDirection.ltr,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('an unknown saved locale defaults to English',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MyApp(initialLocale: 'xx'));
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('switching language saves the choice',
        (WidgetTester tester) async {
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      // The language row in More (which IS Settings, U-S12) toggles
      // en <-> fa; it shows the current language by name (U-S21).
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      // Read through the store: on Windows the raw value is encrypted
      // (S-S7), so the plaintext is only visible through JsonStore.
      expect(await JsonStore().loadString('locale'), 'fa');
      // The Settings page itself is now Persian.
      expect(find.text('تنظیمات'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('large balances do not overflow', () {
    testWidgets('dashboard hero and summary cards at 320px width',
        (WidgetTester tester) async {
      setSurface(tester, const Size(320, 900));
      SharedPreferences.setMockInitialValues({
        'bank_accounts': jsonEncode([
          {
            'bankName': 'Mellat',
            'cardNumber': '6037991123456789',
            'accountNumber': '',
            'iban': 'IR123456789012345678901234',
            'balanceToman': 9876543210123,
            'id': 'a1',
          },
        ]),
        'other_assets': jsonEncode([
          {'kind': 'cash', 'name': 'Wallet', 'amount': 5000000000000},
        ]),
      });
      await pumpPage(
        tester,
        DashboardPage(locale: 'en', onNavigate: (_) {}, ratesService: offlineRatesService()),
      );

      // R-D6: the summary cards live inside the Overview section,
      // folded by default — expand it before measuring them.
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();

      // The huge hero total renders instead of overflowing.
      expect(find.textContaining('Toman'), findsWidgets);
      // The Phase 2 hero is taller (Active pill, teal progress and
      // the large primary button), so at 320px the second summary
      // card starts below the fold; scroll it into view first. The
      // dashboard is a non-lazy SingleChildScrollView (R-140), so
      // every child is built and the scroll can never lose one —
      // find only the page's vertical scroll view (the rates card
      // owns a horizontal one).
      final pageScroll = find.descendant(
        of: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.vertical,
        ),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(
        find.text('Assets Count'),
        200,
        scrollable: pageScroll,
      );
      await tester.pumpAndSettle();
      // Nothing is lazily disposed on a non-lazy column, but the
      // ensureVisible above can still rest where only one of the two
      // stacked cards is fully on screen; scroll back a little so the
      // stacking assertion measures both cards.
      await tester.drag(pageScroll, const Offset(0, 100));
      await tester.pumpAndSettle();
      // Below ~360px the summary cards stack: the second card's
      // label sits below the first card, not beside it.
      final firstTop =
          tester.getTopLeft(find.text('Bank total')).dy;
      final firstBottom =
          tester.getBottomRight(find.text('Bank total')).dy;
      final secondTop =
          tester.getTopLeft(find.text('Assets Count')).dy;
      expect(firstTop, lessThan(firstBottom));
      expect(secondTop, greaterThan(firstBottom));
      expect(tester.takeException(), isNull);
    });

    testWidgets('dashboard summary cards stay side by side at 400px',
        (WidgetTester tester) async {
      setSurface(tester, const Size(400, 900));
      await pumpPage(
        tester,
        DashboardPage(locale: 'en', onNavigate: (_) {}, ratesService: offlineRatesService()),
      );

      // R-D6: the summary cards live inside the folded Overview —
      // expand it before measuring them.
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();

      // Same height band: the two labels share a row.
      final firstTop = tester.getTopLeft(find.text('Bank total')).dy;
      final secondTop = tester.getTopLeft(find.text('Assets Count')).dy;
      expect(secondTop, moreOrLessEquals(firstTop, epsilon: 1.0));
      expect(tester.takeException(), isNull);
    });

    testWidgets('bank card with a very large balance',
        (WidgetTester tester) async {
      setSurface(tester, const Size(320, 800));
      await pumpPage(
        tester,
        BankAccountCard(
          account: BankAccount(
            bankName: 'Mellat',
            cardNumber: '6037991123456789',
            accountNumber: '',
            iban: 'IR123456789012345678901234',
            balanceToman: 123456789012345,
            id: 'a1',
          ),
          locale: 'en',
          cvvStore: CvvStore(vault: InMemorySecretVault()),
          onChanged: (_) {},
        ),
      );

      expect(find.textContaining('Toman'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('history rows and header with very large amounts',
        (WidgetTester tester) async {
      setSurface(tester, const Size(360, 900));
      final backend = MemoryBackend();
      backend.lists[LedgerStore.documentsKey] = [
        LedgerDocument(
          id: 'd1',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: 12345678901234,
          statedBalanceToman: 12345678901234,
          description: '',
          createdAtMillis: 1796227200000,
        ).toJson(),
      ];
      await pumpPage(
        tester,
        AccountHistoryPage(
          account: BankAccount(
            bankName: 'Mellat',
            cardNumber: '6037991123456789',
            accountNumber: '',
            iban: 'IR123456789012345678901234',
            balanceToman: 12345678901234,
            id: 'a1',
          ),
          locale: 'en',
          ledgerStore: LedgerStore(backend: backend),
        ),
      );

      expect(find.textContaining('Toman'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('other assets totals card with a very large total',
        (WidgetTester tester) async {
      setSurface(tester, const Size(320, 900));
      SharedPreferences.setMockInitialValues({
        'other_assets': jsonEncode([
          {'kind': 'cash', 'name': 'Wallet', 'amount': 1234567890123},
          {'kind': 'dollar', 'name': 'USD', 'amount': 987654321},
        ]),
      });
      await pumpPage(tester, const OtherAssetsPage(locale: 'en'));

      expect(find.text('Total Assets'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('chart labels on phones', () {
    testWidgets('Persian category names render at 360px without overflow',
        (WidgetTester tester) async {
      setSurface(tester, const Size(360, 900));
      SharedPreferences.setMockInitialValues({
        'other_assets': jsonEncode([
          {'kind': 'cash', 'name': 'Wallet', 'amount': 123456789},
          {'kind': 'dollar', 'name': 'USD', 'amount': 1234},
          {'kind': 'gold', 'name': 'Gold', 'amount': 12},
          {'kind': 'cryptocurrency', 'name': 'BTC', 'amount': 0.5},
        ]),
      });
      await pumpPage(
        tester,
        DashboardPage(locale: 'fa', onNavigate: (_) {}, ratesService: offlineRatesService()),
      );

      // R-D6: the donut lives inside the folded Overview — expand it
      // before scrolling to the legend.
      await tester.tap(find.text('نمای کلی'));
      await tester.pumpAndSettle();

      // The rates card lengthened the page, so the chart sits below
      // the fold at this size: scroll it into view first. R-131: the
      // donut shows a legend row per LIVE slice only — with no rates
      // (the offline service) the priced categories have no slice, so
      // the assertion uses the cash slice, which needs no rate. The
      // dashboard is a non-lazy SingleChildScrollView (R-140), so the
      // scroll extent is exact on every frame and this settle is
      // stable (with the old lazy ListView the resting position after
      // ensureVisible could sit on the lazy-build boundary, where the
      // estimated and real extents kept flipping and this settle hung
      // forever).
      await tester.scrollUntilVisible(
        find.text('نقد'),
        200,
      );
      await tester.pumpAndSettle();

      // The Persian category name is present in full (R-131 donut:
      // one legend row per live slice — cash is priced without any
      // rate, so it is the one guaranteed slice here).
      expect(find.text('نقد'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('long secrets', () {
    testWidgets('a revealed long token wraps instead of hiding (U-S28)',
        (WidgetTester tester) async {
      const token = 'sk-live-abcdefghijklmnopqrstuvwxyz0123456789ABCDEFGH';
      setSurface(tester, const Size(320, 200));
      await pumpPage(
        tester,
        Builder(
          builder: (context) => revealedSecretText(
            context: context,
            value: token,
            locale: 'en',
          ),
        ),
      );

      final text = tester.widget<Text>(find.text(token));
      // U-S28: the whole value is visible on its own lines now;
      // the old ellipsis hid the rest with no way to see it.
      expect(text.maxLines, isNull);
      expect(text.softWrap, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('accounting header on wide windows', () {
    testWidgets('header and switcher stay capped at 760px',
        (WidgetTester tester) async {
      setSurface(tester, const Size(1400, 900));
      await pumpPage(tester, const AccountingPage(locale: 'en'));

      final switcher = find.byType(SegmentedButton<int>);
      expect(switcher, findsOneWidget);
      final size = tester.getSize(switcher);
      expect(size.width, lessThanOrEqualTo(760));
      // Centred in the 1400px window: (1400 - 760) / 2 + 16 padding.
      final left = tester.getTopLeft(switcher).dx;
      expect(left, moreOrLessEquals(336, epsilon: 1.0));
      expect(tester.takeException(), isNull);
    });
  });
}
