/// Transaction list/detail data + internal-transfer detection
/// (step 5.7, R-023/R-024/R-025).
///
/// The list reads recorded transactions from the encrypted
/// database (approved-sender SMS only, R-027), grouped by Jalali
/// day in Asia/Tehran time, with account/direction/category/
/// search filters and paging. Category picks persist and teach
/// the suggestion engine (categories.dart); suggestions are
/// proposals only and are never written without the owner.
///
/// Internal transfers: an outflow from one tracked account
/// matched with an equal inflow to another tracked account
/// within a short window is marked as one internal transfer and
/// leaves income/expense totals (R-025). Ambiguous matches (more
/// than one candidate leg) are never auto-marked, and a pair the
/// owner unmarked is never re-marked.
library;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import 'accounts.dart';
import 'banks.dart';
import 'categories.dart';
import 'sms_parser.dart';

/// List filters. [categoryId] uses the sentinel 'none' for
/// uncategorized; [direction] is 'credit'/'debit'.
class TxFilter {
  const TxFilter({
    this.accountId,
    this.direction,
    this.categoryId,
    this.query = '',
    this.onlyInternalTransfers = false,
  });

  final String? accountId;
  final String? direction;
  final String? categoryId;
  final String query;
  final bool onlyInternalTransfers;

  TxFilter copyWith({
    String? accountId,
    bool clearAccount = false,
    String? direction,
    bool clearDirection = false,
    String? categoryId,
    bool clearCategory = false,
    String? query,
    bool? onlyInternalTransfers,
  }) => TxFilter(
    accountId: clearAccount ? null : (accountId ?? this.accountId),
    direction: clearDirection ? null : (direction ?? this.direction),
    categoryId: clearCategory ? null : (categoryId ?? this.categoryId),
    query: query ?? this.query,
    onlyInternalTransfers: onlyInternalTransfers ?? this.onlyInternalTransfers,
  );
}

/// One list row: transaction + account + category + suggestion.
class TxRow {
  const TxRow({
    required this.tx,
    required this.account,
    required this.bank,
    this.category,
    this.suggestion,
    this.suggestionCategory,
  });

  final BankTransaction tx;
  final BankAccount account;
  final BankInfo bank;
  final TxCategory? category;
  final CategorySuggestion? suggestion;
  final TxCategory? suggestionCategory;

  bool get isCredit => tx.direction == TxDirection.credit.name;
  bool get isInternalTransfer => tx.transferGroupId != null;
  int get signedRial => isCredit ? tx.amountRial : -tx.amountRial;
  DateTime get effectiveAt => tx.inTextAt ?? tx.occurredAt;

  String get title =>
      isInternalTransfer ? 'انتقال داخلی' : transactionTitle(tx);
}

/// One Jalali day of rows, newest first.
class TxDayGroup {
  const TxDayGroup(this.label, this.rows);
  final String label;
  final List<TxRow> rows;
}

/// Tehran wall-clock Jalali day label: امروز / دیروز / «۳ دی ۱۴۰۵».
String jalaliDayLabel(DateTime utc, {DateTime? nowUtc}) {
  const tehran = Duration(hours: 3, minutes: 30);
  final wall = utc.toUtc().add(tehran);
  final nowWall = (nowUtc ?? DateTime.now().toUtc()).add(tehran);
  final day = DateTime.utc(wall.year, wall.month, wall.day);
  final today = DateTime.utc(nowWall.year, nowWall.month, nowWall.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'امروز';
  if (diff == 1) return 'دیروز';
  final jalali = jalaliFromGregorian(wall);
  return '${toPersianDigits('${jalali.day}')} ${jalali.monthName} '
      '${toPersianDigits('${jalali.year}')}';
}

/// Pure internal-transfer pairing (R-025). Returns pairs of
/// transaction ids (debit leg, credit leg) that match uniquely:
/// opposite directions, different own accounts, equal amount (or
/// debit = credit + its separately labeled fee, Appendix A.7),
/// within [window]. A leg with more than one candidate is
/// ambiguous and pairs with nothing. Already-paired,
/// owner-unmarked, system-adjustment and owner-categorized legs
/// are left alone.
List<(String, String)> pairInternalTransfers(
  List<BankTransaction> transactions, {
  Duration window = const Duration(hours: 48),
}) {
  bool eligible(BankTransaction tx) =>
      tx.source != 'adjustment' &&
      tx.transferGroupId == null &&
      !tx.transferRejected &&
      tx.deletedAt == null &&
      !(tx.categorySource == 'owner' &&
          tx.categoryId != internalTransferCategoryId);

  final debits = [
    for (final tx in transactions)
      if (eligible(tx) && tx.direction == TxDirection.debit.name) tx,
  ];
  final credits = [
    for (final tx in transactions)
      if (eligible(tx) && tx.direction == TxDirection.credit.name) tx,
  ];

  DateTime at(BankTransaction tx) => tx.inTextAt ?? tx.occurredAt;
  bool matches(BankTransaction debit, BankTransaction credit) {
    if (debit.accountId == credit.accountId) return false;
    final fee = debit.feeRial ?? 0;
    if (debit.amountRial != credit.amountRial &&
        debit.amountRial != credit.amountRial + fee) {
      return false;
    }
    return at(debit).difference(at(credit)).abs() <= window;
  }

  // Step 10.2: bucket credits by amount so pairing is linear
  // in practice; the old debit x credit scan was ~50M match
  // calls at 10k transactions, on the UI isolate, per list load.
  final creditsByAmount = <int, List<BankTransaction>>{};
  for (final c in credits) {
    creditsByAmount.putIfAbsent(c.amountRial, () => []).add(c);
  }
  final candidatesOfDebit = <String, List<BankTransaction>>{};
  final candidatesOfCredit = <String, List<BankTransaction>>{
    for (final c in credits) c.id: [],
  };
  for (final d in debits) {
    final fee = d.feeRial ?? 0;
    final pool = <BankTransaction>[
      ...?creditsByAmount[d.amountRial],
      if (fee != 0) ...?creditsByAmount[d.amountRial - fee],
    ];
    final found = [
      for (final c in pool)
        if (matches(d, c)) c,
    ];
    candidatesOfDebit[d.id] = found;
    for (final c in found) {
      candidatesOfCredit[c.id]!.add(d);
    }
  }

  final pairs = <(String, String)>[];
  final used = <String>{};
  for (final debit in debits) {
    final candidates = candidatesOfDebit[debit.id]!;
    if (candidates.length != 1) continue; // ambiguous: never guess
    final credit = candidates.single;
    if (candidatesOfCredit[credit.id]!.length != 1) continue;
    if (used.contains(debit.id) || used.contains(credit.id)) continue;
    used.addAll([debit.id, credit.id]);
    pairs.add((debit.id, credit.id));
  }
  return pairs;
}

class TransactionsService {
  TransactionsService(this._db);

  final LocketDatabase _db;

  CategoryService get categories => CategoryService(_db);

  /// One page of filtered rows, newest first. [suggest] gates
  /// suggestion chips (owner setting, R-024).
  Future<List<TxRow>> page(
    TxFilter filter, {
    int limit = 50,
    int offset = 0,
    bool suggest = true,
  }) async {
    // Step 10.2: without a search needle, paging is SQL
    // ORDER BY + LIMIT/OFFSET; the old code loaded and sorted
    // the whole table three times per list load. Search keeps
    // the normalized in-Dart match (Persian folding), debounced
    // by the page.
    if (normalizeFa(filter.query).isEmpty &&
        filterDigits(filter.query).isEmpty) {
      final query = _baseQuery(filter)
        ..orderBy([
          (t) => OrderingTerm(
            expression: const CustomExpression<int>(
              'coalesce(in_text_at, occurred_at)',
            ),
            mode: OrderingMode.desc,
          ),
          (t) => OrderingTerm.desc(t.id),
        ])
        ..limit(limit, offset: offset);
      return _decorate(await query.get(), suggest: suggest);
    }
    final rows = await _filtered(filter);
    final slice = rows.skip(offset).take(limit).toList();
    return _decorate(slice, suggest: suggest);
  }

  Future<int> count(TxFilter filter) async {
    if (normalizeFa(filter.query).isEmpty &&
        filterDigits(filter.query).isEmpty) {
      final count = _db.bankTransactions.id.count();
      final query = _db.selectOnly(_db.bankTransactions)
        ..addColumns([count])
        ..where(_whereClause(filter));
      final row = await query.getSingle();
      return row.read(count) ?? 0;
    }
    return (await _filtered(filter)).length;
  }

  Expression<bool> _whereClause(TxFilter filter) {
    final t = _db.bankTransactions;
    var where = t.deletedAt.isNull();
    if (filter.accountId != null) {
      where = where & t.accountId.equals(filter.accountId!);
    }
    if (filter.direction != null) {
      where = where & t.direction.equals(filter.direction!);
    }
    if (filter.onlyInternalTransfers) {
      where = where & t.transferGroupId.isNotNull();
    } else if (filter.categoryId == 'none') {
      where = where & t.categoryId.isNull() & t.transferGroupId.isNull();
    } else if (filter.categoryId != null) {
      where = where & t.categoryId.equals(filter.categoryId!);
    }
    return where;
  }

  SimpleSelectStatement<$BankTransactionsTable, BankTransaction> _baseQuery(
    TxFilter filter,
  ) => _db.select(_db.bankTransactions)..where((t) => _whereClause(filter));

  Future<List<BankTransaction>> _filtered(TxFilter filter) async {
    final all = await _baseQuery(filter).get();
    all.sort((a, b) {
      final atA = a.inTextAt ?? a.occurredAt;
      final atB = b.inTextAt ?? b.occurredAt;
      final byTime = atB.compareTo(atA);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });
    final needle = normalizeFa(filter.query);
    final digits = filterDigits(filter.query);
    if (needle.isEmpty && digits.isEmpty) return all;
    final accounts = await _accountMap();
    final categoryNames = {
      for (final c in await categories.all(includeHidden: true))
        c.id: normalizeFa(c.name),
    };
    return [
      for (final tx in all)
        if (_matchesSearch(tx, needle, digits, accounts, categoryNames)) tx,
    ];
  }

  bool _matchesSearch(
    BankTransaction tx,
    String needle,
    String digits,
    Map<String, BankAccount> accounts,
    Map<String, String> categoryNames,
  ) {
    final account = accounts[tx.accountId];
    final haystack = normalizeFa(
      [
        transactionTitle(tx),
        tx.merchant ?? '',
        tx.description ?? '',
        tx.reason ?? '',
        account == null ? '' : bankInfoOf(account.bank).name,
        account?.displayName ?? '',
        account?.accountTail ?? '',
        categoryNames[tx.categoryId] ?? '',
        if (tx.transferGroupId != null) 'انتقال داخلی',
      ].join(' '),
    );
    if (needle.isNotEmpty && haystack.contains(needle)) return true;
    // Amount search in Toman digits, Persian or Latin.
    return digits.isNotEmpty &&
        rialToToman(tx.amountRial).toString().contains(digits);
  }

  Future<Map<String, BankAccount>> _accountMap() async {
    final rows = await (_db.select(
      _db.bankAccounts,
    )..where((t) => t.deletedAt.isNull())).get();
    return {for (final a in rows) a.id: a};
  }

  Future<List<TxRow>> _decorate(
    List<BankTransaction> transactions, {
    required bool suggest,
  }) async {
    if (transactions.isEmpty) return const [];
    final accounts = await _accountMap();
    final categoryRows = await categories.all(includeHidden: true);
    final categoryById = {for (final c in categoryRows) c.id: c};
    final learnings = suggest
        ? await categories.learnings()
        : const <CategoryLearning>[];
    return [
      for (final tx in transactions)
        if (accounts[tx.accountId] != null)
          () {
            final suggestion =
                suggest &&
                    tx.categoryId == null &&
                    tx.transferGroupId == null &&
                    tx.source != 'adjustment'
                ? suggestCategory(
                    tx: tx,
                    learnings: learnings,
                    categoryKinds: {
                      for (final c in categoryRows)
                        c.id: categoryKindOf(c.kind),
                    },
                  )
                : null;
            return TxRow(
              tx: tx,
              account: accounts[tx.accountId]!,
              bank: bankInfoOf(accounts[tx.accountId]!.bank),
              category: categoryById[tx.categoryId],
              suggestion: suggestion,
              suggestionCategory: categoryById[suggestion?.categoryId],
            );
          }(),
    ];
  }

  /// Groups rows by Jalali day (Tehran), preserving order.
  List<TxDayGroup> groupByDay(List<TxRow> rows, {DateTime? nowUtc}) {
    final groups = <TxDayGroup>[];
    for (final row in rows) {
      final label = jalaliDayLabel(row.effectiveAt, nowUtc: nowUtc);
      if (groups.isEmpty || groups.last.label != label) {
        groups.add(TxDayGroup(label, [row]));
      } else {
        groups.last.rows.add(row);
      }
    }
    return groups;
  }

  Future<BankTransaction?> byId(String id) => (_db.select(
    _db.bankTransactions,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Owner picks (or accepts a suggestion for) a category:
  /// persists at once and teaches the engine (R-024). Passing
  /// null clears the category without teaching.
  Future<void> setCategory(String txId, String? categoryId) async {
    final tx = await byId(txId);
    if (tx == null) return;
    await (_db.update(
      _db.bankTransactions,
    )..where((t) => t.id.equals(txId))).write(
      BankTransactionsCompanion(
        categoryId: Value(categoryId),
        categorySource: Value(categoryId == null ? null : 'owner'),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    if (categoryId != null) {
      await categories.teach(tx, categoryId);
    }
  }

  /// Owner reason/note (R-023), free text or a predefined label.
  Future<void> setReason(String txId, String? reason) async {
    final trimmed = reason?.trim();
    await (_db.update(
      _db.bankTransactions,
    )..where((t) => t.id.equals(txId))).write(
      BankTransactionsCompanion(
        reason: Value((trimmed == null || trimmed.isEmpty) ? null : trimmed),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
  }

  /// Runs internal-transfer detection over all recorded
  /// transactions and marks unique pairs (R-025). Returns how
  /// many pairs were newly marked. [enabled] is the owner
  /// setting; off means no marking at all.
  Future<int> detectInternalTransfers({required bool enabled}) async {
    if (!enabled) return 0;
    final all = await (_db.select(
      _db.bankTransactions,
    )..where((t) => t.deletedAt.isNull())).get();
    final pairs = pairInternalTransfers(all);
    if (pairs.isEmpty) return 0;
    await categories.ensureSeeded();
    final now = DateTime.now().toUtc();
    for (final (debitId, creditId) in pairs) {
      final groupId = 'transfer:$debitId:$creditId';
      for (final id in [debitId, creditId]) {
        final tx = all.firstWhere((t) => t.id == id);
        await (_db.update(
          _db.bankTransactions,
        )..where((t) => t.id.equals(id))).write(
          BankTransactionsCompanion(
            transferGroupId: Value(groupId),
            // Neutral category only when the owner has not
            // categorized the leg themselves.
            categoryId: tx.categoryId == null
                ? const Value(internalTransferCategoryId)
                : const Value.absent(),
            categorySource: tx.categoryId == null
                ? const Value('internal')
                : const Value.absent(),
            updatedAt: Value(now),
          ),
        );
      }
    }
    return pairs.length;
  }

  /// Owner unmarks a pair: both legs return to normal
  /// income/expense and detection never re-marks them.
  Future<void> unmarkInternalTransfer(String txId) async {
    final tx = await byId(txId);
    final groupId = tx?.transferGroupId;
    if (tx == null || groupId == null) return;
    final legs = await (_db.select(
      _db.bankTransactions,
    )..where((t) => t.transferGroupId.equals(groupId))).get();
    final now = DateTime.now().toUtc();
    for (final leg in legs) {
      await (_db.update(
        _db.bankTransactions,
      )..where((t) => t.id.equals(leg.id))).write(
        BankTransactionsCompanion(
          transferGroupId: const Value(null),
          transferRejected: const Value(true),
          categoryId: leg.categorySource == 'internal'
              ? const Value(null)
              : const Value.absent(),
          categorySource: leg.categorySource == 'internal'
              ? const Value(null)
              : const Value.absent(),
          updatedAt: Value(now),
        ),
      );
    }
  }
}

/// Latin digits of a search string (Persian/Arabic digits fold).
String filterDigits(String input) {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  const arabic = '٠١٢٣٤٥٦٧٨٩';
  final buffer = StringBuffer();
  for (final rune in input.runes) {
    final ch = String.fromCharCode(rune);
    final p = persian.indexOf(ch);
    final a = arabic.indexOf(ch);
    if (p >= 0) {
      buffer.write(p);
    } else if (a >= 0) {
      buffer.write(a);
    } else if (rune >= 0x30 && rune <= 0x39) {
      buffer.write(ch);
    }
  }
  return buffer.toString();
}
