import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/core/utils/jalali.dart';

// Jalali conversion vectors (R-117, D-142). The anchors are the
// announced Nowruz dates: 1400/01/01 = 2021-03-21, 1401/01/01 =
// 2021-03-21 + 365d = 2022-03-21, 1402/01/01 = 2023-03-21,
// 1403/01/01 = 2024-03-20, 1404/01/01 = 2025-03-21 (1403 is a leap
// year, 366 days), 1405/01/01 = 2026-03-21 (the equinox fell on
// 2026-03-20 18:15 Iran time, after noon, so the year starts the
// next day). 15 Azar 1405 = 2026-12-06 follows from 1 Azar 1405 =
// 2026-11-22 (186 days of the first six months + 30 Mehr + 30 Aban
// from 1 Farvardin).
void main() {
  group('Gregorian to Jalali conversion', () {
    test('Nowruz anchors convert to 1 Farvardin', () {
      expect(toJalali(DateTime(2021, 3, 21)).toString(), '1400/01/01');
      expect(toJalali(DateTime(2022, 3, 21)).toString(), '1401/01/01');
      expect(toJalali(DateTime(2023, 3, 21)).toString(), '1402/01/01');
      expect(toJalali(DateTime(2024, 3, 20)).toString(), '1403/01/01');
      expect(toJalali(DateTime(2025, 3, 21)).toString(), '1404/01/01');
      expect(toJalali(DateTime(2026, 3, 21)).toString(), '1405/01/01');
    });

    test('15 Azar 1405 is 2026-12-06', () {
      final jalali = toJalali(DateTime(2026, 12, 6));
      expect(jalali.year, 1405);
      expect(jalali.month, 9);
      expect(jalali.day, 15);
      expect(jalali.monthName, 'آذر');
      expect(jalali.weekdayName, 'یکشنبه');
    });

    test('Esfand boundaries follow leap years', () {
      // 1403 is a leap year: 30 Esfand exists.
      expect(toJalali(DateTime(2025, 3, 20)).toString(), '1403/12/30');
      // 1404 is not a leap year: Esfand ends on the 29th.
      expect(toJalali(DateTime(2026, 3, 20)).toString(), '1404/12/29');
      expect(isLeapJalaliYear(1403), isTrue);
      expect(isLeapJalaliYear(1404), isFalse);
      expect(jalaliMonthLength(1403, 12), 30);
      expect(jalaliMonthLength(1404, 12), 29);
      expect(jalaliMonthLength(1405, 6), 31);
      expect(jalaliMonthLength(1405, 7), 30);
    });

    test('round-trip Gregorian -> Jalali -> Gregorian', () {
      for (final date in [
        DateTime(2021, 3, 21),
        DateTime(2024, 3, 20),
        DateTime(2025, 3, 20),
        DateTime(2026, 12, 6),
        DateTime(2026, 1, 1),
        DateTime(2027, 6, 15),
      ]) {
        final back = fromJalali(toJalali(date));
        expect(
          DateTime(back.year, back.month, back.day),
          DateTime(date.year, date.month, date.day),
        );
      }
    });

    test('Saturday-first weekday numbers', () {
      // 2026-12-05 is a Saturday, 2026-12-06 a Sunday.
      expect(toJalali(DateTime(2026, 12, 5)).weekdayPersian, 1);
      expect(toJalali(DateTime(2026, 12, 5)).weekdayName, 'شنبه');
      expect(toJalali(DateTime(2026, 12, 6)).weekdayPersian, 2);
      expect(toJalali(DateTime(2026, 12, 6)).weekdayName, 'یکشنبه');
    });
  });

  group('Jalali month arithmetic', () {
    test('31 Shahrivar + 1 month clamps to 30 Mehr', () {
      // 31 Shahrivar 1403 is 2024-09-21 (1 Shahrivar is 2024-08-22).
      final result = addJalaliMonths(DateTime(2024, 9, 21), 1);
      expect(toJalali(result).toString(), '1403/07/30');
    });

    test('31 Mordad + 1 month is 31 Shahrivar (no clamp needed)', () {
      final result = addJalaliMonths(DateTime(2025, 8, 22), 1);
      expect(toJalali(result).toString(), '1404/06/31');
    });

    test('29 Esfand + 1 month is 29 Farvardin', () {
      final result = addJalaliMonths(DateTime(2026, 3, 20), 1);
      expect(toJalali(result).toString(), '1405/01/29');
    });

    test('negative months go back, keeping the time of day', () {
      final result = addJalaliMonths(DateTime(2026, 12, 6, 15, 4), -1);
      expect(toJalali(result).toString(), '1405/08/15');
      expect(result.hour, 15);
      expect(result.minute, 4);
    });

    test('adding months keeps the time of day', () {
      final result = addJalaliMonths(DateTime(2026, 12, 6, 15, 4), 1);
      expect(toJalali(result).toString(), '1405/10/15');
      expect(result.hour, 15);
      expect(result.minute, 4);
    });
  });

  group('Jalali formatting', () {
    test('formatJalaliDate is always Jalali, digits follow the locale', () {
      expect(formatJalaliDate(DateTime(2026, 12, 6), 'fa'), '۱۴۰۵/۰۹/۱۵');
      expect(formatJalaliDate(DateTime(2026, 12, 6), 'en'), '1405/09/15');
    });

    test('formatJalaliMonth', () {
      expect(formatJalaliMonth(DateTime(2026, 12, 6), 'fa'), '۱۴۰۵/۰۹');
      expect(formatJalaliMonth(DateTime(2026, 12, 6), 'en'), '1405/09');
    });

    test('formatDate is Jalali in fa, Gregorian in en', () {
      expect(formatDate(DateTime(2026, 12, 6), 'fa'), '۱۴۰۵/۰۹/۱۵');
      expect(formatDate(DateTime(2026, 12, 6), 'en'), '2026/12/06');
    });

    test('formatMonth is Jalali in fa, Gregorian in en', () {
      expect(formatMonth(DateTime(2026, 12, 6), 'fa'), '۱۴۰۵/۰۹');
      expect(formatMonth(DateTime(2026, 12, 6), 'en'), '2026/12');
    });

    test('formatDateTime is Jalali in fa, Gregorian in en', () {
      expect(
        formatDateTime(DateTime(2026, 12, 6, 15, 4), 'fa'),
        '۱۴۰۵/۰۹/۱۵ ۱۵:۰۴',
      );
      expect(
        formatDateTime(DateTime(2026, 12, 6, 15, 4), 'en'),
        '2026/12/06 15:04',
      );
    });

    test('formatMonthYear is Jalali in fa, Gregorian in en', () {
      expect(formatMonthYear(DateTime(2026, 12, 6), 'fa'), '۱۴۰۵/۰۹');
      expect(formatMonthYear(DateTime(2026, 12, 6), 'en'), '2026/12');
    });

    test('month names', () {
      expect(jalaliMonthName(1), 'فروردین');
      expect(jalaliMonthName(9), 'آذر');
      expect(jalaliMonthName(12), 'اسفند');
      expect(jalaliMonthNames.length, 12);
    });
  });
}
