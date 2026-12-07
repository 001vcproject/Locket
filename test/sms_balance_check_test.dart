import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'test_channel_mocks.dart';

/// SMS parser safety (R-116, D-137): a parsed balance that looks
/// wrong is held for the owner's decision instead of applied.
///
/// All values are synthetic: no real bank data, no real SMS text.
/// The campaign body below is the owner's Blu "2x" message from
/// R-104, kept verbatim because the parser must give no balance and
/// no transaction for it.

Future<LedgerStore> _store([MemoryBackend? backend]) async {
  return LedgerStore(backend: backend ?? MemoryBackend());
}

Future<BankAccount> _account(
  LedgerStore store, {
  int openingBalance = 2177539,
}) {
  return store.createAccountFromSender(
    sender: 'Blu',
    bankName: 'Blu',
    clue: '1234567890',
    openingBalance: openingBalance,
    smsDateMillis: 1000,
  );
}

/// The owner's Blu campaign message (R-104): "روی موجودیت ۲ بار حساب
/// کن" — موجودیت is not موجودی, and the "2" in the link is not money.
const _campaignBody =
    'بلو\nروی موجودیت ۲ بار حساب کن\nهر دقیقه موجودی یک نفر در بلو، دو برابر می‌شود.\nبا افزایش موجودی، می‌توانید مبلغ جایزه خود را بالاتر ببرید.\nhttps://campaign.blubank.com/2x';

void main() {

  mockSecureStorageChannel();
  group('isSuspiciousBalance rule', () {
    test('below 1,000 Toman is always suspicious', () {
      expect(
        LedgerStore.isSuspiciousBalance(
          statedBalance: 2,
          previousBalance: 2177539,
        ),
        isTrue,
      );
      expect(
        LedgerStore.isSuspiciousBalance(
          statedBalance: 999,
          previousBalance: 500,
        ),
        isTrue,
      );
    });

    test('1,000 Toman with a small previous balance is not suspicious', () {
      expect(
        LedgerStore.isSuspiciousBalance(
          statedBalance: 1000,
          previousBalance: 500,
        ),
        isFalse,
      );
    });

    test('under 1% of a previous balance above 1,000,000 is suspicious', () {
      expect(
        LedgerStore.isSuspiciousBalance(
          statedBalance: 19999,
          previousBalance: 2000000,
        ),
        isTrue,
      );
    });

    test('exactly 1% of the previous balance is not suspicious', () {
      expect(
        LedgerStore.isSuspiciousBalance(
          statedBalance: 20000,
          previousBalance: 2000000,
        ),
        isFalse,
      );
    });

    test('the ratio rule does not apply at or below 1,000,000', () {
      expect(
        LedgerStore.isSuspiciousBalance(
          statedBalance: 9999,
          previousBalance: 1000000,
        ),
        isFalse,
      );
    });

    test('a normal new balance is not suspicious', () {
      expect(
        LedgerStore.isSuspiciousBalance(
          statedBalance: 2177000,
          previousBalance: 2177539,
        ),
        isFalse,
      );
    });
  });

  group('suspicious balance is held, not applied', () {
    test('a 2-Toman stated balance holds the adjustment', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۱٬۰۰۰ تومان، مانده: ۲ تومان',
        smsDateMillis: 2000,
        parsedAmount: -1000,
        statedBalance: 2,
      );
      // The transaction still lands; only the adjustment waits.
      final docs = await store.documentsForAccount(account.id);
      expect(
        docs.where((d) => d.kind == 'transaction').length,
        1,
      );
      expect(docs.where((d) => d.kind == 'adjustment'), isEmpty);
      expect(await store.accountBalance(account.id), 2177539 - 1000);
      final checks = await store.pendingBalanceChecks();
      expect(checks.length, 1);
      expect(checks.first.statedBalanceToman, 2);
      expect(checks.first.previousBalanceToman, 2177539);
      expect(checks.first.accountId, account.id);
    });

    test('re-applying the same SMS never enqueues the check twice', () async {
      final store = await _store();
      final account = await _account(store);
      for (var i = 0; i < 2; i++) {
        await store.applyBankSms(
          account: account,
          sender: 'Blu',
          body: 'برداشت ۱٬۰۰۰ تومان، مانده: ۲ تومان',
          smsDateMillis: 2000,
          parsedAmount: -1000,
          statedBalance: 2,
        );
      }
      expect((await store.pendingBalanceChecks()).length, 1);
    });

    test('a normal stated balance still adjusts immediately', () async {
      final store = await _store();
      final account = await _account(store);
      // The stated balance differs from the ledger sum after the
      // transaction (2,177,539 - 539 = 2,177,000), so an adjustment
      // is written at once.
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۵۳۹ تومان، مانده: ۲٬۱۷۶٬۵۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: -539,
        statedBalance: 2176500,
      );
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment').length, 1);
      expect(await store.accountBalance(account.id), 2176500);
      expect(await store.pendingBalanceChecks(), isEmpty);
    });

    test('a small balance on a small account is held too', () async {
      final store = await _store();
      final account = await _account(store, openingBalance: 500);
      // The stated balance (450) differs from the ledger sum after
      // the transaction (500 - 100 = 400), so the adjustment path
      // runs — and 450 is below 1,000, so it is held, not applied.
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۱۰۰ تومان، مانده: ۴۵۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: -100,
        statedBalance: 450,
      );
      expect(await store.accountBalance(account.id), 400);
      expect((await store.pendingBalanceChecks()).length, 1);
    });

    test('accept writes the adjustment and clears the check', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۱٬۰۰۰ تومان، مانده: ۲ تومان',
        smsDateMillis: 2000,
        parsedAmount: -1000,
        statedBalance: 2,
      );
      final check = (await store.pendingBalanceChecks()).first;
      expect(await store.acceptPendingBalanceCheck(check.id), isTrue);
      final docs = await store.documentsForAccount(account.id);
      final adjustment =
          docs.where((d) => d.kind == 'adjustment').toList();
      expect(adjustment.length, 1);
      expect(adjustment.first.statedBalanceToman, 2);
      expect(await store.accountBalance(account.id), 2);
      expect(await store.pendingBalanceChecks(), isEmpty);
    });

    test('accepting twice is a no-op the second time', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۱٬۰۰۰ تومان، مانده: ۲ تومان',
        smsDateMillis: 2000,
        parsedAmount: -1000,
        statedBalance: 2,
      );
      final check = (await store.pendingBalanceChecks()).first;
      expect(await store.acceptPendingBalanceCheck(check.id), isTrue);
      expect(await store.acceptPendingBalanceCheck(check.id), isFalse);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment').length, 1);
    });

    test('ignore drops the check and writes nothing', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۱٬۰۰۰ تومان، مانده: ۲ تومان',
        smsDateMillis: 2000,
        parsedAmount: -1000,
        statedBalance: 2,
      );
      final check = (await store.pendingBalanceChecks()).first;
      expect(await store.ignorePendingBalanceCheck(check.id), isTrue);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment'), isEmpty);
      expect(await store.accountBalance(account.id), 2177539 - 1000);
      expect(await store.pendingBalanceChecks(), isEmpty);
    });

    test('a later normal SMS self-corrects a held balance', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۱٬۰۰۰ تومان، مانده: ۲ تومان',
        smsDateMillis: 2000,
        parsedAmount: -1000,
        statedBalance: 2,
      );
      // The held check stays pending, but the next real balance
      // still wins through the normal adjustment path.
      final afterHeld = await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: 'برداشت ۵۳۹ تومان، مانده: ۲٬۱۷۶٬۵۰۰ تومان',
        smsDateMillis: 3000,
        parsedAmount: -539,
        statedBalance: 2176500,
      );
      expect(afterHeld.balanceToman, 2176500);
    });

    test('the Blu campaign message creates nothing', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: _campaignBody,
        smsDateMillis: 2000,
      );
      expect(await store.documentsForAccount(account.id), hasLength(1));
      expect(await store.pendingBalanceChecks(), isEmpty);
    });

    test('a check for a deleted account is never shown', () async {
      final store = await _store();
      await _account(store);
      await store.enqueuePendingBalanceCheck(
        PendingBalanceCheck(
          id: 'doc-adj-gone',
          accountId: 'no-such-account',
          statedBalanceToman: 2,
          previousBalanceToman: 2177539,
          smsDateMillis: 2000,
        ),
      );
      expect(await store.pendingBalanceChecks(), isEmpty);
      expect((await store.loadPendingBalanceChecks()).length, 1);
      // The stored record survives: only the display skips it.
      expect(
        await store.acceptPendingBalanceCheck('doc-adj-gone'),
        isTrue,
      );
    });
  });

  group('Dashboard balance banner (widget)', () {
    late MemoryBackend backend;
    late LedgerStore store;

    Future<BankAccount> seed() async {
      backend = MemoryBackend();
      store = LedgerStore(backend: backend);
      final account = await _account(store);
      await store.enqueuePendingBalanceCheck(
        PendingBalanceCheck(
          id: 'doc-adj-check',
          accountId: account.id,
          statedBalanceToman: 2,
          previousBalanceToman: 2177539,
          smsDateMillis: 2000,
        ),
      );
      SharedPreferences.setMockInitialValues({
        'other_assets': jsonEncode([]),
        'bank_accounts': jsonEncode([
          {
            'id': account.id,
            'bankName': 'Blu',
            'cardNumber': '',
            'accountNumber': '',
            'iban': '',
            'balanceToman': 2177539,
            'sender': 'Blu',
            'accountClue': '1234567890',
            'ledgerAccountId': 'ledger-${account.id}',
            'createdAtMillis': 1000,
            'updatedAtMillis': 1000,
          },
        ]),
      });
      return account;
    }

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
              ledgerStore: store,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('banner appears for a held balance', (tester) async {
      await seed();
      await pumpDashboard(tester);
      expect(find.text('Balance looks wrong?'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(find.text('Ignore'), findsOneWidget);
      // The hero total shows the same previous balance, so the
      // banner is matched on its own wording, not the bare amount.
      expect(find.textContaining('holds 2 Toman'), findsOneWidget);
      expect(
        find.textContaining('last balance was 2,177,539 Toman'),
        findsOneWidget,
      );
    });

    testWidgets('Accept writes the adjustment and the banner goes away',
        (tester) async {
      final account = await seed();
      await pumpDashboard(tester);
      // H-1 (D-157): a 2 Toman statement against 2,177,539 is the
      // exact R-104 collapse (an order of magnitude apart), so
      // accepting asks ONCE MORE through the confirm dialog before
      // writing anything. The banner Accept opens it; the dialog's
      // Accept confirms.
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(find.text('Use this balance?'), findsOneWidget);
      expect(find.textContaining('about < 0.1x'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Accept'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Balance looks wrong?'), findsNothing);
      expect(find.text('Balance updated.'), findsOneWidget);
      expect(await store.accountBalance(account.id), 2);
      expect(await store.pendingBalanceChecks(), isEmpty);
    });

    testWidgets('Accept without a 10x jump needs no confirmation',
        (tester) async {
      final account = await seed();
      // A believable balance (same size as the previous one) — the
      // normal case the R-104 confirm must not burden.
      await store.enqueuePendingBalanceCheck(
        PendingBalanceCheck(
          id: 'doc-adj-normal',
          accountId: account.id,
          statedBalanceToman: 2160000,
          previousBalanceToman: 2177539,
          smsDateMillis: 3000,
        ),
      );
      await pumpDashboard(tester);
      // The collapse banner is handled first (one banner at a time);
      // dismiss it, then the believable check accepts in one tap.
      await tester.tap(find.text('Ignore'));
      await tester.pumpAndSettle();
      expect(find.text('Use this balance?'), findsNothing);
      await tester.tap(find.text('Accept'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Balance updated.'), findsOneWidget);
      expect(await store.pendingBalanceChecks(), isEmpty);
    });

    testWidgets('Ignore drops the check and the banner goes away',
        (tester) async {
      final account = await seed();
      await pumpDashboard(tester);
      await tester.tap(find.text('Ignore'));
      await tester.pumpAndSettle();
      expect(find.text('Balance looks wrong?'), findsNothing);
      expect(await store.accountBalance(account.id), 2177539);
      expect(await store.pendingBalanceChecks(), isEmpty);
    });

    testWidgets('balance banner shows ahead of the reason banner',
        (tester) async {
      await seed();
      await store.enqueuePendingReason('doc-tx-1');
      await store.saveDocuments([
        ...await store.loadDocuments(),
        LedgerDocument(
          id: 'doc-tx-1',
          accountId: (await store.loadAccounts()).first.id,
          kind: 'transaction',
          amountToman: -500000,
          description: 'Bank SMS',
          createdAtMillis: 2000,
        ),
      ]);
      await pumpDashboard(tester);
      expect(find.text('Balance looks wrong?'), findsOneWidget);
      expect(find.text('Add reason'), findsNothing);
    });
  });
}
