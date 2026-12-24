import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/obligations_page.dart';
import 'package:locket/features/notebook/reminders.dart';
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

  @override
  bool get isSupported => true;
  @override
  Future<void> sync(List<ScheduledReminder> items) async => synced = items;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> canScheduleExact() async => true;
  @override
  Future<void> openExactAlarmSettings() async {}
}

ObligationDraft _draft({
  ObligationKind kind = ObligationKind.debt,
  ObligationDirection direction = ObligationDirection.owe,
  String title = 'بدهی به علی',
  String? personName = 'علی',
  int totalToman = 1000000,
  int year = 1405,
  int month = 11,
  int day = 10,
  int? installmentCount,
  int intervalMonths = 1,
  String? bankName,
  String? serialTail,
}) => ObligationDraft(
  kind: kind,
  direction: direction,
  title: title,
  personName: personName,
  totalToman: totalToman,
  dueYear: year,
  dueMonth: month,
  dueDay: day,
  installmentCount: installmentCount,
  intervalMonths: intervalMonths,
  bankName: bankName,
  serialTail: serialTail,
);

void main() {
  late LocketDatabase db;
  late FakeScheduler scheduler;
  late ObligationsService obligations;
  // 2026-12-25 10:00 UTC = 13:30 Tehran = 4 Dey 1405.
  var now = DateTime.utc(2026, 12, 25, 10);

  setUp(() {
    db = LocketDatabase.memory();
    scheduler = FakeScheduler();
    now = DateTime.utc(2026, 12, 25, 10);
    obligations = ObligationsService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    dueObligations.value = 0;
    dueReminders.value = 0;
  });
  tearDown(() => db.close());

  test('installment schedule: Jalali months clamp, sums exact', () async {
    // First due 31 Shahrivar 1405, monthly: 30 Mehr, 30 Aban,
    // 30 Azar, 30 Dey, 30 Bahman, 29 Esfand (1405 not leap),
    // then back to 31 Farvardin 1406.
    final entry = await obligations.create(
      _draft(
        kind: ObligationKind.installment,
        title: 'وام خودرو',
        personName: null,
        totalToman: 7000000,
        year: 1405,
        month: 6,
        day: 31,
        installmentCount: 8,
      ),
    );
    final dues = [for (final slot in entry.schedule) slot.due];
    expect(dues, [
      const JalaliDate(1405, 6, 31),
      const JalaliDate(1405, 7, 30),
      const JalaliDate(1405, 8, 30),
      const JalaliDate(1405, 9, 30),
      const JalaliDate(1405, 10, 30),
      const JalaliDate(1405, 11, 30),
      const JalaliDate(1405, 12, 29),
      const JalaliDate(1406, 1, 31),
    ]);
    // 7,000,000 Toman = 70,000,000 Rial over 8: 8,750,000 each.
    expect(entry.schedule.every((s) => s.amountRial == 8750000), isTrue);
    expect(
      entry.schedule.fold(0, (sum, s) => sum + s.amountRial),
      entry.totalRial,
    );

    // Uneven split: last installment absorbs the remainder.
    final uneven = await obligations.create(
      _draft(
        kind: ObligationKind.installment,
        title: 'قسط نامساوی',
        personName: null,
        totalToman: 100,
        installmentCount: 3,
      ),
    );
    expect([for (final s in uneven.schedule) s.amountRial], [333, 333, 334]);
    expect(uneven.totalRial, 1000);
  });

  test('partial payments: remaining exact, overpay rejected', () async {
    final entry = await obligations.create(_draft());
    expect(entry.remainingRial, 10000000);
    expect(entry.status, ObligationStatus.open);

    final after = await obligations.recordPayment(
      entry.obligation.id,
      amountToman: 400000,
    );
    expect(after!.paidRial, 4000000);
    expect(after.remainingRial, 6000000);
    expect(after.status, ObligationStatus.partial);

    await expectLater(
      obligations.recordPayment(entry.obligation.id, amountToman: 600001),
      throwsArgumentError,
    );
    await expectLater(
      obligations.recordPayment(entry.obligation.id, amountToman: 0),
      throwsArgumentError,
    );

    final settled = await obligations.recordPayment(
      entry.obligation.id,
      amountToman: 600000,
    );
    expect(settled!.remainingRial, 0);
    expect(settled.status, ObligationStatus.settled);
    expect(settled.nextDue, isNull);

    // Undo the last payment reopens the remainder.
    final reopened = await obligations.deletePayment(settled.payments.last.id);
    expect(reopened!.remainingRial, 6000000);
    expect(reopened.status, ObligationStatus.partial);
  });

  test('installment payments allocate oldest first', () async {
    final entry = await obligations.create(
      _draft(
        kind: ObligationKind.installment,
        title: 'وام',
        personName: null,
        totalToman: 1200000,
        year: 1405,
        month: 10,
        day: 1,
        installmentCount: 12,
      ),
    );
    // First installment due 1 Dey is overdue at 4 Dey.
    expect(entry.isOverdue, isTrue);
    expect(entry.nextDue, const JalaliDate(1405, 10, 1));
    expect(entry.nextDueRial, 1000000);

    // Pay 1.5 installments: first closes, second is half paid.
    final after = await obligations.recordPayment(
      entry.obligation.id,
      amountToman: 150000,
    );
    expect(after!.schedule[0].isPaid, isTrue);
    expect(after.schedule[1].isPartial, isTrue);
    expect(after.schedule[1].remainingRial, 500000);
    expect(after.nextDue, const JalaliDate(1405, 11, 1));
    expect(after.isOverdue, isFalse);
    expect(after.remainingRial, 10500000);
  });

  test('per-person totals net across debts, claims and checks', () async {
    await obligations.create(_draft(totalToman: 1000000)); // owe Ali
    await obligations.create(
      _draft(
        direction: ObligationDirection.owed,
        title: 'طلب از علی',
        totalToman: 300000,
      ),
    );
    final check = await obligations.create(
      _draft(
        kind: ObligationKind.check,
        direction: ObligationDirection.owed,
        title: 'چک علی',
        totalToman: 200000,
        bankName: 'بانک ملت',
        serialTail: '4321',
      ),
    );
    await obligations.create(
      _draft(title: 'بدهی به سارا', personName: 'سارا', totalToman: 500000),
    );
    await obligations.create(
      _draft(
        kind: ObligationKind.installment,
        title: 'وام بانکی',
        personName: null,
        totalToman: 2400000,
        installmentCount: 12,
      ),
    );
    // Partially pay the Ali debt: remaining 600,000 Toman.
    final aliDebt = (await obligations.list()).firstWhere(
      (e) => e.obligation.title == 'بدهی به علی',
    );
    await obligations.recordPayment(aliDebt.obligation.id, amountToman: 400000);

    final totals = await obligations.totals();
    expect(totals.iOweRial, (600000 + 500000 + 2400000) * 10);
    expect(totals.owedToMeRial, (300000 + 200000) * 10);
    expect(totals.netRial, totals.owedToMeRial - totals.iOweRial);

    final people = await obligations.perPersonTotals();
    expect(people.length, 2);
    final ali = people.firstWhere((person) => person.personName == 'علی');
    expect(ali.iOweRial, 6000000);
    expect(ali.owedToMeRial, 5000000);
    expect(ali.netRial, -1000000);
    final sara = people.firstWhere((person) => person.personName == 'سارا');
    expect(sara.netRial, -5000000);
    // Largest absolute net first.
    expect(people.first.personName, 'سارا');

    // A returned check leaves the totals; a bounced one stays.
    await obligations.setCheckStatus(check.obligation.id, 'returned');
    var after = await obligations.totals();
    expect(after.owedToMeRial, 3000000);
    await obligations.setCheckStatus(check.obligation.id, 'bounced');
    after = await obligations.totals();
    expect(after.owedToMeRial, 5000000);
    final bounced = await obligations.get(check.obligation.id);
    expect(bounced!.status, ObligationStatus.bounced);
  });

  test('overdue grouping, filters and badge count', () async {
    await obligations.create(
      _draft(title: 'عقب‌افتاده', month: 10, day: 1), // 1 Dey < 4 Dey
    );
    await obligations.create(
      _draft(title: 'نزدیک', month: 10, day: 8), // within a week
    );
    await obligations.create(_draft(title: 'دور', month: 12, day: 1));
    final settled = await obligations.create(
      _draft(title: 'تسویه', month: 10, day: 2),
    );
    await obligations.recordPayment(
      settled.obligation.id,
      amountToman: 1000000,
    );

    final all = await obligations.list();
    expect(all.first.obligation.title, 'عقب‌افتاده');
    expect(all.last.obligation.title, 'تسویه');
    final overdue = await obligations.list(filter: ObligationFilter.overdue);
    expect(overdue.single.obligation.title, 'عقب‌افتاده');
    expect(overdue.single.status, ObligationStatus.overdue);
    expect(overdue.single.daysUntilDue, -3);
    final settledList = await obligations.list(
      filter: ObligationFilter.settled,
    );
    expect(settledList.single.obligation.title, 'تسویه');
    // Badge: overdue + due within a week; settled/distant excluded.
    expect(dueObligations.value, 2);
  });

  test('due-date reminder follows next due and clears on settle', () async {
    final entry = await obligations.create(
      _draft(
        kind: ObligationKind.installment,
        title: 'وام مسکن',
        personName: null,
        totalToman: 1200000,
        year: 1405,
        month: 11,
        day: 15,
        installmentCount: 12,
      ),
    );
    final reminders = RemindersService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    var groups = await reminders.grouped();
    var all = groups.values.expand((g) => g).toList();
    expect(all.single.reminder.title, 'سررسید اقساط: وام مسکن');
    expect(all.single.reminder.dueMonth, 11);
    expect(all.single.reminder.dueDay, 15);
    expect(all.single.reminder.amountToman, 100000);
    expect(all.single.reminder.advanceMinutes, 1440);
    expect(entry.obligation.reminderId, all.single.reminder.id);

    // Paying the first installment moves the reminder a month on.
    await obligations.recordPayment(entry.obligation.id, amountToman: 100000);
    groups = await reminders.grouped();
    all = groups.values.expand((g) => g).toList();
    expect(all.single.reminder.dueMonth, 12);
    expect(all.single.reminder.dueDay, 15);

    // Settling removes the reminder entirely.
    await obligations.recordPayment(entry.obligation.id, amountToman: 1100000);
    groups = await reminders.grouped();
    expect(groups.values.expand((g) => g), isEmpty);
    final settled = await obligations.get(entry.obligation.id);
    expect(settled!.obligation.reminderId, isNull);
  });

  test('obligations persist across reopen; v10 migrates to v11', () async {
    final dir = await Directory.systemTemp.createTemp('locket-obligations-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'obligations.db'));
    var fileDb = LocketDatabase(NativeDatabase(file));
    final service = ObligationsService(fileDb, clock: () => now);
    final created = await service.create(_draft(title: 'ماندگار'));
    await service.recordPayment(created.obligation.id, amountToman: 250000);
    await fileDb.close();

    fileDb = LocketDatabase(NativeDatabase(file));
    addTearDown(fileDb.close);
    final reopened = await ObligationsService(fileDb, clock: () => now).list();
    expect(reopened.single.obligation.title, 'ماندگار');
    expect(reopened.single.remainingRial, 7500000);
    expect(await fileDb.schemaVersionQuery(), 11);

    final migFile = File(p.join(dir.path, 'v10.db'));
    final raw = sqlite.sqlite3.open(migFile.path);
    raw.execute('''
      CREATE TABLE app_meta (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
      INSERT INTO app_meta VALUES ('device', 'synthetic', 0);
      PRAGMA user_version = 10;
    ''');
    raw.close();
    final migrated = LocketDatabase(NativeDatabase(migFile));
    addTearDown(migrated.close);
    expect(await migrated.schemaVersionQuery(), 11);
    expect(
      (await migrated.select(migrated.appMeta).get()).single.value,
      'synthetic',
    );
    final entry = await ObligationsService(
      migrated,
      clock: () => now,
    ).create(_draft(title: 'پس از مهاجرت'));
    expect(entry.obligation.title, 'پس از مهاجرت');
  });

  testWidgets('obligations page: totals, person net, detail payment', (
    tester,
  ) async {
    final entry = await obligations.create(_draft());
    await obligations.create(
      _draft(
        direction: ObligationDirection.owed,
        title: 'طلب از علی',
        totalToman: 300000,
      ),
    );
    await tester.pumpWidget(
      _app(
        ObligationsPage(database: db, scheduler: scheduler, clock: () => now),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('بدهی‌ها و چک‌ها'), findsWidgets);
    expect(find.text('بدهی به علی'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('حساب هر شخص'), 200);
    await tester.pumpAndSettle();
    expect(find.text('در مجموع بدهکارم'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('بدهی به علی'), -200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('بدهی به علی'));
    await tester.pumpAndSettle();
    expect(find.text('ثبت پرداخت'), findsOneWidget);
    await tester.tap(find.text('ثبت پرداخت'));
    await tester.pumpAndSettle();
    // Default amount is the next due (full remaining); pay half.
    await tester.enterText(
      find.widgetWithText(TextField, 'مبلغ پرداختی به تومان'),
      '۵۰۰٬۰۰۰',
    );
    await tester.tap(find.text('ثبت پرداخت').last);
    await tester.pumpAndSettle();
    final after = await obligations.get(entry.obligation.id);
    expect(after!.remainingRial, 5000000);
    expect(after.status, ObligationStatus.partial);
  });

  testWidgets('editor creates an installment plan', (tester) async {
    await tester.pumpWidget(
      _app(
        ObligationsPage(database: db, scheduler: scheduler, clock: () => now),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('مورد جدید'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('اقساط'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'عنوان'),
      'وام خودرو',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'مبلغ کل اقساط به تومان'),
      '۱۲۰۰۰۰۰۰',
    );
    await tester.tap(find.text('ذخیره'));
    await tester.pumpAndSettle();
    expect(find.text('وام خودرو'), findsOneWidget);
    final all = await obligations.list();
    expect(all.single.kind, ObligationKind.installment);
    expect(all.single.schedule.length, 12);
    expect(all.single.schedule.first.amountRial, 10000000);
  });
}
