import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/utils/format.dart';

void main() {
  group('toPersianDigits', () {
    test('converts Latin digits to Persian digits', () {
      expect(toPersianDigits('0123456789'), '۰۱۲۳۴۵۶۷۸۹');
      expect(toPersianDigits('abc123'), 'abc۱۲۳');
    });
  });

  group('formatToman', () {
    test('formats zero', () {
      expect(formatToman(0, 'fa'), '۰ تومان');
    });

    test('formats with thousand separators and Persian digits', () {
      expect(formatToman(1234567, 'fa'), '۱٬۲۳۴٬۵۶۷ تومان');
      expect(formatToman(1000, 'fa'), '۱٬۰۰۰ تومان');
    });

    test('formats negative amounts', () {
      expect(formatToman(-5000, 'fa'), '-۵٬۰۰۰ تومان');
    });
  });

  group('groupCardNumber', () {
    test('groups digits in fours with spaces', () {
      expect(groupCardNumber('1234567812345678'), '1234 5678 1234 5678');
      expect(groupCardNumber('12345'), '1234 5');
    });

    test('strips non-digits first', () {
      expect(groupCardNumber('1234-5678'), '1234 5678');
    });
  });

  group('maskNumber', () {
    test('shows only the last 4 digits', () {
      expect(maskNumber('1234567812345678'), '•••• •••• •••• 5678');
    });

    test('short numbers are returned as-is', () {
      expect(maskNumber('1234'), '1234');
    });
  });

  group('isValidIban', () {
    test('accepts IR followed by exactly 24 digits', () {
      expect(isValidIban('IR123456789012345678901234'), isTrue);
    });

    test('rejects wrong prefix, wrong length and letters', () {
      expect(isValidIban('IR123'), isFalse);
      expect(isValidIban('XX123456789012345678901234'), isFalse);
      expect(isValidIban('IR12345678901234567890123A'), isFalse);
      expect(isValidIban('IR1234567890123456789012345'), isFalse);
      expect(isValidIban(''), isFalse);
    });
  });
}
