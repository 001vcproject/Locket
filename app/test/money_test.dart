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
      expect(formatToman(501500000), '۵۰٬۱۵۰٬۰۰۰');
      expect(formatToman(1234), '۱۲۳');
      expect(formatToman(-12340), '-۱٬۲۳۴');
    });
  });
}
