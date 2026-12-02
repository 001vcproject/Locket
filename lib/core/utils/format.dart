// Central locale-aware formatting (R-055, D-031).
//
// The selected app locale ('en' or 'fa') is the single source of
// truth for every user-facing number, amount, count and date. Screens
// pass their locale String down from AppShell and call these helpers;
// they never format digits themselves.
//
// Rules:
// - Persian mode: Persian digits (۰۱۲۳۴۵۶۷۸۹), thousands separator
//   '٬', decimal separator '٫', currency word 'تومان'.
// - English mode: Latin digits (0123456789), thousands separator
//   ',', decimal separator '.', currency word 'Toman'.
// - Formatting is presentation only: it never changes a stored
//   value, a calculation, a ledger entry or a sync payload.
// - Technical identifiers (card/account numbers, IBANs, emails,
//   URLs, API keys, tokens, UUIDs) are never digit-converted: they
//   stay Latin and are laid out LTR at the call site. The grouping
//   and masking helpers below therefore keep Latin digits on purpose.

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

const Map<String, String> _persianToLatinDigits = {
  '۰': '0',
  '۱': '1',
  '۲': '2',
  '۳': '3',
  '۴': '4',
  '۵': '5',
  '۶': '6',
  '۷': '7',
  '۸': '8',
  '۹': '9',
  // Arabic-Indic digits, accepted on input as well as Persian ones.
  '٠': '0',
  '١': '1',
  '٢': '2',
  '٣': '3',
  '٤': '4',
  '٥': '5',
  '٦': '6',
  '٧': '7',
  '٨': '8',
  '٩': '9',
};

/// True when [locale] is the Persian locale. Any other value (including
/// an unknown one) behaves as English, matching the locale fallback in
/// main.dart.
bool isFaLocale(String locale) => locale == 'fa';

/// Converts Latin digits in [input] to Persian digits.
String toPersianDigits(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    buffer.write(_latinToPersianDigits[input[i]] ?? input[i]);
  }
  return buffer.toString();
}

/// Converts Persian and Arabic-Indic digits in [input] to Latin
/// digits. Other characters are left untouched.
String toLatinDigits(String input) {
  final buffer = StringBuffer();
  for (var i = 0; i < input.length; i++) {
    buffer.write(_persianToLatinDigits[input[i]] ?? input[i]);
  }
  return buffer.toString();
}

/// Converts the digits in [input] to the digits of [locale]: Persian
/// digits in Persian mode, Latin digits in English mode. Use this for
/// text that already contains digits, such as a keypad label or an
/// amount typed into a form field.
String toLocalizedDigits(String input, String locale) {
  return isFaLocale(locale) ? toPersianDigits(input) : toLatinDigits(input);
}

String _groupThousands(String digits, String separator) {
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) {
      buffer.write(separator);
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}

/// Formats an integer [value] with locale thousand separators and
/// locale digits, for example 1234567 as '۱٬۲۳۴٬۵۶۷' in Persian and
/// '1,234,567' in English.
String formatNumber(int value, String locale) {
  final fa = isFaLocale(locale);
  final sign = value < 0 ? '-' : '';
  final grouped = _groupThousands(value.abs().toString(), fa ? '٬' : ',');
  return fa ? toPersianDigits('$sign$grouped') : '$sign$grouped';
}

/// Formats [value] with up to [maxDecimals] decimal places, trimming
/// trailing zeros, with locale separators and digits. Integers print
/// without a decimal part.
String formatDecimal(double value, String locale, {int maxDecimals = 2}) {
  final fa = isFaLocale(locale);
  final text = value.toStringAsFixed(maxDecimals);
  final trimmed = text.contains('.')
      ? text.replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')
      : text;
  final parts = trimmed.split('.');
  final grouped = _groupThousands(
    parts[0].replaceFirst('-', ''),
    fa ? '٬' : ',',
  );
  final sign = parts[0].startsWith('-') ? '-' : '';
  final digits = parts.length > 1
      ? '$sign$grouped${fa ? '٫' : '.'}${parts[1]}'
      : '$sign$grouped';
  return fa ? toPersianDigits(digits) : digits;
}

/// Formats [amount] as a full Toman value: no decimals, thousand
/// separators, locale digits, followed by the currency word
/// ('تومان' in Persian, 'Toman' in English). The default locale is
/// 'fa' so the long-standing Persian-only callers keep their previous
/// output; every screen passes its own locale explicitly.
String formatToman(int amount, [String locale = 'fa']) {
  final fa = isFaLocale(locale);
  final sign = amount < 0 ? '-' : '';
  final grouped = _groupThousands(amount.abs().toString(), fa ? '٬' : ',');
  final digits = fa ? toPersianDigits('$sign$grouped') : '$sign$grouped';
  return '$digits ${fa ? 'تومان' : 'Toman'}';
}

/// Formats a date and time as 'yyyy/MM/dd HH:mm' with locale digits,
/// for example 2026/12/02 15:04 in English and ۲۰۲۶/۱۲/۰۲ ۱۵:۰۴ in
/// Persian. The calendar stays Gregorian in both locales; only the
/// digits and the reading direction follow the locale.
String formatDateTime(DateTime date, String locale) {
  String two(int n) => n.toString().padLeft(2, '0');
  final text = '${date.year}/${two(date.month)}/${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
  return isFaLocale(locale) ? toPersianDigits(text) : text;
}

/// Formats an epoch-milliseconds timestamp in local time, see
/// [formatDateTime].
String formatDateTimeMillis(int millis, String locale) {
  return formatDateTime(
    DateTime.fromMillisecondsSinceEpoch(millis).toLocal(),
    locale,
  );
}

/// Parses a number the user typed in a form field. Accepts Persian,
/// Arabic-Indic and Latin digits, the locale thousand separators
/// ('٬', ',', space), and '.' or '٫' as the decimal separator, with an
/// optional leading minus ('-' or '−'). Returns null when the text is
/// not a number. The returned value is always a plain Latin-digit
/// number for storage and calculation; formatting never leaks into
/// stored data.
double? parseLocalizedNumber(String input) {
  var text = toLatinDigits(input.trim());
  if (text.isEmpty) {
    return null;
  }
  text = text.replaceAll('−', '-').replaceAll('٫', '.');
  text = text.replaceAll(RegExp(r'[٬,\s_]'), '');
  if (text == '-' || text == '.' || text == '-.') {
    return null;
  }
  // Reject anything that is not one optional sign, digits, and at
  // most one decimal point, so '12a' or '1.2.3' never parses as a
  // number by accident.
  if (!RegExp(r'^-?\d*\.?\d+$').hasMatch(text)) {
    return null;
  }
  return double.tryParse(text);
}

/// Parses an integer the user typed, see [parseLocalizedNumber].
/// Returns null for non-integers and non-numbers.
int? parseLocalizedInt(String input) {
  final value = parseLocalizedNumber(input);
  if (value == null || value != value.truncateToDouble()) {
    return null;
  }
  return value.toInt();
}

/// Groups the digits of [input] in fours separated by spaces.
/// Identifiers keep Latin digits in every locale (R-055).
String groupCardNumber(String input) {
  final digits = toLatinDigits(input).replaceAll(RegExp(r'\D'), '');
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
/// for example "•••• •••• •••• 1234". Digits stay Latin (R-055).
String maskNumber(String input) {
  final digits = toLatinDigits(input).replaceAll(RegExp(r'\D'), '');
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
/// Persian digits are normalized to Latin first, so a pasted or typed
/// Persian-digit IBAN validates the same way.
bool isValidIban(String iban) {
  return RegExp(r'^IR\d{24}$').hasMatch(toLatinDigits(iban).trim());
}

/// Groups an IBAN in fours, keeping the "IR" prefix,
/// for example "IR12 3456 7890 1234 5678 9012 3456".
/// The prefix and digits stay Latin in every locale (R-055).
String groupIban(String iban) {
  final trimmed = toLatinDigits(iban).trim();
  if (!trimmed.startsWith('IR')) {
    return groupCardNumber(trimmed);
  }
  final digits = trimmed.substring(2).replaceAll(RegExp(r'\D'), '');
  final grouped = groupCardNumber(digits);
  return grouped.isEmpty ? 'IR' : 'IR $grouped';
}

/// Masks an IBAN, keeping the "IR" prefix and showing only the last
/// 4 digits, for example "IR •••• •••• •••• •••• •••• 1234".
/// The prefix and digits stay Latin in every locale (R-055).
String maskIban(String iban) {
  final trimmed = toLatinDigits(iban).trim();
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
