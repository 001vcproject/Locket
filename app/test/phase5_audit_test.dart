// Phase-5 audit regression tests (R-069). Each test pins a defect
// found driving the accounting surfaces end to end with synthetic
// data; see STATUS.md session log.
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/accounting/categories.dart';
import 'package:locket/features/accounting/reconciliation.dart';
import 'package:locket/features/accounting/sender_approval.dart';
import 'package:locket/features/accounting/sms_import.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_parser.dart';

BankTransaction _tx({
  required String id,
  String direction = 'debit',
  String? merchant,
  String? typeHint,
  String? merchantSource,
}) {
  final now = DateTime.utc(2026, 12, 20);
  return BankTransaction(
    id: id,
    createdAt: now,
    updatedAt: now,
    accountId: 'account:blu:0001',
    senderId: 'BLU',
    fingerprint: id,
    direction: direction,
    amountRial: 1000000,
    typeHint: typeHint,
    merchant: merchant,
    merchantSource: merchantSource,
    occurredAt: now,
    source: 'sms',
    status: 'recorded',
    transferRejected: false,
  );
}

void main() {
  group('phase5 audit: live SMS routing', () {
    late LocketDatabase db;
    setUp(() => db = LocketDatabase.memory());
    tearDown(() => db.close());

    test('personal SMS never registers a sender or stores an item', () async {
      final result = await SmsInboxProcessor(db).process([
        RawSms(
          sender: '09120000000',
          body: 'سلام، فردا ساعت ۵ می‌بینمت',
          receivedAt: DateTime.utc(2026, 12, 24, 10),
        ),
        RawSms(
          sender: 'ADVERT',
          body: 'جشنواره فروش با تخفیف ویژه، همین حالا خرید کنید',
          receivedAt: DateTime.utc(2026, 12, 24, 11),
        ),
      ]);
      expect(result.ignored, 2);
      expect(await db.select(db.smsSenders).get(), isEmpty);
      expect(await db.select(db.smsInboxItems).get(), isEmpty);
      expect(await SenderApprovalService(db).pendingCount(), 0);
    });

    test('OTP hint from an unregistered gateway sender is kept '
        'without registering the sender', () async {
      await SmsInboxProcessor(db).process([
        RawSms(
          sender: 'GATEWAY',
          body: 'رمز پویا: 123456\nخرید از فروشگاه نمونه\nمبلغ: 1,000,000 ریال',
          receivedAt: DateTime.utc(2026, 12, 24, 10),
        ),
      ]);
      expect(await db.select(db.smsSenders).get(), isEmpty);
      final items = await db.select(db.smsInboxItems).get();
      expect(items, hasLength(1));
      expect(items.single.kind, 'otp');
      expect(items.single.merchant, contains('فروشگاه نمونه'));
    });

    test('catch-up scan records missed approved SMS exactly once '
        '(R-043)', () async {
      final now = DateTime.utc(2026, 12, 24, 12);
      await SmsInboxProcessor(db).process([
        RawSms(
          sender: 'BLU',
          body:
              'بلوبانک\nواریز\nمبلغ 1,000,000 ریال به حساب شما واریز شد\n'
              'موجودی: 5,000,000 ریال',
          receivedAt: now.subtract(const Duration(days: 2)),
        ),
      ]);
      await SenderApprovalService(db).approve('BLU');
      final missed = RawSms(
        sender: 'BLU',
        body:
            'بلوبانک\nبرداشت\nمبلغ 500,000 ریال از حساب شما برداشت شد\n'
            'موجودی: 4,500,000 ریال',
        receivedAt: now.subtract(const Duration(hours: 3)),
      );
      final provider = _FakeInbox([missed]);
      final first = await catchUpSms(db, provider, now: now);
      expect(first.recorded, 1);
      final second = await catchUpSms(db, provider, now: now);
      expect(second.recorded, 0);
      expect(second.duplicates, 1);
      final txs = await db.select(db.bankTransactions).get();
      expect(txs, hasLength(2));
    });

    test('notify sender mirror follows approval and per-card '
        'notify setting', () async {
      final now = DateTime.utc(2026, 12, 24);
      Future<void> sender(String id, String status) => db
          .into(db.smsSenders)
          .insert(
            SmsSendersCompanion.insert(
              id: 'sender:$id',
              createdAt: now,
              updatedAt: now,
              senderId: id,
              bank: 'blu',
              status: status,
              firstSeenAt: now,
              lastSeenAt: now,
            ),
          );
      await sender('BLU', 'approved');
      await sender('SEPAH', 'pending');
      await sender('MELLI', 'approved');
      await db
          .into(db.bankAccounts)
          .insert(
            BankAccountsCompanion.insert(
              id: 'account:blu:0001',
              createdAt: now,
              updatedAt: now,
              bank: 'blu',
              senderId: const Value('BLU'),
              notifyTransactions: const Value(false),
            ),
          );
      // BLU's only card muted notifications; MELLI has no card yet
      // (defaults to notify); SEPAH is not approved.
      expect(await notifySenderIds(db), ['MELLI']);
    });
  });

  group('phase5 audit: reconciliation', () {
    test('undo then re-accept adjustment actually restores it', () async {
      final db = LocketDatabase.memory();
      addTearDown(db.close);
      final now = DateTime.utc(2026, 12, 20);
      await db
          .into(db.bankAccounts)
          .insert(
            BankAccountsCompanion.insert(
              id: 'account:blu:0001',
              createdAt: now,
              updatedAt: now,
              bank: 'blu',
            ),
          );
      Future<void> tx(String id, String dir, int amount, int balance, int h) =>
          db
              .into(db.bankTransactions)
              .insert(
                BankTransactionsCompanion.insert(
                  id: id,
                  createdAt: now,
                  updatedAt: now,
                  accountId: 'account:blu:0001',
                  senderId: 'BLU',
                  fingerprint: id,
                  direction: dir,
                  amountRial: amount,
                  balanceRial: Value(balance),
                  occurredAt: now.add(Duration(hours: h)),
                ),
              );
      await tx('tx1', 'credit', 10000000, 10000000, 0);
      // Missing SMS: balance jumps by an unexplained -3,000,000.
      await tx('tx2', 'debit', 1000000, 6000000, 1);
      final service = ReconciliationService(db);
      await service.reconcileAll(fullHistory: true);
      final disc = (await service.review()).single.discrepancy;
      expect(disc.status, 'open');
      expect(await service.acceptAdjustment(disc.id), isTrue);
      expect(await service.undo(disc.id), isTrue);
      expect(await service.acceptAdjustment(disc.id), isTrue);
      final rows = await db.select(db.bankTransactions).get();
      final adjustment = rows.singleWhere((r) => r.source == 'adjustment');
      expect(adjustment.deletedAt, isNull);
      final after = (await service.review()).single.discrepancy;
      expect(after.status, 'adjusted');
    });

    test('balanceless tail transaction still moves the balance', () {
      const engine = ReconciliationEngine();
      final result = engine.reconcile([
        ChainTx(
          id: 'a',
          signedRial: 10000000,
          balanceRial: 10000000,
          arrivalAt: DateTime.utc(2026, 12, 20),
        ),
        ChainTx(
          id: 'b',
          signedRial: -2500000,
          arrivalAt: DateTime.utc(2026, 12, 20, 1),
        ),
      ]);
      expect(result.certainBalanceRial, 7500000);
    });
  });

  group('phase5 audit: suggestions and parser', () {
    test('internet purchase hint beats the bills keyword', () {
      final suggestion = suggestCategory(
        tx: _tx(
          id: 't1',
          merchant: 'فروشگاه اینترنتی نمونه',
          typeHint: 'internetPurchase',
        ),
        learnings: const [],
      );
      expect(suggestion?.categoryId, 'category:online-purchase');
    });

    test('learned custom category keeps its direction kind', () async {
      final db = LocketDatabase.memory();
      addTearDown(db.close);
      final service = CategoryService(db);
      final customId = await service.add('هزینه سفارشی', CategoryKind.expense);
      final now = DateTime.utc(2026, 12, 20);
      final learning = CategoryLearning(
        id: 'learn:x',
        createdAt: now,
        updatedAt: now,
        token: 'نمونه',
        categoryId: customId,
        weight: 5,
        lastUsedAt: now,
      );
      final kinds = {
        for (final c in await service.all(includeHidden: true))
          c.id: categoryKindOf(c.kind),
      };
      // A credit must not be suggested an expense-only custom
      // category just because it is not a seed.
      final suggestion = suggestCategory(
        tx: _tx(id: 't2', direction: 'credit', merchant: 'نمونه'),
        learnings: [learning],
        categoryKinds: kinds,
      );
      expect(suggestion?.categoryId, isNot(customId));
    });

    test('the word بلوغ does not identify Blu bank', () {
      final parsed = parseBankSms(
        'جشن بلوغ مبارک، ساعت ۵ مهمانی است',
        sender: '09120000000',
      );
      expect(parsed.bank, BankId.unknown);
    });
  });
}

class _FakeInbox implements SmsInboxProvider {
  @override
  Future<int?> count({required DateTime since}) async => null;
  _FakeInbox(this.messages);
  final List<RawSms> messages;

  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async => messages
      .where((m) => !m.receivedAt.isBefore(since))
      .skip(offset)
      .take(limit)
      .toList();
}
