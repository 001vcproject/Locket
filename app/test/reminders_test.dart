import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/features/notebook/reminders_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

class FakeScheduler implements ReminderScheduler {
  List<ScheduledReminder> synced = const [];
  int syncCount = 0;
  bool permission = true;
  bool exact = true;

  @override
  bool get isSupported => true;
  @override
  Future<void> sync(List<ScheduledReminder> items) async {
    synced = items;
    syncCount++;
  }

  @override
  Future<bool> hasPermission() async => permission;
  @override
  Future<bool> requestPermission() async => permission = true;
  @override
  Future<bool> canScheduleExact() async => exact;
  @override
  Future<void> openExactAlarmSettings() async {}
}

ReminderDraft _draft({
  ReminderKind kind = ReminderKind.appointment,
  String title = 'قرار دندان‌پزشکی',
  int year = 1405,
  int month = 10,
  int day = 10,
  int hour = 9,
  int minute = 0,
  ReminderRepeat repeat = ReminderRepeat.none,
  int advanceMinutes = 0,
  int? amountToman,
  int? birthYear,
  String? personName,
}) => ReminderDraft(
  kind: kind,
  title: title,
  personName: personName,
  dueYear: year,
  dueMonth: month,
  dueDay: day,
  dueHour: hour,
  dueMinute: minute,
  repeat: repeat,
  advanceMinutes: advanceMinutes,
  amountToman: amountToman,
  birthYear: birthYear,
);

void main() {
  late LocketDatabase db;
  late FakeScheduler scheduler;
  late RemindersService reminders;
  // 2026-12-25 10:00 UTC = 13:30 Tehran = 4 Dey 1405.
  var now = DateTime.utc(2026, 12, 25, 10);

  setUp(() {
    db = LocketDatabase.memory();
    scheduler = FakeScheduler();
    now = DateTime.utc(2026, 12, 25, 10);
    reminders = RemindersService(db, clock: () => now, scheduler: scheduler);
  });
  tearDown(() => db.close());

  group('occurrence math (Jalali, Tehran)', () {
    test('one-time due converts Tehran wall time to UTC', () {
      final due = reminderOccurrenceUtc(
        anchor: const JalaliDate(1405, 10, 10),
        hour: 9,
        minute: 30,
        repeat: ReminderRepeat.none,
        index: 0,
      );
      // 10 Dey 1405 = 2026-12-31; 09:30 Tehran = 06:00 UTC.
      expect(due, DateTime.utc(2026, 12, 31, 6));
    });

    test('daily and weekly step by Jalali days across month end', () {
      final anchor = JalaliDate(1405, 10, 30); // Dey has 30 days.
      final next = reminderOccurrenceUtc(
        anchor: anchor,
        hour: 8,
        minute: 0,
        repeat: ReminderRepeat.daily,
        index: 1,
      );
      expect(
        jalaliMonthOf(next),
        predicate<JalaliDate>(
          (j) => j.year == 1405 && j.month == 11 && j.day == 1,
        ),
      );
      final weekly = reminderOccurrenceUtc(
        anchor: anchor,
        hour: 8,
        minute: 0,
        repeat: ReminderRepeat.weekly,
        index: 2,
      );
      final j = jalaliMonthOf(weekly);
      expect((j.month, j.day), (11, 14));
    });

    test('monthly clamps to short months and returns to anchor day', () {
      // Anchor 31 Shahrivar; Mehr has 30 days, Aban 30, Azar 30,
      // Dey 30, Bahman 30, Esfand 29/30, Farvardin 31 again.
      final anchor = JalaliDate(1405, 6, 31);
      JalaliDate at(int k) => jalaliMonthOf(
        reminderOccurrenceUtc(
          anchor: anchor,
          hour: 9,
          minute: 0,
          repeat: ReminderRepeat.monthly,
          index: k,
        ),
      );
      expect((at(1).month, at(1).day), (7, 30));
      expect((at(6).month, at(6).day), (12, 29)); // 1405 not leap
      expect((at(7).year, at(7).month, at(7).day), (1406, 1, 31));
    });

    test('yearly Esfand 30 falls to 29 in common years, back in leap', () {
      // 1403 is a leap year (Esfand 30 exists); 1404/1405 common,
      // 1408 leap again.
      final anchor = JalaliDate(1403, 12, 30);
      JalaliDate at(int k) => jalaliMonthOf(
        reminderOccurrenceUtc(
          anchor: anchor,
          hour: 9,
          minute: 0,
          repeat: ReminderRepeat.yearly,
          index: k,
        ),
      );
      expect((at(0).year, at(0).day), (1403, 30));
      expect((at(1).year, at(1).day), (1404, 29));
      expect((at(5).year, at(5).day), (1408, 30));
    });

    test('pending occurrence skips completed ones, keeps overdue', () async {
      final entry = await reminders.create(
        _draft(day: 2, repeat: ReminderRepeat.daily, title: 'دارو'),
      );
      // Anchor 2 Dey, now 4 Dey: pending is the 2 Dey occurrence
      // (overdue), not silently skipped to today.
      expect(entry.pendingDueUtc, isNotNull);
      final j = jalaliMonthOf(entry.pendingDueUtc!);
      expect(j.day, 2);
      final afterDone = await reminders.markDone(entry.reminder.id);
      expect(jalaliMonthOf(afterDone!.pendingDueUtc!).day, 3);
    });
  });

  test('create/edit/delete with grouping overdue/today/upcoming', () async {
    await reminders.create(_draft(title: 'گذشته', day: 1));
    await reminders.create(_draft(title: 'امروز', day: 4, hour: 20));
    final future = await reminders.create(_draft(title: 'آینده', day: 20));
    var groups = await reminders.grouped();
    expect(groups[ReminderGroup.overdue]!.single.reminder.title, 'گذشته');
    expect(groups[ReminderGroup.today]!.single.reminder.title, 'امروز');
    expect(groups[ReminderGroup.upcoming]!.single.reminder.title, 'آینده');

    await reminders.update(
      future.reminder.id,
      _draft(title: 'آینده ویرایش‌شده', day: 21),
    );
    groups = await reminders.grouped();
    expect(
      groups[ReminderGroup.upcoming]!.single.reminder.title,
      'آینده ویرایش‌شده',
    );

    await reminders.delete(future.reminder.id);
    groups = await reminders.grouped();
    expect(groups[ReminderGroup.upcoming], isEmpty);
  });

  test('birthday shows turning age; amount kept in Toman', () async {
    final entry = await reminders.create(
      _draft(
        kind: ReminderKind.birthday,
        title: 'تولد سارا',
        personName: 'سارا',
        year: 1405,
        month: 10,
        day: 15,
        repeat: ReminderRepeat.yearly,
        advanceMinutes: 1440,
        birthYear: 1375,
      ),
    );
    expect(entry.turningAge, 30);
    expect(entry.subtitle, contains('۳۰ ساله می‌شود'));

    final bill = await reminders.create(
      _draft(
        kind: ReminderKind.bill,
        title: 'قبض برق',
        day: 12,
        amountToman: 250000,
      ),
    );
    expect(bill.reminder.amountToman, 250000);
    expect(bill.subtitle, contains('۲۵۰٬۰۰۰'));
    expect(bill.subtitle, contains('تومان'));
  });

  test('done closes one-time; snooze moves only the fire time', () async {
    final once = await reminders.create(_draft(title: 'یک‌بار', day: 4));
    final done = await reminders.markDone(once.reminder.id);
    expect(done!.isDone, isTrue);
    final groups = await reminders.grouped();
    expect(groups[ReminderGroup.done]!.single.reminder.title, 'یک‌بار');
    expect(scheduler.synced.where((s) => s.title == 'یک‌بار'), isEmpty);

    final med = await reminders.create(
      _draft(
        kind: ReminderKind.medication,
        title: 'قرص',
        day: 4,
        hour: 14,
        repeat: ReminderRepeat.daily,
      ),
    );
    final before = scheduler.synced.firstWhere((s) => s.title == 'قرص');
    final snoozed = await reminders.snooze(
      med.reminder.id,
      const Duration(hours: 2),
    );
    expect(snoozed!.pendingDueUtc, med.pendingDueUtc);
    final after = scheduler.synced.firstWhere((s) => s.title == 'قرص');
    expect(after.fireAtUtc, now.add(const Duration(hours: 2)));
    expect(after.fireAtUtc.isAfter(before.fireAtUtc), isTrue);
  });

  test('advance notice fires early; quiet hours defer advance only', () async {
    // Due tomorrow 08:00 Tehran, advance 12h -> fire today 20:00
    // Tehran, outside quiet hours.
    await reminders.create(
      _draft(title: 'قرار صبح', day: 5, hour: 8, advanceMinutes: 720),
    );
    final item = scheduler.synced.firstWhere((s) => s.title == 'قرار صبح');
    final fireTehran = item.fireAtUtc.add(tehranOffset);
    expect(fireTehran.hour, 20);

    // Due day 6 at 09:00, advance 12h -> fire day 5 21:00 fine;
    // advance 10h from 08:00 due -> 22:00, still before 23:00.
    // Due 09:00 with 11h advance -> 22:00 previous... use 9h
    // advance from 08:00 -> 23:00 quiet, deferred to 07:00 due day.
    await reminders.create(
      _draft(title: 'سرویس خودرو', day: 8, hour: 8, advanceMinutes: 540),
    );
    final quiet = scheduler.synced.firstWhere((s) => s.title == 'سرویس خودرو');
    final quietTehran = quiet.fireAtUtc.add(tehranOffset);
    expect(quietTehran.hour, 7);
    expect(jalaliMonthOf(quiet.fireAtUtc).day, 8);

    // A due-time (no advance) reminder inside quiet hours fires
    // as set: medication at 23:30 is the owner's choice.
    await reminders.create(
      _draft(
        kind: ReminderKind.medication,
        title: 'داروی شب',
        day: 4,
        hour: 23,
        minute: 30,
        repeat: ReminderRepeat.daily,
      ),
    );
    final night = scheduler.synced.firstWhere((s) => s.title == 'داروی شب');
    expect(night.fireAtUtc.add(tehranOffset).hour, 23);
  });

  test('scheduler receives next occurrences, capped and future only', () async {
    await reminders.create(
      _draft(
        kind: ReminderKind.medication,
        title: 'داروی روزانه',
        day: 4,
        hour: 21,
        repeat: ReminderRepeat.daily,
      ),
    );
    final items = scheduler.synced
        .where((s) => s.title == 'داروی روزانه')
        .toList();
    expect(items.length, greaterThanOrEqualTo(3));
    expect(items.every((s) => s.fireAtUtc.isAfter(now)), isTrue);
    expect(scheduler.syncCount, greaterThan(0));
  });

  test('reminders persist across reopen; v9 migrates to v10', () async {
    final dir = await Directory.systemTemp.createTemp('locket-reminders-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'reminders.db'));
    var fileDb = LocketDatabase(NativeDatabase(file));
    final service = RemindersService(fileDb, clock: () => now);
    await service.create(_draft(title: 'ماندگار', day: 20));
    await fileDb.close();

    fileDb = LocketDatabase(NativeDatabase(file));
    addTearDown(fileDb.close);
    final reopened = await RemindersService(fileDb, clock: () => now).grouped();
    expect(reopened[ReminderGroup.upcoming]!.single.reminder.title, 'ماندگار');
    expect(await fileDb.schemaVersionQuery(), 12);

    final migFile = File(p.join(dir.path, 'v9.db'));
    final raw = sqlite.sqlite3.open(migFile.path);
    raw.execute('''
      CREATE TABLE app_meta (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
      INSERT INTO app_meta VALUES ('device', 'synthetic', 0);
      PRAGMA user_version = 9;
    ''');
    raw.close();
    final migrated = LocketDatabase(NativeDatabase(migFile));
    addTearDown(migrated.close);
    expect(await migrated.schemaVersionQuery(), 12);
    expect(
      (await migrated.select(migrated.appMeta).get()).single.value,
      'synthetic',
    );
    final entry = await RemindersService(
      migrated,
      clock: () => now,
    ).create(_draft(title: 'پس از مهاجرت', day: 20));
    expect(entry.reminder.title, 'پس از مهاجرت');
  });

  testWidgets('reminders page: groups, add, done', (tester) async {
    await reminders.create(_draft(title: 'قبض آب', day: 1));
    await reminders.create(
      _draft(
        kind: ReminderKind.birthday,
        title: 'تولد سارا',
        day: 15,
        repeat: ReminderRepeat.yearly,
        birthYear: 1375,
      ),
    );
    await tester.pumpWidget(
      _app(RemindersPage(database: db, scheduler: scheduler, clock: () => now)),
    );
    await tester.pumpAndSettle();
    expect(find.text('عقب‌افتاده'), findsOneWidget);
    expect(find.text('قبض آب'), findsOneWidget);
    expect(find.text('تولد سارا'), findsOneWidget);
    expect(find.textContaining('۳۰ ساله می‌شود'), findsOneWidget);

    // Mark the overdue one done from the list.
    await tester.tap(find.byTooltip('انجام شد').first);
    await tester.pumpAndSettle();
    expect(find.text('انجام‌شده'), findsOneWidget);
  });

  testWidgets('editor creates a reminder with kind defaults', (tester) async {
    await tester.pumpWidget(
      _app(RemindersPage(database: db, scheduler: scheduler, clock: () => now)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادآوری جدید'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'عنوان یادآوری'),
      'تمدید بیمه',
    );
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(find.text('تمدید بیمه'), findsOneWidget);
    final groups = await reminders.grouped();
    final all = groups.values.expand((g) => g).toList();
    expect(all.single.reminder.title, 'تمدید بیمه');
  });
}
