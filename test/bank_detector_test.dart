import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/sms/bank_detector.dart';
import 'package:locket/features/sms/sms_models.dart';

void main() {
  group('detectBank', () {
    test('detects a bank from the sender name', () {
      final bank = detectBank(
        'Mellat',
        'برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۵۰۰٬۰۰۰ تومان',
      );
      expect(bank, isNotNull);
      expect(bank!.englishName, 'Mellat');
    });

    test('detects a bank from a Latin sender with Persian body', () {
      final bank = detectBank(
        'BankMelli',
        'واریز ۲۰۰٬۰۰۰ تومان، موجودی: ۱٬۰۰۰٬۰۰۰ تومان',
      );
      expect(bank, isNotNull);
      expect(bank!.englishName, 'Melli');
    });

    test('detects a bank from بانک plus a bank name in the body', () {
      final bank = detectBank(
        '+989121234567',
        'بانک ملت: برداشت ۵۰٬۰۰۰ تومان، مانده: ۳۰۰٬۰۰۰ تومان',
      );
      expect(bank, isNotNull);
      expect(bank!.englishName, 'Mellat');
    });

    test('rejects a non-bank sender', () {
      expect(
        detectBank(
          'Friend',
          'برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۵۰۰٬۰۰۰ تومان',
        ),
        isNull,
      );
    });

    test('rejects a bank sender whose message has no transaction keyword',
        () {
      expect(detectBank('Mellat', 'کد تایید شما: 123456'), isNull);
    });
  });

  group('buildCandidates', () {
    test('groups messages by sender and counts them', () {
      final candidates = buildCandidates([
        SmsRecord(
          sender: 'Mellat',
          body: 'واریز ۲۰۰٬۰۰۰ تومان، موجودی: ۱٬۰۰۰٬۰۰۰ تومان',
          dateMillis: 2000,
        ),
        SmsRecord(
          sender: 'Mellat',
          body: 'برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۸۰۰٬۰۰۰ تومان',
          dateMillis: 1000,
        ),
      ]);
      expect(candidates.length, 1);
      expect(candidates.first.bankName, 'Mellat');
      expect(candidates.first.messageCount, 2);
      expect(candidates.first.sampleDateMillis, 2000);
      expect(
        candidates.first.sampleBody,
        contains('واریز'),
      );
    });

    test('an OTP/ad-only sender is not a candidate', () {
      final candidates = buildCandidates([
        SmsRecord(
          sender: 'Mellat',
          body: 'کد تایید شما: 123456',
          dateMillis: 2000,
        ),
        SmsRecord(
          sender: 'Promo',
          body: 'تخفیف ویژه جشنواره! حراج بزرگ',
          dateMillis: 1000,
        ),
      ]);
      expect(candidates, isEmpty);
    });

    test('a non-bank sender is not a candidate', () {
      final candidates = buildCandidates([
        SmsRecord(
          sender: 'Friend',
          body: 'برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۵۰۰٬۰۰۰ تومان',
          dateMillis: 1000,
        ),
      ]);
      expect(candidates, isEmpty);
    });
  });
}
