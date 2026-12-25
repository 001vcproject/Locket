import 'dart:io';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';

import '../../core/db/database.dart';
import '../../core/jalali.dart';
import '../../core/money.dart';
import '../../core/sample_state.dart';

/// Notebook reminders (step 6.2, R-034).
///
/// Broad life reminders, not only financial: birthdays (with the
/// turning age), appointments, anniversaries, memorials, bills,
/// rent, document/insurance expiry, subscriptions, medication,
/// car service, travel and follow-ups. Dates are Jalali with
/// Asia/Tehran wall time; lunar/Gregorian calendars are deferred
/// by the owner. The anchor date is stored as Jalali fields and
/// occurrences are computed, so monthly/yearly recurrence clamps
/// to short months (31 -> 30, Esfand 30 -> 29) and returns to the
/// anchor day when the month allows it again.
///
/// Notification scheduling is native Android (AlarmManager via
/// [PlatformReminderScheduler], decision D-017): Dart computes the
/// next few fire instants and mirrors them to the native side,
/// which stores titles encrypted with a Keystore key (the
/// encrypted database key is unavailable while locked) and
/// reschedules after reboot. Windows has no background scheduler
/// yet: reminders there are in-app only, and the UI says so.
enum ReminderKind {
  birthday('تولد'),
  appointment('قرار'),
  anniversary('سالگرد ازدواج'),
  memorial('سالگرد درگذشت'),
  bill('قبض'),
  rent('اجاره'),
  expiry('انقضای مدرک یا بیمه'),
  subscription('اشتراک'),
  medication('دارو'),
  carService('سرویس خودرو'),
  travel('سفر'),
  followUp('پیگیری'),
  custom('سفارشی');

  const ReminderKind(this.label);
  final String label;

  static ReminderKind fromName(String name) => values.firstWhere(
    (k) => k.name == name,
    orElse: () => ReminderKind.custom,
  );

  /// Sensible starting repeat when the owner picks this kind;
  /// always editable in the editor.
  ReminderRepeat get defaultRepeat => switch (this) {
    ReminderKind.birthday ||
    ReminderKind.anniversary ||
    ReminderKind.memorial => ReminderRepeat.yearly,
    ReminderKind.medication => ReminderRepeat.daily,
    ReminderKind.subscription => ReminderRepeat.monthly,
    _ => ReminderRepeat.none,
  };

  /// Sensible starting advance notice, in minutes.
  int get defaultAdvanceMinutes => switch (this) {
    ReminderKind.birthday ||
    ReminderKind.anniversary ||
    ReminderKind.memorial ||
    ReminderKind.bill ||
    ReminderKind.rent ||
    ReminderKind.expiry ||
    ReminderKind.subscription ||
    ReminderKind.travel => 1440,
    _ => 0,
  };

  bool get wantsPerson => switch (this) {
    ReminderKind.birthday ||
    ReminderKind.appointment ||
    ReminderKind.anniversary ||
    ReminderKind.memorial ||
    ReminderKind.followUp => true,
    _ => false,
  };

  bool get wantsAmount => switch (this) {
    ReminderKind.bill ||
    ReminderKind.rent ||
    ReminderKind.subscription ||
    ReminderKind.expiry => true,
    _ => false,
  };
}

enum ReminderRepeat {
  none('بدون تکرار'),
  daily('هر روز'),
  weekly('هر هفته'),
  monthly('هر ماه'),
  yearly('هر سال');

  const ReminderRepeat(this.label);
  final String label;

  static ReminderRepeat fromName(String name) => values.firstWhere(
    (r) => r.name == name,
    orElse: () => ReminderRepeat.none,
  );
}

enum ReminderGroup { overdue, today, upcoming, done }

/// Advance-notice choices offered in the editor (minutes, label).
const reminderAdvanceChoices = <(int, String)>[
  (0, 'سر وقت'),
  (15, '۱۵ دقیقه قبل'),
  (60, '۱ ساعت قبل'),
  (1440, '۱ روز قبل'),
  (4320, '۳ روز قبل'),
  (10080, '۷ روز قبل'),
];

/// The [index]-th occurrence instant (UTC) of a reminder anchored
/// at [anchor] Jalali date, [hour]:[minute] Tehran wall time.
/// Index 0 is the anchor itself. Monthly/yearly clamp the day to
/// the target month's length.
DateTime reminderOccurrenceUtc({
  required JalaliDate anchor,
  required int hour,
  required int minute,
  required ReminderRepeat repeat,
  required int index,
}) {
  final date = switch (repeat) {
    ReminderRepeat.none => anchor,
    ReminderRepeat.daily => jalaliFromDayNumber(
      jalaliDayNumber(anchor) + index,
    ),
    ReminderRepeat.weekly => jalaliFromDayNumber(
      jalaliDayNumber(anchor) + 7 * index,
    ),
    ReminderRepeat.monthly => () {
      final total = (anchor.year * 12 + anchor.month - 1) + index;
      final year = total ~/ 12;
      final month = total % 12 + 1;
      final day = min(anchor.day, jalaliMonthDays(year, month));
      return JalaliDate(year, month, day);
    }(),
    ReminderRepeat.yearly => JalaliDate(
      anchor.year + index,
      anchor.month,
      min(anchor.day, jalaliMonthDays(anchor.year + index, anchor.month)),
    ),
  };
  return gregorianFromJalali(date)
      .add(Duration(hours: hour, minutes: minute))
      .subtract(tehranOffset);
}

/// Editor input for creating or updating a reminder.
class ReminderDraft {
  const ReminderDraft({
    required this.kind,
    required this.title,
    this.personName,
    this.note,
    required this.dueYear,
    required this.dueMonth,
    required this.dueDay,
    this.dueHour = 9,
    this.dueMinute = 0,
    this.repeat = ReminderRepeat.none,
    this.advanceMinutes = 0,
    this.amountToman,
    this.birthYear,
  });

  final ReminderKind kind;
  final String title;
  final String? personName;
  final String? note;
  final int dueYear;
  final int dueMonth;
  final int dueDay;
  final int dueHour;
  final int dueMinute;
  final ReminderRepeat repeat;
  final int advanceMinutes;
  final int? amountToman;
  final int? birthYear;
}

/// A reminder row plus its computed pending occurrence.
class ReminderEntry {
  const ReminderEntry(this.reminder, this.pendingDueUtc, this.pendingIndex);

  final Reminder reminder;

  /// Next not-yet-completed occurrence instant; null when done.
  /// May be in the past (overdue): occurrences are never silently
  /// skipped, the owner marks them done.
  final DateTime? pendingDueUtc;
  final int pendingIndex;

  ReminderKind get kind => ReminderKind.fromName(reminder.kind);
  ReminderRepeat get repeat => ReminderRepeat.fromName(reminder.repeat);
  bool get isDone => reminder.status == 'done' || pendingDueUtc == null;

  /// Age turning at the pending occurrence (birthdays only).
  int? get turningAge {
    final birth = reminder.birthYear;
    final due = pendingDueUtc;
    if (kind != ReminderKind.birthday || birth == null || due == null) {
      return null;
    }
    return jalaliMonthOf(due).year - birth;
  }

  /// Persian one-line summary under the title: due label, repeat,
  /// turning age and amount. Amount hiding is applied by the page
  /// (eye toggle), which swaps in [subtitleWithoutAmount].
  String get subtitle => _subtitle(withAmount: true);
  String get subtitleWithoutAmount => _subtitle(withAmount: false);

  String _subtitle({required bool withAmount}) {
    final parts = <String>[kind.label];
    final due = pendingDueUtc;
    if (due != null) parts.add(reminderDueLabel(due));
    if (repeat != ReminderRepeat.none) parts.add(repeat.label);
    final age = turningAge;
    if (age != null && age > 0) {
      parts.add('${toPersianDigits('$age')} ساله می‌شود');
    }
    final amount = reminder.amountToman;
    if (withAmount && amount != null) {
      // Plain grouped digits: formatToman's LTR isolate would
      // flip the unit order inside this RTL sentence.
      // Explicit RTL embedding keeps «۲۵۰٬۰۰۰ تومان» in reading
      // order inside the sentence.
      parts.add('\u202b${_groupedPersian(amount)} تومان\u202c');
    }
    // RLM anchors keep digit-leading parts (dates, amounts) in
    // logical RTL order instead of bidi-scrambling the line.
    return parts.map((part) => '\u200f$part').join('، ');
  }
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

/// «امروز ۰۹:۰۰» / «فردا ۰۹:۰۰» / «۱۵ دی ۱۴۰۵، ۰۹:۰۰» (Tehran).
String reminderDueLabel(DateTime dueUtc, {DateTime? nowUtc}) {
  final local = dueUtc.toUtc().add(tehranOffset);
  final now = (nowUtc ?? DateTime.now().toUtc()).add(tehranOffset);
  final time =
      '${toPersianDigits(local.hour.toString().padLeft(2, '0'))}:'
      '${toPersianDigits(local.minute.toString().padLeft(2, '0'))}';
  final dayDiff = DateTime.utc(
    local.year,
    local.month,
    local.day,
  ).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
  if (dayDiff == 0) return 'امروز $time';
  if (dayDiff == 1) return 'فردا $time';
  if (dayDiff == -1) return 'دیروز $time';
  final j = jalaliFromGregorian(local);
  return '${toPersianDigits('${j.day}')} ${j.monthName} '
      '${toPersianDigits('${j.year}')}، $time';
}

/// One notification to schedule natively.
class ScheduledReminder {
  const ScheduledReminder({
    required this.id,
    required this.fireAtUtc,
    required this.title,
    required this.body,
  });

  /// Stable per reminder+occurrence, so re-sync replaces cleanly.
  final String id;
  final DateTime fireAtUtc;
  final String title;
  final String body;
}

/// Native notification scheduling boundary. The fake in tests
/// records what would be scheduled; Windows reports unsupported
/// (in-app only) instead of pretending.
abstract class ReminderScheduler {
  bool get isSupported;
  Future<void> sync(List<ScheduledReminder> items);
  Future<bool> hasPermission();
  Future<bool> requestPermission();
  Future<bool> canScheduleExact();
  Future<void> openExactAlarmSettings();
}

/// Android AlarmManager bridge (D-017). Fire instants are computed
/// in Dart (Jalali math lives here); native stores the mirrored
/// list with titles encrypted under a Keystore key, posts the
/// notification when an alarm fires, and reschedules after boot.
class PlatformReminderScheduler implements ReminderScheduler {
  PlatformReminderScheduler([MethodChannel? channel])
    : _channel = channel ?? const MethodChannel('ir.locket.locket/reminders');

  final MethodChannel _channel;

  @override
  bool get isSupported => Platform.isAndroid;

  @override
  Future<void> sync(List<ScheduledReminder> items) async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('syncReminders', {
      'items': [
        for (final item in items)
          {
            'id': item.id,
            'fireAtMs': item.fireAtUtc.millisecondsSinceEpoch,
            'title': item.title,
            'body': item.body,
          },
      ],
    });
  }

  @override
  Future<bool> hasPermission() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('hasPermission') ?? false;
  }

  @override
  Future<bool> requestPermission() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('requestPermission') ?? false;
  }

  @override
  Future<bool> canScheduleExact() async {
    if (!isSupported) return false;
    return await _channel.invokeMethod<bool>('canScheduleExact') ?? false;
  }

  @override
  Future<void> openExactAlarmSettings() async {
    if (!isSupported) return;
    await _channel.invokeMethod<void>('openExactAlarmSettings');
  }
}

class RemindersService {
  RemindersService(
    this.db, {
    DateTime Function()? clock,
    Random? random,
    ReminderScheduler? scheduler,
  }) : _clock = clock ?? (() => DateTime.now().toUtc()),
       _random = random ?? Random.secure(),
       _scheduler = scheduler ?? PlatformReminderScheduler();

  final LocketDatabase db;
  final DateTime Function() _clock;
  final Random _random;
  final ReminderScheduler _scheduler;

  ReminderScheduler get scheduler => _scheduler;

  String _newId() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'reminder:${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  JalaliDate _anchor(Reminder r) => JalaliDate(r.dueYear, r.dueMonth, r.dueDay);

  DateTime _occurrence(Reminder r, int index) => reminderOccurrenceUtc(
    anchor: _anchor(r),
    hour: r.dueHour,
    minute: r.dueMinute,
    repeat: ReminderRepeat.fromName(r.repeat),
    index: index,
  );

  /// First occurrence not yet completed. Completed occurrences
  /// are those at or before lastDoneAt; a one-time reminder with
  /// lastDoneAt set (or status done) has none left.
  ReminderEntry _entry(Reminder r) {
    if (r.status == 'done') return ReminderEntry(r, null, 0);
    final repeat = ReminderRepeat.fromName(r.repeat);
    final lastDone = r.lastDoneAt;
    if (repeat == ReminderRepeat.none) {
      if (lastDone != null) return ReminderEntry(r, null, 0);
      return ReminderEntry(r, _occurrence(r, 0), 0);
    }
    var index = 0;
    // Estimate then adjust; occurrences are monotonic in index.
    if (lastDone != null) {
      final anchorDue = _occurrence(r, 0);
      final elapsedDays = lastDone.difference(anchorDue).inDays;
      index = switch (repeat) {
        ReminderRepeat.daily => max(0, elapsedDays),
        ReminderRepeat.weekly => max(0, elapsedDays ~/ 7),
        ReminderRepeat.monthly => max(0, elapsedDays ~/ 28),
        ReminderRepeat.yearly => max(0, elapsedDays ~/ 365),
        ReminderRepeat.none => 0,
      };
      while (index > 0 && _occurrence(r, index - 1).isAfter(lastDone)) {
        index--;
      }
      while (!_occurrence(r, index).isAfter(lastDone)) {
        index++;
      }
    }
    return ReminderEntry(r, _occurrence(r, index), index);
  }

  Future<List<ReminderEntry>> _all() async {
    final rows =
        await (db.select(db.reminders)
              ..where((t) => t.deletedAt.isNull())
              ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]))
            .get();
    return rows.map(_entry).toList();
  }

  /// Reminders grouped for the list page: overdue, today,
  /// upcoming (Tehran calendar days), then done. Each group is
  /// sorted by due instant.
  Future<Map<ReminderGroup, List<ReminderEntry>>> grouped() async {
    final now = _clock();
    final tehranNow = now.add(tehranOffset);
    final todayStartUtc = DateTime.utc(
      tehranNow.year,
      tehranNow.month,
      tehranNow.day,
    ).subtract(tehranOffset);
    final tomorrowStartUtc = todayStartUtc.add(const Duration(days: 1));
    final groups = <ReminderGroup, List<ReminderEntry>>{
      for (final g in ReminderGroup.values) g: [],
    };
    for (final entry in await _all()) {
      final due = entry.pendingDueUtc;
      if (entry.isDone || due == null) {
        groups[ReminderGroup.done]!.add(entry);
      } else if (due.isBefore(todayStartUtc)) {
        groups[ReminderGroup.overdue]!.add(entry);
      } else if (due.isBefore(tomorrowStartUtc)) {
        groups[ReminderGroup.today]!.add(entry);
      } else {
        groups[ReminderGroup.upcoming]!.add(entry);
      }
    }
    for (final list in groups.values) {
      list.sort(
        (a, b) => (a.pendingDueUtc ?? a.reminder.updatedAt).compareTo(
          b.pendingDueUtc ?? b.reminder.updatedAt,
        ),
      );
    }
    return groups;
  }

  Future<ReminderEntry?> get(String id) async {
    final row = await (db.select(
      db.reminders,
    )..where((t) => t.id.equals(id) & t.deletedAt.isNull())).getSingleOrNull();
    return row == null ? null : _entry(row);
  }

  RemindersCompanion _companion(ReminderDraft draft, DateTime now) {
    final day = min(
      draft.dueDay,
      jalaliMonthDays(draft.dueYear, draft.dueMonth),
    );
    return RemindersCompanion(
      kind: Value(draft.kind.name),
      title: Value(draft.title.trim()),
      personName: Value(_blankToNull(draft.personName)),
      note: Value(_blankToNull(draft.note)),
      dueYear: Value(draft.dueYear),
      dueMonth: Value(draft.dueMonth),
      dueDay: Value(day),
      dueHour: Value(draft.dueHour.clamp(0, 23)),
      dueMinute: Value(draft.dueMinute.clamp(0, 59)),
      repeat: Value(draft.repeat.name),
      advanceMinutes: Value(max(0, draft.advanceMinutes)),
      amountToman: Value(draft.amountToman),
      birthYear: Value(draft.birthYear),
      updatedAt: Value(now),
    );
  }

  static String? _blankToNull(String? value) =>
      value == null || value.trim().isEmpty ? null : value.trim();

  Future<ReminderEntry> create(ReminderDraft draft) async {
    final now = _clock();
    final id = _newId();
    await db
        .into(db.reminders)
        .insert(
          _companion(draft, now).copyWith(
            id: Value(id),
            createdAt: Value(now),
            status: const Value('active'),
          ),
        );
    await _afterChange();
    return (await get(id))!;
  }

  Future<ReminderEntry?> update(String id, ReminderDraft draft) async {
    final existing = await get(id);
    if (existing == null) return null;
    // Moving a completed one-time reminder to a new due instant
    // re-arms it (owner rescheduled it, or an obligation's auto
    // due-date reminder followed a payment to the next slot).
    // Editing only the title keeps it done.
    final old = existing.reminder;
    final newDue = reminderOccurrenceUtc(
      anchor: JalaliDate(
        draft.dueYear,
        draft.dueMonth,
        min(draft.dueDay, jalaliMonthDays(draft.dueYear, draft.dueMonth)),
      ),
      hour: draft.dueHour.clamp(0, 23),
      minute: draft.dueMinute.clamp(0, 59),
      repeat: ReminderRepeat.none,
      index: 0,
    );
    final oldDue = _occurrence(old, 0);
    final lastDone = old.lastDoneAt;
    final rearm =
        draft.repeat == ReminderRepeat.none &&
        lastDone != null &&
        newDue != oldDue;
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      _companion(draft, _clock()).copyWith(
        status: Value(existing.isDone && !rearm ? old.status : 'active'),
        lastDoneAt: rearm ? const Value(null) : const Value.absent(),
        cashSettledAt: rearm ? const Value(null) : const Value.absent(),
        cashSettledOccurrenceIndex: rearm
            ? const Value(null)
            : const Value.absent(),
        snoozedUntil: const Value(null),
      ),
    );
    await _afterChange();
    return get(id);
  }

  Future<void> delete(String id) async {
    final now = _clock();
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
    await _afterChange();
  }

  /// Marks the pending occurrence done. Repeating reminders
  /// advance to the next occurrence; one-time reminders close.
  /// Marking an upcoming occurrence done early completes that
  /// occurrence, not a past one.
  Future<ReminderEntry?> markDone(String id) async {
    final entry = await get(id);
    if (entry == null || entry.isDone) return entry;
    final now = _clock();
    final due = entry.pendingDueUtc!;
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(
        lastDoneAt: Value(due),
        status: Value(entry.repeat == ReminderRepeat.none ? 'done' : 'active'),
        snoozedUntil: const Value(null),
        updatedAt: Value(now),
      ),
    );
    await _afterChange();
    return get(id);
  }

  /// Settles the pending occurrence in cash, without a bank
  /// link (step 6.5, R-046): marks it done exactly like
  /// [markDone] and stamps when/which occurrence was cash-paid,
  /// so no Accounting entry exists and the link-suggestion
  /// engine never offers a bank transaction for it afterwards.
  Future<ReminderEntry?> settleCash(String id) async {
    final entry = await get(id);
    if (entry == null || entry.isDone) return entry;
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(
        cashSettledAt: Value(_clock()),
        cashSettledOccurrenceIndex: Value(entry.pendingIndex),
      ),
    );
    return markDone(id);
  }

  /// Reopens a done reminder (undo). A repeating reminder undoes
  /// only its last completed occurrence, never the whole series.
  Future<ReminderEntry?> reopen(String id) async {
    final entry = await get(id);
    if (entry == null) return null;
    final r = entry.reminder;
    DateTime? previousDone;
    var clearCash = true;
    if (entry.repeat != ReminderRepeat.none && r.lastDoneAt != null) {
      final completedIndex = entry.pendingIndex - 1;
      if (completedIndex >= 1) {
        previousDone = _occurrence(r, completedIndex - 1);
      }
      clearCash = r.cashSettledOccurrenceIndex == completedIndex;
    }
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(
        status: const Value('active'),
        lastDoneAt: Value(previousDone),
        cashSettledAt: clearCash ? const Value(null) : const Value.absent(),
        cashSettledOccurrenceIndex: clearCash
            ? const Value(null)
            : const Value.absent(),
        updatedAt: Value(_clock()),
      ),
    );
    await _afterChange();
    return get(id);
  }

  /// Snoozes the next notification by [by] from now; the due
  /// date itself does not move.
  Future<ReminderEntry?> snooze(String id, Duration by) async {
    await (db.update(db.reminders)..where((t) => t.id.equals(id))).write(
      RemindersCompanion(
        snoozedUntil: Value(_clock().add(by)),
        updatedAt: Value(_clock()),
      ),
    );
    await _afterChange();
    return get(id);
  }

  /// Fire instant for one occurrence: due minus advance notice.
  /// Quiet hours (23:00-07:00 Tehran, same window as transaction
  /// notifications) defer advance notices to 07:00 when that is
  /// still before the due instant; a due-time reminder the owner
  /// set inside quiet hours (night medication) fires as set.
  DateTime fireAtFor(ReminderEntry entry, DateTime dueUtc) {
    final advance = entry.reminder.advanceMinutes;
    var fire = dueUtc.subtract(Duration(minutes: advance));
    if (advance > 0) {
      final local = fire.add(tehranOffset);
      if (local.hour >= 23 || local.hour < 7) {
        var morning = DateTime.utc(local.year, local.month, local.day, 7);
        if (local.hour >= 23) morning = morning.add(const Duration(days: 1));
        final deferred = morning.subtract(tehranOffset);
        if (deferred.isBefore(dueUtc)) fire = deferred;
      }
    }
    return fire;
  }

  /// The native schedule: next few occurrences per active
  /// reminder (so repeating reminders keep firing for a while
  /// even if the app is not opened), future fire times only,
  /// soonest first, capped. A snoozed pending occurrence fires
  /// at the snooze instant instead.
  Future<List<ScheduledReminder>> schedule() async {
    final now = _clock();
    final items = <ScheduledReminder>[];
    for (final entry in await _all()) {
      if (entry.isDone) continue;
      final r = entry.reminder;
      for (var k = 0; k < 4; k++) {
        final index = entry.pendingIndex + k;
        if (entry.repeat == ReminderRepeat.none && k > 0) break;
        final due = _occurrence(r, index);
        var fire = fireAtFor(entry, due);
        final snoozed = r.snoozedUntil?.toUtc();
        if (k == 0 && snoozed != null && snoozed.isAfter(fire)) {
          fire = snoozed;
        }
        if (!fire.isAfter(now)) {
          // Advance notice already missed (reminder created or
          // edited inside its advance window): still notify at
          // the due time instead of staying silent.
          if (!due.isAfter(now)) continue;
          fire = due;
        }
        items.add(
          ScheduledReminder(
            id: '${r.id}#$index',
            fireAtUtc: fire,
            title: r.title,
            body: '${entry.kind.label}، ${reminderDueLabel(due, nowUtc: now)}',
          ),
        );
      }
    }
    items.sort((a, b) => a.fireAtUtc.compareTo(b.fireAtUtc));
    return items.take(200).toList();
  }

  /// Mirrors the schedule to the native scheduler and refreshes
  /// the due-reminders badge. Best effort: scheduling must never
  /// break saving a reminder (permission may be denied; the
  /// in-app list still shows everything).
  /// Last mirrored schedule fingerprint (step 10.2): the shell
  /// resyncs every minute for badges, but re-mirroring cancels
  /// and recreates every native alarm each time. Skip the
  /// native mirror when the schedule is unchanged; a fresh app
  /// start always mirrors once.
  static String? _lastMirroredSchedule;

  Future<void> resync() async {
    try {
      final items = await schedule();
      final fingerprint = [
        for (final item in items)
          '${item.id}|${item.fireAtUtc.toIso8601String()}|'
              '${item.title}|${item.body}',
      ].join('\n');
      if (fingerprint != _lastMirroredSchedule) {
        await _scheduler.sync(items);
        _lastMirroredSchedule = fingerprint;
      }
    } catch (_) {
      // Retried on next unlock/change.
    }
    await refreshBadge();
  }

  /// Overdue + due-today count for Home/notifications badges.
  Future<void> refreshBadge() async {
    try {
      final groups = await grouped();
      // Obligation due-date reminders (step 6.3) are counted
      // under dueObligations, not twice.
      final linked =
          await (db.selectOnly(db.obligations)
                ..addColumns([db.obligations.reminderId])
                ..where(db.obligations.reminderId.isNotNull()))
              .get();
      final linkedIds = {
        for (final row in linked) row.read(db.obligations.reminderId),
      };
      final now = _clock();
      dueReminders.value = [
        ...groups[ReminderGroup.overdue]!,
        ...groups[ReminderGroup.today]!,
        // Phase-9 audit: on Windows there is no background
        // notification, so an advance notice whose fire time
        // has arrived must count in-app too, not only on the
        // due day.
        ...groups[ReminderGroup.upcoming]!.where(
          (e) =>
              e.reminder.advanceMinutes > 0 &&
              e.pendingDueUtc != null &&
              !e.pendingDueUtc!
                  .subtract(Duration(minutes: e.reminder.advanceMinutes))
                  .isAfter(now),
        ),
      ].where((e) => !linkedIds.contains(e.reminder.id)).length;
    } catch (_) {
      // Badge keeps its last honest value.
    }
  }

  Future<void> _afterChange() => resync();
}
