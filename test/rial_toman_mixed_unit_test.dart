// Reproducer tests for the Rial/Toman mix-up (owner report 2026-12-07):
// a bank SMS that states a balance/amount in Rial but also mentions
// Toman anywhere else in the message (an equivalent line, a fee line,
// a footer) had its Rial value stored undivided — 10x too large —
// because the unit was decided for the whole message at once.
// The unit must be decided per number, from the unit word that
// follows that number.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/sms/sms_parser.dart';
import 'package:locket/features/accounting/ledger_store.dart';

import 'memory_backend.dart';

void main() {
  group('mixed Rial/Toman messages: unit is decided per number', () {
    test('balance in Rial with a Toman line elsewhere is divided by 10',
        () {
      // Real shape: the balance is stated in Rial; a second line
      // mentions Toman (here an equivalent amount). The stored
      // balance must be the Rial value divided by 10.
      expect(
        parseBalance(
          'مانده: ۳۴٬۰۰۳٬۹۷۰٬۵۴۱ ریال\nمعادل ۳٬۴۰۰٬۳۹۷٬۰۵۴ تومان',
        ),
        3400397054,
      );
    });

    test('balance in Rial with a Toman fee line is divided by 10', () {
      expect(
        parseBalance('مانده: ۹٬۵۰۰٬۰۰۰ ریال\nکارمزد: ۱٬۰۰۰ تومان'),
        950000,
      );
    });

    test('balance in Toman with a Rial word elsewhere is unchanged', () {
      expect(
        parseBalance('مانده: ۹۵۰٬۰۰۰ تومان\n(مبالغ به ریال محاسبه می‌شود)'),
        950000,
      );
    });

    test('Rial-only and Toman-only balances are unchanged', () {
      expect(parseBalance('مانده: ۹٬۵۰۰٬۰۰۰ ریال'), 950000);
      expect(parseBalance('مانده: ۹۵۰٬۰۰۰ تومان'), 950000);
    });

    test('transaction amount in Rial with a Toman line is divided by 10',
        () {
      final tx = parseTransaction(
        'برداشت ۵۰۰٬۰۰۰ ریال، مانده: ۹٬۵۰۰٬۰۰۰ ریال\nکارمزد: ۱٬۰۰۰ تومان',
      );
      expect(tx?.amount, -50000);
      expect(tx?.isDeposit, isFalse);
    });

    test('transaction amount in Toman with a Rial word elsewhere is unchanged',
        () {
      final tx = parseTransaction(
        'واریز ۲۰۰٬۰۰۰ تومان\nمانده: ۵٬۰۰۰٬۰۰۰ ریال',
      );
      expect(tx?.amount, 200000);
      expect(tx?.isDeposit, isTrue);
    });
  });

  group('mixed-unit SMS applied to the ledger', () {
    test('a mixed-unit balance does not inflate the account 10x',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Mellat',
        bankName: 'Mellat',
        clue: '1234567890',
        openingBalance: 1000000,
        smsDateMillis: 1000,
      );
      final tx = parseTransaction(
        'برداشت ۵۰۰٬۰۰۰ ریال، مانده: ۹٬۵۰۰٬۰۰۰ ریال\nکارمزد: ۱٬۰۰۰ تومان',
      );
      final updated = await store.applyBankSms(
        account: account,
        sender: 'Mellat',
        body:
            'برداشت ۵۰۰٬۰۰۰ ریال، مانده: ۹٬۵۰۰٬۰۰۰ ریال\nکارمزد: ۱٬۰۰۰ تومان',
        smsDateMillis: 2000,
        parsedAmount: tx?.amount,
        statedBalance: parseBalance(
          'مانده: ۹٬۵۰۰٬۰۰۰ ریال\nکارمزد: ۱٬۰۰۰ تومان',
        ),
      );
      // 1,000,000 - 50,000 = 950,000 Toman, matching the stated
      // balance of 9,500,000 Rial = 950,000 Toman: no 10x adjustment.
      expect(updated.balanceToman, 950000);
      final docs = await store.documentsForAccount(account.id);
      expect(docs.where((d) => d.kind == 'adjustment'), isEmpty);
    });
  });
}
