import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/transactions.dart';
import 'package:locket/features/notebook/notes.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/features/notebook/transaction_linking.dart';
import 'package:locket/features/sample_pages.dart';
import 'package:material_ui/material_ui.dart';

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

void main() {
  late LocketDatabase db;
  late FakeScheduler scheduler;
  late NotesService notes;
  late RemindersService reminders;
  late ObligationsService obligations;
  late TransactionLinkingService linking;
  // 2026-12-25 10:00 UTC = 13:30 Tehran = 4 Dey 1405.
  var now = DateTime.utc(2026, 12, 25, 10);

  setUp(() async {
    now = DateTime.utc(2026, 12, 25, 10);
    db = LocketDatabase.memory();
    scheduler = FakeScheduler();
    notes = NotesService(db, clock: () => now);
    reminders = RemindersService(db, clock: () => now, scheduler: scheduler);
    obligations = ObligationsService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    linking = TransactionLinkingService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    dueReminders.value = 0;
    dueObligations.value = 0;
    linkSuggestions.value = 0;
    await db
        .into(db.bankAccounts)
        .insert(
          BankAccountsCompanion.insert(
            id: 'a1',
            createdAt: now,
            updatedAt: now,
            bank: 'blu',
            accountTail: const Value('0001'),
            balanceRial: const Value(1000000000),
            lastBalanceAt: Value(now),
          ),
        );
  });
  tearDown(() => db.close());

  Future<void> tx(
    String id,
    String direction,
    int amountRial, {
    DateTime? at,
  }) => db
      .into(db.bankTransactions)
      .insert(
        BankTransactionsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          accountId: 'a1',
          senderId: 'sender',
          fingerprint: id,
          direction: direction,
          amountRial: amountRial,
          occurredAt: at ?? now,
        ),
      );

  ReminderDraft billDraft({int day = 5, int advance = 1440}) => ReminderDraft(
    kind: ReminderKind.bill,
    title: 'قبض برق',
    dueYear: 1405,
    dueMonth: 10,
    dueDay: day,
    advanceMinutes: advance,
    amountToman: 250000,
  );

  test('missed advance notice still fires at the due time', () async {
    // Due tomorrow 09:00 Tehran, one-day advance was today 09:00,
    // already past at 13:30. The owner must still get a
    // notification at the due time, not silence.
    final entry = await reminders.create(billDraft());
    final scheduled = await reminders.schedule();
    expect(scheduled, hasLength(1));
    expect(scheduled.single.id, '${entry.reminder.id}#0');
    expect(scheduled.single.fireAtUtc, entry.pendingDueUtc);
  });

  test('editing a done reminder to a future date re-arms it', () async {
    final entry = await reminders.create(billDraft(day: 4, advance: 0));
    await reminders.markDone(entry.reminder.id);
    expect((await reminders.get(entry.reminder.id))!.isDone, isTrue);

    final edited = await reminders.update(
      entry.reminder.id,
      billDraft(day: 20, advance: 0),
    );
    expect(edited!.isDone, isFalse);
    expect(edited.pendingDueUtc, isNotNull);
    expect(await reminders.schedule(), isNotEmpty);
  });

  test(
    'obligation due reminder re-arms after done + partial payment',
    () async {
      final entry = await obligations.create(
        const ObligationDraft(
          kind: ObligationKind.installment,
          direction: ObligationDirection.owe,
          title: 'وام خودرو',
          totalToman: 12000000,
          dueYear: 1405,
          dueMonth: 10,
          dueDay: 10,
          installmentCount: 12,
        ),
      );
      final reminderId = (await obligations.get(entry.obligation.id))!
          .obligation
          .reminderId!;
      // Owner dismisses the due reminder, then pays the installment;
      // the reminder must aim at the next installment, not stay done.
      await reminders.markDone(reminderId);
      await obligations.recordCashPayment(
        entry.obligation.id,
        amountToman: 1000000,
      );
      final reminder = await reminders.get(reminderId);
      expect(reminder!.isDone, isFalse);
      expect(reminder.pendingDueUtc, isNotNull);
    },
  );

  test('deleted auto reminder is recreated on next change', () async {
    final entry = await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: 'بدهی',
        totalToman: 500000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 10,
      ),
    );
    final reminderId = (await obligations.get(entry.obligation.id))!
        .obligation
        .reminderId!;
    await reminders.delete(reminderId);
    expect(await reminders.get(reminderId), isNull);

    await obligations.recordCashPayment(entry.obligation.id, amountToman: 1000);
    final after = await obligations.get(entry.obligation.id);
    expect(after!.obligation.reminderId, isNotNull);
    expect(after.obligation.reminderId, isNot(reminderId));
    expect(await reminders.get(after.obligation.reminderId!), isNotNull);
  });

  test('reopen undoes only the last repeating occurrence', () async {
    final entry = await reminders.create(
      const ReminderDraft(
        kind: ReminderKind.medication,
        title: 'دارو',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 1,
        repeat: ReminderRepeat.daily,
      ),
    );
    await reminders.markDone(entry.reminder.id); // day 1
    await reminders.markDone(entry.reminder.id); // day 2
    var current = await reminders.get(entry.reminder.id);
    expect(current!.pendingIndex, 2);

    current = await reminders.reopen(entry.reminder.id);
    expect(current!.pendingIndex, 1, reason: 'only day 2 reopens');
  });

  test('per-person totals merge Arabic/Persian spellings', () async {
    await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: 'بدهی اول',
        personName: 'علي كريمي',
        totalToman: 100000,
        dueYear: 1405,
        dueMonth: 11,
        dueDay: 1,
      ),
    );
    await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owed,
        title: 'طلب',
        personName: 'علی  کریمی',
        totalToman: 30000,
        dueYear: 1405,
        dueMonth: 11,
        dueDay: 1,
      ),
    );
    final people = await obligations.perPersonTotals();
    expect(people, hasLength(1));
    expect(people.single.iOweRial, 1000000);
    expect(people.single.owedToMeRial, 300000);
    expect(people.single.netRial, -700000);
  });

  test('changing a returned check into a debt clears the mark', () async {
    final entry = await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.check,
        direction: ObligationDirection.owe,
        title: 'چک',
        totalToman: 500000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 10,
      ),
    );
    await obligations.setCheckStatus(entry.obligation.id, 'returned');
    expect((await obligations.totals()).iOweRial, 0);

    final edited = await obligations.update(
      entry.obligation.id,
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: 'بدهی',
        totalToman: 500000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 10,
      ),
    );
    expect(edited!.isReturned, isFalse);
    expect(edited.status, ObligationStatus.open);
    expect((await obligations.totals()).iOweRial, 5000000);
  });

  test('owed installment link stamps an income category', () async {
    final entry = await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.installment,
        direction: ObligationDirection.owed,
        title: 'اقساط فروش',
        totalToman: 1200000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 10,
        installmentCount: 12,
      ),
    );
    await tx('t1', 'credit', 1000000);
    await linking.linkObligation('t1', entry.obligation.id);
    final linkedTx = await TransactionsService(db).byId('t1');
    expect(linkedTx!.categoryId, 'category:received-person');
    expect(linkedTx.reason, 'دریافت قسط «اقساط فروش»');
  });

  test('note search ignores ZWNJ and alef variants', () async {
    await notes.create(title: 'برنامه', body: 'می‌شود فردا با آقا رضا رفت');
    expect(await notes.list(query: 'میشود'), hasLength(1));
    expect(await notes.list(query: 'اقا رضا'), hasLength(1));
    expect(await notes.list(query: 'می شود'), hasLength(1));
  });

  test('badge does not double-count a due item with a suggestion', () async {
    // Installment due today (due-obligation badge) with an exact
    // debit today (link suggestion): one item needs attention.
    await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.installment,
        direction: ObligationDirection.owe,
        title: 'وام خودرو',
        totalToman: 12000000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 4,
        installmentCount: 12,
      ),
    );
    await tx('t1', 'debit', 10000000);
    await obligations.refreshBadge();
    await linking.refreshBadge();
    expect(dueObligations.value, 1);
    expect(await linking.suggestions(), hasLength(1));
    expect(
      linkSuggestions.value,
      0,
      reason: 'already counted under due obligations',
    );
  });

  test('cash-settled daily reminder is not suggested again', () async {
    final entry = await reminders.create(
      const ReminderDraft(
        kind: ReminderKind.bill,
        title: 'قبض روزانه',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 4,
        repeat: ReminderRepeat.daily,
        amountToman: 100000,
      ),
    );
    await tx('t1', 'debit', 1000000);
    await reminders.settleCash(entry.reminder.id);
    // Tomorrow's occurrence is pending; today's debit paid the
    // cash-settled occurrence and must not settle tomorrow too.
    expect(await linking.suggestions(), isEmpty);
  });

  testWidgets('global search finds notebook body and person, no sample tx', (
    tester,
  ) async {
    await notes.create(title: 'سفر', body: 'دریاچه شورابیل');
    await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owed,
        title: 'طلب',
        personName: 'رضا کریمی',
        totalToman: 100000,
        dueYear: 1405,
        dueMonth: 11,
        dueDay: 1,
      ),
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: SearchPage(database: db)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('واریز حقوق'), findsNothing);
    expect(
      find.textContaining('سررسید طلب'),
      findsNothing,
      reason: 'auto due-date reminder does not duplicate the obligation',
    );
    await tester.enterText(find.byType(TextField), 'شورابیل');
    await tester.pumpAndSettle();
    expect(find.text('سفر'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'كريمي');
    await tester.pumpAndSettle();
    expect(find.text('طلب'), findsOneWidget);
  });
}
