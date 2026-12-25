import 'dart:math' as math;

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/banks.dart';
import 'package:locket/features/accounting/categories.dart';
import 'package:locket/features/accounting/reconciliation.dart';
import 'package:locket/features/accounting/transactions.dart';
import 'package:locket/ui/components.dart';
import 'package:material_ui/material_ui.dart';

/// Step 10.2 accessibility + performance regression tests.
/// Synthetic data only.
Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

double _luminance(Color c) {
  double f(double x) =>
      x <= 0.03928 ? x / 12.92 : math.pow((x + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b);
}

double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Future<void> _account(LocketDatabase db, String id) {
  final now = DateTime.utc(2026, 12, 1);
  return db
      .into(db.bankAccounts)
      .insert(
        BankAccountsCompanion.insert(
          id: id,
          createdAt: now,
          updatedAt: now,
          bank: 'blu',
        ),
      );
}

Future<void> _tx(
  LocketDatabase db,
  String id,
  String accountId,
  String direction,
  int amountRial, {
  int? balanceRial,
  int? feeRial,
  required DateTime at,
  DateTime? updatedAt,
}) {
  return db
      .into(db.bankTransactions)
      .insert(
        BankTransactionsCompanion.insert(
          id: id,
          createdAt: at,
          updatedAt: updatedAt ?? at,
          accountId: accountId,
          senderId: 'sender',
          fingerprint: id,
          direction: direction,
          amountRial: amountRial,
          feeRial: Value(feeRial),
          balanceRial: Value(balanceRial),
          occurredAt: at,
        ),
      );
}

void main() {
  group('accessibility (10.2)', () {
    test('every bank card gradient start passes 4.5:1 for white '
        'and 0.92-alpha small text', () {
      for (final bank in bankRegistry.values) {
        final start = Color.lerp(bank.color, LocketColors.cardShade, 0.45)!;
        expect(
          _contrast(LocketColors.onColor, start),
          greaterThanOrEqualTo(4.5),
          reason: bank.id,
        );
        final small = Color.alphaBlend(
          LocketColors.onColor.withValues(alpha: 0.92),
          start,
        );
        expect(
          _contrast(small, start),
          greaterThanOrEqualTo(4.5),
          reason: '${bank.id} small text',
        );
      }
    });

    testWidgets('tab badge is announced with context, not a bare number', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          LocketTabBar(
            items: const [
              LocketTabItem(Icons.home_outlined, Icons.home_outlined, 'خانه'),
              LocketTabItem(
                Icons.account_balance_outlined,
                Icons.account_balance_outlined,
                'حساب‌ها',
              ),
            ],
            selectedIndex: 0,
            onSelected: (_) {},
            badges: const [0, 3],
          ),
        ),
      );
      expect(
        find.bySemanticsLabel(RegExp('حساب‌ها.*۳.*نیازمند توجه')),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('hidden amount is announced as hidden, not bullets', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(const TomanText(12345000, hidden: true)));
      expect(find.bySemanticsLabel('مبلغ پنهان است'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('skeleton announces loading', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_app(const LocketSkeleton(height: 60)));
      expect(find.bySemanticsLabel('در حال بارگذاری'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('sheet has a labelled close button', (tester) async {
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showLocketSheet<void>(context, child: const Text('محتوا')),
              child: const Text('باز کن'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('باز کن'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('بستن'), findsOneWidget);
      await tester.tap(find.byTooltip('بستن'));
      await tester.pumpAndSettle();
      expect(find.text('محتوا'), findsNothing);
    });

    testWidgets('200% text: tab bar and amount do not overflow', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(390, 844),
            textScaler: TextScaler.linear(2),
          ),
          child: _app(
            Column(
              children: [
                const TomanText(987654321000),
                const Spacer(),
                LocketTabBar(
                  items: const [
                    LocketTabItem(
                      Icons.home_outlined,
                      Icons.home_outlined,
                      'خانه',
                    ),
                    LocketTabItem(
                      Icons.account_balance_outlined,
                      Icons.account_balance_outlined,
                      'حساب‌ها',
                    ),
                    LocketTabItem(
                      Icons.note_alt_outlined,
                      Icons.note_alt_outlined,
                      'دفترچه',
                    ),
                    LocketTabItem(
                      Icons.lock_outlined,
                      Icons.lock_outlined,
                      'گاوصندوق',
                    ),
                    LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
                  ],
                  selectedIndex: 0,
                  onSelected: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('performance regressions (10.2)', () {
    late LocketDatabase db;
    setUp(() => db = LocketDatabase(NativeDatabase.memory()));
    tearDown(() => db.close());

    test('schema v17 with secondary indexes', () async {
      expect(db.schemaVersion, 17);
      final rows = await db
          .customSelect(
            "SELECT name FROM sqlite_master WHERE type='index' "
            "AND name LIKE 'idx_%'",
          )
          .get();
      final names = {for (final r in rows) r.read<String>('name')};
      expect(names.length, greaterThanOrEqualTo(10));
      expect(names, contains('idx_tx_account_time'));
    });

    test('reconcile never bumps updatedAt (no sync re-push storm)', () async {
      await _account(db, 'a1');
      final stamp = DateTime.utc(2026, 12, 1, 9);
      await _tx(
        db,
        't1',
        'a1',
        'credit',
        10000000,
        balanceRial: 10000000,
        at: DateTime.utc(2026, 12, 2, 10),
        updatedAt: stamp,
      );
      await _tx(
        db,
        't2',
        'a1',
        'debit',
        2000000,
        balanceRial: 8000000,
        at: DateTime.utc(2026, 12, 2, 11),
        updatedAt: stamp,
      );
      await ReconciliationService(db).reconcileAccount('a1');
      final rows = await db.select(db.bankTransactions).get();
      for (final row in rows) {
        expect(
          row.updatedAt.millisecondsSinceEpoch,
          stamp.millisecondsSinceEpoch,
          reason: row.id,
        );
      }
      expect(rows.map((r) => r.chainSeq).toSet().length, 2);
    });

    test('SQL paging + count over 300 rows, newest first', () async {
      await _account(db, 'a1');
      final base = DateTime.utc(2026, 1, 1);
      await db.batch((batch) {
        for (var i = 0; i < 300; i++) {
          batch.insert(
            db.bankTransactions,
            BankTransactionsCompanion.insert(
              id: 't$i',
              createdAt: base,
              updatedAt: base,
              accountId: 'a1',
              senderId: 'sender',
              fingerprint: 't$i',
              direction: i.isEven ? 'credit' : 'debit',
              amountRial: 1000 + i,
              occurredAt: base.add(Duration(minutes: i)),
            ),
          );
        }
      });
      final service = TransactionsService(db);
      final watch = Stopwatch()..start();
      final total = await service.count(const TxFilter());
      final page1 = await service.page(
        const TxFilter(),
        limit: 50,
        offset: 0,
        suggest: false,
      );
      final page2 = await service.page(
        const TxFilter(),
        limit: 50,
        offset: 50,
        suggest: false,
      );
      watch.stop();
      // Harness timing only (in-memory SQLite); recorded in
      // VERIFICATION.md, not a device claim.
      // ignore: avoid_print
      print(
        '10.2 harness: count+2 pages over 300 rows '
        '${watch.elapsedMilliseconds}ms',
      );
      expect(total, 300);
      expect(page1.first.tx.id, 't299');
      expect(page1.last.tx.id, 't250');
      expect(page2.first.tx.id, 't249');
      final credits = await service.count(const TxFilter(direction: 'credit'));
      expect(credits, 150);
    });

    test('internal-transfer pairing buckets by amount incl. fee', () async {
      await _account(db, 'a1');
      await _account(db, 'a2');
      final at = DateTime.utc(2026, 12, 2, 10);
      await _tx(db, 'd1', 'a1', 'debit', 5000000, feeRial: 10000, at: at);
      await _tx(
        db,
        'c1',
        'a2',
        'credit',
        4990000,
        at: at.add(const Duration(hours: 1)),
      );
      await _tx(db, 'd2', 'a1', 'debit', 7000000, at: at);
      await _tx(
        db,
        'c2',
        'a2',
        'credit',
        7000000,
        at: at.add(const Duration(days: 10)),
      );
      final all = await db.select(db.bankTransactions).get();
      final pairs = pairInternalTransfers(all);
      expect(pairs, [('d1', 'c1')]);
    });

    test('category seeding is a no-write read once seeded', () async {
      final service = CategoryService(db);
      final first = await service.all();
      expect(first, isNotEmpty);
      final before = await db.select(db.txCategories).get();
      await service.all();
      await service.all();
      final after = await db.select(db.txCategories).get();
      expect(after.length, before.length);
      for (var i = 0; i < before.length; i++) {
        expect(after[i].updatedAt, before[i].updatedAt);
      }
    });
  });
}
