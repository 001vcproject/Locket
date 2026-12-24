import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/money.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/monthly_report.dart';
import 'package:locket/features/accounting/monthly_report_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

/// Hand-computed fixture for Dey 1404 (step 5.8 done-check:
/// report totals equal transaction sums for a sample month).
///
/// Dey 1404 = 22 Dec 2025 .. 20 Jan 2026 Tehran wall time.
/// Rows (exact Rial):
///   income   500,000,009 salary (A) + 100,000,009 other (B)
///            = 600,000,018 -> 60,000,001 Toman, one more than
///            summing the displayed rows (R-045)
///   expense  200,000,000 + 5,000 fee + 50,000,000 (food, A)
///            + 30,000,000 (uncategorized, B)
///            + 2,000 internal-transfer fee = 280,007,000
///   fees     5,000 + 2,000 = 7,000
///   transfer 80,000,000 one side, 1 pair; adjustment +7,000,000
///   hidden account credit 999,000,000 stays out entirely
/// Previous month (Azar): income 300,000,009, expense 140,003,500
/// (exactly half of Dey expense, so +100%).
void main() {
  final now = DateTime.utc(2026, 1, 1);
  const month = ReportMonth(1404, 10);

  BankAccount account(String id, String bank, {bool hidden = false}) =>
      BankAccount(
        id: id,
        createdAt: now,
        updatedAt: now,
        bank: bank,
        accountTail: '000$id',
        displayName: null,
        balanceRial: 0,
        lastBalanceAt: now,
        archived: false,
        hidden: hidden,
        countedInTotal: true,
        notifyTransactions: true,
        senderId: null,
      );

  BankTransaction tx(
    String id,
    String accountId,
    String direction,
    int amountRial, {
    int? feeRial,
    String? merchant,
    String? categoryId,
    String source = 'sms',
    String? transferGroupId,
    required DateTime at,
  }) => BankTransaction(
    id: id,
    createdAt: now,
    updatedAt: now,
    accountId: accountId,
    senderId: 'sender',
    fingerprint: id,
    direction: direction,
    amountRial: amountRial,
    balanceRial: null,
    feeRial: feeRial,
    typeHint: null,
    merchant: merchant,
    description: null,
    occurredAt: at,
    source: source,
    status: 'recorded',
    categoryId: categoryId,
    reason: null,
    inTextAt: null,
    chainSeq: null,
    channel: null,
    categorySource: null,
    transferGroupId: transferGroupId,
    transferRejected: false,
  );

  // Tehran wall time -> UTC instant.
  DateTime tehran(int y, int m, int d, [int h = 12]) =>
      DateTime.utc(y, m, d, h).subtract(tehranOffset);

  List<BankTransaction> fixture() => [
    // Azar 1404 (previous month).
    tx('p1', 'a', 'credit', 300000009, at: tehran(2025, 12, 1)),
    tx('p2', 'a', 'debit', 140003500, at: tehran(2025, 12, 2)),
    // Dey 1404.
    tx(
      't1',
      'a',
      'credit',
      500000009,
      merchant: 'شرکت نمونه',
      categoryId: 'salary',
      at: tehran(2025, 12, 22),
    ),
    tx('t2', 'b', 'credit', 100000009, at: tehran(2025, 12, 25)),
    tx(
      't3',
      'a',
      'debit',
      200000000,
      feeRial: 5000,
      merchant: 'فروشگاه نمونه',
      categoryId: 'food',
      at: tehran(2025, 12, 23),
    ),
    tx(
      't4',
      'a',
      'debit',
      50000000,
      merchant: 'فروشگاه نمونه',
      categoryId: 'food',
      at: tehran(2025, 12, 24),
    ),
    tx(
      't5',
      'b',
      'debit',
      30000000,
      merchant: 'رستوران نمونه',
      at: tehran(2026, 1, 5),
    ),
    tx(
      't6',
      'a',
      'debit',
      80000000,
      feeRial: 2000,
      transferGroupId: 'g1',
      at: tehran(2026, 1, 6),
    ),
    tx(
      't7',
      'b',
      'credit',
      80000000,
      transferGroupId: 'g1',
      at: tehran(2026, 1, 6, 13),
    ),
    tx(
      't8',
      'a',
      'credit',
      7000000,
      source: 'adjustment',
      at: tehran(2026, 1, 7),
    ),
    tx('t9', 'c', 'credit', 999000000, at: tehran(2026, 1, 8)),
    // Bahman (next month) stays out.
    tx('n1', 'a', 'credit', 123000000, at: tehran(2026, 1, 21)),
  ];

  final accounts = [
    account('a', 'blu'),
    account('b', 'melli'),
    account('c', 'mellat', hidden: true),
  ];
  final categories = [
    TxCategory(
      id: 'salary',
      createdAt: now,
      updatedAt: now,
      name: 'حقوق',
      kind: 'income',
      sortOrder: 0,
      isSystem: true,
      hidden: false,
    ),
    TxCategory(
      id: 'food',
      createdAt: now,
      updatedAt: now,
      name: 'خوراک',
      kind: 'expense',
      sortOrder: 0,
      isSystem: true,
      hidden: false,
    ),
  ];

  MonthlyReport report() => computeMonthlyReport(
    month: month,
    transactions: fixture(),
    accounts: accounts,
    categories: categories,
  );

  test('hand-computed totals match, exact Rial converted once', () {
    final r = report();
    expect(r.incomeRial, 600000018);
    expect(r.expenseRial, 280007000);
    expect(r.netRial, 319993018);
    expect(r.feesRial, 7000);
    expect(r.transactionCount, 6);
    // R-045: total Toman is the exact sum converted once, not the
    // sum of displayed rows (50,000,000 + 10,000,000).
    expect(rialToToman(r.incomeRial), 60000001);
    expect(rialToToman(500000009) + rialToToman(100000009), 60000000);
  });

  test('category slices sum to totals with shares', () {
    final r = report();
    final expenseSum = r.expenseCategories.fold(
      0,
      (sum, s) => sum + s.amountRial,
    );
    final incomeSum = r.incomeCategories.fold(
      0,
      (sum, s) => sum + s.amountRial,
    );
    expect(expenseSum, r.expenseRial);
    expect(incomeSum, r.incomeRial);
    expect(r.expenseCategories.first.name, 'خوراک');
    expect(r.expenseCategories.first.amountRial, 250005000);
    expect(r.expenseCategories.first.count, 2);
    expect(r.expenseCategories.first.share, closeTo(0.8929, 0.001));
    expect(
      r.expenseCategories.map((s) => s.name),
      containsAll(['بدون دسته', 'کارمزد انتقال داخلی']),
    );
    expect(r.incomeCategories.first.name, 'حقوق');
    expect(r.incomeCategories.first.share, closeTo(0.8333, 0.001));
  });

  test('internal transfer and adjustment excluded, shown apart', () {
    final r = report();
    expect(r.internalTransferRial, 80000000);
    expect(r.internalTransferCount, 1);
    expect(r.adjustmentNetRial, 7000000);
    expect(r.adjustmentCount, 1);
    // Neither leaks into income (600,000,018 checked above) and
    // the transfer fee is the only transfer money in expense.
    expect(r.expenseRial - 280005000, 2000);
  });

  test('per-account and top-merchant breakdowns', () {
    final r = report();
    expect(r.accounts.length, 2); // hidden account absent
    final a = r.accounts.firstWhere((s) => s.account.id == 'a');
    final b = r.accounts.firstWhere((s) => s.account.id == 'b');
    expect(a.incomeRial, 500000009);
    expect(a.expenseRial, 250007000);
    expect(b.incomeRial, 100000009);
    expect(b.expenseRial, 30000000);
    expect(r.topMerchants.first.name, 'فروشگاه نمونه');
    expect(r.topMerchants.first.amountRial, 250005000);
    expect(r.topMerchants.first.count, 2);
    expect(r.topMerchants[1].name, 'رستوران نمونه');
  });

  test('daily slices land on Jalali days', () {
    final r = report();
    expect(r.daily.length, 30); // Dey has 30 days
    expect(r.daily[0].incomeRial, 500000009); // 1 Dey = 22 Dec
    expect(r.daily[1].expenseRial, 200005000); // 2 Dey
    expect(r.daily[2].expenseRial, 50000000); // 3 Dey
    final dailyIncome = r.daily.fold(0, (s, d) => s + d.incomeRial);
    final dailyExpense = r.daily.fold(0, (s, d) => s + d.expenseRial);
    expect(dailyIncome, r.incomeRial);
    expect(dailyExpense, r.expenseRial);
  });

  test('previous-month comparison percents', () {
    final r = report();
    expect(r.previousIncomeRial, 300000009);
    expect(r.previousExpenseRial, 140003500);
    expect(r.expenseChangePercent, closeTo(100, 0.001));
    expect(r.incomeChangePercent, closeTo(100, 0.001));
    // No previous month at all: percent is null, not infinity.
    final empty = computeMonthlyReport(
      month: const ReportMonth(1403, 1),
      transactions: fixture(),
      accounts: accounts,
      categories: categories,
    );
    expect(empty.isEmpty, isTrue);
    expect(empty.incomeChangePercent, isNull);
    expect(empty.expenseChangePercent, isNull);
  });

  test('Jalali month boundary in Tehran time', () {
    final range = month.range;
    // 1 Dey 1404 00:00 Tehran = 21 Dec 2025 20:30 UTC.
    expect(range.startUtc, DateTime.utc(2025, 12, 21, 20, 30));
    // 1 Bahman 1404 00:00 Tehran = 20 Jan 2026 20:30 UTC.
    expect(range.endUtc, DateTime.utc(2026, 1, 20, 20, 30));
    final edge = computeMonthlyReport(
      month: month,
      transactions: [
        tx('e1', 'a', 'credit', 10000000, at: range.startUtc),
        tx(
          'e2',
          'a',
          'credit',
          20000000,
          at: range.startUtc.subtract(const Duration(seconds: 1)),
        ),
        tx('e3', 'a', 'credit', 40000000, at: range.endUtc),
        tx(
          'e4',
          'a',
          'credit',
          80000000,
          at: range.endUtc.subtract(const Duration(seconds: 1)),
        ),
      ],
      accounts: accounts,
      categories: categories,
    );
    expect(edge.incomeRial, 90000000); // e1 + e4 only
    expect(edge.previousIncomeRial, 20000000); // e2 in Azar
  });

  test('month navigation wraps the year', () {
    expect(const ReportMonth(1404, 1).previous, const ReportMonth(1403, 12));
    expect(const ReportMonth(1404, 12).next, const ReportMonth(1405, 1));
    expect(const ReportMonth(1404, 10).label, 'دی ۱۴۰۴');
    expect(const ReportMonth(1404, 12).days, 29); // 1404 not leap
  });

  group('page', () {
    late Directory dir;
    late LocketDatabase db;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('locket-report-');
      db = LocketDatabase(
        encryptedExecutor(
          File(p.join(dir.path, 'db.sqlite')),
          'test-passphrase',
        ),
      );
      for (final a in accounts) {
        await db
            .into(db.bankAccounts)
            .insert(
              BankAccountsCompanion.insert(
                id: a.id,
                createdAt: now,
                updatedAt: now,
                bank: a.bank,
                accountTail: Value(a.accountTail),
                hidden: Value(a.hidden),
              ),
            );
      }
      for (final c in categories) {
        await db
            .into(db.txCategories)
            .insert(
              TxCategoriesCompanion.insert(
                id: c.id,
                createdAt: now,
                updatedAt: now,
                name: c.name,
                kind: c.kind,
              ),
            );
      }
      for (final t in fixture()) {
        await db
            .into(db.bankTransactions)
            .insert(
              BankTransactionsCompanion.insert(
                id: t.id,
                createdAt: now,
                updatedAt: now,
                accountId: t.accountId,
                senderId: t.senderId,
                fingerprint: t.fingerprint,
                direction: t.direction,
                amountRial: t.amountRial,
                feeRial: Value(t.feeRial),
                merchant: Value(t.merchant),
                occurredAt: t.occurredAt,
                source: Value(t.source),
                categoryId: Value(t.categoryId),
                transferGroupId: Value(t.transferGroupId),
              ),
            );
      }
    });

    tearDown(() async {
      hideAmountsSetting.value = false;
      await db.close();
      await dir.delete(recursive: true);
    });

    Widget app() => MaterialApp(
      theme: locketTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: MonthlyReportPage(database: db, initialMonth: month),
      ),
    );

    testWidgets('shows totals, categories, separate card; month '
        'picker and eye work', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      expect(find.text('دی ۱۴۰۴'), findsOneWidget);
      expect(find.textContaining('۶۰٬۰۰۰٬۰۰۱'), findsOneWidget);
      expect(find.textContaining('۲۸٬۰۰۰٬۷۰۰'), findsOneWidget);
      expect(find.textContaining('نسبت به ماه قبل'), findsNWidgets(2));
      expect(find.text('روند روزانه'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('خوراک'), 200);
      expect(find.text('خوراک'), findsOneWidget);
      expect(find.text('۸۹٪'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('فروشگاه نمونه'), 200);
      expect(find.text('فروشگاه نمونه'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('انتقال داخلی'), 200);
      expect(find.text('انتقال داخلی'), findsOneWidget);
      expect(find.textContaining('۸٬۰۰۰٬۰۰۰'), findsOneWidget);

      // Eye hides amounts.
      hideAmountsSetting.value = true;
      await tester.pump();
      expect(find.textContaining('۸٬۰۰۰٬۰۰۰'), findsNothing);
      expect(find.textContaining('••••••'), findsWidgets);
      hideAmountsSetting.value = false;
      await tester.pump();

      // Previous month shows Azar totals.
      await tester.scrollUntilVisible(find.text('دی ۱۴۰۴'), -300);
      await tester.tap(find.byTooltip('ماه قبل'));
      await tester.pumpAndSettle();
      expect(find.text('آذر ۱۴۰۴'), findsOneWidget);
      expect(find.textContaining('۱۵٬۹۹۹٬۶۵۰'), findsOneWidget);

      // Empty month state.
      await tester.tap(find.byTooltip('ماه قبل'));
      await tester.pumpAndSettle();
      expect(find.text('آبان ۱۴۰۴'), findsOneWidget);
      expect(find.textContaining('تراکنشی ثبت نشده'), findsOneWidget);
    });
  });
}
