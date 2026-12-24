import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/sms_parser.dart';

/// Step 5.1 spike tests (R-049). Every value below is synthetic,
/// invented for these tests from the sanitized templates in
/// docs/specs/accounting.prd.md Appendix A. No real account
/// numbers, amounts, or codes appear here.
void main() {
  group('sanitized templates (Appendix A)', () {
    test('A.1 Blu deposit, Persian digits and dot separators', () {
      final result = parseBankSms(
        'بلوبانک\n'
        'واریز به حساب\n'
        'مبلغ ۲٬۵۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
        'موجودی: ۱۲٬۵۰۰٬۰۰۰ ریال\n'
        '۱۴.۳۲\n'
        '۱۴۰۵.۱۰.۰۳',
        sender: 'BluBank',
      );
      expect(result.kind, SmsKind.transaction);
      expect(result.bank, BankId.blu);
      expect(result.direction, TxDirection.credit);
      expect(result.amountRial, 2500000);
      expect(result.signedAmountRial, 2500000);
      expect(result.balanceRial, 12500000);
      expect(result.accountTail, isNull);
      expect(result.occurredAt?.year, 1405);
      expect(result.occurredAt?.month, 10);
      expect(result.occurredAt?.day, 3);
      expect(result.occurredAt?.hour, 14);
      expect(result.occurredAt?.minute, 32);
      expect(result.confidence, ParseConfidence.high);
    });

    test('A.1 Blu withdrawal', () {
      final result = parseBankSms(
        'بلوبانک\n'
        'برداشت از حساب\n'
        'مبلغ 1,000,000 ریال از حساب شما برداشت شد\n'
        'موجودی: 11,500,000 ریال\n'
        '09:05\n'
        '1405/10/04',
        sender: 'BluBank',
      );
      expect(result.direction, TxDirection.debit);
      expect(result.signedAmountRial, -1000000);
      expect(result.balanceRial, 11500000);
      expect(result.typeHint, TxTypeHint.withdrawal);
    });

    test('A.1 Blu promotion with numbers and link is not a transaction', () {
      final result = parseBankSms(
        'بلوبانک\n'
        'جشنواره تابستانه! با خرید 5,000,000 ریالی شانس برنده شدن دارید\n'
        'https://example.invalid/promo',
        sender: 'BluBank',
      );
      expect(result.kind, SmsKind.nonTransaction);
      expect(result.amountRial, isNull);
    });

    test('A.1 Blu login notice is not a transaction', () {
      final result = parseBankSms(
        'بلوبانک\nورود شما به اپلیکیشن ثبت شد',
        sender: 'BluBank',
      );
      expect(result.kind, SmsKind.nonTransaction);
    });

    test('A.1 OTP: merchant and amount kept, code discarded (R-030)', () {
      final result = parseBankSms(
        'بلوبانک\n'
        'رمز پویا\n'
        'خرید از فروشگاه نمونه\n'
        'مبلغ: 750,000 ریال\n'
        'کد: 123456',
        sender: 'BluBank',
      );
      expect(result.kind, SmsKind.otp);
      expect(result.merchant, 'فروشگاه نمونه');
      expect(result.amountRial, 750000);
      expect(result.toString(), isNot(contains('123456')));
    });

    test('A.2 Melli signed withdrawal, Arabic letter variants', () {
      final result = parseBankSms(
        'بانك ملي ايران\n'
        'برداشت: -2,000,000\n'
        'حساب: ****4321\n'
        'مانده: 8,000,000\n'
        '1003-14:32',
      );
      expect(result.bank, BankId.melli);
      expect(result.direction, TxDirection.debit);
      expect(result.amountRial, 2000000);
      expect(result.balanceRial, 8000000);
      expect(result.accountTail, '4321');
      expect(result.occurredAt?.year, isNull);
      expect(result.occurredAt?.month, 10);
      expect(result.occurredAt?.day, 3);
      expect(result.occurredAt?.hour, 14);
    });

    test('A.2 Melli dividend credit seeds dividend hint', () {
      final result = parseBankSms(
        'بانک ملی ایران\n'
        'سود سهام عدالت: +3,500,000\n'
        'حساب: ****4321\n'
        'مانده: 11,500,000\n'
        '1005-08:00',
      );
      expect(result.direction, TxDirection.credit);
      expect(result.amountRial, 3500000);
      expect(result.typeHint, TxTypeHint.dividend);
    });

    test('A.2 Melli transfer hint', () {
      final result = parseBankSms(
        'بانک ملی ایران\n'
        'انتقال: -1,010,000\n'
        'حساب: ****4321\n'
        'مانده: 10,490,000\n'
        '1005-09:15',
      );
      expect(result.direction, TxDirection.debit);
      expect(result.typeHint, TxTypeHint.transfer);
    });

    test('A.3 Tejarat labeled withdrawal with channel, tail only kept', () {
      final result = parseBankSms(
        'بانک تجارت\n'
        'حساب: 1234567890\n'
        'برداشت: 4,000,000 ریال\n'
        'از طریق: پایانه فروش\n'
        'موجودی: 6,000,000 ریال\n'
        '1405/10/03\n'
        '14:32',
      );
      expect(result.bank, BankId.tejarat);
      expect(result.direction, TxDirection.debit);
      expect(result.amountRial, 4000000);
      expect(result.balanceRial, 6000000);
      expect(result.accountTail, '7890');
      expect(result.toString(), isNot(contains('1234567890')));
      expect(result.channel, 'پایانه فروش');
      expect(result.typeHint, TxTypeHint.purchase);
      expect(result.occurredAt?.year, 1405);
    });

    test('A.3 Tejarat Shetab deposit', () {
      final result = parseBankSms(
        'بانک تجارت\n'
        'حساب: 1234567890\n'
        'واریز: 9,000,000 ریال\n'
        'از طریق: شتاب\n'
        'موجودی: 15,000,000 ریال\n'
        '1405/10/06\n'
        '11:20',
      );
      expect(result.direction, TxDirection.credit);
      expect(result.typeHint, TxTypeHint.transfer);
    });

    test('A.4 Sepah POS purchase, year-less stamp', () {
      final result = parseBankSms(
        'بانک سپه\n'
        'خرید پایانه فروش: 1,200,000\n'
        'حساب: 9876543210\n'
        'موجودی: 3,800,000\n'
        '10/03-14:32',
        sender: 'SEPAH',
      );
      expect(result.bank, BankId.sepah);
      expect(result.direction, TxDirection.debit);
      expect(result.amountRial, 1200000);
      expect(result.accountTail, '3210');
      expect(result.typeHint, TxTypeHint.purchase);
      expect(result.occurredAt?.year, isNull);
      expect(result.occurredAt?.month, 10);
    });

    test('A.4 Sepah internet purchase hint', () {
      final result = parseBankSms(
        'بانک سپه\n'
        'خرید اینترنتی: 600,000\n'
        'حساب: 9876543210\n'
        'موجودی: 3,200,000\n'
        '10/03-15:01',
      );
      expect(result.typeHint, TxTypeHint.internetPurchase);
      expect(result.direction, TxDirection.debit);
    });

    test('A.5 Refah salary credit with description line', () {
      final result = parseBankSms(
        'بانك رفاه\n'
        'حساب 5555444433\n'
        'واریز +50,000,000\n'
        'حقوق آذر ماه\n'
        'مانده 62,000,000\n'
        '10/03-07:30',
      );
      expect(result.bank, BankId.refah);
      expect(result.direction, TxDirection.credit);
      expect(result.amountRial, 50000000);
      expect(result.balanceRial, 62000000);
      expect(result.accountTail, '4433');
      expect(result.description, 'حقوق آذر ماه');
      expect(result.typeHint, TxTypeHint.salary);
    });

    test('A.5 Refah pension, one-digit year stamp', () {
      final result = parseBankSms(
        'بانک رفاه\n'
        'حساب 5555444433\n'
        'واریز +20,000,000\n'
        'مستمری بازنشستگی\n'
        'مانده 82,000,000\n'
        '5/10/03-07:31',
      );
      expect(result.typeHint, TxTypeHint.pension);
      expect(result.occurredAt?.year, 1405);
      expect(result.occurredAt?.month, 10);
    });

    test('A.6 Mellat compact, no brand, sender identifies bank', () {
      final result = parseBankSms(
        'حساب 1111222233\n'
        'برداشت 2,500,000\n'
        'مانده 7,500,000\n'
        '05/10/03-14:32',
        sender: 'BankMellat',
      );
      expect(result.bank, BankId.mellat);
      expect(result.direction, TxDirection.debit);
      expect(result.amountRial, 2500000);
      expect(result.balanceRial, 7500000);
      expect(result.accountTail, '2233');
      expect(result.occurredAt?.year, 1405);
    });

    test('A.6 Mellat structure inferred when sender unknown', () {
      final result = parseBankSms(
        'حساب 1111222233\n'
        'برداشت 2,500,000\n'
        'مانده 7,500,000\n'
        '05/10/03-14:32',
      );
      expect(result.bank, BankId.mellat);
      expect(result.issues, contains('bank inferred from compact structure'));
    });

    test('A.6 Dima sender maps to Mellat', () {
      expect(identifyBank(sender: 'Dima'), BankId.mellat);
      final welcome = parseBankSms(
        'به دیما خوش آمدید\n1405/10/03',
        sender: 'Dima',
      );
      expect(welcome.kind, SmsKind.nonTransaction);
      expect(welcome.bank, BankId.mellat);
    });
  });

  group('normalization and units', () {
    test('Arabic-Indic digits and تومان unit convert to Rial', () {
      final result = parseBankSms(
        'بانک تجارت\n'
        'برداشت: ٤٠٠٬٠٠٠ تومان\n'
        'موجودی: ٦٠٠٬٠٠٠ تومان\n'
        '1405/10/03\n'
        '14:32',
      );
      expect(result.amountRial, 4000000);
      expect(result.balanceRial, 6000000);
    });

    test('separate fee line is extracted, not taken as amount', () {
      final result = parseBankSms(
        'بانک تجارت\n'
        'حساب: 1234567890\n'
        'برداشت: 1,000,000 ریال\n'
        'کارمزد: 10,000 ریال\n'
        'موجودی: 4,990,000 ریال\n'
        '1405/10/03\n'
        '14:32',
      );
      expect(result.amountRial, 1000000);
      expect(result.feeRial, 10000);
    });

    test('normalizeSmsText maps digits and letters', () {
      expect(normalizeSmsText('بانك ملي ۱۲۳ ٤٥٦'), 'بانک ملی 123 456');
    });
  });

  group('sender identification', () {
    test('sender wins over body brand', () {
      expect(identifyBank(sender: 'RefahBank', body: 'بانک سپه'), BankId.refah);
    });

    test('unknown sender and no brand stays unknown', () {
      expect(identifyBank(sender: '09120000000', body: 'سلام'), BankId.unknown);
    });
  });

  group('failures are structured, never thrown', () {
    final cases = <String, String>{
      '': 'empty message',
      'سلام، چطوری؟': 'no transaction amount found',
      'موجودی: 5,000,000 ریال': 'no transaction amount found',
      'مبلغ 1,000,000 ریال': 'amount without direction',
      'برداشت انجام شد': 'no transaction amount found',
    };
    cases.forEach((body, reason) {
      test('unparsed: "$body" -> $reason', () {
        final result = parseBankSms(body);
        expect(result.kind, SmsKind.unparsed);
        expect(result.issues, contains(reason));
      });
    });

    test('generic fallback: unknown bank, labeled movement parses low', () {
      final result = parseBankSms(
        'واریز: 1,000,000 ریال\n'
        'مانده: 2,000,000 ریال\n'
        '1405/10/03 10:00',
      );
      expect(result.kind, SmsKind.transaction);
      expect(result.bank, BankId.unknown);
      expect(result.confidence, ParseConfidence.low);
      expect(result.direction, TxDirection.credit);
    });

    test('missing balance is flagged, still a transaction', () {
      final result = parseBankSms(
        'بانک سپه\nخرید پایانه فروش: 500,000\n10/03-14:32',
      );
      expect(result.kind, SmsKind.transaction);
      expect(result.balanceRial, isNull);
      expect(result.issues, contains('no balance in message'));
      expect(result.confidence, ParseConfidence.medium);
    });

    test('invalid stamp is ignored, not fatal', () {
      final result = parseBankSms(
        'بانک سپه\n'
        'خرید پایانه فروش: 500,000\n'
        'موجودی: 1,000,000\n'
        '13/40-25:99',
      );
      expect(result.kind, SmsKind.transaction);
      expect(result.occurredAt, isNull);
    });
  });
}
