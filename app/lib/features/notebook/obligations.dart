import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/sample_state.dart';
import 'notes.dart' show normalizeNoteSearch;
import 'reminders.dart';

/// Notebook financial items (step 6.3): debts, installment
/// plans and checks, with status, remaining amount and
/// per-person totals.
///
/// Money is exact Rial internally and integer Toman in the UI
/// (R-029/R-031): the owner enters Toman, storage multiplies by
/// ten exactly. Partial payments keep the remainder open.
/// Statuses are computed from payments and due dates, never
/// stored stale; only a check's bounced/returned mark is stored
/// (owner-marked). Installment schedules step Jalali months
/// from the first due date, clamping to short months and
/// Esfand leap years like reminders (step 6.2), and the last
/// installment absorbs the division remainder so the schedule
/// sums to the total exactly.
///
/// Every open item keeps one auto-created due-date reminder
/// (step 6.2) aimed at its next due date; settling or deleting
/// the item removes the reminder. Transaction linking (6.4,
/// R-035) and cash settlement (6.5, R-046) plug into the payment
/// rows later; nothing links automatically here.
enum ObligationKind {
  debt('بدهی'),
  installment('قسط'),
  check('چک');

  const ObligationKind(this.label);
  final String label;

  static ObligationKind fromName(String name) => values.firstWhere(
    (k) => k.name == name,
    orElse: () => ObligationKind.debt,
  );
}

/// 'owe' = I must pay (my debt, my installment plan, a check I
/// issued). 'owed' = owed to me (a claim, a check I received).
enum ObligationDirection {
  owe('بدهکارم'),
  owed('طلبکارم');

  const ObligationDirection(this.label);
  final String label;

  static ObligationDirection fromName(String name) => values.firstWhere(
    (d) => d.name == name,
    orElse: () => ObligationDirection.owe,
  );
}

enum ObligationStatus {
  open('باز'),
  partial('پرداخت جزئی'),
  overdue('عقب‌افتاده'),
  settled('تسویه‌شده'),
  bounced('برگشت خورده'),
  returned('برگشت داده شده');

  const ObligationStatus(this.label);
  final String label;
}

enum ObligationFilter {
  all('همه'),
  owe('بدهی‌ها'),
  owed('طلب‌ها'),
  installments('اقساط'),
  checks('چک‌ها'),
  overdue('عقب‌افتاده'),
  settled('تسویه‌شده');

  const ObligationFilter(this.label);
  final String label;
}

/// One scheduled installment of a plan, with how much of it the
/// recorded payments (allocated oldest first) have covered.
class InstallmentSlot {
  const InstallmentSlot({
    required this.index,
    required this.due,
    required this.amountRial,
    required this.paidRial,
  });

  final int index;
  final JalaliDate due;
  final int amountRial;
  final int paidRial;

  int get remainingRial => amountRial - paidRial;
  bool get isPaid => remainingRial <= 0;
  bool get isPartial => paidRial > 0 && !isPaid;

  DateTime get dueUtc => gregorianFromJalali(due).subtract(tehranOffset);
}

/// Editor input for creating or updating an obligation. Amounts
/// are integer Toman as entered; storage converts to exact Rial.
class ObligationDraft {
  const ObligationDraft({
    required this.kind,
    required this.direction,
    required this.title,
    this.personName,
    required this.totalToman,
    required this.dueYear,
    required this.dueMonth,
    required this.dueDay,
    this.installmentCount,
    this.intervalMonths = 1,
    this.bankName,
    this.serialTail,
    this.note,
  });

  final ObligationKind kind;
  final ObligationDirection direction;
  final String title;
  final String? personName;
  final int totalToman;
  final int dueYear;
  final int dueMonth;
  final int dueDay;
  final int? installmentCount;
  final int intervalMonths;
  final String? bankName;
  final String? serialTail;
  final String? note;
}

/// An obligation row plus its payments and computed state.
class ObligationEntry {
  const ObligationEntry(this.obligation, this.payments, this.nowUtc);

  final Obligation obligation;
  final List<ObligationPayment> payments;
  final DateTime nowUtc;

  ObligationKind get kind => ObligationKind.fromName(obligation.kind);
  ObligationDirection get direction =>
      ObligationDirection.fromName(obligation.direction);
  bool get iOwe => direction == ObligationDirection.owe;

  int get totalRial => obligation.totalRial;
  int get paidRial => payments.fold(0, (sum, p) => sum + p.amountRial);
  int get remainingRial => max(0, totalRial - paidRial);
  bool get isSettled => remainingRial == 0;
  bool get isReturned => obligation.manualStatus == 'returned';
  bool get isBounced => obligation.manualStatus == 'bounced';

  JalaliDate get anchorDue =>
      JalaliDate(obligation.dueYear, obligation.dueMonth, obligation.dueDay);

  /// Installment schedule (empty for debts and checks). Amounts
  /// split the total exactly; the last installment absorbs the
  /// remainder. Payments allocate oldest first.
  List<InstallmentSlot> get schedule {
    if (kind != ObligationKind.installment) return const [];
    final count = max(1, obligation.installmentCount ?? 1);
    final interval = max(1, obligation.intervalMonths);
    final each = totalRial ~/ count;
    var paidLeft = paidRial;
    return [
      for (var i = 0; i < count; i++)
        () {
          final amount = i == count - 1 ? totalRial - each * (count - 1) : each;
          final paid = min(amount, paidLeft);
          paidLeft -= paid;
          final totalMonths =
              (anchorDue.year * 12 + anchorDue.month - 1) + i * interval;
          final year = totalMonths ~/ 12;
          final month = totalMonths % 12 + 1;
          final day = min(anchorDue.day, jalaliMonthDays(year, month));
          return InstallmentSlot(
            index: i,
            due: JalaliDate(year, month, day),
            amountRial: amount,
            paidRial: paid,
          );
        }(),
    ];
  }

  /// Next unpaid due date: the first unpaid installment for a
  /// plan, otherwise the item's own due date. Null when settled
  /// or returned.
  JalaliDate? get nextDue {
    if (isSettled || isReturned) return null;
    if (kind == ObligationKind.installment) {
      for (final slot in schedule) {
        if (!slot.isPaid) return slot.due;
      }
      return null;
    }
    return anchorDue;
  }

  /// Amount coming due at [nextDue]: the unpaid rest of that
  /// installment, otherwise the whole remaining amount.
  int get nextDueRial {
    if (kind == ObligationKind.installment) {
      for (final slot in schedule) {
        if (!slot.isPaid) return slot.remainingRial;
      }
      return 0;
    }
    return remainingRial;
  }

  /// Tehran calendar-day distance to the next due date:
  /// negative when overdue. Null when nothing is due.
  int? get daysUntilDue {
    final due = nextDue;
    if (due == null) return null;
    final today = jalaliMonthOf(nowUtc);
    return jalaliDayNumber(due) - jalaliDayNumber(today);
  }

  bool get isOverdue {
    final days = daysUntilDue;
    return days != null && days < 0;
  }

  ObligationStatus get status {
    if (isSettled) return ObligationStatus.settled;
    if (isBounced) return ObligationStatus.bounced;
    if (isReturned) return ObligationStatus.returned;
    if (isOverdue) return ObligationStatus.overdue;
    if (paidRial > 0) return ObligationStatus.partial;
    return ObligationStatus.open;
  }

  /// Persian one-line summary under the title. The page swaps in
  /// [subtitleWithoutAmount] when amounts are hidden (eye).
  String get subtitle => _subtitle(withAmount: true);
  String get subtitleWithoutAmount => _subtitle(withAmount: false);

  String _subtitle({required bool withAmount}) {
    final parts = <String>[kindLabel];
    final person = obligation.personName;
    if (person != null && person.isNotEmpty) parts.add(person);
    // Overdue already says so in the due part below.
    if (status != ObligationStatus.overdue) parts.add(status.label);
    final due = nextDue;
    if (due != null) {
      final days = daysUntilDue!;
      final when = days < 0
          ? '${toPersianDigits('${-days}')} روز عقب‌افتاده'
          : days == 0
          ? 'سررسید امروز'
          : days == 1
          ? 'سررسید فردا'
          : 'سررسید ${toPersianDigits('${due.day}')} ${due.monthName}';
      parts.add(when);
    }
    if (withAmount && !isSettled) {
      parts.add(
        'مانده\u00a0\u202b${_groupedPersian(rialToToman(remainingRial))}'
        '\u00a0تومان\u202c',
      );
    }
    return parts.map((part) => '\u200f$part').join('، ');
  }

  String get kindLabel => switch ((kind, direction)) {
    (ObligationKind.debt, ObligationDirection.owe) => 'بدهی',
    (ObligationKind.debt, ObligationDirection.owed) => 'طلب',
    (ObligationKind.installment, _) => 'اقساط',
    (ObligationKind.check, ObligationDirection.owe) => 'چک صادره',
    (ObligationKind.check, ObligationDirection.owed) => 'چک دریافتی',
  };
}

String _groupedPersian(int value) {
  final digits = value.abs().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buffer.write('٬');
    buffer.write(digits[i]);
  }
  return toPersianDigits(buffer.toString());
}

/// Net position with one person across every open item.
class PersonTotals {
  const PersonTotals({
    required this.personName,
    required this.iOweRial,
    required this.owedToMeRial,
  });

  final String personName;
  final int iOweRial;
  final int owedToMeRial;

  /// Positive: they owe me net. Negative: I owe them net.
  int get netRial => owedToMeRial - iOweRial;
}

class ObligationsService {
  ObligationsService(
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

  RemindersService get _reminders =>
      RemindersService(db, clock: _clock, scheduler: scheduler);

  String _newId(String prefix) {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '$prefix:${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  Future<List<ObligationEntry>> _all() async {
    final now = _clock();
    final rows =
        await (db.select(db.obligations)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    if (rows.isEmpty) return const [];
    final payments =
        await (db.select(db.obligationPayments)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.paidAt)]))
            .get();
    final byObligation = <String, List<ObligationPayment>>{};
    for (final payment in payments) {
      byObligation.putIfAbsent(payment.obligationId, () => []).add(payment);
    }
    return [
      for (final row in rows)
        ObligationEntry(row, byObligation[row.id] ?? const [], now),
    ];
  }

  /// All items, overdue first, then by next due date, settled
  /// and returned last. Optionally filtered.
  Future<List<ObligationEntry>> list({
    ObligationFilter filter = ObligationFilter.all,
  }) async {
    final entries = await _all();
    final filtered = entries
        .where(
          (e) => switch (filter) {
            ObligationFilter.all => true,
            ObligationFilter.owe => e.iOwe && !e.isSettled && !e.isReturned,
            ObligationFilter.owed => !e.iOwe && !e.isSettled && !e.isReturned,
            ObligationFilter.installments =>
              e.kind == ObligationKind.installment,
            ObligationFilter.checks => e.kind == ObligationKind.check,
            ObligationFilter.overdue => e.isOverdue && !e.isBounced,
            ObligationFilter.settled => e.isSettled,
          },
        )
        .toList();
    filtered.sort((a, b) {
      final rankA = _rank(a);
      final rankB = _rank(b);
      if (rankA != rankB) return rankA.compareTo(rankB);
      final dueA = a.nextDue;
      final dueB = b.nextDue;
      if (dueA != null && dueB != null) {
        return jalaliDayNumber(dueA).compareTo(jalaliDayNumber(dueB));
      }
      return b.obligation.updatedAt.compareTo(a.obligation.updatedAt);
    });
    return filtered;
  }

  static int _rank(ObligationEntry e) {
    if (e.isSettled || e.isReturned) return 3;
    if (e.isBounced) return 1;
    if (e.isOverdue) return 0;
    return 2;
  }

  Future<ObligationEntry?> get(String id) async {
    // Point query (step 10.2); was loading every obligation and
    // payment to find one.
    final row = await (db.select(
      db.obligations,
    )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).getSingleOrNull();
    if (row == null) return null;
    final payments =
        await (db.select(db.obligationPayments)
              ..where((t) => t.obligationId.equals(id) & t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.paidAt)]))
            .get();
    return ObligationEntry(row, payments, _clock());
  }

  /// Remaining totals across open items. Returned checks are
  /// excluded (the paper went back); bounced checks still count
  /// because the money is still owed.
  Future<({int iOweRial, int owedToMeRial, int netRial})> totals() async {
    var iOwe = 0;
    var owedToMe = 0;
    for (final entry in await _all()) {
      if (entry.isSettled || entry.isReturned) continue;
      if (entry.iOwe) {
        iOwe += entry.remainingRial;
      } else {
        owedToMe += entry.remainingRial;
      }
    }
    return (iOweRial: iOwe, owedToMeRial: owedToMe, netRial: owedToMe - iOwe);
  }

  /// Per-person remaining totals, largest absolute net first.
  /// Person names match after Persian/Arabic normalization, so
  /// «علي كريمي» and «علی کریمی» are one person; items without a
  /// person are skipped here (they still count in [totals]).
  Future<List<PersonTotals>> perPersonTotals() async {
    final owe = <String, int>{};
    final owed = <String, int>{};
    final displayName = <String, String>{};
    for (final entry in await _all()) {
      if (entry.isSettled || entry.isReturned) continue;
      final person = entry.obligation.personName?.trim();
      if (person == null || person.isEmpty) continue;
      final key = normalizeNoteSearch(person).replaceAll(RegExp(r'\s+'), ' ');
      displayName.putIfAbsent(key, () => person);
      final map = entry.iOwe ? owe : owed;
      map[key] = (map[key] ?? 0) + entry.remainingRial;
    }
    final people = {...owe.keys, ...owed.keys};
    final result = [
      for (final person in people)
        PersonTotals(
          personName: displayName[person]!,
          iOweRial: owe[person] ?? 0,
          owedToMeRial: owed[person] ?? 0,
        ),
    ];
    result.sort((a, b) => b.netRial.abs().compareTo(a.netRial.abs()));
    return result;
  }

  static String? _blankToNull(String? value) =>
      value == null || value.trim().isEmpty ? null : value.trim();

  ObligationsCompanion _companion(ObligationDraft draft, DateTime now) {
    if (draft.totalToman <= 0) {
      throw ArgumentError.value(
        draft.totalToman,
        'totalToman',
        'must be positive',
      );
    }
    if (draft.kind == ObligationKind.installment &&
        (draft.installmentCount ?? 0) < 1) {
      throw ArgumentError.value(
        draft.installmentCount,
        'installmentCount',
        'installment plans need at least one installment',
      );
    }
    final day = min(
      draft.dueDay,
      jalaliMonthDays(draft.dueYear, draft.dueMonth),
    );
    return ObligationsCompanion(
      kind: Value(draft.kind.name),
      direction: Value(draft.direction.name),
      title: Value(draft.title.trim()),
      personName: Value(_blankToNull(draft.personName)),
      totalRial: Value(draft.totalToman * 10),
      dueYear: Value(draft.dueYear),
      dueMonth: Value(draft.dueMonth),
      dueDay: Value(day),
      installmentCount: Value(
        draft.kind == ObligationKind.installment
            ? draft.installmentCount
            : null,
      ),
      intervalMonths: Value(max(1, draft.intervalMonths)),
      bankName: Value(_blankToNull(draft.bankName)),
      serialTail: Value(
        draft.kind == ObligationKind.check
            ? _blankToNull(draft.serialTail)
            : null,
      ),
      note: Value(_blankToNull(draft.note)),
      // A bounced/returned mark belongs to checks only; editing
      // the item into a debt or installment plan clears it.
      manualStatus: draft.kind == ObligationKind.check
          ? const Value.absent()
          : const Value(null),
      updatedAt: Value(now),
    );
  }

  Future<ObligationEntry> create(ObligationDraft draft) async {
    final now = _clock();
    final id = _newId('obligation');
    await db
        .into(db.obligations)
        .insert(
          _companion(draft, now).copyWith(id: Value(id), createdAt: Value(now)),
        );
    await _afterChange(id);
    return (await get(id))!;
  }

  Future<ObligationEntry?> update(String id, ObligationDraft draft) async {
    final existing = await get(id);
    if (existing == null) return null;
    if (draft.totalToman * 10 < existing.paidRial) {
      throw ArgumentError.value(
        draft.totalToman,
        'totalToman',
        'total cannot drop below what is already paid',
      );
    }
    await (db.update(
      db.obligations,
    )..where((t) => t.id.equals(id))).write(_companion(draft, _clock()));
    await _afterChange(id);
    return get(id);
  }

  Future<void> delete(String id) async {
    final entry = await get(id);
    final now = _clock();
    await (db.update(db.obligations)..where((t) => t.id.equals(id))).write(
      ObligationsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    final reminderId = entry?.obligation.reminderId;
    if (reminderId != null) await _reminders.delete(reminderId);
    await refreshBadge();
  }

  /// Records a cash payment of [amountToman] integer Toman,
  /// settled outside bank SMS (step 6.5, R-046): no Accounting
  /// transaction is created and bank balances never move, so
  /// the monthly bank report cannot double-count it. Full or
  /// partial; overpaying the remaining amount is rejected
  /// instead of silently clamping, so remaining math stays
  /// exact and honest. [paidAt] is the Jalali payment date the
  /// owner picked (defaults to now).
  Future<ObligationEntry?> recordCashPayment(
    String id, {
    required int amountToman,
    DateTime? paidAt,
    String? note,
    int? installmentIndex,
  }) async {
    final entry = await get(id);
    if (entry == null) return null;
    if (amountToman <= 0) {
      throw ArgumentError.value(amountToman, 'amountToman', 'must be positive');
    }
    if (amountToman * 10 > entry.remainingRial) {
      throw ArgumentError.value(
        amountToman,
        'amountToman',
        'payment exceeds the remaining amount',
      );
    }
    final now = _clock();
    await db
        .into(db.obligationPayments)
        .insert(
          ObligationPaymentsCompanion.insert(
            id: _newId('obligation-payment'),
            createdAt: now,
            updatedAt: now,
            obligationId: id,
            amountRial: amountToman * 10,
            paidAt: paidAt ?? now,
            settleKind: const Value('cash'),
            installmentIndex: Value(installmentIndex),
            note: Value(_blankToNull(note)),
          ),
        );
    await _afterChange(id);
    return get(id);
  }

  /// Older name for [recordCashPayment]: a manually recorded
  /// payment was always money settled outside bank SMS.
  Future<ObligationEntry?> recordPayment(
    String id, {
    required int amountToman,
    DateTime? paidAt,
    String? note,
    int? installmentIndex,
  }) => recordCashPayment(
    id,
    amountToman: amountToman,
    paidAt: paidAt,
    note: note,
    installmentIndex: installmentIndex,
  );

  /// Records a payment settled by a bank transaction the owner
  /// confirmed as linked (step 6.4, R-035). [amountRial] is exact
  /// Rial from the transaction, capped by the caller at the
  /// remaining amount; overpaying is rejected here too so the
  /// remaining math can never go negative. The same transaction
  /// can never settle two items.
  Future<ObligationEntry?> recordBankPayment(
    String id, {
    required int amountRial,
    required DateTime paidAt,
    required String transactionId,
    int? installmentIndex,
  }) async {
    final entry = await get(id);
    if (entry == null) return null;
    if (amountRial <= 0) {
      throw ArgumentError.value(amountRial, 'amountRial', 'must be positive');
    }
    if (amountRial > entry.remainingRial) {
      throw ArgumentError.value(
        amountRial,
        'amountRial',
        'payment exceeds the remaining amount',
      );
    }
    final already =
        await (db.select(db.obligationPayments)..where(
              (t) =>
                  t.linkedTransactionId.equals(transactionId) &
                  t.deletedAt.isNull(),
            ))
            .get();
    if (already.isNotEmpty) {
      throw StateError('transaction is already linked to an obligation');
    }
    final now = _clock();
    await db
        .into(db.obligationPayments)
        .insert(
          ObligationPaymentsCompanion.insert(
            id: _newId('obligation-payment'),
            createdAt: now,
            updatedAt: now,
            obligationId: id,
            amountRial: amountRial,
            paidAt: paidAt,
            settleKind: const Value('bank'),
            linkedTransactionId: Value(transactionId),
            installmentIndex: Value(installmentIndex),
          ),
        );
    await _afterChange(id);
    return get(id);
  }

  /// Undoes one recorded payment (soft delete).
  Future<ObligationEntry?> deletePayment(String paymentId) async {
    final payment = await (db.select(
      db.obligationPayments,
    )..where((t) => t.id.equals(paymentId))).getSingleOrNull();
    if (payment == null) return null;
    final now = _clock();
    await (db.update(
      db.obligationPayments,
    )..where((t) => t.id.equals(paymentId))).write(
      ObligationPaymentsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    await _afterChange(payment.obligationId);
    return get(payment.obligationId);
  }

  /// Marks a check bounced/returned, or clears the mark with
  /// null. Only checks carry a manual status.
  Future<ObligationEntry?> setCheckStatus(String id, String? status) async {
    final entry = await get(id);
    if (entry == null || entry.kind != ObligationKind.check) return entry;
    if (status != null && status != 'bounced' && status != 'returned') {
      throw ArgumentError.value(status, 'status', 'bounced or returned');
    }
    await (db.update(db.obligations)..where((t) => t.id.equals(id))).write(
      ObligationsCompanion(
        manualStatus: Value(status),
        updatedAt: Value(_clock()),
      ),
    );
    await _afterChange(id);
    return get(id);
  }

  /// Keeps the item's due-date reminder aimed at its next due
  /// date (09:00 Tehran, one day advance), creating it on first
  /// use and removing it once nothing is due. Best effort: a
  /// reminder failure must never break saving the item.
  Future<void> _syncReminder(String id) async {
    try {
      final entry = await get(id);
      if (entry == null) return;
      final due = entry.nextDue;
      final reminderId = entry.obligation.reminderId;
      if (due == null) {
        if (reminderId != null) {
          await _reminders.delete(reminderId);
          await (db.update(db.obligations)..where((t) => t.id.equals(id)))
              .write(const ObligationsCompanion(reminderId: Value(null)));
        }
        return;
      }
      final draft = ReminderDraft(
        kind: ReminderKind.bill,
        title: 'سررسید ${entry.kindLabel}: ${entry.obligation.title}',
        personName: entry.obligation.personName,
        dueYear: due.year,
        dueMonth: due.month,
        dueDay: due.day,
        advanceMinutes: 1440,
        amountToman: rialToToman(entry.nextDueRial),
      );
      if (reminderId == null) {
        final created = await _reminders.create(draft);
        await (db.update(db.obligations)..where((t) => t.id.equals(id))).write(
          ObligationsCompanion(reminderId: Value(created.reminder.id)),
        );
      } else {
        final updated = await _reminders.update(reminderId, draft);
        if (updated == null) {
          final created = await _reminders.create(draft);
          await (db.update(
            db.obligations,
          )..where((t) => t.id.equals(id))).write(
            ObligationsCompanion(reminderId: Value(created.reminder.id)),
          );
        }
      }
    } catch (_) {
      // Retried on the next change; the item itself is saved.
    }
  }

  /// Overdue + due-within-a-week open items, for Home attention
  /// and badges. Bounced checks always need attention.
  Future<void> refreshBadge() async {
    try {
      var count = 0;
      for (final entry in await _all()) {
        if (entry.isSettled || entry.isReturned) continue;
        final days = entry.daysUntilDue;
        if (entry.isBounced || (days != null && days <= 7)) count++;
      }
      dueObligations.value = count;
    } catch (_) {
      // Badge keeps its last honest value.
    }
  }

  Future<void> _afterChange(String id) async {
    await _syncReminder(id);
    await refreshBadge();
  }
}
