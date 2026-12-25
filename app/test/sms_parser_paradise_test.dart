// R-085: edge cases learned from studying Paradise-flutter
// (github.com/rasoolkhcrm/Paradise-flutter, MIT license), whose
// parser descends from an older Locket SMS engine and was then
// heavily audited. Ideas/formats reimplemented in Locket's own
// parser; every value below is invented synthetic data.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/accounting/sms_parser.dart';

void main() {
  group('bank detection (R-085)', () {
    test('counterparty bank does not steal a transfer SMS', () {
      final r = parseBankSms(
        'بانک تجارت\n'
        'انتقال وجه از حساب شما کسر شد و به حساب مقصد در بانک ملی واریز شد\n'
        'مبلغ 1,500,000 ریال\n'
        'مانده 4,500,000 ریال',
      );
      expect(r.bank, BankId.tejarat);
      expect(r.direction, TxDirection.debit);
      expect(r.amountRial, 1500000);
    });

    test('Mellat bare glued format, no sender, no bank name', () {
      final r = parseBankSms(
        'حساب1111222233\n'
        'برداشت2,500,000\n'
        'مانده7,500,000\n'
        '05/10/03-14:32',
      );
      expect(r.bank, BankId.mellat);
      expect(r.direction, TxDirection.debit);
      expect(r.amountRial, 2500000);
      expect(r.balanceRial, 7500000);
      expect(r.accountTail, '2233');
    });

    test('Ansar and Ghavamin legacy brands map to Sepah', () {
      expect(
        parseBankSms('بانک انصار\nواریز 1,000,000\nمانده 2,000,000').bank,
        BankId.sepah,
      );
      expect(identifyBank(sender: 'GhavaminBank'), BankId.sepah);
    });
  });

  group('amount and balance guards (R-085)', () {
    test('fee-only SMS is a debit movement, not invisible', () {
      final r = parseBankSms(
        'بانک ملت\nکارمزد مبلغ 10,000 تومان کسر شد\nمانده 990,000 تومان',
      );
      expect(r.kind, SmsKind.transaction);
      expect(r.direction, TxDirection.debit);
      expect(r.amountRial, 100000);
    });

    test('campaign word موجودیت is not a balance; bare count no amount', () {
      final r = parseBankSms(
        'بلو\nروی موجودیت 2 بار حساب کن و مبلغ جایزه را دو برابر کن '
        'campaign.example.com/2x',
        sender: 'blu',
      );
      expect(r.kind, isNot(SmsKind.transaction));
      expect(r.balanceRial, isNull);
    });

    test('card number after موجودی کارت is not the balance', () {
      final r = parseBankSms(
        'بانک ملی\nخرید 500,000 ریال\n'
        'موجودی کارت 6037991234567890 مبلغ 9,500,000 ریال',
      );
      expect(r.balanceRial, 9500000);
    });

    test('last stated balance wins', () {
      final r = parseBankSms(
        'بانک سپه\nواریز 1,000,000\nمانده 2,000,000\nموجودی نهایی: 2,500,000 ریال',
      );
      expect(r.balanceRial, 2500000);
    });

    test('trailing minus balance is an overdraft', () {
      final r = parseBankSms(
        'بانک رفاه\nبرداشت 600,000 تومان\nمانده 500,000- تومان',
      );
      expect(r.balanceRial, -5000000);
    });

    test('space-grouped thousands and decimal Toman convert exactly', () {
      final r = parseBankSms(
        'بانک سامان\nواریز 1 234 567 ریال\nمانده 2 000 000 ریال',
      );
      expect(r.amountRial, 1234567);
      expect(r.balanceRial, 2000000);
      final decimal = parseBankSms(
        'بانک سامان\nخرید 100.5 تومان\nمانده 900 تومان',
      );
      expect(decimal.amountRial, 1005);
    });

    test('account number before movement word is not the amount', () {
      final r = parseBankSms(
        'بانک تجارت\nبرداشت از حساب 1234567890 مبلغ 250,000 ریال\n'
        'مانده 750,000 ریال',
      );
      expect(r.amountRial, 250000);
      expect(r.accountTail, '7890');
    });

    test('mixed units: Toman fee does not flip bare Rial balance', () {
      final r = parseBankSms(
        'بانک ملت\nبرداشت 1,000,000\nکارمزد 500 تومان\nمانده 20,000,000',
      );
      expect(r.amountRial, 1000000);
      expect(r.balanceRial, 20000000);
      expect(r.feeRial, 5000);
    });
  });

  group('direction and OTP (R-085)', () {
    test('both sides named: own-account side decides', () {
      final r = parseBankSms(
        'بانک تجارت\nاز حساب شما کسر شد و به حساب مقصد واریز شد '
        'مبلغ 3,000,000 ریال\nمانده 7,000,000 ریال',
      );
      expect(r.direction, TxDirection.debit);
      final credit = parseBankSms(
        'بانک تجارت\nانتقال به حساب شما انجام و مبلغ 3,000,000 ریال '
        'به حساب شما واریز شد\nمانده 7,000,000 ریال',
      );
      expect(credit.direction, TxDirection.credit);
    });

    test('افزوده شد is a credit', () {
      final r = parseBankSms(
        'بانک شهر\nمبلغ 2,000,000 ریال به حساب شما افزوده شد\n'
        'مانده 5,000,000 ریال',
      );
      expect(r.direction, TxDirection.credit);
    });

    test('glued and colon OTP forms never expose the code', () {
      for (final body in [
        'بانک ملی\nرمز123456\nخرید از فروشگاه نمونه مبلغ 250,000 ریال',
        'بانک ملی\nرمز: 654321\nمبلغ 250,000 ریال',
        'کد تایید شما 112233 است',
      ]) {
        final r = parseBankSms(body);
        expect(r.kind, SmsKind.otp, reason: body);
        expect(r.toString(), isNot(contains('123456')));
        expect(r.toString(), isNot(contains('654321')));
        expect(r.toString(), isNot(contains('112233')));
      }
    });

    test('رمز کارت with no digits is not an OTP', () {
      final r = parseBankSms(
        'بانک ملی\nرمز کارت خود را به کسی ندهید\nواریز 1,000,000\nمانده 2,000,000',
      );
      expect(r.kind, SmsKind.transaction);
    });
  });
}
