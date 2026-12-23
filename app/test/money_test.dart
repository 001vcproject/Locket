import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/money.dart';

void main() {
  group('rialToToman truncation (R-031)', () {
    test('drops the final Rial digit', () {
      expect(rialToToman(1234), 123);
      expect(rialToToman(1239), 123);
      expect(rialToToman(9), 0);
      expect(rialToToman(0), 0);
    });
    test('negative amounts truncate toward zero', () {
      expect(rialToToman(-1234), -123);
    });
  });

  group('formatToman', () {
    test('groups thousands with Persian digits', () {
      // Sign and digits sit in an LTR isolate (design system 9.3).
      expect(formatToman(501500000), '\u2066۵۰٬۱۵۰٬۰۰۰\u2069');
      expect(formatToman(1234), '\u2066۱۲۳\u2069');
      expect(formatToman(-12340), '\u2066\u2212۱٬۲۳۴\u2069');
      expect(formatToman(185000000, showPlus: true), '\u2066+۱۸٬۵۰۰٬۰۰۰\u2069');
    });
  });
}
