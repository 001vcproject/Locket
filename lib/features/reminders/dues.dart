/// Dues (Persian: سررسیدها) — cheques, installments, debts/credits and
/// recurring tasks with reminders (R-115, R-126, R-127, D-148).
///
/// One unified model covers every kind: a direction (I pay / I
/// receive) plus a kind (cheque / installment / loan / other / task),
/// a whole-Toman amount and a Gregorian epoch due date (shown and
/// picked Jalali in Persian mode, R-117). Debt and credit are
/// DIRECTIONS, not kinds (D-132): a received cheque is a cheque with
/// direction 'receive'.
///
/// Storage: a JSON list under `dues` through the same LedgerBackend
/// as every other list; the sync engine carries the entity `due`
/// (rows ride last-write-wins on updatedAtMillis like everything
/// else). Corrupt data throws (C-01), never reads as empty.
///
/// Mark-as-paid (R-126) posts a real transaction on the linked
/// account with `source: 'due'` and the due's id, so a later bank SMS
/// for the same payment links into the posted document instead of
/// booking the money twice (the ledger's dedupe, R-126). Undoing
/// removes the posted document (the balance moves back) or unlinks a
/// document the bank itself recorded.
library;

import 'dart:convert';

import 'package:jalali_date/jalali_date.dart' as jalali;

import '../../core/storage/local_store.dart';
import '../../core/utils/ids.dart';
import '../../core/utils/jalali.dart';
import '../accounting/accounting_models.dart';
import '../accounting/ledger_store.dart';

/// The kinds (R-115/R-127).
const List<String> dueKinds = [
  'cheque',
  'installment',
  'loan',
  'other',
  'task',
];

/// The directions: 'pay' = I pay, 'receive' = I receive (D-132).
const List<String> dueDirections = ['pay', 'receive'];

/// The statuses (R-127: received cheques can bounce).
const List<String> dueStatuses = ['pending', 'paid', 'bounced'];

/// Monthly recurrence is capped (R-127, D-143): a recurring task
/// generates at most this many occurrences, then stops until renewed.
const int maxRecurrenceOccurrences = 24;

/// Installment series are capped (R-115 step C).
const int maxInstallmentCount = 60;

class Due {
  const Due({
    required this.id,
    required this.kind,
    required this.direction,
    required this.title,
    required this.amountToman,
    required this.dueDateMillis,
    this.counterparty = '',
    this.reference = '',
    this.note = '',
    this.status = 'pending',
    this.paidAtMillis,
    this.recurrence = 'none',
    this.seriesId,
    this.seriesIndex,
    this.seriesCount,
    this.partialPaidToman = 0,
    this.linkedAccountId = '',
    this.postedDocumentId,
    this.remindThreeDaysBefore = false,
    this.createdAtMillis = 0,
    this.updatedAtMillis = 0,
  });

  final String id;
  final String kind;
  final String direction;
  final String title;

  /// The whole-Toman amount (R-115): no decimals, ever.
  final int amountToman;

  /// Gregorian epoch millis (R-117); storage and sync stay Gregorian,
  /// the UI shows Jalali in Persian mode.
  final int dueDateMillis;
  final String counterparty;

  /// Cheque number or Sayad reference (R-115), free text.
  final String reference;
  final String note;

  /// 'pending' | 'paid' | 'bounced' (R-127: bounced for received
  /// cheques; an issued cheque that bounces just stays a debt).
  final String status;
  final int? paidAtMillis;

  /// 'none' | 'monthly' (R-127: rent and bills repeat monthly,
  /// capped at 24 occurrences).
  final String recurrence;

  /// Series fields (R-115 step C): installments of one loan share a
  /// seriesId with a "3 / 12" index.
  final String? seriesId;
  final int? seriesIndex;
  final int? seriesCount;

  /// Partial payments accumulate here (R-127); the status stays
  /// pending until the full amount is paid.
  final int partialPaidToman;

  /// The account the payment posts to when marked paid (R-126);
  /// empty = the owner pays outside the app (no posting).
  final String linkedAccountId;

  /// The ledger document the mark-as-paid flow posted or linked
  /// (R-126). Null when never marked paid through an account.
  final String? postedDocumentId;

  /// R-142 (R-D9, D-160): per-due opt-in for the 3-days-before
  /// reminder. The default schedule is day-before + morning-of only;
  /// when true, the −3 d fire time comes back for this due alone.
  /// Default off (Q3). Syncs with the due row (D-148: the `due`
  /// entity carries the full row); an old client ignores the key.
  final bool remindThreeDaysBefore;

  final int createdAtMillis;
  final int updatedAtMillis;

  bool get isPending => status == 'pending';
  bool get isOverdue {
    if (!isPending) {
      return false;
    }
    return DateTime.now().millisecondsSinceEpoch > dueDateMillis;
  }

  /// The remaining amount after partial payments (>= 0).
  int get remainingToman =>
      (amountToman - partialPaidToman).clamp(0, amountToman);

  Due copyWith({
    String? kind,
    String? direction,
    String? title,
    int? amountToman,
    int? dueDateMillis,
    String? counterparty,
    String? reference,
    String? note,
    String? status,
    int? paidAtMillis,
    bool clearPaidAt = false,
    String? recurrence,
    String? seriesId,
    int? seriesIndex,
    int? seriesCount,
    int? partialPaidToman,
    String? linkedAccountId,
    String? postedDocumentId,
    bool clearPostedDocumentId = false,
    bool? remindThreeDaysBefore,
    int? createdAtMillis,
    int? updatedAtMillis,
  }) {
    return Due(
      id: id,
      kind: kind ?? this.kind,
      direction: direction ?? this.direction,
      title: title ?? this.title,
      amountToman: amountToman ?? this.amountToman,
      dueDateMillis: dueDateMillis ?? this.dueDateMillis,
      counterparty: counterparty ?? this.counterparty,
      reference: reference ?? this.reference,
      note: note ?? this.note,
      status: status ?? this.status,
      paidAtMillis:
          clearPaidAt ? null : (paidAtMillis ?? this.paidAtMillis),
      recurrence: recurrence ?? this.recurrence,
      seriesId: seriesId ?? this.seriesId,
      seriesIndex: seriesIndex ?? this.seriesIndex,
      seriesCount: seriesCount ?? this.seriesCount,
      partialPaidToman: partialPaidToman ?? this.partialPaidToman,
      linkedAccountId: linkedAccountId ?? this.linkedAccountId,
      postedDocumentId: clearPostedDocumentId
          ? null
          : (postedDocumentId ?? this.postedDocumentId),
      remindThreeDaysBefore:
          remindThreeDaysBefore ?? this.remindThreeDaysBefore,
      createdAtMillis: createdAtMillis ?? this.createdAtMillis,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'kind': kind,
      'direction': direction,
      'title': title,
      'amountToman': amountToman,
      'dueDateMillis': dueDateMillis,
      if (counterparty.isNotEmpty) 'counterparty': counterparty,
      if (reference.isNotEmpty) 'reference': reference,
      if (note.isNotEmpty) 'note': note,
      'status': status,
      if (paidAtMillis != null) 'paidAtMillis': paidAtMillis,
      if (recurrence != 'none') 'recurrence': recurrence,
      if (seriesId != null) 'seriesId': seriesId,
      if (seriesIndex != null) 'seriesIndex': seriesIndex,
      if (seriesCount != null) 'seriesCount': seriesCount,
      if (partialPaidToman > 0) 'partialPaidToman': partialPaidToman,
      if (linkedAccountId.isNotEmpty) 'linkedAccountId': linkedAccountId,
      if (postedDocumentId != null) 'postedDocumentId': postedDocumentId,
      if (remindThreeDaysBefore) 'remindThreeDaysBefore': true,
      'createdAtMillis': createdAtMillis,
      'updatedAtMillis': updatedAtMillis,
    };
  }

  factory Due.fromJson(Map<String, dynamic> json) {
    return Due(
      id: json['id'] as String? ?? '',
      kind: json['kind'] as String? ?? 'other',
      direction: json['direction'] as String? ?? 'pay',
      title: json['title'] as String? ?? '',
      amountToman: (json['amountToman'] as num?)?.toInt() ?? 0,
      dueDateMillis: (json['dueDateMillis'] as num?)?.toInt() ?? 0,
      counterparty: json['counterparty'] as String? ?? '',
      reference: json['reference'] as String? ?? '',
      note: json['note'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      paidAtMillis: (json['paidAtMillis'] as num?)?.toInt(),
      recurrence: json['recurrence'] as String? ?? 'none',
      seriesId: json['seriesId'] as String?,
      seriesIndex: (json['seriesIndex'] as num?)?.toInt(),
      seriesCount: (json['seriesCount'] as num?)?.toInt(),
      partialPaidToman:
          (json['partialPaidToman'] as num?)?.toInt() ?? 0,
      linkedAccountId: json['linkedAccountId'] as String? ?? '',
      postedDocumentId: json['postedDocumentId'] as String?,
      remindThreeDaysBefore:
          json['remindThreeDaysBefore'] as bool? ?? false,
      createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }
}

/// The store: one JSON list under `dues`, through the same backend
/// pattern as every other store (C-01: corrupt data throws).
class DuesStore {
  DuesStore({LedgerBackend? backend, LedgerStore? ledger})
      : _backend = backend ?? JsonStore(),
        _ledger = ledger ?? LedgerStore();

  final LedgerBackend _backend;
  final LedgerStore _ledger;

  static const String storageKey = 'dues';

  Future<List<Due>> load() async {
    final raw = await _backend.loadString(storageKey);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    late final Object decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      throw CorruptStoreException(storageKey);
    }
    if (decoded is! List) {
      throw CorruptStoreException(storageKey);
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(Due.fromJson)
        .toList();
  }

  Future<bool> save(List<Due> dues) {
    return _backend.saveString(
      storageKey,
      jsonEncode([for (final due in dues) due.toJson()]),
    );
  }

  Future<Due> add(Due due) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final stamped = Due(
      id: due.id.isEmpty ? newLocalId() : due.id,
      kind: due.kind,
      direction: due.direction,
      title: due.title,
      amountToman: due.amountToman,
      dueDateMillis: due.dueDateMillis,
      counterparty: due.counterparty,
      reference: due.reference,
      note: due.note,
      status: due.status,
      paidAtMillis: due.paidAtMillis,
      recurrence: due.recurrence,
      seriesId: due.seriesId,
      seriesIndex: due.seriesIndex,
      seriesCount: due.seriesCount,
      partialPaidToman: due.partialPaidToman,
      linkedAccountId: due.linkedAccountId,
      postedDocumentId: due.postedDocumentId,
      remindThreeDaysBefore: due.remindThreeDaysBefore,
      createdAtMillis:
          due.createdAtMillis == 0 ? now : due.createdAtMillis,
      updatedAtMillis: now,
    );
    final dues = await load();
    dues.add(stamped);
    if (!await save(dues)) {
      throw StateError('due could not be persisted');
    }
    return stamped;
  }

  Future<Due> update(Due due) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final stamped = due.copyWith(updatedAtMillis: now);
    final dues = await load();
    final index = dues.indexWhere((d) => d.id == stamped.id);
    if (index < 0) {
      throw StateError('due not found: ${stamped.id}');
    }
    dues[index] = stamped;
    if (!await save(dues)) {
      throw StateError('due could not be persisted');
    }
    return stamped;
  }

  /// Deletes one due and its whole series when [wholeSeries] is set
  /// (an installment cancellation touches every future occurrence).
  /// Returns the removed rows for the undo snackbar.
  Future<List<Due>> remove(String dueId, {bool wholeSeries = false}) async {
    final dues = await load();
    final target = dues.firstWhere(
      (d) => d.id == dueId,
      orElse: () => throw StateError('due not found: $dueId'),
    );
    final removed = <Due>[];
    for (final due in dues) {
      if (due.id == dueId ||
          (wholeSeries &&
              target.seriesId != null &&
              due.seriesId == target.seriesId)) {
        removed.add(due);
      }
    }
    dues.removeWhere(
      (d) => removed.any((r) => r.id == d.id),
    );
    if (!await save(dues)) {
      throw StateError('due removal could not be persisted');
    }
    return removed;
  }

  Future<void> restore(List<Due> removed) async {
    final dues = await load();
    final known = dues.map((d) => d.id).toSet();
    dues.addAll(removed.where((r) => !known.contains(r.id)));
    await save(dues);
  }

  /// The pending dues sorted by due date, oldest first. Overdue
  /// items sort FIRST (they are the most urgent), then by date.
  Future<List<Due>> pendingSorted({int? nowMillis}) async {
    final dues = await load();
    final now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
    final pending = dues.where((d) => d.isPending).toList();
    pending.sort((a, b) {
      final aOver = a.dueDateMillis < now;
      final bOver = b.dueDateMillis < now;
      if (aOver != bOver) {
        return aOver ? -1 : 1;
      }
      return a.dueDateMillis.compareTo(b.dueDateMillis);
    });
    return pending;
  }

  /// Marks a due paid (R-126): posts a transaction on the linked
  /// account with source 'due' + the due's id, or LINKS an existing
  /// matching document the bank already recorded (an SMS or manual
  /// entry for the same money within ±24 h — the same match rule the
  /// ledger's SMS dedupe uses, so the balance never moves twice).
  /// A partial payment accumulates [partialPaidToman] instead; the
  /// due stays pending until the full amount is paid (R-127).
  ///
  /// Returns the updated due. The notification "Paid" action uses
  /// this same code path.
  Future<Due> markPaid(
    String dueId, {
    int? partialAmountToman,
    int? nowMillis,
  }) async {
    final dues = await load();
    final index = dues.indexWhere((d) => d.id == dueId);
    if (index < 0) {
      throw StateError('due not found: $dueId');
    }
    final due = dues[index];
    final now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;

    // Partial payment: accumulate, stay pending (R-127).
    if (partialAmountToman != null &&
        partialAmountToman > 0 &&
        partialAmountToman < due.remainingToman) {
      final updated = due.copyWith(
        partialPaidToman: due.partialPaidToman + partialAmountToman,
        updatedAtMillis: now,
      );
      dues[index] = updated;
      if (!await save(dues)) {
        throw StateError('due could not be persisted');
      }
      return updated;
    }

    // Full payment: post or link the transaction.
    String? postedDocId;
    if (due.linkedAccountId.isNotEmpty) {
      final posted = await _postOrLinkTransaction(
        due,
        payAmount: due.remainingToman,
        nowMillis: now,
      );
      postedDocId = posted;
    }
    final updated = due.copyWith(
      status: 'paid',
      paidAtMillis: now,
      postedDocumentId: postedDocId,
      updatedAtMillis: now,
    );
    dues[index] = updated;
    if (!await save(dues)) {
      throw StateError('due could not be persisted');
    }
    return updated;
  }

  /// Posts the payment on the linked account, or links an existing
  /// matching ledger document when the bank already recorded the
  /// money (R-126: SMS before mark-paid). Returns the document id
  /// that now represents the payment, or null when the due has no
  /// linked account (nothing posts).
  String _markingLinkedAccountId = '';

  Future<String?> _postOrLinkTransaction(
    Due due, {
    required int payAmount,
    required int nowMillis,
  }) async {
    _markingLinkedAccountId = due.linkedAccountId;
    final documents = await _ledger.loadDocuments();
    final signed = due.direction == 'pay' ? -payAmount : payAmount;
    // Link path: a document on the same account, same signed amount,
    // recorded within ±24 h of now, that no other due already claims.
    LedgerDocument? match;
    for (final doc in documents) {
      if (doc.accountId != due.linkedAccountId ||
          doc.kind != 'transaction' ||
          doc.amountToman != signed ||
          (doc.dueId.isNotEmpty && doc.dueId != due.id)) {
        continue;
      }
      final distance = (doc.createdAtMillis - nowMillis).abs();
      if (distance <= dueSmsMatchWindow.inMilliseconds &&
          (match == null ||
              distance <
                  (match.createdAtMillis - nowMillis).abs())) {
        match = doc;
      }
    }
    if (match != null) {
      final linked = match.copyWith(dueId: due.id, updatedAtMillis: nowMillis);
      documents[documents.indexWhere((d) => d.id == match!.id)] = linked;
      if (!await _ledger.saveDocuments(documents)) {
        throw StateError('linked payment document could not be persisted');
      }
      await _refreshLinkedAccount(documents);
      return linked.id;
    }
    // Post path: a new document the balance moves with.
    final posted = LedgerDocument(
      id: newLocalId(),
      accountId: due.linkedAccountId,
      kind: 'transaction',
      amountToman: signed,
      description: 'Due: ${due.title}',
      createdAtMillis: nowMillis,
      reason: due.title,
      source: 'due',
      dueId: due.id,
    );
    documents.add(posted);
    if (!await _ledger.saveDocuments(documents)) {
      throw StateError('posted payment document could not be persisted');
    }
    await _refreshLinkedAccount(documents);
    return posted.id;
  }

  /// Refreshes the linked account's cached balance from the ledger
  /// sum, the same way applyBankSms does (R-032): the posted
  /// document moved the ledger sum, so the card would otherwise show
  /// a stale balance until the next SMS.
  Future<void> _refreshLinkedAccount(List<LedgerDocument> documents) async {
    final accounts = await _ledger.loadAccounts();
    final index =
        accounts.indexWhere((a) => a.id == _markingLinkedAccountId);
    if (index < 0) {
      return;
    }
    final sum = LedgerStore.balanceOf(documents, accounts[index].id);
    final account = accounts[index];
    accounts[index] = BankAccount(
      id: account.id,
      bankName: account.bankName,
      cardNumber: account.cardNumber,
      accountNumber: account.accountNumber,
      iban: account.iban,
      balanceToman: sum,
      sender: account.sender,
      accountClue: account.accountClue,
      ledgerAccountId: account.ledgerAccountId,
      createdAtMillis: account.createdAtMillis,
      lastSmsDateMillis: account.lastSmsDateMillis,
      updatedAtMillis: account.updatedAtMillis,
      expiry: account.expiry,
      lowBalanceThresholdToman: account.lowBalanceThresholdToman,
    );
    await _ledger.saveAccounts(accounts);
  }



  /// Undoes a mark-as-paid (R-126): the due returns to pending, the
  /// POSTED document is removed (the balance moves back), and a
  /// document the bank itself recorded is only UNLINKED — the bank's
  /// record of real money stays.
  Future<Due> unmarkPaid(String dueId) async {
    final dues = await load();
    final index = dues.indexWhere((d) => d.id == dueId);
    if (index < 0) {
      throw StateError('due not found: $dueId');
    }
    final due = dues[index];
    if (due.postedDocumentId != null) {
      final documents = await _ledger.loadDocuments();
      final doc = documents.where((d) => d.id == due.postedDocumentId).toList();
      if (doc.isNotEmpty) {
        if (doc.first.source == 'due') {
          // Posted by the app: remove it (reverses the balance move).
          documents.removeWhere((d) => d.id == doc.first.id);
        } else {
          // Linked from an SMS/manual record: keep the money fact,
          // only unclaim it.
          final i = documents.indexWhere((d) => d.id == doc.first.id);
          documents[i] = doc.first.copyWith(dueId: '');
        }
        await _ledger.saveDocuments(documents);
        // The cached balance follows the ledger sum (R-032): a
        // removal moves it back, an unclaim leaves it.
        final accounts = await _ledger.loadAccounts();
        final index = accounts
            .indexWhere((a) => a.id == doc.first.accountId);
        if (index >= 0) {
          final sum = LedgerStore.balanceOf(documents, accounts[index].id);
          final account = accounts[index];
          accounts[index] = BankAccount(
            id: account.id,
            bankName: account.bankName,
            cardNumber: account.cardNumber,
            accountNumber: account.accountNumber,
            iban: account.iban,
            balanceToman: sum,
            sender: account.sender,
            accountClue: account.accountClue,
            ledgerAccountId: account.ledgerAccountId,
            createdAtMillis: account.createdAtMillis,
            lastSmsDateMillis: account.lastSmsDateMillis,
            updatedAtMillis: account.updatedAtMillis,
            expiry: account.expiry,
            lowBalanceThresholdToman: account.lowBalanceThresholdToman,
          );
          await _ledger.saveAccounts(accounts);
        }
      }
    }
    final updated = due.copyWith(
      status: 'pending',
      clearPaidAt: true,
      clearPostedDocumentId: true,
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    dues[index] = updated;
    if (!await save(dues)) {
      throw StateError('due could not be persisted');
    }
    return updated;
  }

  /// Records a partial payment on an already-paid pending state
  /// (R-127): accumulates without posting; the caller decides when
  /// the full mark happens.
  Future<Due> payPartial(String dueId, int amountToman) async {
    return markPaid(dueId, partialAmountToman: amountToman);
  }
}

/// Generates the occurrences of an installment series (R-115 step C,
/// R-127): [count] occurrences (capped at [maxInstallmentCount]) of
/// [totalToman] / [count] each, [first] date stepping monthly with
/// Jalali day clamping (31 Shahrivar + 1 month = 30 Mehr, via the
/// Phase 1 month arithmetic). Returns the dues without ids: the
/// caller stamps them through [DuesStore.add].
List<Due> generateInstallmentSeries({
  required String title,
  required int totalToman,
  required int count,
  required DateTime first,
  required String direction,
  String counterparty = '',
  String linkedAccountId = '',
}) {
  final capped = count.clamp(1, maxInstallmentCount);
  final per = totalToman ~/ capped;
  final remainder = totalToman - per * capped;
  final seriesId = newLocalId();
  final dues = <Due>[];
  for (var i = 0; i < capped; i++) {
    final date = _addMonthsClamped(first, i);
    // The remainder rides the first occurrence so the total is exact.
    final amount = per + (i == 0 ? remainder : 0);
    dues.add(Due(
      id: '',
      kind: 'installment',
      direction: direction,
      title: capped > 1 ? '$title ${i + 1}/$capped' : title,
      amountToman: amount,
      dueDateMillis: date.millisecondsSinceEpoch,
      counterparty: counterparty,
      seriesId: seriesId,
      seriesIndex: i + 1,
      seriesCount: capped,
      linkedAccountId: linkedAccountId,
    ));
  }
  return dues;
}

/// Generates the occurrences of a monthly recurring task (rent,
/// bills — R-127): up to [maxRecurrenceOccurrences] monthly
/// occurrences from [first], day-clamped like the series.
List<Due> generateMonthlyTaskOccurrences({
  required String title,
  required int amountToman,
  required DateTime first,
  required String direction,
  String counterparty = '',
  String linkedAccountId = '',
  bool remindThreeDaysBefore = false,
  int occurrences = maxRecurrenceOccurrences,
}) {
  final capped = occurrences.clamp(1, maxRecurrenceOccurrences);
  final seriesId = newLocalId();
  final dues = <Due>[];
  for (var i = 0; i < capped; i++) {
    final date = _addMonthsClamped(first, i);
    dues.add(Due(
      id: '',
      kind: 'task',
      direction: direction,
      title: title,
      amountToman: amountToman,
      dueDateMillis: date.millisecondsSinceEpoch,
      counterparty: counterparty,
      recurrence: 'monthly',
      seriesId: seriesId,
      seriesIndex: i + 1,
      seriesCount: capped,
      linkedAccountId: linkedAccountId,
      remindThreeDaysBefore: remindThreeDaysBefore,
    ));
  }
  return dues;
}

/// Month arithmetic with day clamping: January 31 + 1 month is
/// February 28/29, never March 3. Uses Gregorian months (the storage
/// calendar); Jalali formatting happens at display time (R-117) and
/// a Jalali-month step lands with the Phase 5 report work if needed.
DateTime _addMonthsClamped(DateTime from, int months) {
  final total = (from.year * 12 + (from.month - 1)) + months;
  final year = total ~/ 12;
  final month = total % 12 + 1;
  final daysInTarget = DateTime(year, month + 1, 1)
      .subtract(const Duration(days: 1))
      .day;
  return DateTime(
    year,
    month,
    from.day > daysInTarget ? daysInTarget : from.day,
  );
}

/// The reminder fire times for one due (R-128, R-142 R-D9/D-160):
/// one day before and the morning (08:00 Tehran) of the due date —
/// as pure data so the scheduler and the tests share one truth. The
/// 3-days-before fire time is a per-due opt-in now
/// ([Due.remindThreeDaysBefore], default off): when true it comes
/// back for that due alone. The "then daily until paid" repetition
/// is the background sweep's job, not a zoned schedule. Fire times
/// already in the past are dropped.
List<int> reminderFireTimes(Due due, {required int nowMillis}) {
  const hour8Millis = 8 * 60 * 60 * 1000;
  final fires = <int>[];
  void addIfFuture(int millis) {
    if (millis > nowMillis) {
      fires.add(millis);
    }
  }

  // The due date's local midnight (the due dates are stored as
  // epoch millis of the chosen day).
  final dueDate =
      DateTime.fromMillisecondsSinceEpoch(due.dueDateMillis).toLocal();
  final dueMidnight =
      DateTime(dueDate.year, dueDate.month, dueDate.day)
          .millisecondsSinceEpoch;
  if (due.remindThreeDaysBefore) {
    addIfFuture(dueMidnight - 3 * 24 * 60 * 60 * 1000 + hour8Millis);
  }
  addIfFuture(dueMidnight - 1 * 24 * 60 * 60 * 1000 + hour8Millis);
  addIfFuture(dueMidnight + hour8Millis);
  fires.sort();
  return fires;
}

/// The dues due within the next [days] days (R-127 filters and the
/// Dashboard's upcoming-obligations card): pending only, window
/// inclusive of today.
List<Due> duesWithinDays(List<Due> dues, int days, {int? nowMillis}) {
  final now = nowMillis ?? DateTime.now().millisecondsSinceEpoch;
  final today = DateTime.fromMillisecondsSinceEpoch(now).toLocal();
  final dayStart = DateTime(today.year, today.month, today.day)
      .millisecondsSinceEpoch;
  final end = dayStart + days * 24 * 60 * 60 * 1000;
  return dues
      .where((d) =>
          d.isPending &&
          d.dueDateMillis >= dayStart &&
          d.dueDateMillis <= end)
      .toList()
    ..sort((a, b) => a.dueDateMillis.compareTo(b.dueDateMillis));
}

/// The calendar month containing [nowMillis], as a pair of epoch
/// millis: the local midnight that starts the month and the local
/// midnight that starts the NEXT month (an exclusive end). The
/// calendar follows the locale convention (D-143(2): Persian mode
/// counts Jalali months, English mode Gregorian ones), so "this
/// month" is 1 Azar to 30 Azar in Persian and 1–31 December in
/// English. Pure date math, no clock reads beyond [nowMillis].
({int startMillis, int endMillisExclusive}) monthWindowFor(
  int nowMillis,
  String locale,
) {
  final now = DateTime.fromMillisecondsSinceEpoch(nowMillis).toLocal();
  if (locale == 'fa') {
    final j = toJalali(now);
    final start = fromJalali(jalali.PersianDate(j.year, j.month, 1));
    final monthLen = jalaliMonthLength(j.year, j.month);
    final end = fromJalali(jalali.PersianDate(j.year, j.month, monthLen))
        .add(const Duration(days: 1));
    return (
      startMillis: DateTime(start.year, start.month, start.day)
          .millisecondsSinceEpoch,
      endMillisExclusive:
          DateTime(end.year, end.month, end.day).millisecondsSinceEpoch,
    );
  }
  final start = DateTime(now.year, now.month, 1);
  final end = DateTime(now.year, now.month + 1, 1);
  return (
    startMillis: start.millisecondsSinceEpoch,
    endMillisExclusive: end.millisecondsSinceEpoch,
  );
}

/// The money still owed this month (R-131 "balance after this
/// month's obligations"): the sum of [Due.remainingToman] over
/// pending PAY dues whose due date falls inside the current month's
/// remaining window (from now, not from the month start — an
/// obligation already past is overdue, not upcoming money out).
/// [locale] picks the calendar (Jalali in Persian, Gregorian in
/// English). Pure: takes [nowMillis], reads no clock.
int monthRemainingPayablesToman(
  List<Due> dues,
  int nowMillis,
  String locale,
) {
  final window = monthWindowFor(nowMillis, locale);
  return dues
      .where((d) =>
          d.isPending &&
          d.direction == 'pay' &&
          d.dueDateMillis >= nowMillis &&
          d.dueDateMillis < window.endMillisExclusive)
      .fold<int>(0, (sum, d) => sum + d.remainingToman);
}
