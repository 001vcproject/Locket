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
    this.balanceTrendRial = const [],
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

  /// Daily total-balance points (exact Rial), oldest first,
  /// ending at [totalRial]; empty with no accounts (R-090).
  final List<int> balanceTrendRial;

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
  final jalali = jalaliMonthOf(nowUtc);
  final range = jalaliMonthRangeUtc(jalali.year, jalali.month);
  return (
    startUtc: range.startUtc,
    endUtc: range.endUtc,
    monthName: jalali.monthName,
  );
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
    // Step 10.2: bounded SQL instead of loading every
    // transaction. Home + Accounts both watch this snapshot and
    // tableUpdates fires per written row during sync/import, so
    // the old full-table load ran back-to-back at unlock and on
    // every SMS. Recent-5 per account, month sums aggregated in
    // SQL, counts grouped in SQL.
    final accounts = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.deletedAt.isNull() & t.archived.equals(false))).get();

    final recentByAccount = <String, List<BankTransaction>>{};
    for (final account in accounts) {
      recentByAccount[account.id] =
          await (_db.select(_db.bankTransactions)
                ..where(
                  (t) => t.accountId.equals(account.id) & t.deletedAt.isNull(),
                )
                ..orderBy([
                  (t) => OrderingTerm(
                    expression: t.chainSeq.isNotNull(),
                    mode: OrderingMode.desc,
                  ),
                  (t) => OrderingTerm.desc(t.chainSeq),
                  (t) => OrderingTerm(
                    expression: const CustomExpression<int>(
                      'coalesce(in_text_at, occurred_at)',
                    ),
                    mode: OrderingMode.desc,
                  ),
                ])
                ..limit(5))
              .get();
    }

    final openRows = await _db
        .customSelect(
          'SELECT account_id AS aid, COUNT(*) AS c '
          'FROM balance_discrepancies '
          "WHERE status = 'open' AND deleted_at IS NULL "
          'GROUP BY account_id;',
        )
        .get();
    final openByAccount = {
      for (final r in openRows) r.read<String>('aid'): r.read<int>('c'),
    };
    final pendingRow = await _db
        .customSelect(
          "SELECT COUNT(*) AS c FROM sms_senders WHERE status = 'pending';",
        )
        .getSingle();
    final pendingCount = pendingRow.read<int>('c');

    AccountView view(BankAccount account) => AccountView(
      account: account,
      bank: bankInfoOf(account.bank),
      recent: recentByAccount[account.id] ?? const [],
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
    final visibleIds = [for (final v in visible) v.account.id];
    if (visibleIds.isNotEmpty) {
      final placeholders = List.filled(visibleIds.length, '?').join(',');
      final rows = await _db
          .customSelect(
            'SELECT direction AS dir, '
            '(transfer_group_id IS NOT NULL) AS internal, '
            'COALESCE(SUM(amount_rial), 0) AS amount, '
            'COALESCE(SUM(fee_rial), 0) AS fee '
            'FROM bank_transactions '
            'WHERE deleted_at IS NULL AND source <> ? '
            'AND account_id IN ($placeholders) '
            'AND coalesce(in_text_at, occurred_at) >= ? '
            'AND coalesce(in_text_at, occurred_at) < ? '
            'GROUP BY direction, internal;',
            variables: [
              const Variable<String>('adjustment'),
              for (final id in visibleIds) Variable<String>(id),
              Variable<int>(bounds.startUtc.millisecondsSinceEpoch ~/ 1000),
              Variable<int>(bounds.endUtc.millisecondsSinceEpoch ~/ 1000),
            ],
          )
          .get();
      for (final row in rows) {
        final credit = row.read<String>('dir') == TxDirection.credit.name;
        final internal = row.read<int>('internal') != 0;
        if (internal) {
          // Internal transfer: neither leg is income/expense
          // (R-025); only a separate fee still counts.
          if (!credit) expense += row.read<int>('fee');
        } else if (credit) {
          income += row.read<int>('amount');
        } else {
          expense += row.read<int>('amount') + row.read<int>('fee');
        }
      }
    }

    final recentAll =
        [
          for (final v in visible)
            for (final tx in v.recent) RecentTransaction(tx, v),
        ]..sort((a, b) {
          final atA = a.transaction.inTextAt ?? a.transaction.occurredAt;
          final atB = b.transaction.inTextAt ?? b.transaction.occurredAt;
          return atB.compareTo(atA);
        });

    // R-090 balance trend: daily net change over the last 30
    // days from real transactions, walked back from today's
    // total so the last point is the authoritative balance.
    var trend = const <int>[];
    if (visibleIds.isNotEmpty) {
      final nowUtc = now ?? DateTime.now().toUtc();
      final startSec = nowUtc.millisecondsSinceEpoch ~/ 1000 - 30 * 86400;
      final rows = await _db
          .customSelect(
            'SELECT CAST(coalesce(in_text_at, occurred_at) / 86400 AS INTEGER) AS day, '
            "SUM(CASE WHEN direction = 'credit' THEN amount_rial "
            'ELSE -(amount_rial + coalesce(fee_rial, 0)) END) AS net '
            'FROM bank_transactions WHERE deleted_at IS NULL '
            'AND account_id IN (${List.filled(visibleIds.length, '?').join(',')}) '
            'AND coalesce(in_text_at, occurred_at) >= ? '
            'GROUP BY day ORDER BY day;',
            variables: [
              for (final id in visibleIds) Variable<String>(id),
              Variable<int>(startSec),
            ],
          )
          .get();
      final nets = [for (final r in rows) r.read<int>('net')];
      var running = totalRial - nets.fold<int>(0, (a, b) => a + b);
      trend = [running, for (final n in nets) running += n];
      if (trend.length < 2) trend = [totalRial, totalRial];
    }

    return AccountingSnapshot(
      balanceTrendRial: trend,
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
      pendingSenders: pendingCount,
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

  /// Owner assigns an account to a bank (R-084, e.g. an
  /// unknown-bank card he recognizes). If that bank already has
  /// an account for the same tail/sender, transactions merge
  /// into it and the emptied card is removed; otherwise the card
  /// is simply relabelled. Sender registry follows.
  Future<void> assignBank(String accountId, String bankId) async {
    final account = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.id.equals(accountId))).getSingleOrNull();
    if (account == null || account.bank == bankId) return;
    final now = DateTime.now().toUtc();
    final targetId = account.accountTail != null
        ? 'account:$bankId:${account.accountTail}'
        : 'account:$bankId:sender:${account.senderId ?? accountId}';
    final target = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.id.equals(targetId))).getSingleOrNull();
    if (target == null || target.id == accountId) {
      await _write(accountId, BankAccountsCompanion(bank: Value(bankId)));
    } else {
      await (_db.update(
        _db.bankTransactions,
      )..where((t) => t.accountId.equals(accountId))).write(
        BankTransactionsCompanion(
          accountId: Value(target.id),
          updatedAt: Value(now),
        ),
      );
      await (_db.delete(
        _db.bankAccounts,
      )..where((t) => t.id.equals(accountId))).go();
    }
    if (account.senderId != null) {
      await (_db.update(
        _db.smsSenders,
      )..where((t) => t.senderId.equals(account.senderId!))).write(
        SmsSendersCompanion(bank: Value(bankId), updatedAt: Value(now)),
      );
    }
    await ReconciliationService(_db).reconcileAll(fullHistory: true);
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
