// Jalali (Persian) calendar helpers (R-117, D-142).
//
// Conversion is delegated to the `jalali_date` package (pure Dart,
// no dependencies); this module is the app's single entry point for
// it, so the rest of the app never imports the package directly.
// Storage and sync stay Gregorian epoch millis; conversion happens
// only when formatting, picking dates, and doing month arithmetic
// (R-117). In Persian mode every date renders Jalali; in English
// mode Gregorian, unchanged.
//
// This module is self-contained (it uses the package's own digit
// conversion and a local Persian-locale check) so that
// `format.dart` can delegate its locale-aware date functions here
// without a circular import.

// The package import is prefixed so the module's own helpers
// (isLeapJalaliYear, jalaliMonthLength) never shadow — and
// recursively call — the package functions of the same name.
import 'package:jalali_date/jalali_date.dart' as jalali;

export 'package:jalali_date/jalali_date.dart' show PersianDate;

/// True when [locale] is the Persian locale, mirroring
/// `isFaLocale` in `format.dart` (kept local to avoid a circular
/// import: `format.dart` delegates here).
bool _isFa(String locale) => locale == 'fa';

/// Converts a Gregorian [DateTime] to its Jalali date.
jalali.PersianDate toJalali(DateTime date) =>
    jalali.PersianDate.fromDateTime(date);

/// Converts a Jalali date back to its Gregorian [DateTime] (local
/// midnight of that day).
DateTime fromJalali(jalali.PersianDate date) => date.toDateTime();

/// True when [year] is a Jalali leap year (Esfand has 30 days).
bool isLeapJalaliYear(int year) =>
    jalali.PersianDate(year, 1, 1).isLeapYear;

/// Number of days in [month] of Jalali [year].
int jalaliMonthLength(int year, int month) =>
    jalali.PersianDate(year, month, 1).monthLength;

/// Persian month names, Farvardin to Esfand (from the converter).
List<String> get jalaliMonthNames => jalali.PersianDate.monthNames;

/// Persian name of Jalali [month] (1-12), for example `آذر` for 9.
String jalaliMonthName(int month) =>
    jalali.PersianDate.monthNames[month - 1];

/// One-letter Persian weekday names, Saturday-first: ش، ی، د، س، چ،
/// پ، ج. Used as the column headers of the Jalali picker grid.
List<String> get jalaliWeekdayShortNames => const [
      'ش',
      'ی',
      'د',
      'س',
      'چ',
      'پ',
      'ج',
    ];

/// Formats [date] as a Jalali date `yyyy/MM/dd`, for example
/// `1405/09/15` in English mode and `۱۴۰۵/۰۹/۱۵` in Persian mode.
/// Always Jalali, whatever the locale (use [formatDate] for the
/// locale-aware form).
String formatJalaliDate(DateTime date, String locale) {
  return toJalali(date).toString(persianDigits: _isFa(locale));
}

/// Formats [date] as a Jalali date and time `yyyy/MM/dd HH:mm`,
/// always Jalali whatever the locale.
String formatJalaliDateTime(DateTime date, String locale) {
  return toJalali(date).toString(
    showTime: true,
    showSecond: false,
    persianDigits: _isFa(locale),
  );
}

/// Formats [date] as a Jalali month `yyyy/MM`, for example `1405/09`
/// (or `۱۴۰۵/۰۹` in Persian mode). Always Jalali, whatever the
/// locale (use [formatMonth] for the locale-aware form).
String formatJalaliMonth(DateTime date, String locale) {
  final j = toJalali(date);
  String two(int n) => n.toString().padLeft(2, '0');
  final text = '${j.year}/${two(j.month)}';
  return _isFa(locale) ? jalali.toPersianDigits(text) : text;
}

/// Formats [date] as a date only, locale-aware: Jalali in Persian
/// mode (`1405/09/15`), Gregorian in English mode (`2026/12/06`).
String formatDate(DateTime date, String locale) {
  if (_isFa(locale)) {
    return formatJalaliDate(date, locale);
  }
  String two(int n) => n.toString().padLeft(2, '0');
  return '${date.year}/${two(date.month)}/${two(date.day)}';
}

/// Formats [date] as a month only, locale-aware: Jalali in Persian
/// mode (`1405/09`), Gregorian in English mode (`2026/12`).
String formatMonth(DateTime date, String locale) {
  if (_isFa(locale)) {
    return formatJalaliMonth(date, locale);
  }
  return '${date.year}/${date.month.toString().padLeft(2, '0')}';
}

/// Adds [months] Jalali months to [date], keeping the time of day.
/// The day clamps to the length of the target month, so 31 Shahrivar
/// plus one month is 30 Mehr (never rolls into the next month, the
/// way [DateTime] addition does for Gregorian months). Negative
/// values go back.
DateTime addJalaliMonths(DateTime date, int months) {
  final target = toJalali(date).addMonths(months).toDateTime();
  return DateTime(
    target.year,
    target.month,
    target.day,
    date.hour,
    date.minute,
    date.second,
  );
}
