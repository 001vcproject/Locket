import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/sender_approval.dart';
import 'package:locket/features/accounting/sms_import.dart';
import 'package:locket/features/accounting/sms_import_page.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:material_ui/material_ui.dart';

/// Step 5.4 import tests (R-026). All message values are
/// synthetic; the inbox is a fake provider.
const _melliBody =
    'بانک ملی ایران\n'
    'برداشت: -2,000,000\n'
    'حساب: ****4321\n'
    'مانده: 8,000,000\n'
    '1003-14:32';

String _melliVariant(String amount, String balance, String stamp) =>
    'بانک ملی ایران\n'
    'برداشت: -$amount\n'
    'حساب: ****4321\n'
    'مانده: $balance\n'
    '$stamp';

const _bluBody =
    'بلوبانک\n'
    'واریز به حساب\n'
    'مبلغ ۲٬۵۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
    'موجودی: ۱۲٬۵۰۰٬۰۰۰ ریال\n'
    '۱۴.۳۲\n'
    '۱۴۰۵.۱۰.۰۳';

final _now = DateTime(2026, 12, 24, 12);

RawSms _sms(String sender, String body, DateTime at) =>
    RawSms(sender: sender, body: body, receivedAt: at);

class _FakeInbox implements SmsInboxProvider {
  @override
  Future<int?> count({required DateTime since}) async => null;
  _FakeInbox(this.messages);
  final List<RawSms> messages;
  int pages = 0;

  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async {
    pages++;
    // A well-behaved provider filters by date; one test uses a
    // sloppy provider to prove the service re-checks the window.
    return messages.skip(offset).take(limit).toList();
  }
}

void main() {
  late LocketDatabase db;
  late SmsInboxProcessor processor;
  late SenderApprovalService senders;

  setUp(() {
    db = LocketDatabase.memory();
    processor = SmsInboxProcessor(db);
    senders = SenderApprovalService(db);
    pendingSmsSenders.value = 0;
    smsTrackingSetting.value = true;
  });
  tearDown(() => db.close());

  Future<void> approveMelli() async {
    await processor.process([
      _sms('BankMelli', _melliBody, DateTime(2026, 12, 20)),
    ]);
    await senders.approve('BankMelli');
  }

  group('sms import (R-026)', () {
    test('window start is 3 calendar months back, clamped', () {
      expect(SmsImportService.windowStart(_now), DateTime(2026, 9, 24, 12));
      expect(
        SmsImportService.windowStart(DateTime(2026, 5, 31)),
        DateTime(2026, 2, 28),
      );
      expect(
        SmsImportService.windowStart(DateTime(2027, 1, 15)),
        DateTime(2026, 10, 15),
      );
    });

    test('approved sender imports; counts shown', () async {
      await approveMelli();
      final inbox = _FakeInbox([
        _sms(
          'BankMelli',
          _melliVariant('1,000,000', '7,000,000', '0925-10:00'),
          DateTime(2026, 9, 25, 10),
        ),
        _sms(
          'BankMelli',
          _melliVariant('500,000', '6,500,000', '1010-10:00'),
          DateTime(2026, 10, 10, 10),
        ),
      ]);
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.scanned, 2);
      expect(result.imported, 2);
      expect(result.duplicates, 0);
      // 1 live + 2 imported.
      expect(await db.select(db.bankTransactions).get(), hasLength(3));
      final account = await db.select(db.bankAccounts).getSingle();
      // Balance follows the newest message, not import order.
      expect(account.balanceRial, 8000000);
    });

    test('3-month boundary: older messages never import', () async {
      await approveMelli();
      final inbox = _FakeInbox([
        // One minute before the window (sloppy provider returns it).
        _sms(
          'BankMelli',
          _melliVariant('1,000,000', '7,000,000', '0924-11:59'),
          DateTime(2026, 9, 24, 11, 59),
        ),
        // Exactly at the window start: inside.
        _sms(
          'BankMelli',
          _melliVariant('900,000', '7,100,000', '0924-12:00'),
          DateTime(2026, 9, 24, 12),
        ),
      ]);
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.scanned, 1);
      expect(result.imported, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });

    test('duplicates with live capture merge, even minutes apart', () async {
      await approveMelli();
      // Live capture stamped 11:00; the inbox copy of the same SMS
      // carries the phone received time 11:07. Same body, merged.
      final inbox = _FakeInbox([
        _sms('BankMelli', _melliBody, DateTime(2026, 12, 20, 0, 7)),
      ]);
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.duplicates, 1);
      expect(result.imported, 0);
      expect(await db.select(db.bankTransactions).get(), hasLength(1));
    });

    test('unknown sender discovered pending, no transaction', () async {
      final inbox = _FakeInbox([
        _sms(
          'BluBank',
          _bluBody,
          DateTime.now().subtract(const Duration(days: 1)),
        ),
        _sms(
          'BluBank',
          _bluBody.replaceAll('۲٬۵۰۰٬۰۰۰', '۳٬۵۰۰٬۰۰۰'),
          DateTime(2026, 11, 2),
        ),
      ]);
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.imported, 0);
      expect(result.newPendingSenders, 1);
      expect(result.pendingItems, 2);
      expect(await db.select(db.bankTransactions).get(), isEmpty);
      expect(pendingSmsSenders.value, 1);
      // Approving afterwards converts the imported history.
      expect(await senders.approve('BluBank'), 2);
    });

    test('rejected sender skipped silently', () async {
      await processor.process([_sms('BluBank', _bluBody, DateTime(2026, 12))]);
      await senders.reject('BluBank');
      final inbox = _FakeInbox([
        _sms(
          'BluBank',
          _bluBody.replaceAll('۲٬۵۰۰٬۰۰۰', '۴٬۵۰۰٬۰۰۰'),
          DateTime(2026, 11, 5),
        ),
      ]);
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.rejectedSkipped, 1);
      expect(result.imported, 0);
      expect(await db.select(db.bankTransactions).get(), isEmpty);
      final items = await db.select(db.smsInboxItems).get();
      expect(items.where((i) => i.status == 'rejected'), hasLength(2));
    });

    test('unparsed bank SMS waits in review and is counted', () async {
      await approveMelli();
      final inbox = _FakeInbox([
        _sms(
          'BankMelli',
          'بانک ملی ایران\nمتن تازه نامفهوم',
          DateTime(2026, 11),
        ),
      ]);
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.unparsed, 1);
      expect(result.pendingItems, 0);
      expect(result.imported, 0);
    });

    test('personal SMS never registers a pending sender', () async {
      final inbox = _FakeInbox([
        _sms('+989120000000', 'سلام، فردا می‌بینمت', DateTime(2026, 11)),
        _sms('AD', 'جشنواره فروش، همین حالا خرید کنید', DateTime(2026, 11, 2)),
      ]);
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.scanned, 2);
      expect(result.ignored, 2);
      expect(result.newPendingSenders, 0);
      expect(await db.select(db.smsSenders).get(), isEmpty);
      expect(await db.select(db.smsInboxItems).get(), isEmpty);
    });

    test('rerun is idempotent; cancel stops between chunks', () async {
      await approveMelli();
      final many = [
        for (var i = 0; i < SmsImportService.pageSize + 5; i++)
          _sms(
            'BankMelli',
            _melliVariant(
              '${100000 + i}',
              '${9000000 - i}',
              '11${10 + i % 18}-10:00',
            ),
            DateTime(2026, 11, 1).add(Duration(hours: i)),
          ),
      ];
      final cancel = SmsImportCancel();
      var progressCalls = 0;
      final first = await SmsImportService(db, _FakeInbox(many)).run(
        now: _now,
        cancel: cancel,
        onProgress: (p) {
          progressCalls++;
          cancel.cancel();
        },
      );
      expect(first.cancelled, isTrue);
      expect(first.imported, SmsImportService.pageSize);
      expect(progressCalls, 1);
      // Resume: the rest imports, the first chunk merges.
      final second = await SmsImportService(
        db,
        _FakeInbox(many),
      ).run(now: _now);
      expect(second.cancelled, isFalse);
      expect(second.duplicates, SmsImportService.pageSize);
      expect(second.imported, 5);
      // Third run: everything is a duplicate.
      final third = await SmsImportService(db, _FakeInbox(many)).run(now: _now);
      expect(third.imported, 0);
      expect(third.duplicates, many.length);
      expect(
        await db.select(db.bankTransactions).get(),
        hasLength(1 + many.length),
      );
    });
  });

  group('R-083 provider ignores paging (owner 99,528 count)', () {
    List<RawSms> window() => [
      for (var i = 0; i < 7; i++)
        _sms(
          'BankMelli',
          _melliVariant('${1000 + i},000', '7,000,000', '0925-10:0$i'),
          DateTime(2026, 12, 20, 10, i),
        ),
      _sms('Friend', 'سلام، فردا می‌بینمت', DateTime(2026, 12, 21)),
    ];

    test('whole window returned every page: counted once, stops', () async {
      await approveMelli();
      final inbox = _WholeWindowInbox(window());
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.scanned, 8);
      expect(result.total, 8);
      expect(result.fraction, 1.0);
      expect(inbox.pages, 1);
    });

    test('first page repeated forever: counted once, stops', () async {
      await approveMelli();
      final inbox = _RepeatingPageInbox(window());
      final result = await SmsImportService(db, inbox).run(now: _now);
      expect(result.scanned, SmsImportService.pageSize);
      expect(inbox.pages, 2);
    });
  });

  test('unknown-bank Blu account merges on re-scan (R-084)', () async {
    // Pre-fix state, all synthetic: sender/account/item/tx are
    // unknown-bank; re-scanning the same SMS with the smarter
    // parser relabels to Blu with no duplicate transaction.
    const body =
        'بلو\nواریز پول\nکاربر نمونه عزیز، 3,000,000 ریال '
        'به حساب شما نشست.\nموجودی: 13,000,000 ریال\n10:15\n1405/10/03';
    final sms = _sms('50001234', body, DateTime(2026, 12, 23, 10, 15));
    final fingerprint = await smsFingerprint(sms);
    final now = DateTime.utc(2026, 12, 23);
    await db
        .into(db.smsSenders)
        .insert(
          SmsSendersCompanion.insert(
            id: 'sender:50001234',
            createdAt: now,
            updatedAt: now,
            senderId: '50001234',
            bank: 'unknown',
            status: 'approved',
            firstSeenAt: now,
            lastSeenAt: now,
          ),
        );
    await db
        .into(db.bankAccounts)
        .insert(
          BankAccountsCompanion.insert(
            id: 'account:unknown:sender:50001234',
            createdAt: now,
            updatedAt: now,
            bank: 'unknown',
            senderId: const Value('50001234'),
            balanceRial: const Value(1000000),
          ),
        );
    await db
        .into(db.smsInboxItems)
        .insert(
          SmsInboxItemsCompanion.insert(
            id: 'sms:$fingerprint',
            createdAt: now,
            updatedAt: now,
            sender: '50001234',
            bank: 'unknown',
            kind: 'transaction',
            fingerprint: fingerprint,
            receivedAt: sms.receivedAt.toUtc(),
            status: 'converted',
            direction: const Value('credit'),
            amountRial: const Value(3000000),
            balanceRial: const Value(13000000),
          ),
        );
    await db
        .into(db.bankTransactions)
        .insert(
          BankTransactionsCompanion.insert(
            id: 'tx:$fingerprint',
            createdAt: now,
            updatedAt: now,
            accountId: 'account:unknown:sender:50001234',
            senderId: '50001234',
            fingerprint: fingerprint,
            direction: 'credit',
            amountRial: 3000000,
            balanceRial: const Value(13000000),
            occurredAt: sms.receivedAt.toUtc(),
          ),
        );
    final drained = await processor.process([sms]);
    expect(drained.duplicates, 1);
    final accounts = await db.select(db.bankAccounts).get();
    expect(accounts, hasLength(1));
    expect(accounts.single.bank, 'blu');
    expect(accounts.single.balanceRial, 13000000);
    expect(await db.select(db.bankTransactions).get(), hasLength(1));
    final sender = await db.select(db.smsSenders).getSingle();
    expect(sender.bank, 'blu');
  });

  group('import page', () {
    testWidgets('run shows progress counts and result', (tester) async {
      await approveMelli();
      final inbox = _FakeInbox([
        _sms(
          'BankMelli',
          _melliVariant('1,000,000', '7,000,000', '0925-10:00'),
          DateTime.now().subtract(const Duration(days: 2)),
        ),
        _sms(
          'BluBank',
          _bluBody,
          DateTime.now().subtract(const Duration(days: 1)),
        ),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: locketTheme(),
          locale: const Locale('fa', 'IR'),
          home: SmsImportPage(database: db, provider: inbox),
        ),
      );
      await tester.pump();
      expect(find.text('پیامک‌های سه ماه اخیر'), findsOneWidget);
      await tester.tap(find.text('شروع وارد کردن سه ماه اخیر'));
      await tester.pumpAndSettle();
      expect(find.text('وارد کردن تمام شد'), findsOneWidget);
      expect(find.text('تراکنش ثبت‌شده'), findsOneWidget);
      expect(find.text('فرستنده تازه برای تأیید'), findsOneWidget);
      // scanned 2, imported 1, new sender 1, pending items 1.
      expect(find.text('۲'), findsOneWidget);
      expect(find.text('۱'), findsNWidgets(3));
      await tester.scrollUntilVisible(
        find.textContaining('فرستنده‌های پیامک'),
        100,
      );
      expect(find.textContaining('فرستنده‌های پیامک'), findsOneWidget);
    });
  });
}

/// Simulates the MIUI SMS provider ignoring LIMIT/OFFSET: the
/// whole window comes back on every fetch (R-083).
class _WholeWindowInbox implements SmsInboxProvider {
  _WholeWindowInbox(this.messages);
  final List<RawSms> messages;
  int pages = 0;

  @override
  Future<int?> count({required DateTime since}) async =>
      messages.where((m) => !m.receivedAt.isBefore(since)).length;

  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async {
    pages++;
    return messages.where((m) => !m.receivedAt.isBefore(since)).toList();
  }
}

/// Simulates a provider honoring LIMIT but ignoring OFFSET.
class _RepeatingPageInbox implements SmsInboxProvider {
  _RepeatingPageInbox(this.messages);
  final List<RawSms> messages;
  int pages = 0;

  @override
  Future<int?> count({required DateTime since}) async => null;

  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async {
    pages++;
    // Pad to a full page of distinct messages, then repeat it.
    final base = messages.first;
    return [
      for (var i = 0; i < limit; i++)
        RawSms(
          sender: base.sender,
          body: '${base.body} #$i',
          receivedAt: base.receivedAt.add(Duration(minutes: i)),
        ),
    ];
  }
}
