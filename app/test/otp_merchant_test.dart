import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/backup.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/accounting/categories.dart';
import 'package:locket/features/accounting/otp_merchant.dart';
import 'package:locket/features/accounting/sender_approval.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:path/path.dart' as p;

/// Step 5.9 tests (R-030/R-047). All values synthetic; the OTP
/// code below is invented for these tests only.
const _code = '731905';
const _otpBody =
    'بلوبانک\n'
    'رمز پویا\n'
    'خرید از دیجی‌کالای نمونه\n'
    'مبلغ: 750,000 ریال\n'
    'کد: $_code';

String _purchaseBody(int amount, int balance, {String day = '1405.10.03'}) =>
    'بلوبانک\n'
    'برداشت از حساب\n'
    'مبلغ $amount ریال از حساب شما برداشت شد\n'
    'موجودی: $balance ریال\n'
    '14.35\n'
    '$day';

final _t0 = DateTime.utc(2026, 12, 24, 11);

RawSms _sms(String body, {DateTime? at}) =>
    RawSms(sender: 'BluBank', body: body, receivedAt: at ?? _t0);

Future<void> _approveBlu(LocketDatabase db) async {
  final senders = SenderApprovalService(db);
  await senders.noteSeen(senderId: 'BluBank', bankGuess: .blu, seenAt: _t0);
  await senders.approve('BluBank');
}

void main() {
  late LocketDatabase db;
  setUp(() => db = LocketDatabase.memory());
  tearDown(() => db.close());

  test('OTP before purchase: transaction gains merchant name', () async {
    await _approveBlu(db);
    final processor = SmsInboxProcessor(db);
    await processor.process([_sms(_otpBody)]);
    await processor.process([
      _sms(
        _purchaseBody(750000, 11750000),
        at: _t0.add(const Duration(minutes: 3)),
      ),
    ]);
    final tx = await db.select(db.bankTransactions).getSingle();
    expect(tx.merchant, 'دیجی‌کالای نمونه');
    expect(tx.merchantSource, 'otp');
    final hint = await (db.select(
      db.smsInboxItems,
    )..where((t) => t.kind.equals('otp'))).getSingle();
    expect(hint.status, 'enriched');
    expect(hint.linkedTransactionId, tx.id);
  });

  test('OTP after purchase SMS still enriches (same batch)', () async {
    await _approveBlu(db);
    await SmsInboxProcessor(db).process([
      _sms(_purchaseBody(750000, 11750000)),
      _sms(_otpBody, at: _t0.add(const Duration(minutes: 2))),
    ]);
    final tx = await db.select(db.bankTransactions).getSingle();
    expect(tx.merchant, 'دیجی‌کالای نمونه');
  });

  test('ambiguous: two same-amount purchases, nothing attached', () async {
    await _approveBlu(db);
    final processor = SmsInboxProcessor(db);
    await processor.process([
      _sms(_purchaseBody(750000, 11750000)),
      _sms(
        _purchaseBody(750000, 11000000),
        at: _t0.add(const Duration(minutes: 4)),
      ),
      _sms(_otpBody, at: _t0.add(const Duration(minutes: 1))),
    ]);
    final txs = await db.select(db.bankTransactions).get();
    expect(txs, hasLength(2));
    expect(txs.every((t) => t.merchant == null), isTrue);
  });

  test('outside the window: no attach, hint expires and is wiped', () async {
    await _approveBlu(db);
    final processor = SmsInboxProcessor(db);
    await processor.process([_sms(_otpBody)]);
    await processor.process([
      _sms(
        _purchaseBody(750000, 11750000, day: '1405.10.04'),
        at: _t0.add(const Duration(days: 1)),
      ),
    ]);
    final tx = await db.select(db.bankTransactions).getSingle();
    expect(tx.merchant, isNull);
    // Expiry sweep (PRD: merchant/amount used briefly, locally).
    final expired = await OtpMerchantService(db)
        .expireStaleHints(now: _t0.add(const Duration(days: 8)));
    expect(expired, 1);
    final hint = await (db.select(
      db.smsInboxItems,
    )..where((t) => t.kind.equals('otp'))).getSingle();
    expect(hint.status, 'expired');
    expect(hint.merchant, isNull);
    expect(hint.amountRial, isNull);
  });

  test('existing merchant is never overwritten', () async {
    await _approveBlu(db);
    final now = DateTime.now().toUtc();
    await db
        .into(db.bankAccounts)
        .insert(
          BankAccountsCompanion.insert(
            id: 'account:test',
            createdAt: now,
            updatedAt: now,
            bank: 'blu',
          ),
        );
    await db
        .into(db.bankTransactions)
        .insert(
          BankTransactionsCompanion.insert(
            id: 'tx:test',
            createdAt: now,
            updatedAt: now,
            accountId: 'account:test',
            senderId: 'BluBank',
            fingerprint: 'fp-test',
            direction: 'debit',
            amountRial: 750000,
            merchant: const Value('فروشنده اصلی'),
            occurredAt: _t0,
          ),
        );
    await SmsInboxProcessor(db).process([_sms(_otpBody)]);
    final tx = await db.select(db.bankTransactions).getSingle();
    expect(tx.merchant, 'فروشنده اصلی');
  });

  test('code absent from every DB row and from backup round-trip', () async {
    await _approveBlu(db);
    await SmsInboxProcessor(db).process([
      _sms(_otpBody),
      _sms(
        _purchaseBody(750000, 11750000),
        at: _t0.add(const Duration(minutes: 3)),
      ),
    ]);
    Future<void> scan(LocketDatabase target) async {
      final tables = await target
          .customSelect("SELECT name FROM sqlite_master WHERE type='table'")
          .get();
      for (final table in tables) {
        final name = table.read<String>('name');
        final rows = await target.customSelect('SELECT * FROM "$name"').get();
        for (final row in rows) {
          expect(
            jsonEncode(row.data),
            isNot(contains(_code)),
            reason: 'OTP code leaked into $name',
          );
        }
      }
    }

    await scan(db);
    final bytes = await BackupService(db).exportEncrypted('test-passphrase-9');
    expect(utf8.decode(bytes, allowMalformed: true), isNot(contains(_code)));
    final restored = LocketDatabase.memory();
    addTearDown(restored.close);
    await BackupService(restored).restore(bytes, 'test-passphrase-9');
    await scan(restored);
    final tx = await restored.select(restored.bankTransactions).getSingle();
    expect(tx.merchant, 'دیجی‌کالای نمونه');
  });

  test('enriched merchant feeds category suggestion (R-030)', () async {
    await _approveBlu(db);
    await SmsInboxProcessor(db).process([
      _sms(_otpBody),
      _sms(
        _purchaseBody(750000, 11750000),
        at: _t0.add(const Duration(minutes: 3)),
      ),
    ]);
    final tx = await db.select(db.bankTransactions).getSingle();
    // No learnings yet: an OTP merchant means an internet purchase
    // (Appendix B), not the generic purchase seed.
    final seed = suggestCategory(tx: tx, learnings: const []);
    expect(seed?.categoryId, 'category:online-purchase');
    // Once the owner categorizes this merchant, learning wins.
    final now = DateTime.now().toUtc();
    final suggestion = suggestCategory(
      tx: tx,
      learnings: [
        CategoryLearning(
          id: 'learning:test',
          createdAt: now,
          updatedAt: now,
          token: 'کالای',
          categoryId: 'category:daily-shopping',
          weight: 3,
          lastUsedAt: now,
        ),
      ],
    );
    expect(suggestion?.categoryId, 'category:daily-shopping');
    expect(suggestion?.source, 'learned');
  });

  test('schema v7 migrates to v8 keeping transactions', () async {
    final dir = await Directory.systemTemp.createTemp('locket_mig8');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'locket.db'));
    const passphrase = 'test-only-migrate8-key';
    var fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
    await _approveBlu(fileDb);
    await SmsInboxProcessor(fileDb)
        .process([_sms(_purchaseBody(750000, 11750000))]);
    // Roll back to the v7 shape.
    for (final statement in [
      'ALTER TABLE sms_inbox_items DROP COLUMN linked_transaction_id;',
      'ALTER TABLE bank_transactions DROP COLUMN merchant_source;',
    ]) {
      await fileDb.customStatement(statement);
    }
    await fileDb.customStatement('PRAGMA user_version = 7;');
    await fileDb.close();

    fileDb = LocketDatabase(encryptedExecutor(file, passphrase));
    addTearDown(fileDb.close);
    expect(await fileDb.schemaVersionQuery(), 17);
    final row = await fileDb.select(fileDb.bankTransactions).getSingle();
    expect(row.amountRial, 750000);
    expect(row.merchantSource, isNull);
  });
}
