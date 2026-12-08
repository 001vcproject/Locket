import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/manual_transaction_sheet.dart';
import 'package:locket/core/widgets/edit_sheet.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'vault_mock.dart';

BankAccount _account({
  String id = 'acc-1',
  String bankName = 'Mellat',
  int balanceToman = 1000000,
}) {
  return BankAccount(
    id: id,
    bankName: bankName,
    cardNumber: '6037991123456789',
    accountNumber: '1234567890',
    iban: '',
    balanceToman: balanceToman,
    sender: 'Mellat',
    accountClue: '1234567890',
    ledgerAccountId: 'ledger-$id',
    createdAtMillis: 1000,
    updatedAtMillis: 1000,
  );
}

Future<LedgerStore> _seededStore() async {
  final backend = MemoryBackend();
  final store = LedgerStore(backend: backend);
  await store.createAccountFromSender(
    sender: 'Mellat',
    bankName: 'Mellat',
    clue: '1234567890',
    openingBalance: 1000000,
    smsDateMillis: 1000,
  );
  return store;
}

void main() {
  group('LedgerStore.addManualTransaction (R-089)', () {
    test('money in creates a manual transaction and moves the balance',
        () async {
      final store = await _seededStore();
      final account = (await store.loadAccounts()).first;
      final updated = await store.addManualTransaction(
        account: account,
        amountToman: 50000,
        reason: 'refund',
      );
      expect(updated.balanceToman, 1050000);
      expect(await store.accountBalance(account.id), 1050000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.length, 2);
      // The manual doc is found by source, not by position: the
      // opening doc can share its createdAtMillis millisecond, and
      // documentsForAccount orders by that timestamp alone.
      final manual = docs.firstWhere((d) => d.source == 'manual');
      expect(manual.kind, 'transaction');
      expect(manual.source, 'manual');
      expect(manual.amountToman, 50000);
      expect(manual.reason, 'refund');
      expect(manual.smsDateMillis, isNull);
      expect(manual.description, 'Manual transaction');
      expect(manual.id, startsWith('doc-manual-'));
      // 16 hex chars after the prefix.
      expect(
        RegExp(r'^doc-manual-[0-9a-f]{16}$').hasMatch(manual.id),
        isTrue,
      );
      // No adjustment document: a manual entry carries no
      // bank-stated balance to reconcile against.
      expect(
        docs.where((d) => d.kind == 'adjustment'),
        isEmpty,
      );
    });

    test('money out is a negative amount and lowers the balance', () async {
      final store = await _seededStore();
      final account = (await store.loadAccounts()).first;
      final updated = await store.addManualTransaction(
        account: account,
        amountToman: -200000,
        reason: '',
      );
      expect(updated.balanceToman, 800000);
      final docs = await store.documentsForAccount(account.id);
      // Found by source, not by position (see the money-in test:
      // the opening doc can tie on createdAtMillis).
      final manual = docs.firstWhere((d) => d.source == 'manual');
      expect(manual.amountToman, -200000);
      expect(manual.reason, '');
      expect(manual.source, 'manual');
    });

    test('zero amount is rejected and creates no document', () async {
      final store = await _seededStore();
      final account = (await store.loadAccounts()).first;
      await expectLater(
        store.addManualTransaction(
          account: account,
          amountToman: 0,
          reason: 'nothing',
        ),
        throwsA(isA<ArgumentError>()),
      );
      expect((await store.loadDocuments()).length, 1);
      expect(await store.accountBalance(account.id), 1000000);
    });

    test('reason and source survive a JSON round trip; legacy docs '
        'read back as SMS with no reason', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      await store.addManualTransaction(
        account: account,
        amountToman: 10000,
        reason: 'gift',
      );
      // Reload through the stored JSON with a fresh store instance.
      final reloaded = LedgerStore(backend: backend);
      final docs = await reloaded.loadDocuments();
      final manual = docs.firstWhere((d) => d.source == 'manual');
      expect(manual.reason, 'gift');
      // Non-default reason/source serialize, and read back.
      final manualJson = manual.toJson();
      expect(manualJson['reason'], 'gift');
      expect(manualJson['source'], 'manual');
      // A document saved before reason/source existed.
      final legacy = LedgerDocument.fromJson({
        'id': 'doc-legacy',
        'accountId': account.id,
        'kind': 'transaction',
        'amountToman': -5000,
        'description': 'Bank SMS',
        'createdAtMillis': 2000,
      });
      expect(legacy.source, 'sms');
      expect(legacy.reason, '');
      // Default values serialize exactly as before (R-088): no
      // reason/source keys, and they read back as '' / 'sms'.
      final legacyJson = legacy.toJson();
      expect(legacyJson.containsKey('reason'), isFalse);
      expect(legacyJson.containsKey('source'), isFalse);
      expect(LedgerDocument.fromJson(legacyJson).source, 'sms');
    });

    test('a later SMS stating a different balance still wins, and the '
        'manual entry stays in history (D-087)', () async {
      final store = await _seededStore();
      final account = (await store.loadAccounts()).first;
      await store.addManualTransaction(
        account: account,
        amountToman: 50000,
        reason: 'cash in',
      );
      expect(await store.accountBalance(account.id), 1050000);
      // The bank says the balance is 900,000: the ledger sum is
      // corrected with an adjustment document (the bank wins), the
      // manual entry is not rewritten or removed.
      final afterSms = await store.applyBankSms(
        account: (await store.loadAccounts()).first,
        sender: 'Mellat',
        body: 'Deposit 0. Balance: 900,000 Toman.',
        smsDateMillis: 2000,
        parsedAmount: 0,
        statedBalance: 900000,
      );
      expect(afterSms.balanceToman, 900000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.source == 'manual').length, 1);
      expect(docs.where((d) => d.kind == 'adjustment').length, 1);
      expect(docs.firstWhere((d) => d.kind == 'adjustment').amountToman,
          -150000);
    });
  });

  group('AccountHistoryPage manual marker (R-089)', () {
    testWidgets('a manual entry shows the manual marker and its reason; '
        'an SMS entry does not', (tester) async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = _account();
      await store.saveAccounts([account]);
      await store.saveDocuments([
        LedgerDocument(
          id: 'doc-manual-0123456789abcdef',
          accountId: account.id,
          kind: 'transaction',
          amountToman: -50000,
          description: 'Manual transaction',
          createdAtMillis: 3000,
          reason: 'groceries',
          source: 'manual',
        ),
        LedgerDocument(
          id: 'doc-sms-1',
          accountId: account.id,
          kind: 'transaction',
          amountToman: -20000,
          statedBalanceToman: 930000,
          smsDateMillis: 2000,
          description: 'Bank SMS',
          createdAtMillis: 2000,
          source: 'sms',
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: AccountHistoryPage(
              account: account,
              locale: 'en',
              ledgerStore: store,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The marker appears once, under the manual row's amount; the
      // reason shows in the detail line (R-088 format) and the SMS
      // row keeps its stated balance.
      expect(find.text('Manual'), findsOneWidget);
      expect(find.textContaining('Reason: groceries'), findsOneWidget);
      expect(find.textContaining('Stated balance'), findsOneWidget);
      // M-2 (UI/UX audit 2026-12-07, D-157): the DESCRIPTION is the
      // row title when one exists — two same-day transactions are no
      // longer indistinguishable. Neither row is titled by the
      // generic kind any more; the date keeps its own subtitle line.
      expect(find.text('Manual transaction'), findsOneWidget);
      expect(find.text('Bank SMS'), findsOneWidget);
      expect(find.text('Transaction'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a manual entry without a reason shows only the marker',
        (tester) async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = _account();
      await store.saveAccounts([account]);
      await store.saveDocuments([
        LedgerDocument(
          id: 'doc-manual-0123456789abcdef',
          accountId: account.id,
          kind: 'transaction',
          amountToman: 10000,
          description: 'Manual transaction',
          createdAtMillis: 3000,
          source: 'manual',
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: AccountHistoryPage(
              account: account,
              locale: 'en',
              ledgerStore: store,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Manual'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ManualTransactionSheet (R-089)', () {
    late MemoryBackend backend;
    late LedgerStore store;
    late BankAccount first;
    late BankAccount second;

    Future<void> pumpSheet(WidgetTester tester) async {
      backend = MemoryBackend();
      store = LedgerStore(backend: backend);
      first = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1111111111',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      second = await store.createAccountFromSender(
        sender: 'Tejarat',
        bankName: 'Tejarat',
        clue: '2222222222',
        openingBalance: 500000,
        smsDateMillis: 1000,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    showEditSheet<BankAccount>(
                      context: context,
                      builder: (_) => ManualTransactionSheet(
                        accounts: [first, second],
                        initialAccount: first,
                        locale: 'en',
                        ledgerStore: store,
                      ),
                    );
                  },
                  child: const Text('Open'),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    Finder amountField() => find.descendant(
          of: find.byKey(const ValueKey('manualAmountField')),
          matching: find.byType(TextFormField),
        );

    Finder reasonField() => find.descendant(
          of: find.byKey(const ValueKey('manualReasonField')),
          matching: find.byType(TextFormField),
        );

    testWidgets('Persian-digit money-out with a reason saves a manual '
        'document and moves the balance', (tester) async {
      await pumpSheet(tester);
      expect(find.text('Manual transaction'), findsOneWidget);
      await tester.enterText(amountField(), '۵۰۰۰۰');
      await tester.enterText(reasonField(), 'groceries');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final docs = await store.loadDocuments();
      final manual = docs.where((d) => d.source == 'manual').toList();
      expect(manual.length, 1);
      expect(manual.first.amountToman, -50000);
      expect(manual.first.reason, 'groceries');
      expect(manual.first.kind, 'transaction');
      expect(await store.accountBalance(first.id), 950000);
      // The second account is untouched.
      expect(await store.accountBalance(second.id), 500000);
      // No SMS banner: the sheet pops back to the page, and saving
      // a manual entry never creates a banner of its own.
      expect(find.byType(LocketBanner), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('money in saves a positive amount on the picked account',
        (tester) async {
      await pumpSheet(tester);
      // Pick the second account from the picker.
      await tester.tap(find.byType(DropdownButtonFormField<BankAccount>));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Tejarat').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Money in'));
      await tester.pumpAndSettle();
      await tester.enterText(amountField(), '120000');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final docs = await store.loadDocuments();
      final manual = docs.where((d) => d.source == 'manual').toList();
      expect(manual.length, 1);
      expect(manual.first.amountToman, 120000);
      expect(manual.first.accountId, second.id);
      expect(await store.accountBalance(second.id), 620000);
      expect(tester.takeException(), isNull);
    });

    testWidgets('zero amount is rejected and nothing is saved',
        (tester) async {
      await pumpSheet(tester);
      await tester.enterText(amountField(), '۰');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Amount must not be zero.'), findsOneWidget);
      expect(
        (await store.loadDocuments())
            .where((d) => d.source == 'manual'),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a non-number amount is rejected', (tester) async {
      await pumpSheet(tester);
      await tester.enterText(amountField(), 'abc');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Enter a valid amount.'), findsOneWidget);
      expect(
        (await store.loadDocuments())
            .where((d) => d.source == 'manual'),
        isEmpty,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('no account to pick is rejected', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                return ElevatedButton(
                  onPressed: () {
                    showEditSheet<BankAccount>(
                      context: context,
                      builder: (_) => ManualTransactionSheet(
                        accounts: const [],
                        initialAccount: null,
                        locale: 'en',
                        ledgerStore: LedgerStore(backend: MemoryBackend()),
                      ),
                    );
                  },
                  child: const Text('Open'),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.enterText(amountField(), '10000');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Choose an account.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('BankAccountsPage entry point (R-089)', () {
    setUp(() {
      // A persisting vault fake (see vault_mock.dart): this group
      // saves through the real JsonStore, and on Windows that save
      // needs a vault — without one the bounded wait leaves the save
      // unfinished when pumpAndSettle stops (D-072), so the card
      // balance never updates and the test fails on the Windows
      // runner only.
      fakeVault.clear();
      installPersistingVaultMock();
    });

    testWidgets('Add transaction opens the sheet; saving updates the '
        'card balance with no new banner', (tester) async {
      SharedPreferences.setMockInitialValues({
        'bank_accounts':
            '[{"id":"acc-mellat-1","bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"","balanceToman":1200000}]',
        'ledger_documents':
            '[{"id":"doc-open-acc","accountId":"acc-mellat-1","kind":"opening","amountToman":1200000,"description":"Opening balance from SMS","createdAtMillis":1000,"reason":"","source":"sms"}]',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: BankAccountsPage(
              locale: 'en',
              cvvStore: CvvStore(vault: InMemorySecretVault()),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Mellat'), findsOneWidget);
      // One banner only: SMS is unavailable on the test platform.
      // Remember it, so the save below can prove it adds no banner.
      expect(find.byType(LocketBanner), findsOneWidget);
      await tester.ensureVisible(find.text('Add transaction'));
      await tester.tap(find.text('Add transaction'));
      await tester.pumpAndSettle();
      expect(find.text('Manual transaction'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: find.byKey(const ValueKey('manualAmountField')),
          matching: find.byType(TextFormField),
        ),
        '50000',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      // The card balance moved and the save is confirmed; still
      // exactly the one pre-existing banner, no SMS banner. The list
      // is scrolled to the bottom after "Add transaction" was made
      // visible, and the banner is a lazy ListView child at the very
      // top — scroll back up first, so the assertion checks the page
      // state instead of the viewport's lazy-build boundary.
      expect(find.textContaining('1,150,000'), findsOneWidget);
      // R-D1: no "Transaction saved." snackbar — the closed sheet
      // and the moved balance are the confirmation.
      expect(find.byType(SnackBar), findsNothing);
      await tester.drag(find.byType(ListView).first, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(find.byType(LocketBanner), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
