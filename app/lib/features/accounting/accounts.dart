/// Real accounts data for Home + the Accounts tab (step 5.6).
///
/// Everything here reads the encrypted database: accounts and
/// transactions recorded from approved-sender bank SMS (steps
/// 5.3-5.5). Money stays exact Rial end to end; totals are summed
/// in Rial and converted to integer Toman once at display
/// (R-029/R-031/R-045). Only the masked tail exists to show
/// (R-047), so cards render •••• groups plus the tail honestly
/// instead of inventing a full number.
library;

import 'dart:async';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/settings.dart';
import 'banks.dart';
import 'reconciliation.dart';
import 'sms_parser.dart';
import 'transactions.dart';

/// One bank account with everything its card renders.
class AccountView {
  const AccountView({
    required this.account,
    required this.bank,
    required this.recent,
    required this.openDiscrepancies,
  });

  final BankAccount account;
  final BankInfo bank;

  /// Newest transactions first (chain order when reconciled).
  final List<BankTransaction> recent;
  final int openDiscrepancies;

  String get title {
    final custom = account.displayName?.trim();
    return (custom == null || custom.isEmpty) ? bank.name : custom;
  }

  int get balanceRial => account.balanceRial ?? 0;
  bool get hasBalance => account.balanceRial != null;

  /// Card number line: only the masked tail is stored (R-047), so
  /// the leading groups stay masked even when amounts are shown.
  /// Latin digits, grouped like a real card.
  String get cardNumberLine {
    final tail = account.accountTail;
    return tail == null ? '•••• •••• •••• ••••' : '•••• •••• •••• $tail';
  }

  String get tailLine {
    final tail = account.accountTail;
    return tail == null ? 'حساب بانکی' : 'حساب •••• $tail';
  }
}

/// Current Jalali month totals in exact Rial. System balance
/// adjustments are not income or expense and stay out; marked
/// internal-transfer legs stay out on both sides (step 5.7,
/// R-025), though a separately labeled fee on the debit leg is
/// still a real expense.
class MonthSummary {
  const MonthSummary({
    required this.monthName,
    required this.incomeRial,
    required this.expenseRial,
  });

  final String monthName;
  final int incomeRial;

  /// Positive amount; display negates it.
  final int expenseRial;
  int get netRial => incomeRial - expenseRial;
}

/// A transaction with the account it belongs to, for Home recent.
class RecentTransaction {
  const RecentTransaction(this.transaction, this.account);
  final BankTransaction transaction;
  final AccountView account;

  bool get isCredit => transaction.direction == TxDirection.credit.name;
  int get signedRial =>
      isCredit ? transaction.amountRial : -transaction.amountRial;
  String get title => transactionTitle(transaction);
}

/// Everything Home and Accounts render, from one database read.
class AccountingSnapshot {
  const AccountingSnapshot({
    required this.visible,
    required this.hidden,
    required this.totalRial,
    required this.countedAccounts,
    required this.month,
    required this.recent,
    required this.pendingSenders,
  });

  /// Cards in the accordion (not hidden, not archived).
  final List<AccountView> visible;

  /// Owner-hidden cards, shown in their own section to unhide.
  final List<AccountView> hidden;

  /// Exact-Rial sum of counted visible balances; converted to
  /// Toman once at display (R-045).
  final int totalRial;
  final int countedAccounts;
  final MonthSummary month;
  final List<RecentTransaction> recent;
  final int pendingSenders;

  bool get hasAccounts => visible.isNotEmpty || hidden.isNotEmpty;
}

/// Persian title for a recorded transaction: merchant first, then
/// the SMS description, then the type hint, then direction.
String transactionTitle(BankTransaction tx) {
  if (tx.transferGroupId != null) return 'انتقال داخلی';
  final merchant = tx.merchant?.trim();
  if (merchant != null && merchant.isNotEmpty) return merchant;
  final description = tx.description?.trim();
  if (description != null && description.isNotEmpty) return description;
  if (tx.source == 'adjustment') return 'اصلاح موجودی';
  return switch (tx.typeHint) {
    'salary' => 'واریز حقوق',
    'pension' => 'واریز مستمری',
    'dividend' => 'سود سهام',
    'purchase' => 'خرید فروشگاهی',
    'internetPurchase' => 'خرید اینترنتی',
    'transfer' => 'انتقال',
    'fee' => 'کارمزد',
    'deposit' => 'واریز',
    'withdrawal' => 'برداشت',
    _ =>
      tx.direction == TxDirection.credit.name ? 'واریز بانکی' : 'برداشت بانکی',
  };
}

/// Jalali month bounds as UTC instants in Asia/Tehran wall time
/// (UTC+03:30, no DST since 2022; same offset as SMS stamps).
({DateTime startUtc, DateTime endUtc, String monthName}) jalaliMonthBounds(
  DateTime nowUtc,
) {
  const tehran = Duration(hours: 3, minutes: 30);
  final wall = nowUtc.toUtc().add(tehran);
  final jalali = jalaliFromGregorian(wall);
  final start = gregorianFromJalali(JalaliDate(jalali.year, jalali.month, 1))
      .subtract(tehran);
  final next = jalali.month == 12
      ? JalaliDate(jalali.year + 1, 1, 1)
      : JalaliDate(jalali.year, jalali.month + 1, 1);
  final end = gregorianFromJalali(next).subtract(tehran);
  return (startUtc: start, endUtc: end, monthName: jalali.monthName);
}

class AccountsService {
  AccountsService(this._db);

  final LocketDatabase _db;

  /// Live snapshot: re-reads whenever accounts, transactions,
  /// discrepancies or senders change, so approving a sender or a
  /// new SMS updates Home and Accounts without a manual refresh.
  Stream<AccountingSnapshot> watch() async* {
    yield await load();
    await for (final _ in _db.tableUpdates(
      TableUpdateQuery.onAllTables([
        _db.bankAccounts,
        _db.bankTransactions,
        _db.balanceDiscrepancies,
        _db.smsSenders,
      ]),
    )) {
      yield await load();
    }
  }

  Future<AccountingSnapshot> load({DateTime? now}) async {
    final accounts = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.deletedAt.isNull() & t.archived.equals(false))).get();
    final transactions = await (_db.select(
      _db.bankTransactions,
    )..where((t) => t.deletedAt.isNull())).get();
    final openDiscrepancies = await (_db.select(
      _db.balanceDiscrepancies,
    )..where((t) => t.status.equals('open') & t.deletedAt.isNull())).get();
    final pending = await (_db.select(
      _db.smsSenders,
    )..where((t) => t.status.equals('pending'))).get();

    int effectiveAt(BankTransaction tx) =>
        (tx.inTextAt ?? tx.occurredAt).millisecondsSinceEpoch;

    final byAccount = <String, List<BankTransaction>>{};
    for (final tx in transactions) {
      byAccount.putIfAbsent(tx.accountId, () => []).add(tx);
    }
    for (final list in byAccount.values) {
      list.sort((a, b) {
        final seqA = a.chainSeq, seqB = b.chainSeq;
        if (seqA != null && seqB != null) return seqB.compareTo(seqA);
        return effectiveAt(b).compareTo(effectiveAt(a));
      });
    }
    final openByAccount = <String, int>{};
    for (final d in openDiscrepancies) {
      openByAccount[d.accountId] = (openByAccount[d.accountId] ?? 0) + 1;
    }

    AccountView view(BankAccount account) => AccountView(
      account: account,
      bank: bankInfoOf(account.bank),
      recent: (byAccount[account.id] ?? const []).take(5).toList(),
      openDiscrepancies: openByAccount[account.id] ?? 0,
    );

    // Biggest balance first, like the prototype's card order;
    // name breaks ties so the order is stable.
    int byBalance(AccountView a, AccountView b) {
      final byAmount = b.balanceRial.compareTo(a.balanceRial);
      return byAmount != 0 ? byAmount : a.title.compareTo(b.title);
    }

    final visible = [
      for (final a in accounts)
        if (!a.hidden) view(a),
    ]..sort(byBalance);
    final hidden = [
      for (final a in accounts)
        if (a.hidden) view(a),
    ]..sort(byBalance);

    var totalRial = 0;
    var counted = 0;
    for (final v in visible) {
      if (v.account.countedInTotal) {
        totalRial += v.balanceRial;
        counted++;
      }
    }

    final bounds = jalaliMonthBounds(now ?? DateTime.now().toUtc());
    var income = 0, expense = 0;
    final visibleIds = {for (final v in visible) v.account.id};
    for (final tx in transactions) {
      if (tx.source == 'adjustment') continue;
      if (!visibleIds.contains(tx.accountId)) continue;
      final at = tx.inTextAt ?? tx.occurredAt;
      if (at.isBefore(bounds.startUtc) || !at.isBefore(bounds.endUtc)) {
        continue;
      }
      if (tx.transferGroupId != null) {
        // Internal transfer: neither leg is income/expense
        // (R-025); only a separate fee still counts.
        if (tx.direction != TxDirection.credit.name) {
          expense += tx.feeRial ?? 0;
        }
        continue;
      }
      if (tx.direction == TxDirection.credit.name) {
        income += tx.amountRial;
      } else {
        expense += tx.amountRial + (tx.feeRial ?? 0);
      }
    }

    final viewById = {
      for (final v in [...visible, ...hidden]) v.account.id: v,
    };
    final recentAll =
        [
          for (final tx in transactions)
            if (viewById.containsKey(tx.accountId) &&
                !viewById[tx.accountId]!.account.hidden)
              RecentTransaction(tx, viewById[tx.accountId]!),
        ]..sort(
          (a, b) =>
              effectiveAt(b.transaction).compareTo(effectiveAt(a.transaction)),
        );

    return AccountingSnapshot(
      visible: visible,
      hidden: hidden,
      totalRial: totalRial,
      countedAccounts: counted,
      month: MonthSummary(
        monthName: bounds.monthName,
        incomeRial: income,
        expenseRial: expense,
      ),
      recent: recentAll.take(5).toList(),
      pendingSenders: pending.length,
    );
  }

  /// Card refresh: re-run reconciliation for every account (the
  /// balance chain is the source of truth, step 5.5) and report
  /// how many discrepancies are open afterwards. Importing newer
  /// SMS stays its own explicit action in Settings.
  Future<int> refresh() async {
    final service = ReconciliationService(_db);
    await service.reconcileAll();
    await TransactionsService(_db)
        .detectInternalTransfers(enabled: transferDetectSetting.value);
    return service.openCount();
  }

  Future<void> rename(String accountId, String? name) => _write(
    accountId,
    BankAccountsCompanion(
      displayName: Value(
        (name == null || name.trim().isEmpty) ? null : name.trim(),
      ),
    ),
  );

  Future<void> setHidden(String accountId, bool hidden) =>
      _write(accountId, BankAccountsCompanion(hidden: Value(hidden)));

  Future<void> setCountedInTotal(String accountId, bool counted) =>
      _write(accountId, BankAccountsCompanion(countedInTotal: Value(counted)));

  Future<void> setNotify(String accountId, bool notify) => _write(
    accountId,
    BankAccountsCompanion(notifyTransactions: Value(notify)),
  );

  Future<void> _write(String accountId, BankAccountsCompanion values) async {
    await (_db.update(_db.bankAccounts)..where((t) => t.id.equals(accountId)))
        .write(values.copyWith(updatedAt: Value(DateTime.now().toUtc())));
  }
}
