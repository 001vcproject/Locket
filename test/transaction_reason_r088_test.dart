import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'test_channel_mocks.dart';

/// Transaction reasons + SMS notification banner (R-088).
///
/// All values are synthetic: no real bank data, no real SMS text.
/// The Persian bodies below are generic transaction sentences, the
/// same shape the existing ledger tests use.

Future<LedgerStore> _store([MemoryBackend? backend]) async {
  return LedgerStore(backend: backend ?? MemoryBackend());
}

Future<BankAccount> _account(LedgerStore store) {
  return store.createAccountFromSender(
    sender: 'Tejarat',
    bankName: 'Tejarat',
    clue: '1234567890',
    openingBalance: 1000000,
    smsDateMillis: 1000,
  );
}

const _txBody = 'برداشت ۵۰۰٬۰۰۰ تومان، مانده: ۵۰۰٬۰۰۰ تومان';

Future<LedgerDocument> _applyTx(LedgerStore store, BankAccount account) async {
  await store.applyBankSms(
    account: account,
    sender: 'Tejarat',
    body: _txBody,
    smsDateMillis: 2000,
    parsedAmount: -500000,
    statedBalance: 500000,
  );
  final docs = await store.documentsForAccount(account.id);
  return docs.firstWhere((d) => d.kind == 'transaction');
}

void main() {

  mockSecureStorageChannel();
  group('LedgerDocument reason/source', () {
    test('legacy documents without reason/source read as empty/sms', () {
      final doc = LedgerDocument.fromJson({
        'id': 'doc-1',
        'accountId': 'acc-1',
        'kind': 'transaction',
        'amountToman': -500000,
        'description': 'Bank SMS',
        'createdAtMillis': 2000,
      });
      expect(doc.reason, '');
      expect(doc.source, 'sms');
    });

    test('documents with default values serialize exactly as before', () {
      final doc = LedgerDocument(
        id: 'doc-1',
        accountId: 'acc-1',
        kind: 'transaction',
        amountToman: -500000,
        description: 'Bank SMS',
        createdAtMillis: 2000,
      );
      final json = doc.toJson();
      expect(json.containsKey('reason'), isFalse);
      expect(json.containsKey('source'), isFalse);
    });

    test('non-default reason/source serialize, and read back', () {
      final doc = LedgerDocument(
        id: 'doc-1',
        accountId: 'acc-1',
        kind: 'transaction',
        amountToman: -500000,
        description: 'Bank SMS',
        createdAtMillis: 2000,
        reason: 'Shopping',
        source: 'manual',
      );
      final json = doc.toJson();
      expect(json['reason'], 'Shopping');
      expect(json['source'], 'manual');
      final roundTrip = LedgerDocument.fromJson(json);
      expect(roundTrip.reason, 'Shopping');
      expect(roundTrip.source, 'manual');
    });

    test('copyWith replaces reason and source, keeps the rest', () {
      final doc = LedgerDocument(
        id: 'doc-1',
        accountId: 'acc-1',
        kind: 'transaction',
        amountToman: -500000,
        description: 'Bank SMS',
        createdAtMillis: 2000,
      );
      final changed = doc.copyWith(reason: 'خرید', source: 'manual');
      expect(changed.reason, 'خرید');
      expect(changed.source, 'manual');
      expect(changed.id, 'doc-1');
      expect(changed.amountToman, -500000);
    });
  });

  group('setDocumentReason', () {
    test('saves the reason exactly as typed', () async {
      final store = await _store();
      final account = await _account(store);
      final doc = await _applyTx(store, account);
      expect(await store.setDocumentReason(doc.id, 'خرید روزانه'), isTrue);
      final reloaded = await store.loadDocuments();
      expect(
        reloaded.firstWhere((d) => d.id == doc.id).reason,
        'خرید روزانه',
      );
    });

    test('trims whitespace and caps the reason at 200 characters', () async {
      final store = await _store();
      final account = await _account(store);
      final doc = await _applyTx(store, account);
      final long = '  ${'x' * 250}  ';
      expect(await store.setDocumentReason(doc.id, long), isTrue);
      final reloaded = await store.loadDocuments();
      final saved = reloaded.firstWhere((d) => d.id == doc.id).reason;
      expect(saved.length, 200);
      expect(saved, 'x' * 200);
    });

    test('returns false for an unknown document id', () async {
      final store = await _store();
      expect(await store.setDocumentReason('doc-missing', 'Shopping'),
          isFalse);
    });

    test('clearing the reason back to empty works', () async {
      final store = await _store();
      final account = await _account(store);
      final doc = await _applyTx(store, account);
      await store.setDocumentReason(doc.id, 'Shopping');
      expect(await store.setDocumentReason(doc.id, '  '), isTrue);
      final reloaded = await store.loadDocuments();
      expect(reloaded.firstWhere((d) => d.id == doc.id).reason, '');
    });
  });

  group('pending reason list (enqueue at SMS apply time)', () {
    test('a new SMS transaction is enqueued exactly once', () async {
      final store = await _store();
      final account = await _account(store);
      final doc = await _applyTx(store, account);
      expect(await store.loadPendingReasons(), [doc.id]);
      // Re-applying the same SMS overwrites the same document and
      // must not enqueue it a second time.
      await store.applyBankSms(
        account: account,
        sender: 'Tejarat',
        body: _txBody,
        smsDateMillis: 2000,
        parsedAmount: -500000,
        statedBalance: 500000,
      );
      expect(await store.loadPendingReasons(), [doc.id]);
    });

    test('an OTP message enqueues nothing', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Tejarat',
        body: 'Your verification code is 123456',
        smsDateMillis: 2000,
        parsedAmount: -500000,
        statedBalance: 500000,
      );
      expect(await store.loadPendingReasons(), isEmpty);
    });

    test('a stale SMS enqueues nothing', () async {
      final store = await _store();
      final account = await _account(store);
      await _applyTx(store, account);
      // The account object from before the apply still carries the
      // old lastSmsDateMillis; reload it, or the message would not
      // be stale from the ledger's point of view.
      final fresh = (await store.loadAccounts()).first;
      await store.applyBankSms(
        account: fresh,
        sender: 'Tejarat',
        body: 'برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۴۰۰٬۰۰۰ تومان',
        smsDateMillis: 1500,
        parsedAmount: -100000,
        statedBalance: 400000,
      );
      expect((await store.loadPendingReasons()).length, 1);
    });

    test('an adjustment-only SMS enqueues nothing', () async {
      final store = await _store();
      final account = await _account(store);
      await store.applyBankSms(
        account: account,
        sender: 'Tejarat',
        body: 'مانده: ۹۰۰٬۰۰۰ تومان',
        smsDateMillis: 2000,
        statedBalance: 900000,
      );
      expect(await store.loadPendingReasons(), isEmpty);
    });

    test('a manually saved document never enqueues', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      // What R-089 does: a manual transaction document written
      // straight to the ledger, never through applyBankSms.
      await store.saveDocuments([
        LedgerDocument(
          id: 'doc-manual-1',
          accountId: 'acc-1',
          kind: 'transaction',
          amountToman: -20000,
          description: 'Manual entry',
          createdAtMillis: 3000,
          source: 'manual',
        ),
      ]);
      expect(await store.loadPendingReasons(), isEmpty);
    });

    test('pending resolution skips manual and missing documents', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await _account(store);
      final smsDoc = await _applyTx(store, account);
      await store.saveDocuments([
        ...await store.loadDocuments(),
        LedgerDocument(
          id: 'doc-manual-1',
          accountId: account.id,
          kind: 'transaction',
          amountToman: -20000,
          description: 'Manual entry',
          createdAtMillis: 3000,
          source: 'manual',
        ),
      ]);
      await store.enqueuePendingReason('doc-manual-1');
      await store.enqueuePendingReason('doc-gone');
      final resolved = await store.pendingReasonDocuments();
      expect(resolved.map((d) => d.id), [smsDoc.id]);
    });

    test('removePendingReason drops the id; unknown ids are a no-op',
        () async {
      final store = await _store();
      final account = await _account(store);
      final doc = await _applyTx(store, account);
      expect(await store.removePendingReason('doc-missing'), isTrue);
      expect(await store.removePendingReason(doc.id), isTrue);
      expect(await store.loadPendingReasons(), isEmpty);
    });
  });

  group('pending list is never synced', () {
    test('collectLocal never reads the pending key', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await _account(store);
      final doc = await _applyTx(store, account);
      await store.setDocumentReason(doc.id, 'Shopping');
      expect(await store.loadPendingReasons(), [doc.id]);

      final repository = SyncRepository(backend: backend);
      final collected = await repository.collectLocal();

      // No sync entity mentions the pending list, and no payload
      // carries a pending doc id as a reason-list entry.
      expect(
        collected.keys,
        unorderedEquals([
          'profile',
          'profile_secret',
          'credential',
          'credential_secret',
          'preset',
          'account',
          'document',
          'asset',
          'authenticator',
          'authenticator_secret',
          'monitored_sender',
          'ignored_sender',
          'due',
        ]),
      );
      final dumped = jsonEncode(
        collected.values
            .expand((rows) => rows)
            .map((r) => r.payload)
            .toList(),
      );
      expect(dumped.contains('pending_transaction_reasons'), isFalse);
      // The reason itself DOES sync, on the document row — that is
      // how the other device learns it (R-087 reads it there).
      final docRows = collected['document']!;
      expect(docRows.length, 2); // opening + transaction (no adjustment:
      // the stated balance already equals the ledger sum)
      final txRow =
          docRows.firstWhere((r) => r.id == doc.id);
      expect(txRow.payload['reason'], 'Shopping');
      // And collecting never consumes the local pending list.
      expect(await store.loadPendingReasons(), [doc.id]);
    });
  });

  group('Dashboard reason banner (widget)', () {
    late MemoryBackend backend;
    late LedgerStore store;

    Future<BankAccount> seed({
      required int amount,
      String source = 'sms',
      bool pending = true,
    }) async {
      backend = MemoryBackend();
      store = LedgerStore(backend: backend);
      final account = await _account(store);
      final doc = LedgerDocument(
        id: 'doc-tx-1',
        accountId: account.id,
        kind: 'transaction',
        amountToman: amount,
        statedBalanceToman: 500000,
        smsDateMillis: 2000,
        description: 'Bank SMS',
        createdAtMillis: 2000,
        source: source,
      );
      await store.saveDocuments([
        ...await store.loadDocuments(),
        doc,
      ]);
      if (pending) {
        await store.enqueuePendingReason(doc.id);
      }
      SharedPreferences.setMockInitialValues({
        'other_assets': jsonEncode([]),
        'bank_accounts': jsonEncode([
          {
            'id': account.id,
            'bankName': 'Tejarat',
            'cardNumber': '',
            'accountNumber': '',
            'iban': '',
            'balanceToman': 500000,
            'sender': 'Tejarat',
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

    testWidgets('banner appears for a new SMS transaction', (tester) async {
      await seed(amount: -500000);
      await pumpDashboard(tester);
      expect(find.text('500,000 Toman left Tejarat'), findsOneWidget);
      expect(find.text('Add reason'), findsOneWidget);
      expect(find.text('No reason'), findsOneWidget);
    });

    testWidgets('banner states an incoming amount as entered',
        (tester) async {
      await seed(amount: 250000);
      await pumpDashboard(tester);
      expect(find.text('250,000 Toman entered Tejarat'), findsOneWidget);
    });

    testWidgets(
        'No reason records the transaction without a reason and the '
        'banner never reappears', (tester) async {
      await seed(amount: -500000);
      await pumpDashboard(tester);
      await tester.tap(find.text('No reason'));
      await tester.pumpAndSettle();
      expect(find.text('500,000 Toman left Tejarat'), findsNothing);
      expect(await store.loadPendingReasons(), isEmpty);
      final docs = await store.loadDocuments();
      expect(
        docs.firstWhere((d) => d.id == 'doc-tx-1').reason,
        '',
      );
      // Reopening the Dashboard shows no banner for it again.
      await pumpDashboard(tester);
      expect(find.text('500,000 Toman left Tejarat'), findsNothing);
    });

    testWidgets('Add reason saves the reason and the banner never reappears',
        (tester) async {
      await seed(amount: -500000);
      await pumpDashboard(tester);
      await tester.tap(find.text('Add reason'));
      await tester.pumpAndSettle();
      expect(find.text('Transaction reason'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Shopping');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      // R-D1: no "Reason saved." snackbar — the closed sheet and the
      // vanished banner are the confirmation.
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('500,000 Toman left Tejarat'), findsNothing);
      expect(await store.loadPendingReasons(), isEmpty);
      final docs = await store.loadDocuments();
      expect(
        docs.firstWhere((d) => d.id == 'doc-tx-1').reason,
        'Shopping',
      );
      await pumpDashboard(tester);
      expect(find.text('500,000 Toman left Tejarat'), findsNothing);
    });

    testWidgets('dismissing the reason sheet leaves the banner in place',
        (tester) async {
      await seed(amount: -500000);
      await pumpDashboard(tester);
      await tester.tap(find.text('Add reason'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('500,000 Toman left Tejarat'), findsOneWidget);
      expect(await store.loadPendingReasons(), ['doc-tx-1']);
    });

    testWidgets('manual entries create no banner', (tester) async {
      await seed(amount: -500000, source: 'manual', pending: false);
      await pumpDashboard(tester);
      expect(find.text('Add reason'), findsNothing);
      expect(find.text('No reason'), findsNothing);
    });

    testWidgets('a pending manual document is never shown',
        (tester) async {
      await seed(amount: -500000, source: 'manual', pending: true);
      await pumpDashboard(tester);
      expect(find.text('Add reason'), findsNothing);
    });
  });

  group('history shows the reason (widget)', () {
    testWidgets('reason appears under the transaction row', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await _account(store);
      final doc = await _applyTx(store, account);
      await store.setDocumentReason(doc.id, 'Debt repayment');
      tester.view.physicalSize = const Size(400, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: AccountHistoryPage(
            account: account,
            locale: 'en',
            ledgerStore: store,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The row shows the stated balance and the reason as two
      // lines of one detail text, so match the reason line within it.
      expect(
        find.textContaining('Reason: Debt repayment'),
        findsOneWidget,
      );
    });
  });
}
