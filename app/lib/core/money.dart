/// Money display rules (R-029, R-031, R-045): exact values are stored in
/// Rial; the UI shows integer Toman only, dropping the final Rial digit.
int rialToToman(int rial) => rial >= 0 ? rial ~/ 10 : -((-rial) ~/ 10);

const _persianDigits = ['۰', '۱', '۲', '۳', '۴', '۵', '۶', '۷', '۸', '۹'];

String toPersianDigits(String input) => input.replaceAllMapped(
  RegExp(r'[0-9]'),
  (m) => _persianDigits[int.parse(m.group(0)!)],
);

/// Formats a Rial amount as grouped integer Toman with Persian digits,
/// for example 501500000 Rial -> ۵۰٬۱۵۰٬۰۰۰
String formatToman(int rial) {
  final toman = rialToToman(rial);
  final sign = toman < 0 ? '-' : '';
  final digits = toman.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('٬');
    buffer.write(digits[i]);
  }
  return '$sign${toPersianDigits(buffer.toString())}';
}
