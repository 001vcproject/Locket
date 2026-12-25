import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/discrepancy_page.dart';
import 'package:locket/features/accounting/reconciliation.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_parser.dart';
import 'package:material_ui/material_ui.dart';

/// Step 5.5 balance-chain reconciliation tests (R-022/R-041/
/// R-042). All values synthetic.
ChainTx _tx(
  String id,
  int signed,
  int? balance, {
  int? fee,
  int minute = 0,
  DateTime? inTextAt,
  DateTime? arrivalAt,
}) => ChainTx(
  id: id,
  signedRial: signed,
  feeRial: fee,
  balanceRial: balance,
  inTextAt: inTextAt,
  arrivalAt: arrivalAt ?? DateTime.utc(2026, 12, 24, 10, minute),
);

void main() {
  const engine = ReconciliationEngine();

  group('reconciliation engine (R-022/R-042)', () {
    test('clean chain verifies with no discrepancy', () {
      final result = engine.reconcile([
        _tx('a', 10000000, 10000000, minute: 1),
        _tx('b', -2000000, 8000000, minute: 2),
        _tx('c', 500000, 8500000, minute: 3),
      ]);
      expect(result.discrepancies, isEmpty);
      expect(result.certainBalanceRial, 8500000);
      expect(result.ordered.map((t) => t.id), ['a', 'b', 'c']);
    });

    test('missing SMS produces a discrepancy, never a silent fix', () {
      // A -3,000,000 withdrawal SMS never arrived between b and c.
      final result = engine.reconcile([
        _tx('a', 10000000, 10000000, minute: 1),
        _tx('b', -2000000, 8000000, minute: 2),
        _tx('c', 500000, 5500000, minute: 3),
      ]);
      expect(result.discrepancies, hasLength(1));
      final gap = result.discrepancies.single;
      expect(gap.transactionId, 'c');
      expect(gap.previousTransactionId, 'b');
      expect(gap.expectedRial, 8500000);
      expect(gap.actualRial, 5500000);
      expect(gap.diffRial, -3000000);
      expect(gap.kind, DiscrepancyKind.gap);
      // Bank balance still reported as current; nothing rewritten.
      expect(result.certainBalanceRial, 5500000);
    });

    test('separate fee line is part of the chain arithmetic', () {
      final result = engine.reconcile([
        _tx('a', 10000000, 10000000, minute: 1),
        _tx('b', -2000000, 7995000, fee: 5000, minute: 2),
      ]);
      expect(result.discrepancies, isEmpty);
    });

    test('out-of-order arrival is reordered by the balance chain', () {
      final result = engine.reconcile([
        _tx('c', 500000, 8500000, minute: 1),
        _tx('a', 10000000, 10000000, minute: 3),
        _tx('b', -2000000, 8000000, minute: 2),
      ]);
      expect(result.ordered.map((t) => t.id), ['a', 'b', 'c']);
      expect(result.discrepancies, isEmpty);
    });

    test('in-text time breaks ties before arrival time', () {
      // Two balanceless transactions: in-text order wins even
      // though arrival order is reversed.
      final early = DateTime.utc(2026, 12, 24, 9);
      final late = DateTime.utc(2026, 12, 24, 11);
      final result = engine.reconcile([
        _tx('x', -100000, null, inTextAt: late, arrivalAt: early),
        _tx('y', -200000, null, inTextAt: early, arrivalAt: late),
      ]);
      expect(result.ordered.map((t) => t.id), ['y', 'x']);
    });

    test('window is at least 5 and expands to last certain balance', () {
      // 10 clean transactions: window is exactly the last 5.
      var balance = 0;
      final clean = <ChainTx>[];
      for (var i = 0; i < 10; i++) {
        balance += 100000;
        clean.add(_tx('t$i', 100000, balance, minute: i));
      }
      expect(engine.reconcile(clean).windowStart, 5);

      // A gap at t7 makes t7 uncertain, so the window (which
      // would start at t5, right after certain t4) still starts
      // at 5; but with the gap at t4 the window must expand back
      // past the uncertain stretch to the last certain balance.
      final gapped = <ChainTx>[];
      balance = 0;
      for (var i = 0; i < 10; i++) {
        balance += 100000;
        if (i == 4) balance -= 50000; // missing SMS before t4
        gapped.add(_tx('t$i', 100000, balance, minute: i));
      }
      final result = engine.reconcile(gapped);
      expect(result.discrepancies, hasLength(1));
      // t4 is discrepant (not certain), t5+ verify again, so the
      // last-5 window starting after certain t4... t4 is not
      // certain, hence expansion back to after certain t3.
      expect(result.windowStart, 4);
    });

    test('duplicate-looking transaction is flagged as duplicate', () {
      final stamp = DateTime.utc(2026, 12, 24, 10, 30);
      final result = engine.reconcile([
        _tx('a', 10000000, 10000000, minute: 1),
        _tx('b', -2000000, 8000000, inTextAt: stamp, minute: 2),
        _tx('b2', -2000000, 8000000, inTextAt: stamp, minute: 3),
      ]);
      expect(result.discrepancies, hasLength(1));
      expect(result.discrepancies.single.kind, DiscrepancyKind.duplicate);
    });

    test('jalali stamp resolves to an instant; year-less fills year', () {
      final arrival = DateTime.utc(2026, 12, 24, 11);
      final full = resolveSmsStamp(
        const SmsDateTime(year: 1405, month: 10, day: 3, hour: 14, minute: 32),
        arrival,
      );
      expect(full, isNotNull);
      final back = jalaliFromGregorian(
        full!.add(const Duration(hours: 3, minutes: 30)),
      );
      expect((back.year, back.month, back.day), (1405, 10, 3));

      final yearLess = resolveSmsStamp(
        const SmsDateTime(month: 10, day: 3, hour: 14, minute: 32),
        arrival,
      );
      expect(yearLess, full);
      expect(resolveSmsStamp(null, arrival), isNull);
    });
  });

  test('current balance is latest reported, not chain end (R-084)', () {
    // Gap between segments; chain ordering must not leave the
    // account showing the older segment balance.
    final result = engine.reconcile([
      _tx('old1', 5000000, 5000000, minute: 1),
      _tx('old2', -1000000, 4000000, minute: 2),
      _tx('new1', 9000000, 20000000, minute: 30),
      _tx('new2', -2000000, 18000000, minute: 31),
    ]);
    expect(result.certainBalanceRial, 18000000);
  });

  group('reconciliation service (R-041)', () {
    late LocketDatabase db;
    late ReconciliationService service;

    Future<void> seedAccount() async {
      final now = DateTime.now().toUtc();
      await db
          .into(db.bankAccounts)
          .insert(
            BankAccountsCompanion.insert(
              id: 'account:melli:4321',
              createdAt: now,
              updatedAt: now,
              bank: 'melli',
              accountTail: const Value('4321'),
            ),
          );
    }

    Future<void> seedTx(
      String id,
      String direction,
      int amount,
      int balance,
      int minute,
    ) async {
      final now = DateTime.now().toUtc();
      await db
          .into(db.bankTransactions)
          .insert(
            BankTransactionsCompanion.insert(
              id: id,
              createdAt: now,
              updatedAt: now,
              accountId: 'account:melli:4321',
              senderId: 'BankMelli',
              fingerprint: 'fp-$id',
              direction: direction,
              amountRial: amount,
              balanceRial: Value(balance),
              occurredAt: DateTime.utc(2026, 12, 24, 10, minute),
            ),
          );
    }

    /// Chain with a missing -3,000,000 SMS before tx c.
    Future<void> seedGap() async {
      await seedAccount();
      await seedTx('a', 'credit', 10000000, 10000000, 1);
      await seedTx('b', 'debit', 2000000, 8000000, 2);
      await seedTx('c', 'credit', 500000, 5500000, 3);
    }

    setUp(() {
      db = LocketDatabase.memory();
      service = ReconciliationService(db);
      openDiscrepancies.value = 0;
      hideAmountsSetting.value = false;
    });
    tearDown(() => db.close());

    test('gap is recorded open; balance is last certain, unfixed', () async {
      await seedGap();
      await service.reconcileAll(fullHistory: true);
      final rows = await db.select(db.balanceDiscrepancies).get();
      expect(rows, hasLength(1));
      expect(rows.single.status, 'open');
      expect(rows.single.expectedRial, 8500000);
      expect(rows.single.actualRial, 5500000);
      expect(rows.single.diffRial, -3000000);
      expect(openDiscrepancies.value, 1);
      final account = await db.select(db.bankAccounts).getSingle();
      expect(account.balanceRial, 5500000);
      // No adjustment exists without owner confirmation (R-041).
      final txs = await db.select(db.bankTransactions).get();
      expect(txs.where((t) => t.source == 'adjustment'), isEmpty);
      expect(txs.map((t) => t.chainSeq), containsAll([0, 1, 2]));
    });

    test('confirm adjustment closes chain; undo reopens the gap', () async {
      await seedGap();
      await service.reconcileAll(fullHistory: true);
      final disc = await db.select(db.balanceDiscrepancies).getSingle();

      expect(await service.acceptAdjustment(disc.id), isTrue);
      var row = await db.select(db.balanceDiscrepancies).getSingle();
      expect(row.status, 'adjusted');
      expect(openDiscrepancies.value, 0);
      final adjustments = (await db.select(db.bankTransactions).get())
          .where((t) => t.source == 'adjustment' && t.deletedAt == null)
          .toList();
      expect(adjustments, hasLength(1));
      expect(adjustments.single.amountRial, 3000000);
      expect(adjustments.single.direction, 'debit');
      // Chain now verifies end to end.
      final result = await service.reconcileAccount(
        'account:melli:4321',
        fullHistory: true,
      );
      expect(result.discrepancies, isEmpty);
      expect(result.certainBalanceRial, 5500000);

      expect(await service.undo(disc.id), isTrue);
      row = await db.select(db.balanceDiscrepancies).getSingle();
      expect(row.status, 'open');
      expect(openDiscrepancies.value, 1);
      final live = (await db.select(db.bankTransactions).get()).where(
        (t) => t.source == 'adjustment' && t.deletedAt == null,
      );
      expect(live, isEmpty);
    });

    test('reject and reviewed dismiss; undo reopens; no adjustment', () async {
      await seedGap();
      await service.reconcileAll(fullHistory: true);
      final disc = await db.select(db.balanceDiscrepancies).getSingle();

      await service.rejectAdjustment(disc.id);
      var row = await db.select(db.balanceDiscrepancies).getSingle();
      expect(row.status, 'rejected');
      expect(openDiscrepancies.value, 0);
      // Re-reconciling never rewrites an owner decision.
      await service.reconcileAll(fullHistory: true);
      row = await db.select(db.balanceDiscrepancies).getSingle();
      expect(row.status, 'rejected');

      expect(await service.undo(disc.id), isTrue);
      await service.markReviewed(disc.id);
      row = await db.select(db.balanceDiscrepancies).getSingle();
      expect(row.status, 'reviewed');
      final txs = await db.select(db.bankTransactions).get();
      expect(txs.where((t) => t.source == 'adjustment'), isEmpty);
    });

    test('late SMS closing the chain resolves the open record', () async {
      await seedGap();
      await service.reconcileAll(fullHistory: true);
      // The missing -3,000,000 SMS finally arrives.
      await seedTx('missing', 'debit', 3000000, 5000000, 2);
      await service.reconcileAll(fullHistory: true);
      final row = await db.select(db.balanceDiscrepancies).getSingle();
      expect(row.status, 'resolved');
      expect(openDiscrepancies.value, 0);
    });

    testWidgets('page shows gap and confirm flow adjusts', (tester) async {
      await seedGap();
      await service.reconcileAll(fullHistory: true);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: locketTheme(),
          builder: (context, child) =>
              Directionality(textDirection: TextDirection.rtl, child: child!),
          home: DiscrepancyPage(database: db),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('مغایرت موجودی بانک ملی'), findsOneWidget);
      expect(find.text('تأیید اصلاح'), findsOneWidget);

      await tester.tap(find.text('تأیید اصلاح'));
      await tester.pumpAndSettle();
      // Confirmation dialog: adjustment only after this tap.
      expect(find.text('تأیید اصلاح موجودی'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'تأیید اصلاح'));
      await tester.pumpAndSettle();
      final row = await db.select(db.balanceDiscrepancies).getSingle();
      expect(row.status, 'adjusted');
      expect(find.text('واگردانی'), findsOneWidget);
    });
  });
}
