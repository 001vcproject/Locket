import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/sms/bank_detector.dart';
import 'package:locket/features/sms/sms_models.dart';
import 'package:locket/features/sms/sms_parser.dart';

import 'memory_backend.dart';

// Tests for R-062: SMS detection improved from the owner's sample
// messages. Every sample below is SYNTHETIC: invented account numbers,
// amounts and balances in the same format as the real messages, never
// the owner's real data. The real screenshots stay out of the repo.

void main() {
  group('Refah purchases (R-062)', () {
    // Sender is the Rightel gateway name, not the bank: detection
    // comes from "بانک رفاه" in the body.
    const body =
        'بانک رفاه\nحساب 123456789\nخرید -150,000\nمانده 2,000,000\n08/25-12:19';

    test('detects Refah from the body when the sender is the gateway',
        () {
      final bank = detectBank('RighTel', body);
      expect(bank, isNotNull);
      expect(bank!.englishName, 'Refah');
    });

    test('خرید parses as a withdrawal, not a missed message', () {
      final tx = parseTransaction(body);
      expect(tx, isNotNull);
      expect(tx!.amount, -150000);
      expect(tx.isDeposit, isFalse);
    });

    test('balance and account clue parse from the same message', () {
      expect(parseBalance(body), 2000000);
      expect(extractAccountClue(body), '123456789');
    });

    test('a Refah deposit still parses (regression)', () {
      const deposit =
          'بانک رفاه\nحساب 123456789\nواریز +1,000,000\nمانده 3,000,000\n5/09/01-20:07';
      expect(detectBank('RighTel', deposit)!.englishName, 'Refah');
      final tx = parseTransaction(deposit);
      expect(tx!.amount, 1000000);
      expect(tx.isDeposit, isTrue);
      expect(parseBalance(deposit), 3000000);
    });

    test('the account number before خرید is never the amount', () {
      // The clue (123456789) sits one line above خرید; a nearest-
      // number search could grab it instead of the purchase amount.
      const tricky =
          'بانک رفاه\nحساب 123456789\nخرید پایانه فروش: -240,000\nمانده 1,760,000';
      expect(parseTransaction(tricky)!.amount, -240000);
    });
  });

  group('Sepah purchases (R-062)', () {
    const pos =
        'بانک سپه\nخرید پایانه فروش: 25,000,000\nحساب: 1001614224000\nمانده: 1,500,000,000\n8/26-18:46';

    test('detects Sepah and parses a point-of-sale purchase', () {
      final bank = detectBank('+989121234567', pos);
      expect(bank, isNotNull);
      expect(bank!.englishName, 'Sepah');
      final tx = parseTransaction(pos);
      expect(tx!.amount, -25000000);
      expect(tx.isDeposit, isFalse);
      expect(parseBalance(pos), 1500000000);
      expect(extractAccountClue(pos), '1001614224000');
    });

    test('parses an internet purchase', () {
      const online =
          'بانک سپه\nخرید اینترنتی: 750,000\nحساب: 1001614224000\nمانده: 1,499,250,000\n8/26-20:10';
      final tx = parseTransaction(online);
      expect(tx!.amount, -750000);
      expect(parseBalance(online), 1499250000);
    });
  });

  group('Tejarat Rial messages (regression)', () {
    const withdrawal =
        '*بانک تجارت*\nحساب: 0251325339000\nبرداشت: 2,000,000 ریال\nاز طریق: پایانه فروش\nمانده: 8,000,000 ریال\n1405/07/07\n19:27';

    test('detects Tejarat and converts Rial to Toman', () {
      final bank = detectBank('Tejarat', withdrawal);
      expect(bank, isNotNull);
      expect(bank!.englishName, 'Tejarat');
      final tx = parseTransaction(withdrawal);
      expect(tx!.amount, -200000);
      expect(tx.isDeposit, isFalse);
      expect(parseBalance(withdrawal), 800000);
      expect(extractAccountClue(withdrawal), '0251325339000');
    });

    test('a Tejarat deposit converts the same way', () {
      const deposit =
          '*بانک تجارت*\nحساب: 0251325339000\nواریز: 10,000,000 ریال\nاز طریق: همراه بانک\nمانده: 18,000,000 ریال\n1405/07/07\n19:27';
      final tx = parseTransaction(deposit);
      expect(tx!.amount, 1000000);
      expect(tx.isDeposit, isTrue);
      expect(parseBalance(deposit), 1800000);
    });
  });

  group('Blu (R-062)', () {
    const withdrawal =
        'بلو\nبرداشت پول\nمیلاد عزیز، 1,500,000 ریال از حساب شما پرید.\nموجودی: 20,000,000 ریال\n۱۸:۳۴\n۱۴۰۵.۰۸.۲۶';
    const deposit =
        'بلو\nواریز پول\nمیلاد عزیز، 3,000,000 ریال به حساب شما نشست.\nموجودی: 23,000,000 ریال\n۲۳:۴۶\n۱۴۰۵.۰۸.۲۴';
    const referral =
        'بلو\nاز دوست رسید\nمیلاد عزیز، 3,000,000 ریال بابت معرفی بلو به سارا احمدی در حساب نشست\nموجودی: 26,000,000 ریال\n۰۴:۱۶\n۱۴۰۵.۰۸.۲۵';
    const otp =
        'بلو\nبفرمایید رمز پویا\nخرید\nشرکت ارتباطات مبین نت\nمبلغ: 1,500,000 ریال\nرمز: 123456\n02:29';
    const ad =
        'بلو\nگل در دقیقه ۹۰\nمیلاد عزیز، فقط ۳ روز تا پایان مسابقه سوپرلیگ مانده است. با دعوت دوستان به بلو یا بلومجونیور به جز دریافت ۳۰۰ هزار تومان برای هر دعوت برنده کارت آل‌بالویی شوید.\nhttps://campaign.blubank.com/super-league';
    const welcome = 'بلو\nمیلاد عزیز خوش آمدید.\n21:41:48\n1405.08.28';

    test('detects Blu from the sender', () {
      expect(detectBank('Blu', withdrawal)!.englishName, 'Blu');
      expect(detectBank('blubank', withdrawal)!.englishName, 'Blu');
    });

    test('detects Blu from the first-line header with an unknown sender',
        () {
      expect(detectBank('3000123456', withdrawal)!.englishName, 'Blu');
    });

    test('برداشت پول parses as a Rial withdrawal with a موجودی balance',
        () {
      final tx = parseTransaction(withdrawal);
      expect(tx!.amount, -150000);
      expect(tx.isDeposit, isFalse);
      expect(parseBalance(withdrawal), 2000000);
    });

    test('Blu messages carry no account clue', () {
      expect(extractAccountClue(withdrawal), isNull);
      expect(extractAccountClue(deposit), isNull);
    });

    test('واریز پول parses as a Rial deposit', () {
      final tx = parseTransaction(deposit);
      expect(tx!.amount, 300000);
      expect(tx.isDeposit, isTrue);
      expect(parseBalance(deposit), 2300000);
    });

    test('a referral reward that only says نشست parses as a deposit',
        () {
      final tx = parseTransaction(referral);
      expect(tx, isNotNull);
      expect(tx!.amount, 300000);
      expect(tx.isDeposit, isTrue);
      expect(parseBalance(referral), 2600000);
    });

    test('a dynamic-password message is OTP even though it quotes an amount',
        () {
      expect(isOtpOrAd(otp), isTrue);
      expect(parseTransaction(otp), isNull);
      expect(parseBalance(otp), isNull);
    });

    test('the promo message is an ad and parses nothing', () {
      // "مانده است" means "remains" here, not a balance: the promo
      // word plus no parseable transaction or balance marks it an ad.
      expect(isOtpOrAd(ad), isTrue);
      expect(parseTransaction(ad), isNull);
      expect(parseBalance(ad), isNull);
    });

    test('a welcome message detects no bank and parses nothing', () {
      expect(detectBank('Blu', welcome), isNull);
      expect(parseTransaction(welcome), isNull);
      expect(parseBalance(welcome), isNull);
    });

    test('the owner-reported withdrawal parses its real balance (R-104)',
        () {
      // The exact SMS from the owner's screenshot: 990,000 Rial out,
      // balance 21,775,398 Rial, i.e. 2,177,539 Toman — not 2 Toman.
      const reported =
          'بلو\nبرداشت پول\nمیلاد عزیز، 990,000 ریال از حساب شما پرید.\nموجودی: 21,775,398 ریال\n23:09\n1405.09.11';
      final tx = parseTransaction(reported);
      expect(tx!.amount, -99000);
      expect(tx.isDeposit, isFalse);
      expect(parseBalance(reported), 2177539);
    });

    test('the Blu 2x campaign SMS parses nothing (R-104)', () {
      const campaign =
          'بلو\nروی موجودیت ۲ بار حساب کن\nهر دقیقه موجودی یک نفر در بلو، دو برابر می‌شود.\nبا افزایش موجودی، می‌توانید مبلغ جایزه خود را بالاتر ببرید.\nhttps://campaign.blubank.com/2x';
      expect(isOtpOrAd(campaign), isTrue);
      expect(parseTransaction(campaign), isNull);
      expect(parseBalance(campaign), isNull);
    });

    test('an OTP-only Blu sender is not a candidate', () {
      final candidates = buildCandidates([
        SmsRecord(sender: 'Blu', body: otp, dateMillis: 1000),
      ]);
      expect(candidates, isEmpty);
    });

    test('a Blu sender with an OTP and a transaction is a candidate', () {
      final candidates = buildCandidates([
        SmsRecord(sender: 'Blu', body: otp, dateMillis: 1000),
        SmsRecord(sender: 'Blu', body: withdrawal, dateMillis: 2000),
      ]);
      expect(candidates.length, 1);
      expect(candidates.first.bankName, 'Blu');
      expect(candidates.first.messageCount, 2);
    });
  });

  group('Mellat old format (R-062)', () {
    // The older Mellat format states no bank name at all: only the
    // sender (Mellat's 300033 short code) identifies the bank.
    const body =
        'حساب 7004073000\nبرداشت 1,000,000\nمانده 100,000,000\n03/05/29-18:31';

    test('detects Mellat from the 300033 short-code sender', () {
      final bank = detectBank('300033', body);
      expect(bank, isNotNull);
      expect(bank!.englishName, 'Mellat');
    });

    test('detects Mellat from the Mellat sender too', () {
      expect(detectBank('Mellat', body)!.englishName, 'Mellat');
    });

    test('parses the withdrawal, balance and clue', () {
      final tx = parseTransaction(body);
      expect(tx!.amount, -1000000);
      expect(tx.isDeposit, isFalse);
      expect(parseBalance(body), 100000000);
      expect(extractAccountClue(body), '7004073000');
    });
  });

  group('Blu ledger routing without an account clue', () {
    test('a clueless Blu SMS routes to the single Blu account', () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Blu',
        bankName: 'Blu',
        clue: null,
        openingBalance: 2000000,
        smsDateMillis: 1000,
      );
      const body =
          'بلو\nبرداشت پول\nمیلاد عزیز، 1,500,000 ریال از حساب شما پرید.\nموجودی: 18,500,000 ریال';
      final routed = await store.findAccountForSms(
        sender: 'Blu',
        body: body,
      );
      expect(routed, isNotNull);
      expect(routed!.id, account.id);
      final updated = await store.applyBankSms(
        account: routed,
        sender: 'Blu',
        body: body,
        smsDateMillis: 2000,
        parsedAmount: parseTransaction(body)!.amount,
        statedBalance: parseBalance(body),
      );
      expect(updated.balanceToman, 1850000);
      expect(await store.accountBalance(account.id), 1850000);
    });

    test('re-applying the same Blu SMS never duplicates the transaction',
        () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Blu',
        bankName: 'Blu',
        clue: null,
        openingBalance: 2000000,
        smsDateMillis: 1000,
      );
      const body =
          'بلو\nواریز پول\nمیلاد عزیز، 3,000,000 ریال به حساب شما نشست.\nموجودی: 23,000,000 ریال';
      Future<void> apply() async {
        await store.applyBankSms(
          account: account,
          sender: 'Blu',
          body: body,
          smsDateMillis: 2000,
          parsedAmount: parseTransaction(body)!.amount,
          statedBalance: parseBalance(body),
        );
      }

      await apply();
      await apply();
      expect(await store.accountBalance(account.id), 2300000);
      expect((await store.loadDocuments()).length, 2);
    });

    test('a Blu OTP message never creates a ledger document', () async {
      final store = LedgerStore(backend: MemoryBackend());
      final account = await store.createAccountFromSender(
        sender: 'Blu',
        bankName: 'Blu',
        clue: null,
        openingBalance: 2000000,
        smsDateMillis: 1000,
      );
      const otpBody =
          'بلو\nبفرمایید رمز پویا\nخرید\nشرکت ارتباطات مبین نت\nمبلغ: 1,500,000 ریال\nرمز: 123456\n02:29';
      // Even a caller that parsed the quoted amount must not get a
      // transaction through: the ledger refuses OTP bodies itself.
      await store.applyBankSms(
        account: account,
        sender: 'Blu',
        body: otpBody,
        smsDateMillis: 3000,
        parsedAmount: 150000,
        statedBalance: null,
      );
      expect(await store.accountBalance(account.id), 2000000);
      expect((await store.loadDocuments()).length, 1);
    });
  });
}
