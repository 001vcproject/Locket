import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/monthly_report.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/obligations_page.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/features/notebook/reminders_page.dart';
import 'package:locket/features/notebook/transaction_linking.dart';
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
  @override
  bool get isSupported => true;
  @override
  Future<void> sync(List<ScheduledReminder> items) async {}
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
  int? installmentCount,
}) => ObligationDraft(
  kind: kind,
  direction: direction,
  title: title,
  personName: personName,
  totalToman: totalToman,
  dueYear: 1405,
  dueMonth: 10,
  dueDay: 10,
  installmentCount: installmentCount,
);

void main() {
  late LocketDatabase db;
  late ObligationsService obligations;
  late RemindersService reminders;
  late TransactionLinkingService linking;
  // 2026-12-25 10:00 UTC = 13:30 Tehran = 4 Dey 1405.
  final now = DateTime.utc(2026, 12, 25, 10);

  setUp(() {
    db = LocketDatabase.memory();
    final scheduler = FakeScheduler();
    obligations = ObligationsService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    reminders = RemindersService(db, clock: () => now, scheduler: scheduler);
    linking = TransactionLinkingService(
      db,
      clock: () => now,
      scheduler: scheduler,
    );
    hideAmountsSetting.value = false;
    dueObligations.value = 0;
    dueReminders.value = 0;
    linkSuggestions.value = 0;
  });
  tearDown(() => db.close());

  Future<int> txCount() async =>
      (await db.select(db.bankTransactions).get()).length;

  test('full cash settle: closes with no bank transaction', () async {
    final entry = await obligations.create(_draft());
    expect(entry.obligation.reminderId, isNotNull);

    final settled = await obligations.recordCashPayment(
      entry.obligation.id,
      amountToman: 1000000,
      note: 'دستی دادم',
    );
    expect(settled!.isSettled, isTrue);
    expect(settled.status, ObligationStatus.settled);
    expect(settled.remainingRial, 0);
    expect(settled.payments.single.settleKind, 'cash');
    expect(settled.payments.single.linkedTransactionId, isNull);
    expect(settled.payments.single.note, 'دستی دادم');
    // No Accounting entry, bank balance untouched (R-046/R-027).
    expect(await txCount(), 0);
    // Due-date reminder cleared, totals and person net empty.
    expect(settled.obligation.reminderId, isNull);
    expect((await obligations.totals()).iOweRial, 0);
    expect(await obligations.perPersonTotals(), isEmpty);
  });

  test('partial cash: remainder, totals, undo restores', () async {
    final entry = await obligations.create(_draft());
    final after = await obligations.recordCashPayment(
      entry.obligation.id,
      amountToman: 400000,
    );
    expect(after!.remainingRial, 6000000);
    expect(after.status, ObligationStatus.partial);
    expect((await obligations.totals()).iOweRial, 6000000);
    final people = await obligations.perPersonTotals();
    expect(people.single.netRial, -6000000);
    expect(await txCount(), 0);

    // Overpay and non-positive rejected, nothing recorded.
    expect(
      () => obligations.recordCashPayment(
        entry.obligation.id,
        amountToman: 600001,
      ),
      throwsArgumentError,
    );
    expect(
      () => obligations.recordCashPayment(entry.obligation.id, amountToman: 0),
      throwsArgumentError,
    );

    final undone = await obligations.deletePayment(after.payments.single.id);
    expect(undone!.remainingRial, 10000000);
    expect(undone.status, ObligationStatus.open);
    expect(undone.obligation.reminderId, isNotNull);
  });

  test('cash installment closes its slot, plan stays open', () async {
    final entry = await obligations.create(
      _draft(
        kind: ObligationKind.installment,
        title: 'وام',
        personName: null,
        totalToman: 3000000,
        installmentCount: 3,
      ),
    );
    final after = await obligations.recordCashPayment(
      entry.obligation.id,
      amountToman: 1000000,
    );
    expect(after!.schedule[0].isPaid, isTrue);
    expect(after.schedule[1].isPaid, isFalse);
    expect(after.isSettled, isFalse);
    expect(after.nextDueRial, 10000000);
    expect(await txCount(), 0);
  });

  test('cash does not enter the monthly bank report', () async {
    final entry = await obligations.create(_draft());
    await obligations.recordCashPayment(
      entry.obligation.id,
      amountToman: 1000000,
    );
    final report = await MonthlyReportService(db)
        .load(const ReportMonth(1405, 10));
    expect(report.incomeRial, 0);
    expect(report.expenseRial, 0);
    expect(report.transactionCount, 0);
  });

  test('no link suggestion for a cash-settled amount', () async {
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
    final entry = await obligations.create(_draft());
    // A same-amount debit near the due date would suggest a link.
    await db
        .into(db.bankTransactions)
        .insert(
          BankTransactionsCompanion.insert(
            id: 't1',
            createdAt: now,
            updatedAt: now,
            accountId: 'a1',
            senderId: 'sender',
            fingerprint: 't1',
            direction: 'debit',
            amountRial: 10000000,
            occurredAt: now,
          ),
        );
    expect(await linking.suggestions(), hasLength(1));

    // Cash-settling the whole amount removes the suggestion:
    // the bank transaction must not settle it a second time.
    await obligations.recordCashPayment(
      entry.obligation.id,
      amountToman: 1000000,
    );
    expect(await linking.suggestions(), isEmpty);
  });

  test('amount reminder cash settle: done, no suggestion after', () async {
    final created = await reminders.create(
      const ReminderDraft(
        kind: ReminderKind.bill,
        title: 'قبض برق',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 10,
        amountToman: 500000,
      ),
    );
    final settled = await reminders.settleCash(created.reminder.id);
    expect(settled!.isDone, isTrue);
    expect(settled.reminder.cashSettledAt, isNotNull);
    expect(settled.reminder.linkedTransactionId, isNull);
    expect(await txCount(), 0);

    // Undo reopens and clears the cash stamp.
    final reopened = await reminders.reopen(created.reminder.id);
    expect(reopened!.isDone, isFalse);
    expect(reopened.reminder.cashSettledAt, isNull);
  });

  test('v12 migrates to v13 keeping reminders', () async {
    final dir = await Directory.systemTemp.createTemp('locket-cash-');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'cash.db'));
    var fileDb = LocketDatabase(NativeDatabase(file));
    await RemindersService(fileDb, clock: () => now).create(
      const ReminderDraft(
        kind: ReminderKind.bill,
        title: 'قبض ماندگار',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 20,
        amountToman: 100000,
      ),
    );
    await fileDb.close();
    // Roll the file back to the v12 shape.
    final raw = sqlite.sqlite3.open(file.path);
    raw.execute('ALTER TABLE reminders DROP COLUMN cash_settled_at;');
    raw.execute(
      'ALTER TABLE reminders DROP COLUMN cash_settled_occurrence_index;',
    );
    raw.execute('PRAGMA user_version = 12;');
    raw.close();

    fileDb = LocketDatabase(NativeDatabase(file));
    addTearDown(fileDb.close);
    expect(await fileDb.schemaVersionQuery(), 14);
    final service = RemindersService(fileDb, clock: () => now);
    final groups = await service.grouped();
    final entry = groups[ReminderGroup.upcoming]!.single;
    expect(entry.reminder.title, 'قبض ماندگار');
    final settled = await service.settleCash(entry.reminder.id);
    expect(settled!.reminder.cashSettledAt, isNotNull);
  });

  testWidgets('detail: cash sheet settles, history labels نقدی', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final entry = await obligations.create(_draft());
    await tester.pumpWidget(
      _app(
        ObligationDetailPage(
          service: obligations,
          obligationId: entry.obligation.id,
          clock: () => now,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('تسویه نقدی'));
    await tester.tap(find.text('تسویه نقدی'));
    await tester.pumpAndSettle();
    expect(find.textContaining('بدون تراکنش بانکی ثبت می‌شود'), findsOneWidget);
    // Amount defaults to the next-due amount; add a note, submit.
    await tester.enterText(
      find.widgetWithText(TextField, 'توضیح (اختیاری)'),
      'نقد دادم',
    );
    await tester.tap(find.text('ثبت تسویه نقدی'));
    await tester.pumpAndSettle();

    expect(find.textContaining('نقدی'), findsWidgets);
    expect(find.textContaining('نقد دادم'), findsOneWidget);
    final after = await obligations.get(entry.obligation.id);
    expect(after!.isSettled, isTrue);
    expect(after.payments.single.settleKind, 'cash');
    expect(await txCount(), 0);
  });

  testWidgets('reminders: cash settle from the row menu', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final created = await reminders.create(
      const ReminderDraft(
        kind: ReminderKind.bill,
        title: 'قبض برق',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 10,
        amountToman: 500000,
      ),
    );
    await tester.pumpWidget(
      _app(RemindersPage(database: db, clock: () => now)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('گزینه‌های یادآوری'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('پرداخت نقدی'));
    await tester.pumpAndSettle();
    expect(find.textContaining('نقدی پرداخت شد'), findsOneWidget);
    final after = await reminders.get(created.reminder.id);
    expect(after!.isDone, isTrue);
    expect(after.reminder.cashSettledAt, isNotNull);
  });
}
