/// Monthly Jalali report (step 5.8, R-026/R-029/R-031/R-045).
///
/// Every total is summed in exact Rial and converted to integer
/// Toman once at display, so a report total can differ by a Toman
/// from summing the displayed rows (the page explains this,
/// R-045). Month boundaries are Jalali months in Asia/Tehran
/// wall time. Classification matches the Home monthly summary
/// (step 5.6/5.7): hidden accounts stay out, system balance
/// adjustments and internal-transfer legs are neither income nor
/// expense (shown separately), and a separately labeled fee is
/// always an expense.
library;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import 'banks.dart';
import 'sms_parser.dart' show TxDirection;

/// A Jalali year-month the report can show.
class ReportMonth {
  const ReportMonth(this.year, this.month);

  factory ReportMonth.current([DateTime? nowUtc]) {
    final j = jalaliMonthOf(nowUtc ?? DateTime.now().toUtc());
    return ReportMonth(j.year, j.month);
  }

  final int year;
  final int month;

  String get monthName => JalaliDate.monthNames[month - 1];
  String get label => '$monthName ${toPersianDigits('$year')}';
  int get days => jalaliMonthDays(year, month);

  ReportMonth get previous =>
      month == 1 ? ReportMonth(year - 1, 12) : ReportMonth(year, month - 1);
  ReportMonth get next =>
      month == 12 ? ReportMonth(year + 1, 1) : ReportMonth(year, month + 1);

  bool isAfter(ReportMonth other) =>
      year > other.year || (year == other.year && month > other.month);

  ({DateTime startUtc, DateTime endUtc}) get range =>
      jalaliMonthRangeUtc(year, month);

  @override
  bool operator ==(Object other) =>
      other is ReportMonth && other.year == year && other.month == month;

  @override
  int get hashCode => Object.hash(year, month);
}

/// One category's share of the month's income or expense.
class CategorySlice {
  const CategorySlice({
    required this.name,
    required this.amountRial,
    required this.count,
    required this.share,
  });

  final String name;
  final int amountRial;
  final int count;

  /// Fraction of the matching income/expense total, 0..1.
  final double share;
}

/// One account's month.
class AccountSlice {
  const AccountSlice({
    required this.account,
    required this.bank,
    required this.incomeRial,
    required this.expenseRial,
    required this.count,
  });

  final BankAccount account;
  final BankInfo bank;
  final int incomeRial;
  final int expenseRial;
  final int count;

  int get netRial => incomeRial - expenseRial;

  String get title {
    final custom = account.displayName?.trim();
    return (custom == null || custom.isEmpty) ? bank.name : custom;
  }
}

/// One merchant's expense total.
class MerchantSlice {
  const MerchantSlice({
    required this.name,
    required this.amountRial,
    required this.count,
  });

  final String name;
  final int amountRial;
  final int count;
}

/// Income/expense of one Jalali day, for the daily chart.
class DaySlice {
  const DaySlice(this.day, this.incomeRial, this.expenseRial);
  final int day;
  final int incomeRial;
  final int expenseRial;
}

/// The whole report for one month, all amounts exact Rial.
class MonthlyReport {
  const MonthlyReport({
    required this.month,
    required this.incomeRial,
    required this.expenseRial,
    required this.feesRial,
    required this.transactionCount,
    required this.expenseCategories,
    required this.incomeCategories,
    required this.accounts,
    required this.topMerchants,
    required this.daily,
    required this.internalTransferRial,
    required this.internalTransferCount,
    required this.adjustmentNetRial,
    required this.adjustmentCount,
    required this.previousIncomeRial,
    required this.previousExpenseRial,
  });

  final ReportMonth month;
  final int incomeRial;

  /// Positive; includes labeled fees.
  final int expenseRial;
  final int feesRial;
  final int transactionCount;
  final List<CategorySlice> expenseCategories;
  final List<CategorySlice> incomeCategories;
  final List<AccountSlice> accounts;
  final List<MerchantSlice> topMerchants;

  /// One entry per day of the month, day 1 first.
  final List<DaySlice> daily;

  /// One side of the marked internal-transfer pairs (the credit
  /// legs), so the moved money is not double-counted.
  final int internalTransferRial;
  final int internalTransferCount;

  /// Signed sum of system balance adjustments (R-041).
  final int adjustmentNetRial;
  final int adjustmentCount;

  final int previousIncomeRial;
  final int previousExpenseRial;

  int get netRial => incomeRial - expenseRial;
  int get previousNetRial => previousIncomeRial - previousExpenseRial;

  bool get isEmpty =>
      transactionCount == 0 &&
      internalTransferCount == 0 &&
      adjustmentCount == 0;

  /// Percent change vs the previous month; null when the previous
  /// month had none of it (a percent would be meaningless).
  double? get incomeChangePercent =>
      _percentChange(previousIncomeRial, incomeRial);
  double? get expenseChangePercent =>
      _percentChange(previousExpenseRial, expenseRial);

  static double? _percentChange(int previous, int current) =>
      previous == 0 ? null : (current - previous) / previous * 100;
}

class _Totals {
  var income = 0;
  var expense = 0;
}

/// Pure report computation over already-loaded rows, so the
/// hand-computed fixture test needs no database. [transactions]
/// may span the previous month too; rows outside both months and
/// rows of hidden/archived accounts are ignored.
MonthlyReport computeMonthlyReport({
  required ReportMonth month,
  required List<BankTransaction> transactions,
  required List<BankAccount> accounts,
  required List<TxCategory> categories,
}) {
  final visibleAccounts = [
    for (final a in accounts)
      if (!a.hidden && !a.archived) a,
  ];
  final visibleIds = {for (final a in visibleAccounts) a.id};
  final categoryNames = {for (final c in categories) c.id: c.name};
  final range = month.range;
  final prevRange = month.previous.range;

  var income = 0, expense = 0, fees = 0, count = 0;
  var transferRial = 0, adjustmentNet = 0, adjustmentCount = 0;
  final transferGroups = <String>{};
  final expenseByCategory = <String, _Totals>{};
  final incomeByCategory = <String, _Totals>{};
  final byAccount = <String, _Totals>{};
  final accountCounts = <String, int>{};
  final merchants = <String, _Totals>{};
  final merchantCounts = <String, int>{};
  final dailyIncome = List<int>.filled(month.days, 0);
  final dailyExpense = List<int>.filled(month.days, 0);
  final previous = _Totals();

  void addCategory(
    Map<String, _Totals> map,
    String? categoryId,
    int amount, {
    String fallback = 'بدون دسته',
  }) {
    final name = categoryId == null
        ? fallback
        : (categoryNames[categoryId] ?? fallback);
    final slice = map.putIfAbsent(name, _Totals.new);
    slice.income += amount;
    slice.expense += 1; // reused as the row count for slices
  }

  for (final tx in transactions) {
    if (tx.deletedAt != null || !visibleIds.contains(tx.accountId)) {
      continue;
    }
    final at = tx.inTextAt ?? tx.occurredAt;
    final inMonth = !at.isBefore(range.startUtc) && at.isBefore(range.endUtc);
    final inPrevious =
        !at.isBefore(prevRange.startUtc) && at.isBefore(prevRange.endUtc);
    if (!inMonth && !inPrevious) continue;

    final credit = tx.direction == TxDirection.credit.name;
    final fee = tx.feeRial ?? 0;

    // Amounts this row contributes to income/expense, under the
    // same rules as the Home summary: adjustments and transfer
    // legs are neither, a labeled fee always is expense.
    var rowIncome = 0, rowExpense = 0;
    if (tx.source == 'adjustment') {
      if (inMonth) {
        adjustmentNet += credit ? tx.amountRial : -tx.amountRial;
        adjustmentCount++;
      }
      continue;
    }
    if (tx.transferGroupId != null) {
      if (inMonth) {
        transferGroups.add(tx.transferGroupId!);
        if (credit) transferRial += tx.amountRial;
      }
      if (!credit) rowExpense = fee;
    } else if (credit) {
      rowIncome = tx.amountRial;
    } else {
      rowExpense = tx.amountRial + fee;
    }

    if (inPrevious) {
      previous.income += rowIncome;
      previous.expense += rowExpense;
      continue;
    }

    income += rowIncome;
    expense += rowExpense;
    if (!credit) fees += fee;
    if (rowIncome > 0 || rowExpense > 0) count++;

    final day = jalaliFromGregorian(at.toUtc().add(tehranOffset)).day;
    if (day >= 1 && day <= month.days) {
      dailyIncome[day - 1] += rowIncome;
      dailyExpense[day - 1] += rowExpense;
    }

    final accountTotals = byAccount.putIfAbsent(tx.accountId, _Totals.new);
    accountTotals.income += rowIncome;
    accountTotals.expense += rowExpense;
    if (rowIncome > 0 || rowExpense > 0) {
      accountCounts[tx.accountId] = (accountCounts[tx.accountId] ?? 0) + 1;
    }

    if (rowIncome > 0) {
      addCategory(incomeByCategory, tx.categoryId, rowIncome);
    }
    if (rowExpense > 0) {
      // A transfer leg's fee is not the neutral transfer category;
      // it gets its own honest bucket so slices sum to expense.
      addCategory(
        expenseByCategory,
        tx.transferGroupId != null ? null : tx.categoryId,
        rowExpense,
        fallback: tx.transferGroupId != null
            ? 'کارمزد انتقال داخلی'
            : 'بدون دسته',
      );
    }
    final merchant = tx.merchant?.trim();
    if (!credit &&
        tx.transferGroupId == null &&
        merchant != null &&
        merchant.isNotEmpty) {
      final slice = merchants.putIfAbsent(merchant, _Totals.new);
      slice.expense += rowExpense;
      merchantCounts[merchant] = (merchantCounts[merchant] ?? 0) + 1;
    }
  }

  List<CategorySlice> slices(Map<String, _Totals> map, int total) {
    final list = [
      for (final entry in map.entries)
        CategorySlice(
          name: entry.key,
          amountRial: entry.value.income,
          count: entry.value.expense,
          share: total == 0 ? 0 : entry.value.income / total,
        ),
    ]..sort((a, b) => b.amountRial.compareTo(a.amountRial));
    return list;
  }

  final accountSlices = [
    for (final account in visibleAccounts)
      if (byAccount.containsKey(account.id))
        AccountSlice(
          account: account,
          bank: bankInfoOf(account.bank),
          incomeRial: byAccount[account.id]!.income,
          expenseRial: byAccount[account.id]!.expense,
          count: accountCounts[account.id] ?? 0,
        ),
  ]..sort((a, b) => b.expenseRial.compareTo(a.expenseRial));

  final merchantSlices = [
    for (final entry in merchants.entries)
      MerchantSlice(
        name: entry.key,
        amountRial: entry.value.expense,
        count: merchantCounts[entry.key] ?? 0,
      ),
  ]..sort((a, b) => b.amountRial.compareTo(a.amountRial));

  return MonthlyReport(
    month: month,
    incomeRial: income,
    expenseRial: expense,
    feesRial: fees,
    transactionCount: count,
    expenseCategories: slices(expenseByCategory, expense),
    incomeCategories: slices(incomeByCategory, income),
    accounts: accountSlices,
    topMerchants: merchantSlices.take(5).toList(),
    daily: [
      for (var d = 1; d <= month.days; d++)
        DaySlice(d, dailyIncome[d - 1], dailyExpense[d - 1]),
    ],
    internalTransferRial: transferRial,
    internalTransferCount: transferGroups.length,
    adjustmentNetRial: adjustmentNet,
    adjustmentCount: adjustmentCount,
    previousIncomeRial: previous.income,
    previousExpenseRial: previous.expense,
  );
}

class MonthlyReportService {
  MonthlyReportService(this._db);

  final LocketDatabase _db;

  Future<MonthlyReport> load(ReportMonth month) async {
    final accounts = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.deletedAt.isNull())).get();
    final categories = await (_db.select(
      _db.txCategories,
    )..where((t) => t.deletedAt.isNull())).get();
    final from = month.previous.range.startUtc;
    final to = month.range.endUtc;
    final transactions =
        await (_db.select(_db.bankTransactions)..where(
              (t) =>
                  t.deletedAt.isNull() &
                  (t.inTextAt.isBiggerOrEqualValue(from) |
                      (t.inTextAt.isNull() &
                          t.occurredAt.isBiggerOrEqualValue(from))) &
                  (t.inTextAt.isSmallerThanValue(to) |
                      (t.inTextAt.isNull() &
                          t.occurredAt.isSmallerThanValue(to))),
            ))
            .get();
    return computeMonthlyReport(
      month: month,
      transactions: transactions,
      accounts: accounts,
      categories: categories,
    );
  }
}
