import 'ledger_store.dart';

/// Monthly spending report data (R-087).
///
/// Pure functions over ledger documents: totals in/out for one month,
/// transactions grouped by reason, and daily spending for the chart.
/// Only 'transaction' documents count as spending. 'opening' and
/// 'adjustment' documents are bookkeeping — the opening balance and
/// the bank-wins correction (R-032, R-037) — not money in or out, so
/// they are excluded from every total, group and chart bar here.
///
/// A transaction's reason comes from the R-088 `reason` field of
/// [LedgerDocument] ('' means no reason). This file only reads it,
/// never writes it, and never changes the model: documents saved
/// before reasons existed read as no reason through the field's
/// fromJson default.
class ReportTransaction {
  const ReportTransaction({
    required this.amountToman,
    required this.createdAtMillis,
    this.reason = '',
    this.kind = 'transaction',
    this.isOwnTransfer = false,
  });

  /// Builds the report view of one ledger document. Only the fields
  /// the report reads are copied; nothing is written back.
  factory ReportTransaction.fromDocument(LedgerDocument doc) {
    return ReportTransaction(
      amountToman: doc.amountToman,
      createdAtMillis: doc.createdAtMillis,
      reason: reportReasonOf(doc),
      kind: doc.kind,
      isOwnTransfer: doc.isOwnTransfer,
    );
  }

  /// True when this transaction only moved money between the owner's
  /// own accounts (R-118): excluded from every total and group here.
  final bool isOwnTransfer;

  /// Signed amount in Toman: positive is money in, negative is money
  /// out. Amounts are stored as Latin digits (R-064); formatting
  /// happens at the call site, never here.
  final int amountToman;

  /// Epoch milliseconds of the transaction, in local time.
  final int createdAtMillis;

  /// The reason the owner gave the transaction (R-088); '' means the
  /// transaction has no reason.
  final String reason;

  /// Ledger kind: 'transaction', 'opening' or 'adjustment'. Only
  /// 'transaction' counts as spending.
  final String kind;
}

/// Reads the reason of a ledger document (R-088 field `reason`).
/// Documents saved before reasons existed read as no reason ('')
/// through the field's fromJson default.
String reportReasonOf(LedgerDocument doc) {
  return doc.reason;
}

/// One reason group of a monthly report: the transactions that share
/// a reason, with their totals and count.
class ReasonGroup {
  const ReasonGroup({
    required this.reason,
    required this.totalIn,
    required this.totalOut,
    required this.count,
  });

  /// The reason, or '' for the "No reason" group.
  final String reason;

  /// Sum of the positive amounts in the group (>= 0).
  final int totalIn;

  /// Sum of the negative amounts in the group (<= 0).
  final int totalOut;

  /// Number of transactions in the group.
  final int count;

  /// Net total of the group: money in plus money out (signed).
  int get total => totalIn + totalOut;
}

/// The spending report for one calendar month.
class MonthlySpending {
  const MonthlySpending({
    required this.year,
    required this.month,
    required this.totalIn,
    required this.totalOut,
    required this.groups,
    required this.dailyOut,
    required this.transactionCount,
    this.ownTransferCount = 0,
    this.ownTransferNet = 0,
  });

  final int year;
  final int month;

  /// Sum of the positive transaction amounts in the month (>= 0).
  final int totalIn;

  /// Sum of the negative transaction amounts in the month (<= 0).
  final int totalOut;

  /// Reason groups, biggest net total first; ties broken by reason so
  /// the order is stable.
  final List<ReasonGroup> groups;

  /// Money out per day of the month, as positive magnitudes:
  /// `dailyOut[day - 1]` is the spending on that day. Days with no
  /// spending are 0. The list has one entry per day of the month.
  final List<int> dailyOut;

  /// Number of transactions in the month.
  final int transactionCount;

  /// Own-account transfers in the month (R-118): excluded from every
  /// total above, reported as their own line. The net of an
  /// own-transfer month is 0 by construction — the same money leaves
  /// one account and enters another — but a part-marked transfer can
  /// net non-zero within one month.
  final int ownTransferCount;
  final int ownTransferNet;

  /// Net total of the month: money in plus money out (signed).
  int get net => totalIn + totalOut;

  /// Number of days in the month.
  int get daysInMonth => dailyOut.length;

  /// The day of the month with the most spending (1-based), or 0
  /// when nothing was spent.
  int get peakDay {
    var peak = 0;
    var peakValue = 0;
    for (var i = 0; i < dailyOut.length; i++) {
      if (dailyOut[i] > peakValue) {
        peakValue = dailyOut[i];
        peak = i + 1;
      }
    }
    return peak;
  }
}

/// Number of days in [month] of [year] (Gregorian calendar, the same
/// calendar the app uses for every date).
int daysInMonth(int year, int month) {
  final firstOfNext = month == 12
      ? DateTime(year + 1, 1, 1)
      : DateTime(year, month + 1, 1);
  return firstOfNext.subtract(const Duration(days: 1)).day;
}

/// The first day of the month [delta] months away from [month]
/// (negative goes backwards). Rolls over year boundaries: December
/// plus one is January of the next year.
DateTime addMonths(DateTime month, int delta) {
  final total = (month.year * 12 + (month.month - 1)) + delta;
  final year = total ~/ 12;
  final monthOfYear = total % 12 + 1;
  return DateTime(year, monthOfYear, 1);
}

/// Summarizes the spending of one calendar month from [documents].
///
/// Only 'transaction' documents dated in that month count; 'opening'
/// and 'adjustment' documents are excluded, as are transactions from
/// any other month. Transactions with no reason (reason '') are
/// grouped together under the '' group, shown as "No reason".
MonthlySpending summarizeMonthlySpending(
  List<LedgerDocument> documents, {
  required int year,
  required int month,
}) {
  return summarizeReportTransactions(
    documents.map(ReportTransaction.fromDocument).toList(),
    year: year,
    month: month,
  );
}

/// Same summary over already-adapted [ReportTransaction]s, so the
/// grouping and totals are testable without a ledger store.
MonthlySpending summarizeReportTransactions(
  List<ReportTransaction> transactions, {
  required int year,
  required int month,
}) {
  final days = daysInMonth(year, month);
  final dailyOut = List<int>.filled(days, 0);
  var totalIn = 0;
  var totalOut = 0;
  var count = 0;
  var ownCount = 0;
  var ownNet = 0;
  final byReason = <String, _GroupAccumulator>{};
  for (final transaction in transactions) {
    if (transaction.kind != 'transaction') {
      continue;
    }
    final date = DateTime.fromMillisecondsSinceEpoch(
      transaction.createdAtMillis,
    ).toLocal();
    if (date.year != year || date.month != month) {
      continue;
    }
    // R-118: own-account transfers are excluded from every total,
    // group and chart bar; they are summarised separately instead.
    if (transaction.isOwnTransfer) {
      ownCount++;
      ownNet += transaction.amountToman;
      continue;
    }
    count++;
    final amount = transaction.amountToman;
    if (amount >= 0) {
      totalIn += amount;
    } else {
      totalOut += amount;
      dailyOut[date.day - 1] += -amount;
    }
    // R-118: the grouping key is the NORMALIZED reason, so 'خرید',
    // 'خرید ' and a Persian-digit variant form one group.
    final group = byReason.putIfAbsent(
      normalizeReason(transaction.reason),
      () => _GroupAccumulator(),
    );
    group.add(amount);
  }
  final groups = byReason.entries.map((entry) {
    return ReasonGroup(
      reason: entry.key,
      totalIn: entry.value.totalIn,
      totalOut: entry.value.totalOut,
      count: entry.value.count,
    );
  }).toList();
  groups.sort((a, b) {
    final byTotal = b.total.abs().compareTo(a.total.abs());
    if (byTotal != 0) {
      return byTotal;
    }
    return a.reason.compareTo(b.reason);
  });
  return MonthlySpending(
    year: year,
    month: month,
    totalIn: totalIn,
    totalOut: totalOut,
    groups: groups,
    dailyOut: dailyOut,
    transactionCount: count,
    ownTransferCount: ownCount,
    ownTransferNet: ownNet,
  );
}

class _GroupAccumulator {
  var totalIn = 0;
  var totalOut = 0;
  var count = 0;

  void add(int amount) {
    count++;
    if (amount >= 0) {
      totalIn += amount;
    } else {
      totalOut += amount;
    }
  }
}
