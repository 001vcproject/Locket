import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/accounts.dart';
import 'package:locket/features/accounting/categories.dart';
import 'package:locket/features/accounting/transactions.dart';
import 'package:locket/features/accounting/transactions_page.dart';
import 'package:path/path.dart' as p;
import 'package:material_ui/material_ui.dart';

Future<void> _account(LocketDatabase db, String id, String bank) {
  final now = DateTime.now().toUtc();
  return db
      .into(db.bankAccounts)
      .insert(
        BankAccountsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          bank: bank,
          accountTail: const Value('0001'),
          balanceRial: const Value(1000000000),
          lastBalanceAt: Value(now),
        ),
      );
}

Future<void> _tx(
  LocketDatabase db,
  String id,
  String accountId,
  String direction,
  int amountRial, {
  int? feeRial,
  String? merchant,
  String? description,
  String? typeHint,
  String? channel,
  String? categoryId,
  DateTime? at,
}) {
  final now = DateTime.now().toUtc();
  return db
      .into(db.bankTransactions)
      .insert(
        BankTransactionsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          accountId: accountId,
          senderId: 'sender',
          fingerprint: id,
          direction: direction,
          amountRial: amountRial,
          feeRial: Value(feeRial),
          merchant: Value(merchant),
          description: Value(description),
          typeHint: Value(typeHint),
          channel: Value(channel),
          categoryId: Value(categoryId),
          occurredAt: at ?? now,
        ),
      );
}

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: ListView(children: [child])),
  ),
);

void main() {
  late LocketDatabase db;
  setUp(() {
    db = LocketDatabase.memory();
    hideAmountsSetting.value = false;
    categorySuggestSetting.value = true;
    transferDetectSetting.value = true;
  });
  tearDown(() async {
    hideAmountsSetting.value = false;
    await db.close();
  });

  group('categories (R-032)', () {
    test('Appendix B seeds with kinds, idempotent, rename survives', () async {
      final service = CategoryService(db);
      await service.ensureSeeded();
      final all = await service.all(includeHidden: true);
      expect(all.length, categorySeeds.length);
      expect(all.where((c) => c.kind == 'income').length, 8);
      expect(all.where((c) => c.kind == 'expense').length, 18);
      expect(all.where((c) => c.kind == 'neutral').length, 2);
      await service.rename('category:food', 'خوراک من');
      await service.ensureSeeded();
      expect((await service.byId('category:food'))!.name, 'خوراک من');
      expect((await service.all(includeHidden: true)).length, all.length);
    });

    test('owner add + hide keeps transaction history', () async {
      await _account(db, 'a1', 'blu');
      final service = CategoryService(db);
      final id = await service.add('حیوان خانگی', CategoryKind.expense);
      await _tx(db, 't1', 'a1', 'debit', 100000, categoryId: id);
      await service.setHidden(id, true);
      expect(
        (await service.all()).any((c) => c.id == id),
        isFalse,
        reason: 'hidden leaves the picker',
      );
      final row = await TransactionsService(db).byId('t1');
      expect(row!.categoryId, id, reason: 'history keeps the category');
    });
  });

  group('suggestions learn (R-024)', () {
    test('seed rules from type hint, channel and keywords', () async {
      await _account(db, 'a1', 'blu');
      await _tx(
        db,
        't1',
        'a1',
        'credit',
        500000000,
        typeHint: 'salary',
        description: 'حقوق آذر',
      );
      await _tx(db, 't2', 'a1', 'debit', 2000000, channel: 'پایانه فروشگاهی');
      await _tx(db, 't3', 'a1', 'debit', 900000, merchant: 'رستوران بامداد');
      final rows = await TransactionsService(db).page(const TxFilter());
      final byId = {for (final r in rows) r.tx.id: r};
      expect(byId['t1']!.suggestionCategory!.id, 'category:salary');
      expect(byId['t2']!.suggestionCategory!.id, 'category:daily-shopping');
      expect(byId['t3']!.suggestionCategory!.id, 'category:food');
      // Suggestions are proposals only: nothing was written.
      expect(byId['t1']!.tx.categoryId, isNull);
    });

    test('owner pick persists and teaches; learned overrides seed', () async {
      await _account(db, 'a1', 'mellat');
      // اسنپ seed-suggests transport; the owner says it is food.
      await _tx(db, 't1', 'a1', 'debit', 2900000, merchant: 'اسنپ‌فود');
      final service = TransactionsService(db);
      var rows = await service.page(const TxFilter());
      expect(rows.single.suggestionCategory!.id, 'category:transport');

      await service.setCategory('t1', 'category:food');
      await service.setReason('t1', 'ناهار کاری');
      final saved = await service.byId('t1');
      expect(saved!.categoryId, 'category:food');
      expect(saved.categorySource, 'owner');
      expect(saved.reason, 'ناهار کاری');

      await _tx(db, 't2', 'a1', 'debit', 3100000, merchant: 'اسنپ‌فود');
      rows = await service.page(const TxFilter());
      final next = rows.firstWhere((r) => r.tx.id == 't2');
      expect(next.suggestion!.source, 'learned');
      expect(next.suggestionCategory!.id, 'category:food');

      // Clearing a category does not teach.
      await service.setCategory('t1', null);
      expect((await service.byId('t1'))!.categoryId, isNull);
    });

    test('suggestions off means no chips', () async {
      await _account(db, 'a1', 'blu');
      await _tx(db, 't1', 'a1', 'credit', 1000, typeHint: 'salary');
      final rows = await TransactionsService(db)
          .page(const TxFilter(), suggest: false);
      expect(rows.single.suggestion, isNull);
    });
  });

  group('list filters, search, paging, grouping', () {
    setUp(() async {
      await _account(db, 'a1', 'blu');
      await _account(db, 'a2', 'melli');
      final now = DateTime.now().toUtc();
      await _tx(
        db,
        't1',
        'a1',
        'credit',
        150000000,
        merchant: 'شرکت نمونه',
        at: now,
      );
      await _tx(
        db,
        't2',
        'a2',
        'debit',
        12500000,
        merchant: 'فروشگاه شهروند',
        categoryId: 'category:daily-shopping',
        at: now.subtract(const Duration(days: 1)),
      );
      await _tx(
        db,
        't3',
        'a1',
        'debit',
        1800000,
        merchant: 'اسنپ',
        at: now.subtract(const Duration(days: 2)),
      );
    });

    test('direction, account, category and uncategorized filters', () async {
      final service = TransactionsService(db);
      expect(
        (await service.page(const TxFilter(direction: 'credit'))).length,
        1,
      );
      expect(
        (await service.page(const TxFilter(accountId: 'a2'))).single.tx.id,
        't2',
      );
      expect(
        (await service.page(
          const TxFilter(categoryId: 'category:daily-shopping'),
        )).single.tx.id,
        't2',
      );
      expect(
        (await service.page(const TxFilter(categoryId: 'none'))).length,
        2,
      );
    });

    test('search matches merchant and Toman amount digits', () async {
      final service = TransactionsService(db);
      expect(
        (await service.page(const TxFilter(query: 'شهروند'))).single.tx.id,
        't2',
      );
      // 12,500,000 Rial = 1,250,000 Toman.
      expect(
        (await service.page(const TxFilter(query: '۱۲۵۰۰۰۰'))).single.tx.id,
        't2',
      );
      expect(await service.count(const TxFilter(query: 'ناموجود')), 0);
    });

    test('paging and Jalali day groups', () async {
      final service = TransactionsService(db);
      final first = await service.page(const TxFilter(), limit: 2);
      final rest = await service.page(const TxFilter(), limit: 2, offset: 2);
      expect(first.length, 2);
      expect(rest.single.tx.id, 't3');
      final groups = service.groupByDay(await service.page(const TxFilter()));
      expect(groups.first.label, 'امروز');
      expect(groups[1].label, 'دیروز');
    });
  });

  group('internal transfers (R-025)', () {
    test(
      'unique pair marked, excluded from month totals, unmark restores',
      () async {
        await _account(db, 'a1', 'blu');
        await _account(db, 'a2', 'melli');
        final now = DateTime.now().toUtc();
        await _tx(db, 'out', 'a1', 'debit', 200000000, at: now);
        await _tx(
          db,
          'in',
          'a2',
          'credit',
          200000000,
          at: now.add(const Duration(minutes: 5)),
        );
        await _tx(db, 'salary', 'a1', 'credit', 500000000, at: now);

        final service = TransactionsService(db);
        expect(await service.detectInternalTransfers(enabled: true), 1);
        final out = await service.byId('out');
        final incoming = await service.byId('in');
        expect(out!.transferGroupId, isNotNull);
        expect(out.transferGroupId, incoming!.transferGroupId);
        expect(out.categoryId, internalTransferCategoryId);

        var snapshot = await AccountsService(db).load();
        expect(snapshot.month.incomeRial, 500000000);
        expect(snapshot.month.expenseRial, 0);

        await service.unmarkInternalTransfer('out');
        expect((await service.byId('out'))!.transferGroupId, isNull);
        expect((await service.byId('in'))!.transferGroupId, isNull);
        expect((await service.byId('out'))!.categoryId, isNull);
        snapshot = await AccountsService(db).load();
        expect(snapshot.month.incomeRial, 700000000);
        expect(snapshot.month.expenseRial, 200000000);

        // Owner said no: detection must not re-mark the pair.
        expect(await service.detectInternalTransfers(enabled: true), 0);
      },
    );

    test(
      'ambiguous, same-account and owner-categorized never auto-mark',
      () async {
        await _account(db, 'a1', 'blu');
        await _account(db, 'a2', 'melli');
        await _account(db, 'a3', 'tejarat');
        final now = DateTime.now().toUtc();
        // Ambiguous: one debit, two equal credits.
        await _tx(db, 'out', 'a1', 'debit', 100000000, at: now);
        await _tx(db, 'in1', 'a2', 'credit', 100000000, at: now);
        await _tx(db, 'in2', 'a3', 'credit', 100000000, at: now);
        // Same account pair.
        await _tx(db, 'same-out', 'a1', 'debit', 50000000, at: now);
        await _tx(db, 'same-in', 'a1', 'credit', 50000000, at: now);
        final service = TransactionsService(db);
        expect(await service.detectInternalTransfers(enabled: true), 0);
        expect((await service.byId('out'))!.transferGroupId, isNull);

        // Owner-categorized leg is left alone.
        await _tx(db, 'rent', 'a1', 'debit', 300000000, at: now);
        await _tx(db, 'rent-in', 'a2', 'credit', 300000000, at: now);
        await service.setCategory('rent', 'category:housing');
        expect(await service.detectInternalTransfers(enabled: true), 0);
        expect((await service.byId('rent'))!.categoryId, 'category:housing');
      },
    );

    test('fee-split pair and disabled setting', () async {
      await _account(db, 'a1', 'blu');
      await _account(db, 'a2', 'melli');
      final now = DateTime.now().toUtc();
      await _tx(db, 'out', 'a1', 'debit', 100005000, feeRial: 5000, at: now);
      await _tx(db, 'in', 'a2', 'credit', 100000000, at: now);
      final service = TransactionsService(db);
      expect(await service.detectInternalTransfers(enabled: false), 0);
      expect(await service.detectInternalTransfers(enabled: true), 1);
      // The separate fee still counts as expense.
      final snapshot = await AccountsService(db).load();
      expect(snapshot.month.expenseRial, 5000);
      expect(snapshot.month.incomeRial, 0);
    });
  });

  test('schema v6 migrates to v7 keeping transactions', () async {
    final dir = await Directory.systemTemp.createTemp('locket_mig7');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'locket.db'));
    const passphrase = 'test-only-migrate7-key';
    var fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
    await _account(fileDb, 'a1', 'blu');
    await _tx(fileDb, 't1', 'a1', 'debit', 4200000);
    // Roll back to the v6 shape.
    for (final statement in [
      'DROP INDEX IF EXISTS idx_tx_transfer;',
      'DROP INDEX IF EXISTS idx_tx_category;',
      'ALTER TABLE sms_inbox_items DROP COLUMN channel;',
      'ALTER TABLE bank_transactions DROP COLUMN channel;',
      'ALTER TABLE bank_transactions DROP COLUMN category_source;',
      'ALTER TABLE bank_transactions DROP COLUMN transfer_group_id;',
      'ALTER TABLE bank_transactions DROP COLUMN transfer_rejected;',
      'ALTER TABLE sms_inbox_items DROP COLUMN linked_transaction_id;',
      'ALTER TABLE bank_transactions DROP COLUMN merchant_source;',
      'DROP TABLE tx_categories;',
      'DROP TABLE category_learnings;',
    ]) {
      await fileDb.customStatement(statement);
    }
    await fileDb.customStatement('PRAGMA user_version = 6;');
    await fileDb.close();

    fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
    expect(await fileDb.schemaVersionQuery(), 17);
    final row = await fileDb.select(fileDb.bankTransactions).getSingle();
    expect(row.amountRial, 4200000);
    expect(row.transferGroupId, isNull);
    expect(row.transferRejected, isFalse);
    await CategoryService(fileDb).ensureSeeded();
    expect(
      (await fileDb.select(fileDb.txCategories).get()).length,
      categorySeeds.length,
    );
    await fileDb.close();
  });

  group('TransactionsView', () {
    testWidgets('suggestion chip accepts and detail edits persist', (
      tester,
    ) async {
      await _account(db, 'a1', 'mellat');
      await _tx(db, 't1', 'a1', 'debit', 2900000, merchant: 'رستوران بامداد');
      await tester.pumpWidget(_app(TransactionsView(database: db)));
      await tester.pumpAndSettle();
      expect(find.text('رستوران بامداد'), findsOneWidget);
      expect(find.text('پیشنهاد: خوراک و رستوران'), findsOneWidget);

      await tester.tap(find.text('پیشنهاد: خوراک و رستوران'));
      await tester.pumpAndSettle();
      expect(
        (await TransactionsService(db).byId('t1'))!.categoryId,
        'category:food',
      );

      // Open detail, change category + reason, both persist.
      await tester.tap(find.text('رستوران بامداد'));
      await tester.pumpAndSettle();
      expect(find.text('دلیل'), findsOneWidget);
      await tester.tap(find.text('خرید روزانه و خواربار'));
      await tester.pumpAndSettle();
      expect(
        (await TransactionsService(db).byId('t1'))!.categoryId,
        'category:daily-shopping',
      );
      await tester.scrollUntilVisible(
        find.text('ثبت دلیل'),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.enterText(find.byType(TextField).last, 'شام با خانواده');
      await tester.tap(find.text('ثبت دلیل'));
      await tester.pumpAndSettle();
      expect(
        (await TransactionsService(db).byId('t1'))!.reason,
        'شام با خانواده',
      );
    });

    testWidgets('filter chips and search narrow the list', (tester) async {
      await _account(db, 'a1', 'blu');
      await _tx(db, 't1', 'a1', 'credit', 500000000, merchant: 'شرکت نمونه');
      await _tx(db, 't2', 'a1', 'debit', 1000000, merchant: 'اسنپ');
      await tester.pumpWidget(_app(TransactionsView(database: db)));
      await tester.pumpAndSettle();
      expect(find.text('شرکت نمونه'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'برداشت'));
      await tester.pumpAndSettle();
      expect(find.text('شرکت نمونه'), findsNothing);
      expect(find.text('اسنپ'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'ناموجود');
      await tester.pump(const Duration(milliseconds: 300)); // debounce
      await tester.pumpAndSettle();
      expect(find.text('تراکنشی با این فیلتر پیدا نشد'), findsOneWidget);
    });
  });
}
