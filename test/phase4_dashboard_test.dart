import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/utils/jalali.dart';
import 'package:locket/features/accounting/net_worth_snapshots.dart';
import 'package:locket/features/reminders/dues.dart';
import 'package:locket/features/dashboard/dashboard_charts.dart';

/// Phase 4 (R-131) pure logic: the donut segment math, the trend
/// sparkline points, and the "balance after this month's
/// obligations" month-window math (Jalali in Persian, Gregorian in
/// English). All pure functions — no clock reads beyond the given
/// nowMillis.
void main() {
  group('donutSegments', () {
    const colors = [
      Color(0xFF111111),
      Color(0xFF222222),
      Color(0xFF333333),
      Color(0xFF444444),
      Color(0xFF555555),
      Color(0xFF666666),
    ];

    test('bank is the first slice, then the five categories', () {
      final segments = donutSegments(
        bankToman: 700,
        categoryTotals: const {
          'cash': 100,
          'gold': 100,
          'coins': 100,
          'currency': 100,
          'crypto': 100,
        },
        colors: colors,
      );
      expect(segments, hasLength(6));
      expect(segments.first.category, 'bank');
      expect(segments.first.valueToman, 700);
      expect(
        segments.skip(1).map((s) => s.category).toList(),
        ['cash', 'gold', 'coins', 'currency', 'crypto'],
      );
    });

    test('fractions sum to exactly 1.0', () {
      final segments = donutSegments(
        bankToman: 333,
        categoryTotals: const {
          'cash': 1,
          'gold': 2,
          'coins': 4,
          'currency': 7,
          'crypto': 11,
        },
        colors: colors,
      );
      final sum = segments
          .fold<double>(0, (acc, s) => acc + s.fraction);
      // The last live segment takes the remainder, so the ring can
      // trust the sum.
      expect(sum, 1.0);
      expect(
        segments.fold<int>(0, (acc, s) => acc + s.valueToman),
        333 + 1 + 2 + 4 + 7 + 11,
      );
    });

    test('zero-value categories produce no slice and no gap', () {
      final segments = donutSegments(
        bankToman: 1000,
        categoryTotals: const {
          'cash': 0,
          'gold': 500,
          'coins': 0,
          'currency': 0,
          'crypto': 0,
        },
        colors: colors,
      );
      expect(segments, hasLength(2));
      expect(
        segments.map((s) => s.category).toList(),
        ['bank', 'gold'],
      );
    });

    test('a fully empty portfolio has no segments', () {
      final segments = donutSegments(
        bankToman: 0,
        categoryTotals: const {
          'cash': 0,
          'gold': 0,
          'coins': 0,
          'currency': 0,
          'crypto': 0,
        },
        colors: colors,
      );
      expect(segments, isEmpty);
    });
  });

  group('NetWorthSparkline.trendValues', () {
    NetWorthSnapshot snapshot(int dayMillis, int total) => NetWorthSnapshot(
          dayMillis: dayMillis,
          totalToman: total,
          banksToman: total,
          assetsToman: 0,
        );

    test('fewer than two points produce no trend', () {
      expect(NetWorthSparkline.trendValues([]), isEmpty);
      expect(
        NetWorthSparkline.trendValues([snapshot(0, 100)]),
        hasLength(1),
      );
    });

    test('the newest 30 points are used, oldest first', () {
      final snapshots = [
        for (var i = 0; i < 40; i++) snapshot(i, i * 1000),
      ];
      final values = NetWorthSparkline.trendValues(snapshots);
      expect(values, hasLength(NetWorthSparkline.maxPoints));
      // The oldest kept point is day 10 (40 - 30).
      expect(values.first, 10000.0);
      expect(values.last, 39000.0);
    });
  });

  group('monthWindowFor', () {
    // 2026-12-07 is 1405-09-16 Jalali (Azar). Windows are computed
    // from the given nowMillis only.
    final dec7 = DateTime.utc(2026, 12, 7, 12).millisecondsSinceEpoch;

    test('the Gregorian window covers exactly the English month', () {
      final window = monthWindowFor(dec7, 'en');
      final start = DateTime.fromMillisecondsSinceEpoch(window.startMillis)
          .toLocal();
      final end =
          DateTime.fromMillisecondsSinceEpoch(window.endMillisExclusive)
              .toLocal();
      expect(start.year, 2026);
      expect(start.month, 12);
      expect(start.day, 1);
      expect(end.year, 2027);
      expect(end.month, 1);
      expect(end.day, 1);
    });

    test('the Persian window covers exactly the Jalali month', () {
      final window = monthWindowFor(dec7, 'fa');
      final start = DateTime.fromMillisecondsSinceEpoch(window.startMillis)
          .toLocal();
      final end =
          DateTime.fromMillisecondsSinceEpoch(window.endMillisExclusive)
              .toLocal();
      // 1405/09/01 Jalali falls in late November 2026; Azar has 30
      // days, so the window is 30 days long.
      final days =
          (window.endMillisExclusive - window.startMillis) /
              Duration.millisecondsPerDay;
      expect(days, 30);
      final startJalali = toJalali(start);
      expect(startJalali.month, 9);
      expect(startJalali.day, 1);
      // The exclusive end is the first day of the NEXT Jalali month.
      final endJalali = toJalali(end);
      expect(endJalali.month, 10);
      expect(endJalali.day, 1);
    });
  });

  group('monthRemainingPayablesToman', () {
    Due due({
      required String id,
      required String direction,
      required int amount,
      required DateTime date,
      String status = 'pending',
    }) {
      return Due(
        id: id,
        kind: 'other',
        title: id,
        amountToman: amount,
        dueDateMillis: date.millisecondsSinceEpoch,
        direction: direction,
        status: status,
      );
    }

    final now = DateTime.utc(2026, 12, 7, 12).millisecondsSinceEpoch;

    test('counts this month\'s pending pay dues only', () {
      final dues = [
        due(
          id: 'pay-this-month',
          direction: 'pay',
          amount: 1000,
          date: DateTime.utc(2026, 12, 20),
        ),
        due(
          id: 'receive-this-month',
          direction: 'receive',
          amount: 5000,
          date: DateTime.utc(2026, 12, 21),
        ),
        due(
          id: 'pay-next-month',
          direction: 'pay',
          amount: 7000,
          date: DateTime.utc(2027, 1, 5),
        ),
        due(
          id: 'pay-past',
          direction: 'pay',
          amount: 9000,
          date: DateTime.utc(2026, 12, 1),
        ),
        due(
          id: 'pay-paid',
          direction: 'pay',
          amount: 11000,
          date: DateTime.utc(2026, 12, 25),
          status: 'paid',
        ),
      ];
      expect(monthRemainingPayablesToman(dues, now, 'en'), 1000);
    });

    test('partial payments count only the remaining part (R-127)', () {
      final dues = [
        due(
          id: 'pay-partial',
          direction: 'pay',
          amount: 10000,
          date: DateTime.utc(2026, 12, 20),
        ).copyWith(partialPaidToman: 3000),
      ];
      expect(monthRemainingPayablesToman(dues, now, 'en'), 7000);
    });

    test('the Persian calendar window differs from the Gregorian one',
        () {
      // 2026-12-28 sits inside Jalali Dey 1405 (which runs from
      // about 2026-12-22 to 2027-01-20), while the Gregorian month
      // ends on 2027-01-01. A due on 2027-01-10 is therefore still
      // "this month" in Persian mode but next month in English —
      // the D-143(2) calendar split, end to end.
      final lateDec =
          DateTime.utc(2026, 12, 28, 12).millisecondsSinceEpoch;
      final dues = [
        due(
          id: 'pay-dey',
          direction: 'pay',
          amount: 2000,
          date: DateTime.utc(2027, 1, 10),
        ),
      ];
      expect(monthRemainingPayablesToman(dues, lateDec, 'fa'), 2000);
      expect(monthRemainingPayablesToman(dues, lateDec, 'en'), 0);
    });
  });
}
