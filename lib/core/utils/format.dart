// Formatting helpers: Persian digits, Toman amounts, card numbers and IBAN.

const Map<String, String> _latinToPersianDigits = {
  '0': '۰',
  '1': '۱',
  '2': '۲',
  '3': '۳',
  '4': '۴',
  '5': '۵',
  '6': '۶',
  '7': '۷',
  '8': '۸',
  '9': '۹',
};

/// Converts Latin digits in [input] to Persian digits.
String toPersianDigits(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    buffer.write(_latinToPersianDigits[input[i]] ?? input[i]);
  }
  return buffer.toString();
}

String _groupThousands(String digits) {
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write('٬');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Formats [amount] as a full Toman value: no decimals, thousand
/// separators, Persian digits, followed by the word Toman.
String formatToman(int amount) {
  final sign = amount < 0 ? '-' : '';
  final grouped = _groupThousands(amount.abs().toString());
  return '${toPersianDigits('$sign$grouped')} تومان';
}

/// Groups the digits of [input] in fours separated by spaces.
String groupCardNumber(String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && i % 4 == 0) {
      buffer.write(' ');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Shows only the last 4 digits, masking the rest in groups of four,
/// for example "•••• •••• •••• 1234".
String maskNumber(String input) {
  final digits = input.replaceAll(RegExp(r'\D'), '');
  if (digits.length <= 4) {
    return digits;
  }
  final last4 = digits.substring(digits.length - 4);
  final maskedCount = digits.length - 4;
  final fullGroups = maskedCount ~/ 4;
  final remainder = maskedCount % 4;
  final parts = <String>[];
  for (var i = 0; i < fullGroups; i++) {
    parts.add('••••');
  }
  if (remainder > 0) {
    parts.add('•' * remainder);
  }
  parts.add(last4);
  return parts.join(' ');
}

/// Returns true when [iban] is exactly "IR" followed by 24 digits.
bool isValidIban(String iban) {
  return RegExp(r'^IR\d{24}$').hasMatch(iban.trim());
}

/// Groups an IBAN in fours, keeping the "IR" prefix,
/// for example "IR12 3456 7890 1234 5678 9012 3456".
String groupIban(String iban) {
  final trimmed = iban.trim();
  if (!trimmed.startsWith('IR')) {
    return groupCardNumber(trimmed);
  }
  final digits = trimmed.substring(2).replaceAll(RegExp(r'\D'), '');
  final grouped = groupCardNumber(digits);
  return grouped.isEmpty ? 'IR' : 'IR $grouped';
}

/// Masks an IBAN, keeping the "IR" prefix and showing only the last
/// 4 digits, for example "IR •••• •••• •••• •••• •••• 1234".
String maskIban(String iban) {
  final trimmed = iban.trim();
  if (!trimmed.startsWith('IR')) {
    return maskNumber(trimmed);
  }
  final digits = trimmed.substring(2).replaceAll(RegExp(r'\D'), '');
  if (digits.length <= 4) {
    return trimmed;
  }
  final last4 = digits.substring(digits.length - 4);
  final maskedCount = digits.length - 4;
  final fullGroups = maskedCount ~/ 4;
  final remainder = maskedCount % 4;
  final parts = <String>['IR'];
  for (var i = 0; i < fullGroups; i++) {
    parts.add('••••');
  }
  if (remainder > 0) {
    parts.add('•' * remainder);
  }
  parts.add(last4);
  return parts.join(' ');
}
