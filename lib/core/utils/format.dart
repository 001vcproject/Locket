// Central locale-aware formatting (R-055, D-031).
//
// Dates are locale-aware through jalali.dart (R-117): Jalali in
// Persian mode, Gregorian in English mode.

import 'jalali.dart';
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
// - Technical identifiers (emails, URLs, API keys, tokens, UUIDs)
//   are never digit-converted: they stay Latin and are laid out LTR
//   at the call site. The one exception is a bank card (R-060,
//   D-038): the card/account numbers and IBAN shown on a saved bank
//   card follow the card locale, and the bank name is shown in
//   Persian in Persian mode. The grouping and masking helpers below
//   therefore take a locale and default to Latin ('en') so every
//   other caller keeps the R-055 behaviour.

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
/// ('تومان' in Persian, 'Toman' in English). The locale is required:
/// a forgotten argument used to silently render Persian digits and
/// 'تومان' in English mode (docs/audits/AUDIT_R077.md C-S05).
String formatToman(int amount, String locale) {
  final fa = isFaLocale(locale);
  final sign = amount < 0 ? '-' : '';
  final grouped = _groupThousands(amount.abs().toString(), fa ? '٬' : ',');
  final digits = fa ? toPersianDigits('$sign$grouped') : '$sign$grouped';
  return '$digits ${fa ? 'تومان' : 'Toman'}';
}

/// Formats a date and time as 'yyyy/MM/dd HH:mm' with locale digits,
/// for example 2026/12/02 15:04 in English and ۱۴۰۵/۰۹/۱۵ ۱۵:۰۴ in
/// Persian. The calendar follows the locale (R-117): Jalali in
/// Persian mode, Gregorian in English mode.
String formatDateTime(DateTime date, String locale) {
  if (isFaLocale(locale)) {
    return formatJalaliDateTime(date, locale);
  }
  String two(int n) => n.toString().padLeft(2, '0');
  return '${date.year}/${two(date.month)}/${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}

/// Formats an epoch-milliseconds timestamp in local time, see
/// [formatDateTime].
String formatDateTimeMillis(int millis, String locale) {
  return formatDateTime(
    DateTime.fromMillisecondsSinceEpoch(millis).toLocal(),
    locale,
  );
}

/// Formats a month as 'yyyy/MM' with locale digits, for example
/// 2026/12 in English and ۱۴۰۵/۰۹ in Persian. The calendar follows
/// the locale (R-117): Jalali in Persian mode, Gregorian in English
/// mode. Note: this formats the month of the given date; the monthly
/// report's own month grouping switches to Jalali months in Phase 5.
String formatMonthYear(DateTime date, String locale) {
  return formatMonth(date, locale);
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
/// In Persian mode the digits are Persian digits, in English mode
/// Latin digits (R-060, D-038): bank card and account numbers on a
/// bank card follow the card locale. Other identifiers still stay
/// Latin in every locale (R-055); this helper is only for bank
/// numbers, never for emails, URLs, API keys or UUIDs.
String groupCardNumber(String input, [String locale = 'en']) {
  final digits = toLatinDigits(input).replaceAll(RegExp(r'\D'), '');
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && i % 4 == 0) {
      buffer.write(' ');
    }
    buffer.write(digits[i]);
  }
  final grouped = buffer.toString();
  return isFaLocale(locale) ? toPersianDigits(grouped) : grouped;
}

/// Shows only the last 4 digits, masking the rest in groups of four,
/// for example "•••• •••• •••• 1234" in English and
/// "•••• •••• •••• ۱۲۳۴" in Persian. The digits follow [locale]
/// (R-060, D-038); see [groupCardNumber].
String maskNumber(String input, [String locale = 'en']) {
  final digits = toLatinDigits(input).replaceAll(RegExp(r'\D'), '');
  if (digits.length <= 4) {
    return isFaLocale(locale) ? toPersianDigits(digits) : digits;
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
  final masked = parts.join(' ');
  return isFaLocale(locale) ? toPersianDigits(masked) : masked;
}

/// Returns true when [iban] is exactly "IR" followed by 24 digits.
/// Persian digits are normalized to Latin first, so a pasted or typed
/// Persian-digit IBAN validates the same way.
bool isValidIban(String iban) {
  return RegExp(r'^IR\d{24}$').hasMatch(toLatinDigits(iban).trim());
}

/// Returns true when [expiry] is a card expiry date in MM/YY form
/// with a valid month (01-12). Persian digits are normalized to Latin
/// first, so a typed Persian-digit date validates the same way.
bool isValidExpiry(String expiry) {
  final latin = toLatinDigits(expiry).trim();
  final match = RegExp(r'^(\d{2})/(\d{2})$').firstMatch(latin);
  if (match == null) {
    return false;
  }
  final month = int.tryParse(match.group(1)!);
  return month != null && month >= 1 && month <= 12;
}

/// Groups an IBAN in fours, keeping the "IR" prefix,
/// for example "IR12 3456 7890 1234 5678 9012 3456" in English and
/// "IR ۱۲۳۴ ۵۶۷۸ ۹۰۱۲ ۳۴۵۶ ۷۸۹۰ ۱۲۳۴" in Persian.
/// The "IR" prefix stays Latin in every locale; only the digits
/// follow [locale] (R-060, D-038).
String groupIban(String iban, [String locale = 'en']) {
  final trimmed = toLatinDigits(iban).trim();
  if (!trimmed.startsWith('IR')) {
    return groupCardNumber(trimmed, locale);
  }
  final digits = trimmed.substring(2).replaceAll(RegExp(r'\D'), '');
  final grouped = groupCardNumber(digits, locale);
  return grouped.isEmpty ? 'IR' : 'IR $grouped';
}

/// Masks an IBAN, keeping the "IR" prefix and showing only the last
/// 4 digits, for example "IR •••• •••• •••• •••• •••• 1234" in
/// English and "IR •••• •••• •••• •••• •••• ۱۲۳۴" in Persian.
/// The "IR" prefix stays Latin; the digits follow [locale]
/// (R-060, D-038).
String maskIban(String iban, [String locale = 'en']) {
  final trimmed = toLatinDigits(iban).trim();
  if (!trimmed.startsWith('IR')) {
    return maskNumber(trimmed, locale);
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
  final masked = parts.join(' ');
  return isFaLocale(locale) ? toPersianDigits(masked) : masked;
}
