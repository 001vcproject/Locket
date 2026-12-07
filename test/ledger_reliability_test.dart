import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/sms/sms_parser.dart';

import 'memory_backend.dart';

/// Reliability tests for the SMS-to-ledger pipeline: a failed storage
/// operation must never mark an SMS as processed, historical messages
/// must not create stale or duplicate transactions, and Rial-denominated
/// messages must not produce 10x values in the Toman ledger.
void main() {
  group('failed storage never marks an SMS processed', () {
    test('when the document save fails, the SMS stays unprocessed', () async {
      final backend = MemoryBackend();
      final store = LedgerStore(backend: backend);
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      // The next document save fails (platform storage broken).
      backend.failingKeys.add(LedgerStore.documentsKey);
      final before = (await backend.loadStringList(
        LedgerStore.processedSmsKey,
      )).length;
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'برداشت ۲۰٬۰۰۰ تومان، مانده: ۸۰٬۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: -20000,
        statedBalance: 80000,
      );
      // The account is unchanged: nothing was recorded.
      expect(updated.balanceToman, 100000);
      final processed = await backend.loadStringList(
        LedgerStore.processedSmsKey,
      );
      // The SMS was NOT marked processed (only the opening SMS mark
      // from account creation existed before, and none was added).
      expect(processed.length, before);
      expect(await store.accountBalance(account.id), 100000);
    });

    test('a retried SMS after a failed save applies exactly once',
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
      const body = 'برداشت ۲۰٬۰۰۰ تومان، مانده: ۹۰٬۰۰۰ تومان';
      // First attempt: the document save fails.
      backend.failingKeys.add(LedgerStore.documentsKey);
      await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: body,
        smsDateMillis: 2000,
        parsedAmount: -20000,
        statedBalance: 90000,
      );
      // Storage recovers; the scan applies the same SMS again.
      backend.failingKeys.clear();
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: body,
        smsDateMillis: 2000,
        parsedAmount: -20000,
        statedBalance: 90000,
      );
      expect(updated.balanceToman, 90000);
      final docs = await store.documentsForAccount(account.id);
      // Exactly one transaction and one adjustment: the deterministic
      // id overwrites the failed attempt's rows, never duplicates.
      expect(docs.where((d) => d.kind == 'transaction').length, 1);
      expect(docs.where((d) => d.kind == 'adjustment').length, 1);
      expect(
        docs.firstWhere((d) => d.kind == 'adjustment').amountToman,
        10000,
      );
      expect(await store.accountBalance(account.id), 90000);
    });
  });

  group('historical messages never corrupt the balance', () {
    test('a late-arriving older SMS is skipped, not applied', () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      // A newer SMS moves the balance to 80000 and becomes the newest
      // applied SMS. Production re-reads the account from the store
      // before each message (findAccountBySender), which is exactly
      // what returns the updated lastSmsDateMillis marker.
      final afterNewer = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'برداشت ۲۰٬۰۰۰ تومان، مانده: ۸۰٬۰۰۰ تومان',
        smsDateMillis: 5000,
        parsedAmount: -20000,
        statedBalance: 80000,
      );
      expect(afterNewer.balanceToman, 80000);
      // An older, never-seen SMS arrives late (restored inbox, delayed
      // delivery). It must not create a stale transaction or drag the
      // bank-wins adjustment back to its old stated balance.
      final stale = await store.applyBankSms(
        account: afterNewer,
        sender: 'Mellat',
        body: 'برداشت ۱۰٬۰۰۰ تومان، مانده: ۷۰٬۰۰۰ تومان',
        smsDateMillis: 3000,
        parsedAmount: -10000,
        statedBalance: 70000,
      );
      expect(stale.balanceToman, 80000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.amountToman == -10000), isEmpty);
      expect(await store.accountBalance(account.id), 80000);
    });

    test('messages with the same date as the last applied SMS still apply',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 100000,
        smsDateMillis: 1000,
      );
      // Same millisecond as the opening SMS (coarse SMS timestamps):
      // strictly-older means <, so this still applies.
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'واریز ۱۰۰۰ تومان',
        smsDateMillis: 1000,
        parsedAmount: 1000,
      );
      expect(updated.balanceToman, 101000);
    });

    test('deterministic ids: the same SMS produces the same document ids',
        () async {
      const body = 'برداشت ۲۰٬۰۰۰ تومان، مانده: ۸۰٬۰۰۰ تومان';
      final first = LedgerStore(backend: MemoryBackend());
      final second = LedgerStore(backend: MemoryBackend());
      expect(
        first.transactionDocId('Mellat', 2000, body),
        second.transactionDocId('Mellat', 2000, body),
      );
      expect(
        first.adjustmentDocId('Mellat', 2000, body),
        second.adjustmentDocId('Mellat', 2000, body),
      );
      expect(
        LedgerStore.accountIdForSender('Mellat', '1234567890'),
        LedgerStore.accountIdForSender('Mellat', '1234567890'),
      );
      // A different clue is a different account identity (R-036).
      expect(
        LedgerStore.accountIdForSender('Mellat', '1234567890'),
        isNot(LedgerStore.accountIdForSender('Mellat', '0987654321')),
      );
    });
  });

  group('Rial and Toman units', () {
    test('isRialDenominated detects Rial-only messages', () {
      expect(isRialDenominated('مبلغ: ۵۰۰٬۰۰۰ ریال'), isTrue);
      expect(isRialDenominated('amount 500000 Rial'), isTrue);
      expect(isRialDenominated('برداشت ۵۰۰٬۰۰۰ تومان'), isFalse);
      expect(isRialDenominated('no unit words'), isFalse);
      // Both unit words: ambiguous, treated as Toman (no conversion).
      expect(isRialDenominated('۵۰۰٬۰۰۰ ریال (تومان)'), isFalse);
    });

    test('a Rial withdrawal is divided by 10 into the Toman ledger',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      // Bank message states 500,000 Rial (= 50,000 Toman) withdrawn
      // and a new balance of 9,500,000 Rial (= 950,000 Toman).
      final tx = parseTransaction('برداشت ۵۰۰٬۰۰۰ ریال');
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body: 'برداشت ۵۰۰٬۰۰۰ ریال، مانده: ۹٬۵۰۰٬۰۰۰ ریال',
        smsDateMillis: 2000,
        parsedAmount: tx?.amount,
        statedBalance: parseBalance('مانده: ۹٬۵۰۰٬۰۰۰ ریال'),
      );
      // 1,000,000 - 50,000 = 950,000 Toman; the stated balance in Rial
      // is 9,500,000 Rial = 950,000 Toman, matching the ledger, so no
      // wrong 10x adjustment is created.
      expect(updated.balanceToman, 950000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment'), isEmpty);
    });

    test('parseBalance and parseTransaction convert Rial values', () {
      expect(parseBalance('مانده: ۹٬۵۰۰٬۰۰۰ ریال'), 950000);
      expect(parseBalance('موجودی: 1,234,567 Rial'), 123456);
      expect(parseBalance('مانده: ۹۵۰٬۰۰۰ تومان'), 950000);
      final tx = parseTransaction('واریز ۲٬۰۰۰٬۰۰۰ ریال');
      expect(tx?.amount, 200000);
      expect(tx?.isDeposit, isTrue);
    });

    test('a Rial balance is converted even when Toman appears elsewhere',
        () {
      // Corrected 2026-12-07 (Rial/Toman mix-up): the balance number
      // is followed by ریال, so it is divided by 10 even though the
      // message also mentions تومان. The old expectation (950000)
      // stored the Rial value undivided — 10x too large.
      expect(parseBalance('مانده: ۹۵۰٬۰۰۰ ریال معادل ۹۵٬۰۰۰ تومان'),
          95000);
    });
  });
}
