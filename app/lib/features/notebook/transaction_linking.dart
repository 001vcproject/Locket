/// Transaction linking with owner confirmation (step 6.4,
/// R-016/R-035).
///
/// When a recorded bank transaction's amount is close to an open
/// debt, installment, check or amount-bearing reminder near its
/// due date, the app *suggests* linking them. Nothing ever links
/// automatically: confirming is an owner tap, rejecting is
/// remembered per pair (schema v12 link_rejections), and manual
/// linking (partial or different amounts, PRD section 5) goes
/// through the same confirm path.
///
/// Confirming an obligation records a bank payment of the
/// transaction's exact Rial amount (capped at the remaining
/// amount, remainder stays open), sets the transaction category
/// and reason when the owner has not set their own, and moves
/// the due-date reminder. Confirming a reminder marks that
/// occurrence done. Unlinking undoes both sides.
library;

import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/sample_state.dart';
import '../accounting/banks.dart';
import '../accounting/categories.dart';
import 'obligations.dart';
import 'reminders.dart';

enum LinkTargetKind { obligation, reminder }

/// One suggested pair. [targetRial] is the amount the item
/// expects (next installment, remaining debt/check, reminder
/// amount); [diffRial] is how far the transaction (plus its
/// separately labeled fee) sits from it.
class LinkSuggestion {
  const LinkSuggestion({
    required this.tx,
    required this.account,
    required this.targetRial,
    required this.diffRial,
    required this.daysFromDue,
    this.obligation,
    this.reminder,
  });

  final BankTransaction tx;
  final BankAccount? account;
  final ObligationEntry? obligation;
  final ReminderEntry? reminder;
  final int targetRial;
  final int diffRial;

  /// Tehran calendar days from due date to transaction date:
  /// negative when the transaction came before the due date.
  final int daysFromDue;

  LinkTargetKind get kind =>
      obligation != null ? LinkTargetKind.obligation : LinkTargetKind.reminder;

  String get targetId => obligation?.obligation.id ?? reminder!.reminder.id;

  String get targetTitle =>
      obligation?.obligation.title ?? reminder!.reminder.title;

  String get targetKindLabel => obligation?.kindLabel ?? reminder!.kind.label;

  bool get isExact => diffRial == 0;
  bool get isCredit => tx.direction == 'credit';
  DateTime get txAt => tx.inTextAt ?? tx.occurredAt;
  String get bankName => account == null ? '' : bankInfoOf(account!.bank).name;

  /// Payment the confirm would record against an obligation:
  /// the transaction amount, capped at what remains.
  int get paymentRial {
    final remaining = obligation?.remainingRial ?? targetRial;
    return min(tx.amountRial, remaining);
  }
}

/// A transaction already linked, for detail screens.
class LinkedTarget {
  const LinkedTarget({this.obligation, this.payment, this.reminder});

  final ObligationEntry? obligation;
  final ObligationPayment? payment;
  final ReminderEntry? reminder;

  bool get isLinked => obligation != null || reminder != null;
  String get title =>
      obligation?.obligation.title ?? reminder?.reminder.title ?? '';
  String get kindLabel => obligation?.kindLabel ?? reminder?.kind.label ?? '';
}

class TransactionLinkingService {
  TransactionLinkingService(
    this.db, {
    DateTime Function()? clock,
    Random? random,
    this.scheduler,
  }) : _clock = clock ?? (() => DateTime.now().toUtc()),
       _random = random ?? Random.secure();

  final LocketDatabase db;
  final DateTime Function() _clock;
  final Random _random;
  final ReminderScheduler? scheduler;

  ObligationsService get _obligations =>
      ObligationsService(db, clock: _clock, scheduler: scheduler);
  RemindersService get _reminders =>
      RemindersService(db, clock: _clock, scheduler: scheduler);

  String _newId() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'link-rejection:${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  static DateTime _txAt(BankTransaction tx) => tx.inTextAt ?? tx.occurredAt;

  /// Amount closeness (R-035 "close"): within 1% of the target
  /// or 5,000 Toman, whichever is larger. A separately labeled
  /// bank fee counts toward the match (the installment plus its
  /// fee left the account together) but is never recorded as
  /// part of the payment.
  static int _diffRial(BankTransaction tx, int targetRial) {
    final plain = (tx.amountRial - targetRial).abs();
    final fee = tx.feeRial ?? 0;
    if (fee <= 0) return plain;
    return min(plain, (tx.amountRial + fee - targetRial).abs());
  }

  static bool _closeEnough(int diffRial, int targetRial) =>
      diffRial <= max(targetRial ~/ 100, 50000);

  /// Date proximity: from 14 days before the due date to 45 days
  /// after it. An overdue item also matches a recent transaction
  /// (paid late, long after the due date).
  bool _nearDue(DateTime txAt, DateTime dueUtc) {
    final txDay = jalaliDayNumber(jalaliMonthOf(txAt));
    final dueDay = jalaliDayNumber(jalaliMonthOf(dueUtc));
    final delta = txDay - dueDay;
    if (delta >= -14 && delta <= 45) return true;
    final nowDay = jalaliDayNumber(jalaliMonthOf(_clock()));
    return delta > 45 && nowDay - txDay <= 30 && dueDay < nowDay;
  }

  int _daysFromDue(DateTime txAt, DateTime dueUtc) =>
      jalaliDayNumber(jalaliMonthOf(txAt)) -
      jalaliDayNumber(jalaliMonthOf(dueUtc));

  Future<Set<String>> _linkedTransactionIds() async {
    final payments =
        await (db.select(db.obligationPayments)..where(
              (t) => t.deletedAt.isNull() & t.linkedTransactionId.isNotNull(),
            ))
            .get();
    final reminders =
        await (db.select(db.reminders)..where(
              (t) => t.deletedAt.isNull() & t.linkedTransactionId.isNotNull(),
            ))
            .get();
    return {
      for (final p in payments) p.linkedTransactionId!,
      for (final r in reminders) r.linkedTransactionId!,
    };
  }

  bool _eligibleTx(BankTransaction tx, Set<String> linked) =>
      tx.deletedAt == null &&
      tx.source != 'adjustment' &&
      tx.transferGroupId == null &&
      !linked.contains(tx.id);

  /// All current suggestions, best first (exact amount, then
  /// smallest relative difference, then nearest due date).
  /// Optionally narrowed to one obligation or one transaction
  /// for their detail screens. Computing suggestions never
  /// writes anything (R-035).
  Future<List<LinkSuggestion>> suggestions({
    String? obligationId,
    String? transactionId,
    int limit = 20,
  }) async {
    final linked = await _linkedTransactionIds();
    final rejections = await (db.select(
      db.linkRejections,
    )..where((t) => t.deletedAt.isNull())).get();
    final rejected = {
      for (final r in rejections)
        '${r.transactionId}|${r.targetKind}|${r.targetId}',
    };
    bool wasRejected(String txId, LinkTargetKind kind, String targetId) =>
        rejected.contains('$txId|${kind.name}|$targetId');

    // Step 10.2: badge refresh runs this every minute; with no
    // open obligation and no amount reminder there is nothing
    // to suggest, so do not load the transaction table at all.
    if (obligationId == null && transactionId == null) {
      final targetCount = await db
          .customSelect(
            'SELECT (SELECT COUNT(*) FROM obligations '
            'WHERE deleted_at IS NULL) + '
            '(SELECT COUNT(*) FROM reminders '
            'WHERE deleted_at IS NULL AND amount_toman IS NOT NULL '
            'AND amount_toman > 0) AS c;',
          )
          .getSingle();
      if (targetCount.read<int>('c') == 0) return const [];
    }
    final txs =
        await (db.select(db.bankTransactions)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)]))
            .get();
    final eligible = [
      for (final tx in txs)
        if (_eligibleTx(tx, linked) &&
            (transactionId == null || tx.id == transactionId))
          tx,
    ];
    if (eligible.isEmpty) return const [];
    final accounts = {
      for (final a in await (db.select(
        db.bankAccounts,
      )..where((t) => t.deletedAt.isNull())).get())
        a.id: a,
    };

    final result = <LinkSuggestion>[];

    // Obligations: debts, installments, checks.
    final obligations = await _obligations.list();
    final obligationReminderIds = {
      for (final e in obligations) e.obligation.reminderId,
    };
    for (final entry in obligations) {
      if (obligationId != null && entry.obligation.id != obligationId) {
        continue;
      }
      if (entry.isSettled || entry.isReturned) continue;
      final due = entry.nextDue;
      if (due == null) continue;
      final dueUtc = gregorianFromJalali(due).subtract(tehranOffset);
      // Next installment, or the whole remainder when paying a
      // plan off early; whichever the transaction is closer to.
      final targets = <int>{
        entry.nextDueRial,
        if (entry.remainingRial != entry.nextDueRial) entry.remainingRial,
      };
      final wantDirection = entry.iOwe ? 'debit' : 'credit';
      for (final tx in eligible) {
        if (tx.direction != wantDirection) continue;
        if (wasRejected(
          tx.id,
          LinkTargetKind.obligation,
          entry.obligation.id,
        )) {
          continue;
        }
        if (!_nearDue(_txAt(tx), dueUtc)) continue;
        var bestTarget = targets.first;
        var bestDiff = _diffRial(tx, bestTarget);
        for (final target in targets.skip(1)) {
          final diff = _diffRial(tx, target);
          if (diff < bestDiff) {
            bestDiff = diff;
            bestTarget = target;
          }
        }
        if (!_closeEnough(bestDiff, bestTarget)) continue;
        result.add(
          LinkSuggestion(
            tx: tx,
            account: accounts[tx.accountId],
            obligation: entry,
            targetRial: bestTarget,
            diffRial: bestDiff,
            daysFromDue: _daysFromDue(_txAt(tx), dueUtc),
          ),
        );
      }
    }

    // Amount-bearing reminders (bills, rent, subscriptions...),
    // except the auto due-date reminders of obligations above.
    if (obligationId == null) {
      final groups = await _reminders.grouped();
      final entries = [for (final group in groups.values) ...group];
      for (final entry in entries) {
        final amountToman = entry.reminder.amountToman;
        final dueUtc = entry.pendingDueUtc;
        if (amountToman == null || amountToman <= 0) continue;
        if (entry.isDone || dueUtc == null) continue;
        if (obligationReminderIds.contains(entry.reminder.id)) continue;
        final targetRial = amountToman * 10;
        for (final tx in eligible) {
          if (tx.direction != 'debit') continue;
          if (wasRejected(tx.id, LinkTargetKind.reminder, entry.reminder.id)) {
            continue;
          }
          // A transaction from before the previous occurrence was
          // cash-settled paid that occurrence; never offer it for
          // the next one (daily bills would double-settle).
          final cashAt = entry.reminder.cashSettledAt;
          if (cashAt != null &&
              entry.reminder.cashSettledOccurrenceIndex ==
                  entry.pendingIndex - 1 &&
              !_txAt(tx).isAfter(cashAt)) {
            continue;
          }
          if (!_nearDue(_txAt(tx), dueUtc)) continue;
          final diff = _diffRial(tx, targetRial);
          if (!_closeEnough(diff, targetRial)) continue;
          result.add(
            LinkSuggestion(
              tx: tx,
              account: accounts[tx.accountId],
              reminder: entry,
              targetRial: targetRial,
              diffRial: diff,
              daysFromDue: _daysFromDue(_txAt(tx), dueUtc),
            ),
          );
        }
      }
    }

    result.sort((a, b) {
      final byExact = (a.isExact ? 0 : 1).compareTo(b.isExact ? 0 : 1);
      if (byExact != 0) return byExact;
      final ratioA = a.diffRial / max(1, a.targetRial);
      final ratioB = b.diffRial / max(1, b.targetRial);
      final byRatio = ratioA.compareTo(ratioB);
      if (byRatio != 0) return byRatio;
      final byDays = a.daysFromDue.abs().compareTo(b.daysFromDue.abs());
      if (byDays != 0) return byDays;
      return _txAt(b.tx).compareTo(_txAt(a.tx));
    });
    return result.take(limit).toList();
  }

  /// Refreshes the shared suggestion counter (Home attention,
  /// notifications badge). Best effort like the other badges.
  /// A suggestion whose target already counts under the due
  /// reminders/obligations badge is not counted twice, so the
  /// notifications total stays one per item needing attention.
  Future<void> refreshBadge() async {
    try {
      final now = _clock();
      final tehranNow = now.add(tehranOffset);
      final tomorrowStartUtc = DateTime.utc(
        tehranNow.year,
        tehranNow.month,
        tehranNow.day,
      ).add(const Duration(days: 1)).subtract(tehranOffset);
      bool alreadyCounted(LinkSuggestion s) {
        final obligation = s.obligation;
        if (obligation != null) {
          final days = obligation.daysUntilDue;
          return obligation.isBounced || (days != null && days <= 7);
        }
        final due = s.reminder!.pendingDueUtc;
        return due != null && due.isBefore(tomorrowStartUtc);
      }

      final all = await suggestions(limit: 1000);
      linkSuggestions.value = all.where((s) => !alreadyCounted(s)).length;
    } catch (_) {
      // Badge keeps its last honest value.
    }
  }

  /// Owner dismissed this pair; never suggest it again.
  Future<void> reject(LinkSuggestion suggestion) async {
    final now = _clock();
    await db
        .into(db.linkRejections)
        .insert(
          LinkRejectionsCompanion.insert(
            id: _newId(),
            createdAt: now,
            updatedAt: now,
            transactionId: suggestion.tx.id,
            targetKind: suggestion.kind.name,
            targetId: suggestion.targetId,
          ),
          mode: InsertMode.insertOrIgnore,
        );
    await refreshBadge();
  }

  /// What this transaction is linked to, if anything.
  Future<LinkedTarget> linkedTarget(String transactionId) async {
    final payment =
        await (db.select(db.obligationPayments)..where(
              (t) =>
                  t.linkedTransactionId.equals(transactionId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (payment != null) {
      return LinkedTarget(
        obligation: await _obligations.get(payment.obligationId),
        payment: payment,
      );
    }
    final reminderRow =
        await (db.select(db.reminders)..where(
              (t) =>
                  t.linkedTransactionId.equals(transactionId) &
                  t.deletedAt.isNull(),
            ))
            .getSingleOrNull();
    if (reminderRow != null) {
      return LinkedTarget(reminder: await _reminders.get(reminderRow.id));
    }
    return const LinkedTarget();
  }

  Future<BankTransaction> _txOrThrow(String transactionId) async {
    final tx = await (db.select(
      db.bankTransactions,
    )..where((t) => t.id.equals(transactionId))).getSingleOrNull();
    if (tx == null || tx.deletedAt != null) {
      throw ArgumentError.value(transactionId, 'transactionId', 'not found');
    }
    if (tx.source == 'adjustment' || tx.transferGroupId != null) {
      throw ArgumentError.value(
        transactionId,
        'transactionId',
        'adjustments and internal transfers cannot settle an item',
      );
    }
    return tx;
  }

  /// Category + reason a confirmed link stamps on the
  /// transaction (PRD section 5), only where the owner has not
  /// set their own. [categorySource] 'link' marks it ours so
  /// unlinking can take it back.
  Future<void> _stampTransaction(
    BankTransaction tx, {
    required String categoryId,
    required String reason,
  }) async {
    await CategoryService(db).ensureSeeded();
    final now = _clock();
    await (db.update(
      db.bankTransactions,
    )..where((t) => t.id.equals(tx.id))).write(
      BankTransactionsCompanion(
        categoryId: tx.categoryId == null
            ? Value(categoryId)
            : const Value.absent(),
        categorySource: tx.categoryId == null
            ? const Value('link')
            : const Value.absent(),
        reason: (tx.reason == null || tx.reason!.trim().isEmpty)
            ? Value(reason)
            : const Value.absent(),
        updatedAt: Value(now),
      ),
    );
  }

  Future<void> _unstampTransaction(String transactionId) async {
    final tx = await (db.select(
      db.bankTransactions,
    )..where((t) => t.id.equals(transactionId))).getSingleOrNull();
    if (tx == null) return;
    final clearCategory = tx.categorySource == 'link';
    final clearReason =
        tx.reason != null && _linkReasonPrefixes.any(tx.reason!.startsWith);
    if (!clearCategory && !clearReason) return;
    await (db.update(
      db.bankTransactions,
    )..where((t) => t.id.equals(transactionId))).write(
      BankTransactionsCompanion(
        categoryId: clearCategory ? const Value(null) : const Value.absent(),
        categorySource: clearCategory
            ? const Value(null)
            : const Value.absent(),
        reason: clearReason ? const Value(null) : const Value.absent(),
        updatedAt: Value(_clock()),
      ),
    );
  }

  static const _linkReasonPrefixes = [
    'پرداخت قسط «',
    'دریافت قسط «',
    'تسویه بدهی «',
    'دریافت طلب «',
    'پرداخت چک «',
    'وصول چک «',
    'پرداخت «',
  ];

  /// Owner confirmed (suggestion tap or manual pick): link
  /// [transactionId] to an open obligation. Records a bank
  /// payment of the transaction amount capped at the remaining
  /// amount; a partial link keeps the remainder open.
  Future<ObligationEntry?> linkObligation(
    String transactionId,
    String obligationId,
  ) async {
    final tx = await _txOrThrow(transactionId);
    final entry = await _obligations.get(obligationId);
    if (entry == null) return null;
    if (entry.isSettled || entry.isReturned) {
      throw StateError('obligation is already settled');
    }
    final wantDirection = entry.iOwe ? 'debit' : 'credit';
    if (tx.direction != wantDirection) {
      throw ArgumentError(
        entry.iOwe
            ? 'a debt is settled by a debit, not a credit'
            : 'a claim is settled by a credit, not a debit',
      );
    }
    if ((await linkedTarget(transactionId)).isLinked) {
      throw StateError('transaction is already linked');
    }
    int? installmentIndex;
    if (entry.kind == ObligationKind.installment) {
      for (final slot in entry.schedule) {
        if (!slot.isPaid) {
          installmentIndex = slot.index;
          break;
        }
      }
    }
    final updated = await _obligations.recordBankPayment(
      obligationId,
      amountRial: min(tx.amountRial, entry.remainingRial),
      paidAt: _txAt(tx),
      transactionId: transactionId,
      installmentIndex: installmentIndex,
    );
    final (categoryId, reason) = switch ((entry.kind, entry.iOwe)) {
      (ObligationKind.installment, true) => (
        'category:installment',
        'پرداخت قسط «${entry.obligation.title}»',
      ),
      (ObligationKind.installment, false) => (
        'category:received-person',
        'دریافت قسط «${entry.obligation.title}»',
      ),
      (ObligationKind.debt, true) => (
        'category:debt-repayment',
        'تسویه بدهی «${entry.obligation.title}»',
      ),
      (ObligationKind.debt, false) => (
        'category:received-person',
        'دریافت طلب «${entry.obligation.title}»',
      ),
      (ObligationKind.check, true) => (
        'category:check-payment',
        'پرداخت چک «${entry.obligation.title}»',
      ),
      (ObligationKind.check, false) => (
        'category:received-person',
        'وصول چک «${entry.obligation.title}»',
      ),
    };
    await _stampTransaction(tx, categoryId: categoryId, reason: reason);
    await refreshBadge();
    return updated;
  }

  /// Owner confirmed: link [transactionId] to an amount-bearing
  /// reminder and mark its pending occurrence done.
  Future<ReminderEntry?> linkReminder(
    String transactionId,
    String reminderId,
  ) async {
    final tx = await _txOrThrow(transactionId);
    if (tx.direction != 'debit') {
      throw ArgumentError('a bill reminder is paid by a debit, not a credit');
    }
    final entry = await _reminders.get(reminderId);
    if (entry == null) return null;
    if (entry.isDone) throw StateError('reminder is already done');
    if ((await linkedTarget(transactionId)).isLinked) {
      throw StateError('transaction is already linked');
    }
    await (db.update(
      db.reminders,
    )..where((t) => t.id.equals(reminderId))).write(
      RemindersCompanion(
        linkedTransactionId: Value(transactionId),
        linkedOccurrenceIndex: Value(entry.pendingIndex),
        updatedAt: Value(_clock()),
      ),
    );
    final done = await _reminders.markDone(reminderId);
    final categoryId = switch (entry.kind) {
      ReminderKind.rent => 'category:housing',
      ReminderKind.subscription => 'category:entertainment',
      _ => 'category:bills',
    };
    await _stampTransaction(
      tx,
      categoryId: categoryId,
      reason: 'پرداخت «${entry.reminder.title}»',
    );
    await refreshBadge();
    return done;
  }

  /// Confirm a suggestion as shown.
  Future<void> confirm(LinkSuggestion suggestion) async {
    if (suggestion.obligation != null) {
      await linkObligation(suggestion.tx.id, suggestion.targetId);
    } else {
      await linkReminder(suggestion.tx.id, suggestion.targetId);
    }
  }

  /// Undo an obligation link: the bank payment is removed, the
  /// remaining amount reopens and the category/reason the link
  /// stamped are taken back.
  Future<ObligationEntry?> unlinkObligationPayment(String paymentId) async {
    final payment = await (db.select(
      db.obligationPayments,
    )..where((t) => t.id.equals(paymentId))).getSingleOrNull();
    if (payment == null) return null;
    final updated = await _obligations.deletePayment(paymentId);
    final txId = payment.linkedTransactionId;
    if (txId != null) await _unstampTransaction(txId);
    await refreshBadge();
    return updated;
  }

  /// Undo a reminder link: clears the link and reopens the
  /// occurrence it settled (unless the owner has since completed
  /// a later occurrence, which is left alone).
  Future<ReminderEntry?> unlinkReminder(String reminderId) async {
    final entry = await _reminders.get(reminderId);
    if (entry == null) return null;
    final txId = entry.reminder.linkedTransactionId;
    final linkedIndex = entry.reminder.linkedOccurrenceIndex;
    await (db.update(
      db.reminders,
    )..where((t) => t.id.equals(reminderId))).write(
      RemindersCompanion(
        linkedTransactionId: const Value(null),
        linkedOccurrenceIndex: const Value(null),
        updatedAt: Value(_clock()),
      ),
    );
    ReminderEntry? result = await _reminders.get(reminderId);
    if (linkedIndex != null) {
      final r = entry.reminder;
      final settledByLink = entry.repeat == ReminderRepeat.none
          ? entry.isDone
          : entry.pendingIndex == linkedIndex + 1;
      if (settledByLink) {
        final previousDone = linkedIndex == 0
            ? null
            : reminderOccurrenceUtc(
                anchor: JalaliDate(r.dueYear, r.dueMonth, r.dueDay),
                hour: r.dueHour,
                minute: r.dueMinute,
                repeat: entry.repeat,
                index: linkedIndex - 1,
              );
        await (db.update(
          db.reminders,
        )..where((t) => t.id.equals(reminderId))).write(
          RemindersCompanion(
            status: const Value('active'),
            lastDoneAt: Value(previousDone),
            updatedAt: Value(_clock()),
          ),
        );
        await _reminders.resync();
        result = await _reminders.get(reminderId);
      }
    }
    if (txId != null) await _unstampTransaction(txId);
    await refreshBadge();
    return result;
  }

  /// Manual-link candidates: recent unlinked transactions in the
  /// direction that settles [entry], newest first. Amount and
  /// date do not filter here; the owner chooses (PRD section 5).
  Future<List<LinkSuggestion>> transactionsForObligation(
    ObligationEntry entry, {
    int limit = 30,
  }) async {
    final linked = await _linkedTransactionIds();
    final wantDirection = entry.iOwe ? 'debit' : 'credit';
    final txs =
        await (db.select(db.bankTransactions)
              ..where(
                (t) => t.deletedAt.isNull() & t.direction.equals(wantDirection),
              )
              ..orderBy([(t) => OrderingTerm.desc(t.occurredAt)])
              ..limit(limit * 2))
            .get();
    final accounts = {
      for (final a in await (db.select(
        db.bankAccounts,
      )..where((t) => t.deletedAt.isNull())).get())
        a.id: a,
    };
    final due = entry.nextDue;
    final dueUtc = due == null
        ? _clock()
        : gregorianFromJalali(due).subtract(tehranOffset);
    return [
      for (final tx in txs)
        if (_eligibleTx(tx, linked))
          LinkSuggestion(
            tx: tx,
            account: accounts[tx.accountId],
            obligation: entry,
            targetRial: entry.nextDueRial,
            diffRial: _diffRial(tx, entry.nextDueRial),
            daysFromDue: _daysFromDue(_txAt(tx), dueUtc),
          ),
    ].take(limit).toList();
  }

  /// Manual-link targets for one transaction: open obligations
  /// in the settling direction plus amount-bearing reminders
  /// (debits only), nearest due first.
  Future<({List<ObligationEntry> obligations, List<ReminderEntry> reminders})>
  targetsForTransaction(BankTransaction tx) async {
    final obligations = await _obligations.list();
    final obligationReminderIds = {
      for (final e in obligations) e.obligation.reminderId,
    };
    final open = [
      for (final entry in obligations)
        if (!entry.isSettled &&
            !entry.isReturned &&
            (entry.iOwe ? 'debit' : 'credit') == tx.direction)
          entry,
    ];
    var reminders = const <ReminderEntry>[];
    if (tx.direction == 'debit') {
      final groups = await _reminders.grouped();
      reminders = [
        for (final group in groups.values)
          for (final entry in group)
            if (!entry.isDone &&
                (entry.reminder.amountToman ?? 0) > 0 &&
                !obligationReminderIds.contains(entry.reminder.id))
              entry,
      ];
    }
    return (obligations: open, reminders: reminders);
  }
}
