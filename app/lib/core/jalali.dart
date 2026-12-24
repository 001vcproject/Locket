import 'money.dart';

/// Gregorian -> Jalali conversion for display dates (R-067: the
/// Home header showed a hardcoded sample date). Arithmetic Jalali
/// calendar (33-year break table, the standard jalaali algorithm).
class JalaliDate {
  const JalaliDate(this.year, this.month, this.day);
  final int year;
  final int month;
  final int day;

  @override
  bool operator ==(Object other) =>
      other is JalaliDate &&
      other.year == year &&
      other.month == month &&
      other.day == day;

  @override
  int get hashCode => Object.hash(year, month, day);

  @override
  String toString() => 'JalaliDate($year, $month, $day)';

  static const monthNames = [
    'فروردین',
    'اردیبهشت',
    'خرداد',
    'تیر',
    'مرداد',
    'شهریور',
    'مهر',
    'آبان',
    'آذر',
    'دی',
    'بهمن',
    'اسفند',
  ];

  String get monthName => monthNames[month - 1];

  /// e.g. پنجشنبه ۳ دی ۱۴۰۵
  String header(DateTime gregorian) {
    const weekdays = [
      'دوشنبه',
      'سه‌شنبه',
      'چهارشنبه',
      'پنجشنبه',
      'جمعه',
      'شنبه',
      'یکشنبه',
    ];
    return '${weekdays[gregorian.weekday - 1]} '
        '${toPersianDigits('$day')} $monthName '
        '${toPersianDigits('$year')}';
  }
}

const _breaks = [
  -61,
  9,
  38,
  199,
  426,
  686,
  756,
  818,
  1111,
  1181,
  1210,
  1635,
  2060,
  2097,
  2192,
  2262,
  2324,
  2394,
  2456,
  3178,
];

int _div(int a, int b) => a ~/ b;

({int leap, int gy, int march}) _jalCal(int jy) {
  final bl = _breaks.length;
  final gy = jy + 621;
  var leapJ = -14;
  var jp = _breaks[0];
  var jump = 0;
  for (var i = 1; i < bl; i++) {
    final jm = _breaks[i];
    jump = jm - jp;
    if (jy < jm) break;
    leapJ += _div(jump, 33) * 8 + _div(jump % 33, 4);
    jp = jm;
  }
  var n = jy - jp;
  leapJ += _div(n, 33) * 8 + _div((n % 33) + 3, 4);
  if (jump % 33 == 4 && jump - n == 4) leapJ += 1;
  final leapG = _div(gy, 4) - _div((_div(gy, 100) + 1) * 3, 4) - 150;
  final march = 20 + leapJ - leapG;
  if (jump - n < 6) n = n - jump + _div(jump + 4, 33) * 33;
  var leap = ((n + 1) % 33 - 1) % 4;
  if (leap < 0) leap += 4;
  return (leap: leap, gy: gy, march: march);
}

int _g2d(int gy, int gm, int gd) {
  var d =
      _div((gy + _div(gm - 8, 6) + 100100) * 1461, 4) +
      _div(153 * ((gm + 9) % 12) + 2, 5) +
      gd -
      34840408;
  d = d - _div(_div(gy + 100100 + _div(gm - 8, 6), 100) * 3, 4) + 752;
  return d;
}

int _j2d(int jy, int jm, int jd) {
  final r = _jalCal(jy);
  return _g2d(r.gy, 3, r.march) +
      (jm - 1) * 31 -
      _div(jm, 7) * (jm - 7) +
      jd -
      1;
}

JalaliDate jalaliFromGregorian(DateTime date) {
  final jdn = _g2d(date.year, date.month, date.day);
  var jy = date.year - 621;
  final r = _jalCal(jy);
  final jdn1f = _g2d(date.year, 3, r.march);
  var k = jdn - jdn1f;
  if (k >= 0) {
    if (k <= 185) return JalaliDate(jy, 1 + _div(k, 31), k % 31 + 1);
    k -= 186;
  } else {
    jy -= 1;
    k += 179;
    if (r.leap == 1) k += 1;
  }
  return JalaliDate(jy, 7 + _div(k, 30), k % 30 + 1);
}

/// Asia/Tehran offset (UTC+03:30, no DST since 2022); the same
/// offset bank SMS stamps use.
const tehranOffset = Duration(hours: 3, minutes: 30);

/// Jalali month containing [instantUtc], by Tehran wall time
/// (R-029).
JalaliDate jalaliMonthOf(DateTime instantUtc) =>
    jalaliFromGregorian(instantUtc.toUtc().add(tehranOffset));

/// [start, end) UTC bounds of a Jalali month in Tehran wall time.
({DateTime startUtc, DateTime endUtc}) jalaliMonthRangeUtc(
  int year,
  int month,
) {
  final start = gregorianFromJalali(JalaliDate(year, month, 1))
      .subtract(tehranOffset);
  final next = month == 12
      ? JalaliDate(year + 1, 1, 1)
      : JalaliDate(year, month + 1, 1);
  final end = gregorianFromJalali(next).subtract(tehranOffset);
  return (startUtc: start, endUtc: end);
}

/// Days in a Jalali month (for sample schedules).
int jalaliMonthDays(int jy, int jm) =>
    jm <= 6 ? 31 : (jm <= 11 ? 30 : (_jalCal(jy).leap == 0 ? 30 : 29));

/// Absolute Jalali day number (Julian day), for date arithmetic
/// such as daily/weekly reminder recurrence (step 6.2).
int jalaliDayNumber(JalaliDate j) => _j2d(j.year, j.month, j.day);

/// Inverse of [jalaliDayNumber].
JalaliDate jalaliFromDayNumber(int dayNumber) {
  // Fliegel-Van Flandern JDN -> Gregorian, then convert.
  var l = dayNumber + 68569;
  final n = _div(4 * l, 146097);
  l -= _div(146097 * n + 3, 4);
  final i = _div(4000 * (l + 1), 1461001);
  l -= _div(1461 * i, 4) - 31;
  final k = _div(80 * l, 2447);
  final day = l - _div(2447 * k, 80);
  l = _div(k, 11);
  final month = k + 2 - 12 * l;
  final year = 100 * (n - 49) + i + l;
  return jalaliFromGregorian(DateTime.utc(year, month, day));
}

/// Jalali -> Gregorian date (step 5.5: in-text SMS stamps become
/// real instants for balance-chain ordering, R-042). Inverse of
/// [jalaliFromGregorian] via the Julian day number.
DateTime gregorianFromJalali(JalaliDate j) {
  // Fliegel-Van Flandern JDN -> Gregorian.
  var l = _j2d(j.year, j.month, j.day) + 68569;
  final n = _div(4 * l, 146097);
  l -= _div(146097 * n + 3, 4);
  final i = _div(4000 * (l + 1), 1461001);
  l -= _div(1461 * i, 4) - 31;
  final k = _div(80 * l, 2447);
  final day = l - _div(2447 * k, 80);
  l = _div(k, 11);
  final month = k + 2 - 12 * l;
  final year = 100 * (n - 49) + i + l;
  return DateTime.utc(year, month, day);
}
