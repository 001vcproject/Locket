import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/ledger_store.dart';

import 'memory_backend.dart';

Future<LedgerStore> _store() async {
  return LedgerStore(backend: MemoryBackend());
}

void main() {
  group('createAccountFromSender', () {
    test('creates an account with an opening document', () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 500000,
        smsDateMillis: 1000,
      );
      expect(account.bankName, 'Mellat');
      expect(account.balanceToman, 500000);
      expect(account.ledgerAccountId, 'ledger-${account.id}');
      expect(account.ledgerAccountId.isNotEmpty, isTrue);
      final docs = await store.loadDocuments();
      expect(docs.length, 1);
      expect(docs.first.kind, 'opening');
      expect(docs.first.amountToman, 500000);
      expect(await store.accountBalance(account.id), 500000);
    });

    test('duplicate linking returns the same account, no second account',
        () async {
      final store = await _store();
      final first = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 500000,
        smsDateMillis: 1000,
      );
      final second = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 700000,
        smsDateMillis: 2000,
      );
      expect(second.id, first.id);
      expect((await store.loadAccounts()).length, 1);
      expect((await store.loadDocuments()).length, 1);
      expect(await store.accountBalance(first.id), 500000);
    });

    test('the same bank with a different clue creates a second account',
        () async {
      final store = await _store();
      await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1111111111',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '2222222222',
        openingBalance: 200000,
        smsDateMillis: 1000,
      );
      expect((await store.loadAccounts()).length, 2);
    });

    test('a failed opening-document save is healed by retrying', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      backend.failingKeys.add(LedgerStore.documentsKey);
      // The account is saved, then the opening document fails: the
      // creation throws and the account is left with no documents.
      await expectLater(
        store.createAccountFromSender(
          sender: 'Mellat',
          bankName: 'Mellat',
          clue: '1234567890',
          openingBalance: 100000,
          smsDateMillis: 1000,
        ),
        throwsA(isA<StateError>()),
      );
      expect((await store.loadAccounts()).length, 1);
      expect(await store.loadDocuments(), isEmpty);
      // Recovery: storage works again and the confirmation is
      // retried. The same account is returned, now with its opening
      // document backfilled instead of a balance of 0 forever.
      backend.failingKeys.clear();
      final retried = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      final docs = await store.loadDocuments();
      expect(docs.length, 1);
      expect(docs.first.kind, 'opening');
      expect(docs.first.amountToman, 100000);
      expect(await store.accountBalance(retried.id), 100000);
    });

    test('an existing account without an opening document gets one',
        () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      // Simulate the half-created state: the opening document is
      // gone while the account (with its cached balance) remains.
      await store.saveDocuments([]);
      final linked = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 999999,
        smsDateMillis: 2000,
      );
      expect(linked.id, account.id);
      final docs = await store.loadDocuments();
      expect(docs.length, 1);
      expect(docs.first.kind, 'opening');
      // The backfill restores the account's own cached balance, not
      // the retry's opening balance.
      expect(docs.first.amountToman, 100000);
      expect(await store.accountBalance(account.id), 100000);
    });

    test('findAccountByBankAndClue finds the linked account', () async {
      final store = await _store();
      final created = await store.createAccountFromSender(
        sender: 'Melli',
        bankName: 'Melli',
        clue: '9999999999',
        openingBalance: 1000,
        smsDateMillis: 1000,
      );
      final found = await store.findAccountByBankAndClue(
        'Melli',
        '9999999999',
      );
      expect(found?.id, created.id);
      expect(await store.findAccountByBankAndClue('Melli', '0000000000'),
          isNull);
    });
  });

  group('findAccountForSms routes by account clue', () {
    Future<LedgerStore> twoAccountStore() async {
      final store = await _store();
      await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '6037991111111111',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '6037992222222222',
        openingBalance: 200000,
        smsDateMillis: 1000,
      );
      return store;
    }

    test('a message for the second account routes to the second account',
        () async {
      final store = await twoAccountStore();
      final accounts = await store.loadAccounts();
      final second = accounts.firstWhere(
        (a) => a.accountClue == '6037992222222222',
      );
      final routed = await store.findAccountForSms(
        sender: 'Mellat',
        body: 'برداشت ۱۰٬۰۰۰ تومان، مانده: ۱۹۰٬۰۰۰ تومان، '
            'کارت 6037992222222222',
      );
      expect(routed?.id, second.id);
      final first = accounts.firstWhere(
        (a) => a.accountClue == '6037991111111111',
      );
      final routedFirst = await store.findAccountForSms(
        sender: 'Mellat',
        body: 'واریز ۵٬۰۰۰ تومان، مانده: ۱۰۵٬۰۰۰ تومان، '
            'کارت 6037991111111111',
      );
      expect(routedFirst?.id, first.id);
    });

    test('a message with no clue does not guess between two accounts',
        () async {
      final store = await twoAccountStore();
      final routed = await store.findAccountForSms(
        sender: 'Mellat',
        body: 'برداشت ۱۰٬۰۰۰ تومان، مانده: ۱۹۰٬۰۰۰ تومان',
      );
      expect(routed, isNull);
    });

    test('a message with an unknown clue routes nowhere', () async {
      final store = await twoAccountStore();
      final routed = await store.findAccountForSms(
        sender: 'Mellat',
        body: 'برداشت ۱۰٬۰۰۰ تومان، مانده: ۱۹۰٬۰۰۰ تومان، '
            'کارت 6037993333333333',
      );
      expect(routed, isNull);
    });

    test('a message with no clue falls back to the only account',
        () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '6037991111111111',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      final routed = await store.findAccountForSms(
        sender: 'Mellat',
        body: 'برداشت ۱۰٬۰۰۰ تومان، مانده: ۹۰٬۰۰۰ تومان',
      );
      expect(routed?.id, account.id);
    });
  });

  group('applyBankSms', () {
    test('transaction then bank-wins adjustment', () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'برداشت ۲۰٬۰۰۰ تومان، مانده: ۹۰٬۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: -20000,
        statedBalance: 90000,
      );
      // Ledger sum after the transaction is 80000, the bank states
      // 90000, so an adjustment of +10000 brings the sum to the bank
      // balance: the bank wins.
      expect(updated.balanceToman, 90000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.map((d) => d.kind).toSet(), {
        'opening',
        'transaction',
        'adjustment',
      });
      final adjustment = docs.firstWhere((d) => d.kind == 'adjustment');
      expect(adjustment.amountToman, 10000);
      expect(await store.accountBalance(account.id), 90000);
    });

    test('no adjustment when the stated balance matches the ledger sum',
        () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'برداشت ۲۰٬۰۰۰ تومان، مانده: ۸۰٬۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: -20000,
        statedBalance: 80000,
      );
      expect(updated.balanceToman, 80000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment'), isEmpty);
    });

    test('a transaction without a stated balance only adds the transaction',
        () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'واریز ۵۰۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: 50000,
      );
      expect(updated.balanceToman, 150000);
    });

    test('the same SMS applied twice is recorded only once', () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      const body = 'برداشت ۲۰٬۰۰۰ تومان، مانده: ۸۰٬۰۰۰ تومان';
      await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: body,
        smsDateMillis: 2000,
        parsedAmount: -20000,
        statedBalance: 80000,
      );
      await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: body,
        smsDateMillis: 2000,
        parsedAmount: -20000,
        statedBalance: 80000,
      );
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'transaction').length, 1);
      expect(await store.accountBalance(account.id), 80000);
    });

    test('an OTP message never creates a transaction', () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'کد تایید شما: 123456',
        smsDateMillis: 2000,
        parsedAmount: -5000,
      );
      expect(updated.balanceToman, 100000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.length, 1);
    });

    test('balance changes only through the ledger, never by direct set',
        () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      // Editing details through copyWith cannot change the balance:
      // copyWith has no balance parameter.
      final edited = account.copyWith(bankName: 'Mellat Bank');
      expect(edited.balanceToman, 100000);
      expect(edited.bankName, 'Mellat Bank');
      // Only applyBankSms moves the balance, and only by the signed
      // transaction amount.
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'واریز ۵۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      expect(updated.balanceToman, 105000);
      expect(LedgerStore.balanceOf(
        await store.loadDocuments(),
        account.id,
      ), 105000);
    });
  });

  group('SMS reliability contract', () {
    test('a stale SMS older than the newest applied SMS is skipped',
        () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 5000,
      );
      // A newer deposit first.
      final newer = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'واریز ۲۰۰۰۰ تومان',
        smsDateMillis: 9000,
        parsedAmount: 20000,
        statedBalance: 120000,
      );
      expect(newer.balanceToman, 120000);
      expect(newer.lastSmsDateMillis, 9000);
      // A late-arriving historical message: must not create a
      // transaction nor drag the bank-wins adjustment back.
      final stale = await store.applyBankSms(
        account: newer,
        sender: 'Mellat',
        body: 'برداشت ۵۰۰۰ تومان',
        smsDateMillis: 3000,
        parsedAmount: -5000,
        statedBalance: 95000,
      );
      expect(stale.balanceToman, 120000);
      final docs = await store.loadDocuments();
      // The deposit brought the sum to exactly the stated balance, so
      // no adjustment document is needed.
      expect(docs.where((d) => d.kind == 'transaction').length, 1);
      expect(docs.where((d) => d.kind == 'adjustment').length, 0);
    });

    test('an equal-date SMS is not treated as stale', () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 5000,
      );
      // Different body, same date: a distinct message that must be
      // applied, not skipped by the monotonic guard.
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'واریز ۱۰۰۰ تومان',
        smsDateMillis: 5000,
        parsedAmount: 1000,
      );
      expect(updated.balanceToman, 101000);
    });

    test('a failed document save never marks the SMS processed',
        () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      // Simulate a broken storage for ledger documents only.
      backend.failingKeys.add(LedgerStore.documentsKey);
      final failed = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'واریز ۵۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      // The balance did not move and nothing was marked processed:
      // the message must be retried on the next scan, not lost.
      expect(failed.balanceToman, 100000);
      expect(backend.stringLists[LedgerStore.processedSmsKey] ?? [],
          isEmpty);
      // Recovery: storage works again, the same SMS is applied once.
      backend.failingKeys.clear();
      final recovered = await store.applyBankSms(
        account: failed,
        sender: 'Mellat',
        body: 'واریز ۵۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      expect(recovered.balanceToman, 105000);
      final docs = await store.loadDocuments();
      expect(docs.where((d) => d.kind == 'transaction').length, 1);
    });

    test('concurrent applies are serialised and none is lost', () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      // Five live SMS arriving at once: without serialisation each
      // apply would read the same documents and overwrite the
      // others' transactions.
      final results = await Future.wait([
        for (var i = 0; i < 5; i++)
          store.applyBankSms(
            account: account,
            sender: 'Mellat',
            body: 'واریز ۱٬۰۰۰ تومان #$i',
            smsDateMillis: 2000 + i * 1000,
            parsedAmount: 1000,
          ),
      ]);
      expect(results.last.balanceToman, 105000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'transaction').length, 5);
      expect(await store.accountBalance(account.id), 105000);
    });

    test('document ids are deterministic across repeated applications',
        () async {
      final store = await _store();
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      final first = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'واریز ۵۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      final firstDocs = await store.loadDocuments();
      final txId = firstDocs
          .firstWhere((d) => d.kind == 'transaction')
          .id;
      // A second store over the same data (fresh processed list, as if
      // the dedup mark was lost) applies the same SMS again.
      final backend = MemoryBackend();
      backend.lists[LedgerStore.accountsKey] = (await store.loadAccounts())
          .map((a) => a.toJson())
          .toList();
      backend.lists[LedgerStore.documentsKey] =
          firstDocs.map((d) => d.toJson()).toList();
      final store2 = LedgerStore(backend: backend);
      await store2.applyBankSms(
        account: first,
        sender: 'Mellat',
        body: 'واریز ۵۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: 5000,
      );
      final docs2 = await store2.loadDocuments();
      // No second transaction document: the same id was overwritten.
      expect(docs2.where((d) => d.kind == 'transaction').length, 1);
      expect(
        docs2.firstWhere((d) => d.kind == 'transaction').id,
        txId,
      );
      expect(LedgerStore.balanceOf(docs2, account.id), 105000);
    });

    test('account and opening ids are deterministic per sender and clue',
        () async {
      final id1 = LedgerStore.accountIdForSender('Mellat', '1234');
      final id2 = LedgerStore.accountIdForSender('Mellat', '1234');
      final id3 = LedgerStore.accountIdForSender('Mellat', '5678');
      final id4 = LedgerStore.accountIdForSender('Melli', '1234');
      expect(id1, id2);
      expect(id1, isNot(id3));
      expect(id1, isNot(id4));
      expect(LedgerStore.openingDocIdFor(id1),
          LedgerStore.openingDocIdFor(id2));
    });

    test('a failed account save aborts account creation', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      backend.failingKeys.add(LedgerStore.accountsKey);
      await expectLater(
        store.createAccountFromSender(
          sender: 'Mellat',
          bankName: 'Mellat',
          clue: '1234567890',
          openingBalance: 100000,
          smsDateMillis: 1000,
        ),
        throwsA(isA<StateError>()),
      );
      // Nothing was half-written: no accounts, no documents.
      expect(await store.loadAccounts(), isEmpty);
      expect(await store.loadDocuments(), isEmpty);
    });
  });
}
