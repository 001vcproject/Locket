import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/notifications_page.dart';
import 'package:locket/features/accounting/transactions.dart';
import 'package:locket/features/accounting/transactions_page.dart';
import 'package:locket/features/notebook/obligations.dart';
import 'package:locket/features/notebook/reminders.dart';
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

void main() {
  late LocketDatabase db;
  late ObligationsService obligations;
  late RemindersService reminders;
  late TransactionLinkingService linking;
  // 2026-12-25 10:00 UTC = 13:30 Tehran = 4 Dey 1405.
  final now = DateTime.utc(2026, 12, 25, 10);

  setUp(() async {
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
    int? feeRial,
    DateTime? at,
    String source = 'sms',
    String? transferGroupId,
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
          feeRial: Value(feeRial),
          occurredAt: at ?? now,
          source: Value(source),
          transferGroupId: Value(transferGroupId),
        ),
      );

  Future<ObligationEntry> installment() => obligations.create(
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

  test('close amount suggests; nothing links without confirm', () async {
    final entry = await installment();
    // 995,000 Toman debit vs 1,000,000 Toman installment.
    await tx('t1', 'debit', 9950000);

    final suggestions = await linking.suggestions();
    expect(suggestions, hasLength(1));
    expect(suggestions.single.targetId, entry.obligation.id);
    expect(suggestions.single.isExact, isFalse);
    expect(suggestions.single.diffRial, 50000);

    // Computing suggestions wrote nothing (R-035).
    final untouched = await obligations.get(entry.obligation.id);
    expect(untouched!.payments, isEmpty);
    expect(untouched.remainingRial, 120000000);
    expect((await linking.linkedTarget('t1')).isLinked, isFalse);

    await linking.refreshBadge();
    // Due within a week: already counted under due obligations,
    // so the suggestion badge does not count it twice (phase-6
    // audit).
    expect(linkSuggestions.value, 0);

    // Confirm: bank payment recorded, remainder stays open,
    // category and reason stamped.
    final updated = await linking.linkObligation('t1', entry.obligation.id);
    expect(updated!.paidRial, 9950000);
    expect(updated.remainingRial, 120000000 - 9950000);
    expect(updated.payments.single.settleKind, 'bank');
    expect(updated.payments.single.linkedTransactionId, 't1');
    expect(updated.payments.single.installmentIndex, 0);
    final linkedTx = await TransactionsService(db).byId('t1');
    expect(linkedTx!.categoryId, 'category:installment');
    expect(linkedTx.categorySource, 'link');
    expect(linkedTx.reason, 'پرداخت قسط «وام خودرو»');
    expect(await linking.suggestions(), isEmpty);
    expect(linkSuggestions.value, 0);
  });

  test('amount plus separate fee counts exact; fee is not payment', () async {
    final entry = await installment();
    await tx('t1', 'debit', 9950000, feeRial: 50000);
    final suggestions = await linking.suggestions();
    expect(suggestions.single.isExact, isTrue);
    final updated = await linking.linkObligation('t1', entry.obligation.id);
    expect(updated!.paidRial, 9950000);
    expect(updated.schedule.first.remainingRial, 50000);
  });

  test('direction mismatch, far amount and far date never suggest', () async {
    await installment();
    // Credit cannot settle what I owe.
    await tx('t-credit', 'credit', 10000000);
    // Far amount.
    await tx('t-far', 'debit', 5000000);
    // Exact amount but 90 days before the due date.
    await tx(
      't-early',
      'debit',
      10000000,
      at: now.subtract(const Duration(days: 90)),
    );
    // Internal-transfer leg and system adjustment are excluded.
    await tx('t-transfer', 'debit', 10000000, transferGroupId: 'g1');
    await tx('t-adjust', 'debit', 10000000, source: 'adjustment');
    expect(await linking.suggestions(), isEmpty);

    // A claim (owed to me) matches a credit, not a debit.
    final claim = await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owed,
        title: 'طلب از رضا',
        personName: 'رضا',
        totalToman: 500000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 8,
      ),
    );
    await tx('t-claim-debit', 'debit', 5000000);
    expect(
      (await linking.suggestions()).where(
        (s) => s.targetId == claim.obligation.id,
      ),
      isEmpty,
    );
    await tx('t-claim-credit', 'credit', 5000000);
    final claimSuggestions = (await linking.suggestions()).where(
      (s) => s.targetId == claim.obligation.id,
    );
    expect(claimSuggestions.single.tx.id, 't-claim-credit');
  });

  test('reject is remembered per pair; other targets still suggest', () async {
    final entry = await installment();
    final debt = await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: 'بدهی به علی',
        personName: 'علی',
        totalToman: 1000000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 9,
      ),
    );
    await tx('t1', 'debit', 10000000);
    var suggestions = await linking.suggestions();
    expect(suggestions, hasLength(2));

    final installmentSuggestion = suggestions.firstWhere(
      (s) => s.targetId == entry.obligation.id,
    );
    await linking.reject(installmentSuggestion);
    suggestions = await linking.suggestions();
    expect(suggestions.single.targetId, debt.obligation.id);

    // Rejecting again is harmless; nothing was linked.
    await linking.reject(installmentSuggestion);
    expect((await obligations.get(entry.obligation.id))!.payments, isEmpty);
  });

  test('manual link of a different amount; unlink restores', () async {
    final entry = await installment();
    // 400,000 Toman: far from the installment, manual only.
    await tx('t1', 'debit', 4000000);
    expect(await linking.suggestions(), isEmpty);
    final candidates = await linking.transactionsForObligation(entry);
    expect(candidates.single.tx.id, 't1');

    final updated = await linking.linkObligation('t1', entry.obligation.id);
    expect(updated!.paidRial, 4000000);
    expect(updated.remainingRial, 116000000);
    final paymentId = updated.payments.single.id;

    // The same transaction cannot settle something else.
    final other = await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: 'بدهی دیگر',
        totalToman: 400000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 9,
      ),
    );
    expect(
      () => linking.linkObligation('t1', other.obligation.id),
      throwsStateError,
    );
    // Direction mismatch is refused on the manual path too.
    await tx('t2', 'credit', 4000000);
    expect(
      () => linking.linkObligation('t2', entry.obligation.id),
      throwsArgumentError,
    );

    final restored = await linking.unlinkObligationPayment(paymentId);
    expect(restored!.paidRial, 0);
    expect(restored.remainingRial, 120000000);
    final unlinkedTx = await TransactionsService(db).byId('t1');
    expect(unlinkedTx!.categoryId, isNull);
    expect(unlinkedTx.reason, isNull);
    expect((await linking.linkedTarget('t1')).isLinked, isFalse);
  });

  test('link caps at remaining when transaction is slightly over', () async {
    final debt = await obligations.create(
      const ObligationDraft(
        kind: ObligationKind.debt,
        direction: ObligationDirection.owe,
        title: 'بدهی کوچک',
        totalToman: 100000,
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 6,
      ),
    );
    // 100,500 Toman debit vs 100,000 Toman debt: close, over.
    await tx('t1', 'debit', 1005000);
    expect(await linking.suggestions(), hasLength(1));
    final updated = await linking.linkObligation('t1', debt.obligation.id);
    expect(updated!.paidRial, 1000000);
    expect(updated.isSettled, isTrue);
  });

  test('bill reminder suggestion, confirm done, unlink reopens', () async {
    final bill = await reminders.create(
      const ReminderDraft(
        kind: ReminderKind.bill,
        title: 'قبض برق',
        dueYear: 1405,
        dueMonth: 10,
        dueDay: 6,
        amountToman: 250000,
      ),
    );
    await tx('t1', 'debit', 2500000);
    final suggestions = await linking.suggestions();
    expect(suggestions.single.kind, LinkTargetKind.reminder);
    expect(suggestions.single.targetId, bill.reminder.id);

    final done = await linking.linkReminder('t1', bill.reminder.id);
    expect(done!.isDone, isTrue);
    final linkedTx = await TransactionsService(db).byId('t1');
    expect(linkedTx!.categoryId, 'category:bills');
    expect(linkedTx.reason, 'پرداخت «قبض برق»');
    expect(await linking.suggestions(), isEmpty);

    final reopened = await linking.unlinkReminder(bill.reminder.id);
    expect(reopened!.isDone, isFalse);
    expect(reopened.reminder.linkedTransactionId, isNull);
    final unlinkedTx = await TransactionsService(db).byId('t1');
    expect(unlinkedTx!.categoryId, isNull);
    expect(unlinkedTx.reason, isNull);
  });

  test('repeating reminder link advances one occurrence only', () async {
    final rent = await reminders.create(
      const ReminderDraft(
        kind: ReminderKind.rent,
        title: 'اجاره خانه',
        dueYear: 1405,
        dueMonth: 9,
        dueDay: 6,
        repeat: ReminderRepeat.monthly,
        amountToman: 8000000,
      ),
    );
    expect(rent.pendingIndex, 0);
    await tx('t1', 'debit', 80000000);
    final advanced = await linking.linkReminder('t1', rent.reminder.id);
    expect(advanced!.isDone, isFalse);
    expect(advanced.pendingIndex, 1);

    final back = await linking.unlinkReminder(rent.reminder.id);
    expect(back!.pendingIndex, 0);
    expect(back.isDone, isFalse);
  });

  test('obligation auto-reminder is not suggested separately', () async {
    await installment();
    await tx('t1', 'debit', 10000000);
    final suggestions = await linking.suggestions();
    // Only the installment itself, not its due-date reminder.
    expect(suggestions, hasLength(1));
    expect(suggestions.single.kind, LinkTargetKind.obligation);
  });

  test('v11 migrates to v12 keeping data; rejections persist', () async {
    final dir = await Directory.systemTemp.createTemp('locket-linking-');
    addTearDown(() => dir.delete(recursive: true));
    final migFile = File(p.join(dir.path, 'v11.db'));
    final raw = sqlite.sqlite3.open(migFile.path);
    raw.execute('''
      CREATE TABLE app_meta (
        key TEXT NOT NULL PRIMARY KEY,
        value TEXT NOT NULL,
        updated_at INTEGER NOT NULL
      );
      INSERT INTO app_meta VALUES ('device', 'synthetic', 0);
      PRAGMA user_version = 11;
    ''');
    raw.close();
    final migrated = LocketDatabase(NativeDatabase(migFile));
    addTearDown(migrated.close);
    expect(await migrated.schemaVersionQuery(), 16);
    expect(
      (await migrated.select(migrated.appMeta).get()).single.value,
      'synthetic',
    );
    // New table is usable after migration.
    final nowUtc = DateTime.now().toUtc();
    await migrated
        .into(migrated.linkRejections)
        .insert(
          LinkRejectionsCompanion.insert(
            id: 'link-rejection:test',
            createdAt: nowUtc,
            updatedAt: nowUtc,
            transactionId: 't1',
            targetKind: 'obligation',
            targetId: 'o1',
          ),
        );
    expect(await migrated.select(migrated.linkRejections).get(), hasLength(1));
  });

  testWidgets('notifications center: confirm suggestion links', (tester) async {
    final entry = await installment();
    await tx('t1', 'debit', 10000000);
    await tester.pumpWidget(_app(NotificationsPage(database: db)));
    await tester.pumpAndSettle();

    expect(find.text('پیشنهاد پیوند'), findsOneWidget);
    expect(find.textContaining('وام خودرو'), findsWidgets);
    // Still unlinked until the tap.
    expect((await obligations.get(entry.obligation.id))!.payments, isEmpty);

    await tester.tap(find.text('تأیید پیوند'));
    await tester.pumpAndSettle();

    final updated = await obligations.get(entry.obligation.id);
    expect(updated!.paidRial, 10000000);
    expect(find.text('پیشنهاد پیوند'), findsNothing);
  });

  testWidgets('transaction detail: manual link picker confirms', (
    tester,
  ) async {
    final entry = await installment();
    await tx('t1', 'debit', 4000000);
    final row = (await TransactionsService(
      db,
    ).page(const TxFilter(), suggest: false)).single;
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showTransactionDetail(context, database: db, row: row),
            child: const Text('باز کردن'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کردن'));
    await tester.pumpAndSettle();

    final manual = find.text('پیوند دستی به بدهی، قسط، چک یا قبض');
    await tester.ensureVisible(manual);
    await tester.pumpAndSettle();
    await tester.tap(manual);
    await tester.pumpAndSettle();

    expect(find.text('وام خودرو'), findsWidgets);
    await tester.tap(find.text('وام خودرو').last);
    await tester.pumpAndSettle();

    // Effect dialog first; nothing linked yet.
    expect(find.text('پیوند این تراکنش؟'), findsOneWidget);
    expect((await obligations.get(entry.obligation.id))!.payments, isEmpty);
    await tester.tap(find.text('تأیید پیوند'));
    await tester.pumpAndSettle();

    final updated = await obligations.get(entry.obligation.id);
    expect(updated!.paidRial, 4000000);
    expect(find.textContaining('پیوند خورده است'), findsOneWidget);
  });
}
