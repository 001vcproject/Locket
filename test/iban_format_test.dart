import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/utils/format.dart';

void main() {
  group('groupIban', () {
    test('groups the digits in fours and keeps the IR prefix', () {
      expect(
        groupIban('IR123456789012345678901234'),
        'IR 1234 5678 9012 3456 7890 1234',
      );
    });

    test('falls back to card grouping without an IR prefix', () {
      expect(groupIban('12345678'), '1234 5678');
    });
  });

  group('maskIban', () {
    test('keeps IR, masks the middle, shows the last 4 digits', () {
      expect(
        maskIban('IR123456789012345678901234'),
        'IR •••• •••• •••• •••• •••• 1234',
      );
    });

    test('short values are left alone', () {
      expect(maskIban('IR1234'), 'IR1234');
    });
  });
}
