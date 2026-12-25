/// Balance chain + reconciliation (step 5.5, R-022/R-041/R-042).
///
/// Authority order for ordering one account's transactions:
/// balance chain first, then the in-text Jalali stamp, then SMS
/// arrival time. The chain check is exact Rial arithmetic:
/// previous balance + signed amount - fee must equal the balance
/// the bank reported. A mismatch (missing SMS, duplicate, bundled
/// fee) becomes a discrepancy record for owner review -- it is
/// NEVER fixed silently. The only fix is the system-computed
/// adjustment transaction, recorded only after the owner taps
/// confirm (R-041); the owner never types an amount (R-027).
///
/// Reconciliation window (R-042): at least the last 5 SMS,
/// expanding back until the window starts right after a certain
/// (chain-verified) balance. The 3-month import reconciles the
/// full history per account.
library;

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/sample_state.dart';
import 'sms_parser.dart';

enum DiscrepancyKind { gap, duplicate }

enum DiscrepancyStatus { open, reviewed, rejected, adjusted, resolved }

DiscrepancyStatus discrepancyStatusOf(String value) => DiscrepancyStatus.values
    .firstWhere((s) => s.name == value, orElse: () => DiscrepancyStatus.open);

/// One transaction as the pure engine sees it. Money is exact
/// Rial; [signedRial] is credit-positive.
class ChainTx {
  const ChainTx({
    required this.id,
    required this.signedRial,
    this.feeRial,
    this.balanceRial,
    this.inTextAt,
    required this.arrivalAt,
  });

  final String id;
  final int signedRial;
  final int? feeRial;
  final int? balanceRial;
  final DateTime? inTextAt;
  final DateTime arrivalAt;

  int get fee => feeRial ?? 0;

  /// Balance before this transaction implied by its own report.
  int? get impliedPrevious =>
      balanceRial == null ? null : balanceRial! - signedRial + fee;

  DateTime get sortTime => inTextAt ?? arrivalAt;
}

/// A chain break: [expectedRial] from the chain, [actualRial]
/// reported by the bank, on transaction [transactionId].
class ChainDiscrepancy {
  const ChainDiscrepancy({
    required this.transactionId,
    required this.previousTransactionId,
    required this.kind,
    required this.expectedRial,
    required this.actualRial,
  });

  final String transactionId;
  final String? previousTransactionId;
  final DiscrepancyKind kind;
  final int expectedRial;
  final int actualRial;

  int get diffRial => actualRial - expectedRial;
}

class ReconciliationResult {
  const ReconciliationResult({
    required this.ordered,
    required this.discrepancies,
    required this.certainBalanceRial,
    required this.windowStart,
  });

  /// Transactions in balance-chain order.
  final List<ChainTx> ordered;
  final List<ChainDiscrepancy> discrepancies;

  /// Last bank-reported balance in chain order (the account's
  /// current balance); null when no SMS carried a balance.
  final int? certainBalanceRial;

  /// Start index of the variable reconciliation window inside
  /// [ordered] (R-042): last 5 at minimum, expanded back to the
  /// last certain balance.
  final int windowStart;
}

/// Pure reconciliation engine: no I/O, fully unit-tested.
class ReconciliationEngine {
  const ReconciliationEngine({this.minWindow = 5});

  /// R-022/R-042: always consider at least the last 5 SMS.
  final int minWindow;

  ReconciliationResult reconcile(List<ChainTx> transactions) {
    final ordered = _orderByChain(transactions);
    final discrepancies = <ChainDiscrepancy>[];
    final certain = List<bool>.filled(ordered.length, false);
    int? running;
    for (var i = 0; i < ordered.length; i++) {
      final tx = ordered[i];
      if (running == null) {
        // First known balance anchors the chain; before it there
        // is nothing to verify against.
        if (tx.balanceRial != null) {
          running = tx.balanceRial;
          certain[i] = true;
        }
        continue;
      }
      final expected = running + tx.signedRial - tx.fee;
      if (tx.balanceRial == null) {
        running = expected;
        continue;
      }
      if (tx.balanceRial == expected) {
        certain[i] = true;
      } else {
        discrepancies.add(
          ChainDiscrepancy(
            transactionId: tx.id,
            previousTransactionId: i == 0 ? null : ordered[i - 1].id,
            kind: _isDuplicateOfPrevious(ordered, i)
                ? DiscrepancyKind.duplicate
                : DiscrepancyKind.gap,
            expectedRial: expected,
            actualRial: tx.balanceRial!,
          ),
        );
      }
      // The bank-reported balance is authoritative going forward;
      // the gap stays recorded, never papered over.
      running = tx.balanceRial;
    }
    // Current balance (R-084): the latest bank-reported balance
    // by SMS arrival -- the same figure the sender-identification
    // step shows -- plus any later balanceless movements. The
    // chain-order end must not decide this: with gaps, chain
    // ordering can end on an older segment and the account then
    // showed a stale balance while identification was correct.
    int? certainBalance;
    ChainTx? latestBalanceTx;
    for (final tx in transactions) {
      if (tx.balanceRial == null) continue;
      if (latestBalanceTx == null ||
          tx.arrivalAt.isAfter(latestBalanceTx.arrivalAt) ||
          (tx.arrivalAt.isAtSameMomentAs(latestBalanceTx.arrivalAt) &&
              (tx.inTextAt ?? tx.arrivalAt).isAfter(
                latestBalanceTx.inTextAt ?? latestBalanceTx.arrivalAt,
              ))) {
        latestBalanceTx = tx;
      }
    }
    if (latestBalanceTx != null) {
      certainBalance = latestBalanceTx.balanceRial;
      for (final tx in transactions) {
        if (tx.balanceRial == null &&
            tx.arrivalAt.isAfter(latestBalanceTx.arrivalAt)) {
          certainBalance = certainBalance! + tx.signedRial - tx.fee;
        }
      }
    } else {
      certainBalance = running;
    }
    return ReconciliationResult(
      ordered: ordered,
      discrepancies: discrepancies,
      certainBalanceRial: certainBalance,
      windowStart: _windowStart(ordered, certain),
    );
  }

  bool _isDuplicateOfPrevious(List<ChainTx> ordered, int i) {
    if (i == 0) return false;
    final tx = ordered[i];
    final prev = ordered[i - 1];
    return tx.balanceRial != null &&
        tx.balanceRial == prev.balanceRial &&
        tx.signedRial == prev.signedRial &&
        tx.inTextAt != null &&
        tx.inTextAt == prev.inTextAt;
  }

  /// Balance-chain ordering (R-042): repeatedly take the earliest
  /// remaining transaction whose implied previous balance equals
  /// the running balance; at the start or across a gap, take the
  /// head of the earliest chain segment. This puts out-of-order
  /// SMS back into chain order whenever the balances prove it,
  /// and only falls back to timestamps across a gap.
  ///
  /// A coincidental balance match must not drag an old segment
  /// after a newer one: a chain link is ignored when both stamps
  /// are known and the follower's in-text time is earlier than
  /// its predecessor's (chain > in-text > arrival, but in-text
  /// still vetoes impossible links; arrival never does).
  List<ChainTx> _orderByChain(List<ChainTx> transactions) {
    final remaining = List<ChainTx>.of(transactions)
      ..sort((a, b) {
        final byTime = a.sortTime.compareTo(b.sortTime);
        if (byTime != 0) return byTime;
        final byArrival = a.arrivalAt.compareTo(b.arrivalAt);
        return byArrival != 0 ? byArrival : a.id.compareTo(b.id);
      });

    bool linkValid(ChainTx before, ChainTx after) =>
        after.impliedPrevious == before.balanceRial &&
        !(before.inTextAt != null &&
            after.inTextAt != null &&
            after.inTextAt!.isBefore(before.inTextAt!));

    final ordered = <ChainTx>[];
    int? running;
    while (remaining.isNotEmpty) {
      var pick = -1;
      if (running != null && ordered.isNotEmpty) {
        pick = remaining.indexWhere(
          (tx) => tx.impliedPrevious == running && linkValid(ordered.last, tx),
        );
      }
      if (pick < 0) {
        // Segment head: no remaining transaction validly links
        // into it. Earliest first, so older segments stay older.
        pick = remaining.indexWhere(
          (tx) =>
              tx.impliedPrevious != null &&
              !remaining.any(
                (other) => other.id != tx.id && linkValid(other, tx),
              ),
        );
        // A balanceless transaction stamped before the segment
        // head still belongs before it.
        if (pick > 0 && remaining.first.balanceRial == null) pick = 0;
        if (pick < 0) pick = 0;
      }
      final tx = remaining.removeAt(pick);
      ordered.add(tx);
      if (tx.balanceRial != null) {
        running = tx.balanceRial;
      } else if (running != null) {
        running = running + tx.signedRial - tx.fee;
      }
    }
    return ordered;
  }

  /// Variable window (R-042): last [minWindow] at minimum,
  /// expanding back until the transaction just before the window
  /// is a certain (chain-verified) balance or history runs out.
  int _windowStart(List<ChainTx> ordered, List<bool> certain) {
    var start = ordered.length - minWindow;
    if (start < 0) start = 0;
    while (start > 0 && !certain[start - 1]) {
      start--;
    }
    return start;
  }
}

/// One discrepancy row joined with its account for the review
/// screen. Amounts exact Rial; display converts once (R-045).
class DiscrepancyReview {
  const DiscrepancyReview({required this.discrepancy, required this.account});

  final BalanceDiscrepancy discrepancy;
  final BankAccount account;
}

/// Database side of step 5.5: persists chain order, discrepancy
/// records and the account's certain balance; applies owner
/// resolutions. Adjustment requires the owner's explicit tap
/// (R-041) -- nothing here runs it automatically.
class ReconciliationService {
  ReconciliationService(this._db, {ReconciliationEngine? engine})
    : _engine = engine ?? const ReconciliationEngine();

  final LocketDatabase _db;
  final ReconciliationEngine _engine;

  /// Reconciles every account. [fullHistory] after the 3-month
  /// import / sender approval (R-042); live drains reconcile the
  /// variable window only, leaving older records untouched.
  Future<void> reconcileAll({bool fullHistory = false}) async {
    final accounts = await _db.select(_db.bankAccounts).get();
    for (final account in accounts) {
      await reconcileAccount(account.id, fullHistory: fullHistory);
    }
    await refreshBadge();
  }

  Future<ReconciliationResult> reconcileAccount(
    String accountId, {
    bool fullHistory = false,
  }) async {
    final rows =
        await (_db.select(_db.bankTransactions)..where(
              (t) => t.accountId.equals(accountId) & t.deletedAt.isNull(),
            ))
            .get();
    final result = _engine.reconcile([
      for (final row in rows)
        ChainTx(
          id: row.id,
          signedRial: row.direction == TxDirection.credit.name
              ? row.amountRial
              : -row.amountRial,
          feeRial: row.feeRial,
          balanceRial: row.balanceRial,
          inTextAt: row.inTextAt,
          arrivalAt: row.occurredAt,
        ),
    ]);
    final now = DateTime.now().toUtc();
    final windowIds = result.ordered
        .skip(fullHistory ? 0 : result.windowStart)
        .map((tx) => tx.id)
        .toSet();
    final currentSeq = {for (final row in rows) row.id: row.chainSeq};
    await _db.transaction(() async {
      // Step 10.2: chainSeq is derived ordering. Only write rows
      // whose position changed and never bump updatedAt for it --
      // bumping every row made one new SMS mark the account's
      // whole history dirty for sync (full re-encrypt + re-push)
      // and broke last-writer-wins stamps. chain_seq is also
      // excluded from sync payloads; each device recomputes it.
      for (var i = 0; i < result.ordered.length; i++) {
        if (currentSeq[result.ordered[i].id] == i) continue;
        await (_db.update(_db.bankTransactions)
              ..where((t) => t.id.equals(result.ordered[i].id)))
            .write(BankTransactionsCompanion(chainSeq: Value(i)));
      }
      final found = <String>{};
      for (final gap in result.discrepancies) {
        if (!windowIds.contains(gap.transactionId)) continue;
        found.add(gap.transactionId);
        await _upsertDiscrepancy(accountId, gap, now);
      }
      // Open records inside the window whose chain now closes
      // (the missing SMS arrived late) resolve themselves; the
      // record stays for history. Reviewed/rejected/adjusted
      // records are owner decisions and are never rewritten.
      final open =
          await (_db.select(_db.balanceDiscrepancies)..where(
                (t) =>
                    t.accountId.equals(accountId) &
                    t.status.equals(DiscrepancyStatus.open.name),
              ))
              .get();
      for (final row in open) {
        if (windowIds.contains(row.transactionId) &&
            !found.contains(row.transactionId)) {
          await (_db.update(
            _db.balanceDiscrepancies,
          )..where((t) => t.id.equals(row.id))).write(
            BalanceDiscrepanciesCompanion(
              status: Value(DiscrepancyStatus.resolved.name),
              updatedAt: Value(now),
            ),
          );
        }
      }
      if (result.certainBalanceRial != null) {
        final last = result.ordered
            .where((tx) => tx.balanceRial != null)
            .reduce((a, b) => b.arrivalAt.isAfter(a.arrivalAt) ? b : a);
        await (_db.update(
          _db.bankAccounts,
        )..where((t) => t.id.equals(accountId))).write(
          BankAccountsCompanion(
            balanceRial: Value(result.certainBalanceRial),
            lastBalanceAt: Value(last.arrivalAt),
            updatedAt: Value(now),
          ),
        );
      }
    });
    return result;
  }

  Future<void> _upsertDiscrepancy(
    String accountId,
    ChainDiscrepancy gap,
    DateTime now,
  ) async {
    final id = 'disc:${gap.transactionId}';
    final existing = await (_db.select(
      _db.balanceDiscrepancies,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    if (existing == null) {
      await _db
          .into(_db.balanceDiscrepancies)
          .insert(
            BalanceDiscrepanciesCompanion.insert(
              id: id,
              createdAt: now,
              updatedAt: now,
              accountId: accountId,
              transactionId: gap.transactionId,
              previousTransactionId: Value(gap.previousTransactionId),
              kind: gap.kind.name,
              expectedRial: gap.expectedRial,
              actualRial: gap.actualRial,
              diffRial: gap.diffRial,
              detectedAt: now,
            ),
          );
    } else if (existing.status == DiscrepancyStatus.open.name ||
        existing.status == DiscrepancyStatus.resolved.name) {
      // Still (or again) discrepant: refresh the numbers and make
      // sure it is open for review. Owner-decided records keep
      // their status and amounts.
      await (_db.update(
        _db.balanceDiscrepancies,
      )..where((t) => t.id.equals(id))).write(
        BalanceDiscrepanciesCompanion(
          previousTransactionId: Value(gap.previousTransactionId),
          kind: Value(gap.kind.name),
          expectedRial: Value(gap.expectedRial),
          actualRial: Value(gap.actualRial),
          diffRial: Value(gap.diffRial),
          status: Value(DiscrepancyStatus.open.name),
          updatedAt: Value(now),
        ),
      );
    }
  }

  /// Owner-confirmed system adjustment (R-041): records a neutral
  /// adjustment transaction for exactly the computed difference,
  /// placed in the chain just before the discrepant transaction,
  /// so the chain verifies end to end. Only ever called from the
  /// owner's confirm tap. Returns false when not applicable.
  Future<bool> acceptAdjustment(String discrepancyId) async {
    final disc = await _discrepancy(discrepancyId);
    if (disc == null ||
        (disc.status != DiscrepancyStatus.open.name &&
            disc.status != DiscrepancyStatus.reviewed.name)) {
      return false;
    }
    final tx = await (_db.select(
      _db.bankTransactions,
    )..where((t) => t.id.equals(disc.transactionId))).getSingleOrNull();
    if (tx == null) return false;
    final signed = tx.direction == TxDirection.credit.name
        ? tx.amountRial
        : -tx.amountRial;
    // Running balance before the discrepant transaction.
    final previousRunning = disc.expectedRial - signed + (tx.feeRial ?? 0);
    final now = DateTime.now().toUtc();
    final adjustmentId = 'adj:${disc.id}';
    await _db.transaction(() async {
      // Re-accepting after an undo must resurrect the soft-deleted
      // adjustment row; insertOrIgnore alone would leave it
      // deleted while the discrepancy claims adjusted (audit).
      final existingAdjustment = await (_db.select(
        _db.bankTransactions,
      )..where((t) => t.id.equals(adjustmentId))).getSingleOrNull();
      if (existingAdjustment != null) {
        await (_db.update(
          _db.bankTransactions,
        )..where((t) => t.id.equals(adjustmentId))).write(
          BankTransactionsCompanion(
            deletedAt: const Value(null),
            direction: Value(
              disc.diffRial >= 0
                  ? TxDirection.credit.name
                  : TxDirection.debit.name,
            ),
            amountRial: Value(disc.diffRial.abs()),
            balanceRial: Value(previousRunning + disc.diffRial),
            updatedAt: Value(now),
          ),
        );
      } else {
        await _db
            .into(_db.bankTransactions)
            .insert(
              BankTransactionsCompanion.insert(
                id: adjustmentId,
                createdAt: now,
                updatedAt: now,
                accountId: disc.accountId,
                senderId: 'system',
                fingerprint: adjustmentId,
                direction: disc.diffRial >= 0
                    ? TxDirection.credit.name
                    : TxDirection.debit.name,
                amountRial: disc.diffRial.abs(),
                balanceRial: Value(previousRunning + disc.diffRial),
                typeHint: const Value('adjustment'),
                occurredAt: tx.occurredAt,
                inTextAt: Value(tx.inTextAt),
                source: const Value('adjustment'),
              ),
              mode: InsertMode.insertOrIgnore,
            );
      }
      await (_db.update(
        _db.balanceDiscrepancies,
      )..where((t) => t.id.equals(disc.id))).write(
        BalanceDiscrepanciesCompanion(
          status: Value(DiscrepancyStatus.adjusted.name),
          adjustmentTransactionId: Value(adjustmentId),
          updatedAt: Value(now),
        ),
      );
    });
    await reconcileAccount(disc.accountId, fullHistory: true);
    await refreshBadge();
    return true;
  }

  /// Owner looked at it and accepts the bank balance as-is,
  /// without an adjustment transaction. Undoable.
  Future<void> markReviewed(String discrepancyId) =>
      _setStatus(discrepancyId, DiscrepancyStatus.reviewed);

  /// Owner rejects the proposed adjustment; the discrepancy is
  /// dismissed from the open queue. Undoable.
  Future<void> rejectAdjustment(String discrepancyId) =>
      _setStatus(discrepancyId, DiscrepancyStatus.rejected);

  /// Undoes an owner decision: an adjustment transaction is
  /// soft-deleted and the discrepancy returns to open; a
  /// reviewed/rejected record simply reopens. The chain then
  /// shows the gap again -- nothing is hidden.
  Future<bool> undo(String discrepancyId) async {
    final disc = await _discrepancy(discrepancyId);
    if (disc == null || disc.status == DiscrepancyStatus.open.name) {
      return false;
    }
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      final adjustmentId = disc.adjustmentTransactionId;
      if (adjustmentId != null) {
        await (_db.update(
          _db.bankTransactions,
        )..where((t) => t.id.equals(adjustmentId))).write(
          BankTransactionsCompanion(
            deletedAt: Value(now),
            updatedAt: Value(now),
          ),
        );
      }
      await (_db.update(
        _db.balanceDiscrepancies,
      )..where((t) => t.id.equals(disc.id))).write(
        BalanceDiscrepanciesCompanion(
          status: Value(DiscrepancyStatus.open.name),
          adjustmentTransactionId: const Value(null),
          updatedAt: Value(now),
        ),
      );
    });
    await reconcileAccount(disc.accountId, fullHistory: true);
    await refreshBadge();
    return true;
  }

  Future<void> _setStatus(String id, DiscrepancyStatus status) async {
    await (_db.update(
      _db.balanceDiscrepancies,
    )..where((t) => t.id.equals(id))).write(
      BalanceDiscrepanciesCompanion(
        status: Value(status.name),
        updatedAt: Value(DateTime.now().toUtc()),
      ),
    );
    await refreshBadge();
  }

  Future<BalanceDiscrepancy?> _discrepancy(String id) => (_db.select(
    _db.balanceDiscrepancies,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  /// Open discrepancies first, then owner-decided ones (for undo),
  /// newest detection first within each group.
  Future<List<DiscrepancyReview>> review() async {
    final rows = await (_db.select(
      _db.balanceDiscrepancies,
    )..orderBy([(t) => OrderingTerm.desc(t.detectedAt)])).get();
    final accounts = {
      for (final a in await _db.select(_db.bankAccounts).get()) a.id: a,
    };
    final reviews = [
      for (final row in rows)
        if (accounts[row.accountId] != null)
          DiscrepancyReview(
            discrepancy: row,
            account: accounts[row.accountId]!,
          ),
    ];
    reviews.sort((a, b) {
      final aOpen = a.discrepancy.status == DiscrepancyStatus.open.name;
      final bOpen = b.discrepancy.status == DiscrepancyStatus.open.name;
      if (aOpen != bOpen) return aOpen ? -1 : 1;
      return b.discrepancy.detectedAt.compareTo(a.discrepancy.detectedAt);
    });
    return reviews;
  }

  Future<int> openCount() async {
    final rows = await (_db.select(
      _db.balanceDiscrepancies,
    )..where((t) => t.status.equals(DiscrepancyStatus.open.name))).get();
    return rows.length;
  }

  Future<void> refreshBadge() async {
    openDiscrepancies.value = await openCount();
  }
}
