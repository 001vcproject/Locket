import 'dart:io';

import 'lock_test_support.dart';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/money.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/accounts.dart';
import 'package:locket/features/accounting/accounts_page.dart';
import 'package:locket/features/accounting/banks.dart';
import 'package:locket/features/home.dart';
import 'package:path/path.dart' as p;
import 'package:material_ui/material_ui.dart';

Future<void> _account(
  LocketDatabase db,
  String id,
  String bank,
  String? tail,
  int? balanceRial,
) {
  final now = DateTime.now().toUtc();
  return db
      .into(db.bankAccounts)
      .insert(
        BankAccountsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          bank: bank,
          accountTail: Value(tail),
          balanceRial: Value(balanceRial),
          lastBalanceAt: Value(balanceRial == null ? null : now),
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
  String source = 'sms',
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
          occurredAt: at ?? now,
          source: Value(source),
        ),
      );
}

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  group('bank registry (R-052)', () {
    test('covers parsed banks and the major Iranian banks', () {
      for (final id in [
        'blu',
        'melli',
        'tejarat',
        'sepah',
        'refah',
        'mellat',
        'dima',
        'saderat',
        'parsian',
        'pasargad',
        'saman',
        'maskan',
        'keshavarzi',
        'mehr_iran',
        'resalat',
      ]) {
        expect(bankRegistry.containsKey(id), isTrue, reason: id);
      }
      expect(bankRegistry.length, greaterThanOrEqualTo(28));
      // Distinct brand colours, Persian names, no crash on unknown.
      final colors = bankRegistry.values.map((b) => b.color).toSet();
      expect(colors.length, bankRegistry.length);
      expect(bankInfoOf('nope').name, 'بانک نامشخص');
      expect(bankInfoOf('melli').name, contains('ملی'));
    });

    testWidgets('logo mark renders motif + monogram offline', (tester) async {
      await tester.pumpWidget(
        _app(
          Row(
            children: [
              for (final bank in bankRegistry.values.take(6))
                BankLogoMark(bank),
            ],
          ),
        ),
      );
      expect(find.byType(BankLogoMark), findsNWidgets(6));
      expect(tester.takeException(), isNull);
    });
  });

  group('AccountsService', () {
    late LocketDatabase db;
    setUp(() => db = LocketDatabase.memory());
    tearDown(() => db.close());

    test('totals sum exact Rial, converted to Toman once (R-045)', () async {
      // Each balance ends in 9 Rial: summing displayed Toman rows
      // would lose 2 Toman; the exact-Rial total must not.
      await _account(db, 'a1', 'blu', '0001', 100000009);
      await _account(db, 'a2', 'melli', '0002', 200000009);
      final snapshot = await AccountsService(db).load();
      expect(snapshot.totalRial, 300000018);
      expect(rialToToman(snapshot.totalRial), 30000001);
      expect(snapshot.countedAccounts, 2);
      expect(snapshot.visible.first.account.id, 'a2'); // biggest first
    });

    test('hidden and uncounted cards leave the total', () async {
      await _account(db, 'a1', 'blu', '0001', 100000000);
      await _account(db, 'a2', 'melli', '0002', 50000000);
      await _account(db, 'a3', 'mellat', '0003', 70000000);
      final service = AccountsService(db);
      await service.setHidden('a3', true);
      await service.setCountedInTotal('a2', false);
      final snapshot = await service.load();
      expect(snapshot.visible.map((v) => v.account.id), ['a1', 'a2']);
      expect(snapshot.hidden.single.account.id, 'a3');
      expect(snapshot.totalRial, 100000000);
      expect(snapshot.countedAccounts, 1);
    });

    test('monthly summary: Jalali bounds, fees, adjustment excluded', () async {
      await _account(db, 'a1', 'blu', '0001', 0);
      final bounds = jalaliMonthBounds(DateTime.now().toUtc());
      await _tx(db, 't1', 'a1', 'credit', 100000000, at: bounds.startUtc);
      await _tx(
        db,
        't2',
        'a1',
        'debit',
        40000000,
        feeRial: 6000,
        at: bounds.startUtc.add(const Duration(hours: 1)),
      );
      // Before the month and a system adjustment: both excluded.
      await _tx(
        db,
        't3',
        'a1',
        'credit',
        999000000,
        at: bounds.startUtc.subtract(const Duration(minutes: 1)),
      );
      await _tx(
        db,
        't4',
        'a1',
        'credit',
        555000000,
        source: 'adjustment',
        at: bounds.startUtc.add(const Duration(hours: 2)),
      );
      final snapshot = await AccountsService(db).load();
      expect(snapshot.month.incomeRial, 100000000);
      expect(snapshot.month.expenseRial, 40006000);
      expect(snapshot.month.netRial, 59994000);
    });

    test('card settings persist across database reopen semantics', () async {
      await _account(db, 'a1', 'blu', '0001', 1000);
      final service = AccountsService(db);
      await service.rename('a1', 'حساب اصلی');
      await service.setNotify('a1', false);
      await service.setCountedInTotal('a1', false);
      final row = await (db.select(db.bankAccounts)).getSingle();
      expect(row.displayName, 'حساب اصلی');
      expect(row.notifyTransactions, isFalse);
      expect(row.countedInTotal, isFalse);
      expect(row.hidden, isFalse);
      // Clearing the name falls back to the bank name.
      await service.rename('a1', '  ');
      final snapshot = await service.load();
      expect(snapshot.visible.single.title, 'بلوبانک');
    });

    test('refresh reconciles and reports open discrepancies', () async {
      await seedSyntheticAccounts(db);
      final open = await AccountsService(db).refresh();
      expect(open, 0);
    });

    test('schema v5 account migrates to v7 keeping its balance', () async {
      final dir = await Directory.systemTemp.createTemp('locket_mig6');
      addTearDown(() => dir.delete(recursive: true));
      final file = File(p.join(dir.path, 'locket.db'));
      const passphrase = 'test-only-migrate6-key';
      var fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
      await _account(fileDb, 'a1', 'blu', '0001', 123000000);
      // Roll back to the v5 shape: drop the 5.6 account columns
      // and the 5.7 category/transfer columns and tables.
      for (final column in [
        'hidden',
        'counted_in_total',
        'notify_transactions',
        'sender_id',
      ]) {
        await fileDb.customStatement(
          'ALTER TABLE bank_accounts DROP COLUMN $column;',
        );
      }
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
      await fileDb.customStatement('PRAGMA user_version = 5;');
      await fileDb.close();

      fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
      expect(await fileDb.schemaVersionQuery(), 17);
      final row = await fileDb.select(fileDb.bankAccounts).getSingle();
      expect(row.balanceRial, 123000000);
      expect(row.hidden, isFalse);
      expect(row.countedInTotal, isTrue);
      expect(row.notifyTransactions, isTrue);
      expect(row.senderId, isNull);
      await fileDb.close();
    });

    test('card number line shows masked groups plus tail only', () async {
      await _account(db, 'a1', 'blu', null, 1000);
      await _account(db, 'a2', 'melli', '9876', 2000);
      final snapshot = await AccountsService(db).load();
      final byId = {for (final v in snapshot.visible) v.account.id: v};
      expect(byId['a1']!.cardNumberLine, '•••• •••• •••• ••••');
      expect(byId['a2']!.cardNumberLine, '•••• •••• •••• 9876');
    });
  });

  group('AccountsPage', () {
    late LocketDatabase db;
    setUp(() {
      db = LocketDatabase.memory();
      hideAmountsSetting.value = false;
    });
    tearDown(() async {
      hideAmountsSetting.value = false;
      await db.close();
    });

    testWidgets('empty state points at sender approval, no sample cards', (
      tester,
    ) async {
      await tester.pumpWidget(_app(AccountsPage(database: db)));
      await tester.pumpAndSettle();
      expect(find.textContaining('هنوز حسابی نیست'), findsOneWidget);
      expect(find.text('فرستنده‌های پیامک'), findsOneWidget);
      expect(find.textContaining('داده نمونه'), findsNothing);
    });

    testWidgets('accordion keeps exactly one card expanded', (tester) async {
      await seedSyntheticAccounts(db);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(AccountsPage(database: db)));
      await tester.pumpAndSettle();
      // Blu (biggest balance) expanded, Mellat collapsed.
      expect(find.byTooltip('تنظیمات کارت'), findsOneWidget);
      expect(find.textContaining('0001'), findsWidgets);
      await tester.tap(find.text('بانک ملت'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('تنظیمات کارت'), findsOneWidget);
      expect(find.textContaining('0002'), findsWidgets);
      expect(find.textContaining('0001'), findsWidgets); // collapsed tail
      // Recent transactions from real rows.
      await tester.scrollUntilVisible(find.text('واریز حقوق'), 200);
      expect(find.text('واریز حقوق'), findsWidgets);
    });

    testWidgets('eye hides amounts and tail on Accounts and Home', (
      tester,
    ) async {
      await seedSyntheticAccounts(db);
      await tester.pumpWidget(_app(AccountsPage(database: db)));
      await tester.pumpAndSettle();
      expect(find.textContaining('۲۸٬۴۵۰٬۰۰۰'), findsWidgets);
      await tester.tap(find.byTooltip('پنهان کردن مبالغ'));
      await tester.pumpAndSettle();
      expect(find.textContaining('۲۸٬۴۵۰٬۰۰۰'), findsNothing);
      expect(find.textContaining('0001'), findsNothing);
      expect(find.textContaining('••••••'), findsWidgets);
      // Home honors the same eye (global setting).
      await tester.pumpWidget(_app(HomePage(database: db, onGoToTab: (_) {})));
      await tester.pumpAndSettle();
      expect(find.textContaining('۵۰٬۱۱۵٬۰۰۰'), findsNothing);
      expect(find.textContaining('••••••'), findsWidgets);
    });

    testWidgets('card settings rename + hide persist in the page', (
      tester,
    ) async {
      await seedSyntheticAccounts(db);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(AccountsPage(database: db)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('تنظیمات کارت'));
      await tester.pumpAndSettle();
      expect(find.text('فرستنده: sender-blu'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'حساب اصلی من');
      await tester.tap(find.text('ذخیره نام'));
      await tester.pumpAndSettle();
      expect(find.text('حساب اصلی من'), findsOneWidget);
      final row = await (db.select(
        db.bankAccounts,
      )..where((t) => t.id.equals('account:blu:0001'))).getSingle();
      expect(row.displayName, 'حساب اصلی من');
    });

    testWidgets('refresh button reconciles and confirms in Persian', (
      tester,
    ) async {
      await seedSyntheticAccounts(db);
      await tester.pumpWidget(_app(AccountsPage(database: db)));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('به‌روزرسانی'));
      await tester.pumpAndSettle();
      expect(find.textContaining('تطبیق داده شدند'), findsOneWidget);
    });
  });
}
