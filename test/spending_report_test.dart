import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/spending_report.dart';

/// Noon local time, so the day never shifts with the timezone the
/// test runs in.
int _millis(int year, int month, int day) {
  return DateTime(year, month, day, 12).millisecondsSinceEpoch;
}

LedgerDocument _doc({
  required String id,
  required String kind,
  required int amount,
  required int atMillis,
}) {
  return LedgerDocument(
    id: id,
    accountId: 'acc-1',
    kind: kind,
    amountToman: amount,
    description: 'Test',
    createdAtMillis: atMillis,
  );
}

void main() {
  group('summarizeMonthlySpending', () {
    test('groups transactions by reason, in/out totals and net', () {
      final summary = summarizeMonthlySpending(
        [
          _doc(
            id: 't1',
            kind: 'transaction',
            amount: -50000,
            atMillis: _millis(2026, 12, 5),
          ),
          _doc(
            id: 't2',
            kind: 'transaction',
            amount: -30000,
            atMillis: _millis(2026, 12, 6),
          ),
          _doc(
            id: 't3',
            kind: 'transaction',
            amount: 200000,
            atMillis: _millis(2026, 12, 7),
          ),
        ],
        year: 2026,
        month: 12,
      );
      expect(summary.totalIn, 200000);
      expect(summary.totalOut, -80000);
      expect(summary.net, 120000);
      expect(summary.transactionCount, 3);
      expect(summary.groups.length, 1);
      expect(summary.groups.first.reason, '');
      expect(summary.groups.first.totalIn, 200000);
      expect(summary.groups.first.totalOut, -80000);
      expect(summary.groups.first.total, 120000);
      expect(summary.groups.first.count, 3);
    });

    test('reason groups come from ReportTransaction reasons', () {
      final at = _millis(2026, 12, 5);
      final summary = summarizeReportTransactions(
        [
          ReportTransaction(
            amountToman: -50000,
            createdAtMillis: at,
            reason: 'shopping',
          ),
          ReportTransaction(
            amountToman: -20000,
            createdAtMillis: at,
            reason: 'shopping',
          ),
          ReportTransaction(
            amountToman: -100000,
            createdAtMillis: at,
            reason: 'rent',
          ),
          ReportTransaction(
            amountToman: 50000,
            createdAtMillis: at,
            reason: '',
          ),
        ],
        year: 2026,
        month: 12,
      );
      expect(summary.groups.length, 3);
      // Biggest net total first: rent (100000), shopping (70000),
      // then the no-reason group (50000).
      expect(summary.groups[0].reason, 'rent');
      expect(summary.groups[0].total, -100000);
      expect(summary.groups[0].count, 1);
      expect(summary.groups[1].reason, 'shopping');
      expect(summary.groups[1].total, -70000);
      expect(summary.groups[1].count, 2);
      expect(summary.groups[2].reason, '');
      expect(summary.groups[2].total, 50000);
      expect(summary.groups[2].count, 1);
      expect(summary.totalIn, 50000);
      expect(summary.totalOut, -170000);
    });

    test('transactions from other months are excluded', () {
      final summary = summarizeMonthlySpending(
        [
          _doc(
            id: 't1',
            kind: 'transaction',
            amount: -50000,
            atMillis: _millis(2026, 12, 5),
          ),
          _doc(
            id: 't2',
            kind: 'transaction',
            amount: -90000,
            atMillis: _millis(2026, 11, 30),
          ),
          _doc(
            id: 't3',
            kind: 'transaction',
            amount: -70000,
            atMillis: _millis(2027, 1, 1),
          ),
        ],
        year: 2026,
        month: 12,
      );
      expect(summary.transactionCount, 1);
      expect(summary.totalOut, -50000);
      expect(summary.totalIn, 0);
    });

    test('opening and adjustment documents are excluded everywhere', () {
      final summary = summarizeMonthlySpending(
        [
          _doc(
            id: 'o1',
            kind: 'opening',
            amount: 1000000,
            atMillis: _millis(2026, 12, 1),
          ),
          _doc(
            id: 'a1',
            kind: 'adjustment',
            amount: -700000,
            atMillis: _millis(2026, 12, 5),
          ),
          _doc(
            id: 't1',
            kind: 'transaction',
            amount: -50000,
            atMillis: _millis(2026, 12, 5),
          ),
        ],
        year: 2026,
        month: 12,
      );
      expect(summary.transactionCount, 1);
      expect(summary.totalIn, 0);
      expect(summary.totalOut, -50000);
      expect(summary.net, -50000);
      expect(summary.groups.length, 1);
      expect(summary.groups.first.count, 1);
      // The opening and adjustment amounts never reach the chart.
      expect(summary.dailyOut[4], 50000);
      expect(summary.dailyOut.where((v) => v != 0).length, 1);
    });

    test('daily spending and peak day feed the chart', () {
      final summary = summarizeMonthlySpending(
        [
          _doc(
            id: 't1',
            kind: 'transaction',
            amount: -50000,
            atMillis: _millis(2026, 12, 5),
          ),
          _doc(
            id: 't2',
            kind: 'transaction',
            amount: -20000,
            atMillis: _millis(2026, 12, 5),
          ),
          _doc(
            id: 't3',
            kind: 'transaction',
            amount: 100000,
            atMillis: _millis(2026, 12, 20),
          ),
          _doc(
            id: 't4',
            kind: 'transaction',
            amount: -120000,
            atMillis: _millis(2026, 12, 20),
          ),
        ],
        year: 2026,
        month: 12,
      );
      expect(summary.daysInMonth, 31);
      expect(summary.dailyOut[4], 70000);
      expect(summary.dailyOut[19], 120000);
      // Money in never counts as spending.
      expect(summary.dailyOut.where((v) => v != 0).length, 2);
      expect(summary.peakDay, 20);
    });

    test('empty month summarizes to zeros', () {
      final summary = summarizeMonthlySpending(
        [],
        year: 2026,
        month: 12,
      );
      expect(summary.totalIn, 0);
      expect(summary.totalOut, 0);
      expect(summary.net, 0);
      expect(summary.groups, isEmpty);
      expect(summary.transactionCount, 0);
      expect(summary.dailyOut.length, 31);
      expect(summary.dailyOut.every((v) => v == 0), isTrue);
      expect(summary.peakDay, 0);
    });
  });

  group('month arithmetic', () {
    test('addMonths rolls over year boundaries', () {
      expect(addMonths(DateTime(2026, 12, 1), 1), DateTime(2027, 1, 1));
      expect(addMonths(DateTime(2027, 1, 1), -1), DateTime(2026, 12, 1));
      expect(addMonths(DateTime(2026, 12, 1), -12), DateTime(2025, 12, 1));
      expect(addMonths(DateTime(2026, 10, 1), 2), DateTime(2026, 12, 1));
      expect(addMonths(DateTime(2026, 10, 1), 0), DateTime(2026, 10, 1));
    });

    test('daysInMonth follows the Gregorian calendar', () {
      expect(daysInMonth(2026, 2), 28);
      expect(daysInMonth(2024, 2), 29);
      expect(daysInMonth(2026, 12), 31);
      expect(daysInMonth(2026, 11), 30);
    });
  });

  group('reason reading', () {
    test('a document saved before reasons existed reads as no reason',
        () {
      final doc = _doc(
        id: 't1',
        kind: 'transaction',
        amount: -50000,
        atMillis: _millis(2026, 12, 5),
      );
      expect(reportReasonOf(doc), '');
      expect(ReportTransaction.fromDocument(doc).reason, '');
    });
  });

  group('formatMonthYear', () {
    test('formats the month with locale digits and calendar', () {
      expect(formatMonthYear(DateTime(2026, 12, 15), 'en'), '2026/12');
      // 1 October 2026 is 9 Mehr 1405 (R-117).
      expect(formatMonthYear(DateTime(2026, 10, 1), 'fa'), '۱۴۰۵/۰۷');
      expect(formatMonthYear(DateTime(2027, 1, 31), 'en'), '2027/01');
    });
  });
}
