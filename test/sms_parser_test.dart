import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/sms/sms_parser.dart';

void main() {
  group('toLatinDigits', () {
    test('converts Persian digits to Latin digits', () {
      expect(toLatinDigits('۰۱۲۳۴۵۶۷۸۹'), '0123456789');
    });

    test('converts Arabic digits to Latin digits', () {
      expect(toLatinDigits('٠١٢٣٤٥٦٧٨٩'), '0123456789');
    });

    test('leaves other characters alone', () {
      expect(toLatinDigits('a۱b٢c'), 'a1b2c');
    });
  });

  group('parseBalance', () {
    test('finds balance after مانده with Persian digits and separators', () {
      expect(parseBalance('مانده: ۱٬۲۳۴٬۵۶۷ تومان'), 1234567);
    });

    test('finds balance after موجودی with Latin digits and converts Rial', () {
      // The message states the balance in Rial: the ledger stores Toman,
      // so 5,000,000 Rial becomes 500,000 Toman (no 10x inflation).
      expect(parseBalance('موجودی حساب 5000000 ریال'), 500000);
    });

    test('handles Arabic digits and separators', () {
      expect(parseBalance('موجودی: ١٬٠٠٠٬٠٠٠ تومان'), 1000000);
    });

    test('handles commas and spaces as separators', () {
      expect(parseBalance('مانده: 1,234,567 تومان'), 1234567);
      expect(parseBalance('مانده 1234567 تومان'), 1234567);
    });

    test('takes the last balance when several appear', () {
      expect(
        parseBalance('مانده قبلی: ۱۰۰۰ تومان، مانده: ۲۰۰۰ تومان'),
        2000,
      );
    });

    test('returns null when no balance keyword is present', () {
      expect(parseBalance('سلام، روز خوبی داشته باشید'), isNull);
    });

    test('ignores موجودیت in a Blu campaign message (R-104)', () {
      // "روی موجودیت ۲ بار حساب کن" is a promo: موجودیت is not the
      // balance word موجودی, and the ۲ after it is a count, not money.
      // Before the fix this parsed as a stated balance of 2 Toman.
      const campaign =
          'بلو\nروی موجودیت ۲ بار حساب کن\nهر دقیقه موجودی یک نفر در بلو، دو برابر می‌شود.\nبا افزایش موجودی، می‌توانید مبلغ جایزه خود را بالاتر ببرید.\nhttps://campaign.blubank.com/2x';
      expect(parseBalance(campaign), isNull);
    });

    test('ignores a bare single-digit count after موجودی (R-104)', () {
      expect(parseBalance('موجودی شما ۲ برابر شد'), isNull);
    });

    test('keeps a small balance when its unit is stated (R-104)', () {
      expect(parseBalance('موجودی: ۵۰۰ تومان'), 500);
    });
  });

  group('parseTransaction', () {
    test('withdrawal after برداشت is negative', () {
      final tx = parseTransaction('برداشت ۱۰۰٬۰۰۰ تومان از حساب شما');
      expect(tx, isNotNull);
      expect(tx!.amount, -100000);
      expect(tx.isDeposit, isFalse);
    });

    test('deposit after واریز is positive', () {
      final tx = parseTransaction('واریز ۲۵۰٬۰۰۰ تومان به حساب شما');
      expect(tx, isNotNull);
      expect(tx!.amount, 250000);
      expect(tx.isDeposit, isTrue);
    });

    test('amount after مبلغ defaults to positive', () {
      final tx = parseTransaction('مبلغ تراکنش: ۵۰٬۰۰۰ تومان');
      expect(tx, isNotNull);
      expect(tx!.amount, 50000);
      expect(tx.isDeposit, isTrue);
    });

    test('amount before برداشت is a withdrawal', () {
      final tx = parseTransaction('حساب شما ۱۰۰٬۰۰۰ تومان برداشت شد');
      expect(tx, isNotNull);
      expect(tx!.amount, -100000);
      expect(tx.isDeposit, isFalse);
    });

    test('a card number after برداشت is not mistaken for the amount', () {
      final tx = parseTransaction(
        'برداشت از کارت 6037991123456789 مبلغ ۱۰۰٬۰۰۰ تومان',
      );
      expect(tx, isNotNull);
      expect(tx!.amount, -100000);
    });

    test('returns null when no amount keyword is present', () {
      expect(parseTransaction('سلام، روز خوبی داشته باشید'), isNull);
    });
  });

  group('extractAccountClue', () {
    test('finds a 16-digit card number', () {
      expect(
        extractAccountClue('کارت 6037991123456789'),
        '6037991123456789',
      );
    });

    test('finds a spaced 16-digit card number', () {
      expect(
        extractAccountClue('کارت 6037 9911 2345 6789'),
        '6037991123456789',
      );
    });

    test('finds an account number after شماره حساب', () {
      expect(
        extractAccountClue('شماره حساب: 1234567890'),
        '1234567890',
      );
    });

    test('returns null when no clue is present', () {
      expect(extractAccountClue('سلام، روز خوبی داشته باشید'), isNull);
    });
  });

  group('isOtpOrAd', () {
    test('a one-time code message is OTP', () {
      expect(isOtpOrAd('کد تایید شما: 123456'), isTrue);
      expect(isOtpOrAd('Your OTP is 123456'), isTrue);
    });

    test('an ad or promo message is an ad', () {
      expect(isOtpOrAd('تخفیف ویژه جشنواره! حراج بزرگ'), isTrue);
      expect(isOtpOrAd('فروش ویژه، قرعه‌کشی بزرگ'), isTrue);
    });

    test('a bank transaction message is neither', () {
      expect(
        isOtpOrAd('برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۵۰۰٬۰۰۰ تومان'),
        isFalse,
      );
    });

    test('a code message that also states a balance is not OTP', () {
      expect(isOtpOrAd('کد شما 1234، مانده: 5000 تومان'), isFalse);
    });

    test('a Blu campaign message is an ad and parses nothing (R-104)', () {
      const campaign =
          'بلو\nروی موجودیت ۲ بار حساب کن\nهر دقیقه موجودی یک نفر در بلو، دو برابر می‌شود.\nبا افزایش موجودی، می‌توانید مبلغ جایزه خود را بالاتر ببرید.\nhttps://campaign.blubank.com/2x';
      expect(isOtpOrAd(campaign), isTrue);
      expect(parseTransaction(campaign), isNull);
      expect(parseBalance(campaign), isNull);
    });
  });
}
