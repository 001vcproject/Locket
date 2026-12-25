import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/sender_approval.dart';
import 'package:locket/features/accounting/senders_page.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:material_ui/material_ui.dart';

/// Step 5.3 sender approval tests (R-010/R-021). All message
/// values are synthetic.
const _melliBody =
    'بانک ملی ایران\n'
    'برداشت: -2,000,000\n'
    'حساب: ****4321\n'
    'مانده: 8,000,000\n'
    '1003-14:32';

const _bluBody =
    'بلوبانک\n'
    'واریز به حساب\n'
    'مبلغ ۲٬۵۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
    'موجودی: ۱۲٬۵۰۰٬۰۰۰ ریال\n'
    '۱۴.۳۲\n'
    '۱۴۰۵.۱۰.۰۳';

RawSms _sms({
  String sender = 'BankMelli',
  String body = _melliBody,
  DateTime? at,
}) => RawSms(
  sender: sender,
  body: body,
  receivedAt: at ?? DateTime.utc(2026, 12, 24, 11),
);

void main() {
  late LocketDatabase db;
  late SmsInboxProcessor processor;
  late SenderApprovalService senders;

  setUp(() {
    db = LocketDatabase.memory();
    processor = SmsInboxProcessor(db);
    senders = SenderApprovalService(db);
    pendingSmsSenders.value = 0;
    hideAmountsSetting.value = false;
  });
  tearDown(() => db.close());

  group('sender approval (R-010/R-021)', () {
    test('unknown sender queues pending, creates no transaction', () async {
      final result = await processor.process([_sms()]);
      expect(result.pendingReview, 1);
      expect(result.recorded, 0);
      expect(await db.select(db.bankTransactions).get(), isEmpty);
      expect(await db.select(db.bankAccounts).get(), isEmpty);
      final sender = await db.select(db.smsSenders).getSingle();
      expect(sender.status, 'pending');
      expect(sender.bank, 'melli');
      expect(sender.messageCount, 1);
      expect(pendingSmsSenders.value, 1);
    });

    test('approve converts held items to exact-Rial transactions', () async {
      await processor.process([
        _sms(),
        _sms(
          body:
              'بانک ملی ایران\n'
              'سود سهام عدالت: +3,500,000\n'
              'حساب: ****4321\n'
              'مانده: 11,500,000\n'
              '1005-08:00',
          at: DateTime.utc(2026, 12, 25, 8),
        ),
      ]);
      final recorded = await senders.approve('BankMelli');
      expect(recorded, 2);
      final txs = await db.select(db.bankTransactions).get();
      expect(txs, hasLength(2));
      expect(txs.first.direction, 'debit');
      expect(txs.first.amountRial, 2000000);
      expect(txs.last.direction, 'credit');
      expect(txs.last.amountRial, 3500000);
      final account = await db.select(db.bankAccounts).getSingle();
      expect(account.bank, 'melli');
      expect(account.accountTail, '4321');
      // Latest balance wins.
      expect(account.balanceRial, 11500000);
      final items = await db.select(db.smsInboxItems).get();
      expect(items.every((i) => i.status == 'converted'), isTrue);
      expect(pendingSmsSenders.value, 0);
    });

    test('approved sender auto-records new SMS; duplicate is safe', () async {
      await processor.process([_sms()]);
      await senders.approve('BankMelli');
      final again = await processor.process([
        _sms(
          body:
              'بانک ملی ایران\n'
              'انتقال: -1,010,000\n'
              'حساب: ****4321\n'
              'مانده: 10,490,000\n'
              '1005-09:15',
          at: DateTime.utc(2026, 12, 26, 9),
        ),
      ]);
      expect(again.recorded, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
      // Re-drain of the same message: fingerprint dedupe, no double.
      final dup = await processor.process([
        _sms(
          body:
              'بانک ملی ایران\n'
              'انتقال: -1,010,000\n'
              'حساب: ****4321\n'
              'مانده: 10,490,000\n'
              '1005-09:15',
          at: DateTime.utc(2026, 12, 26, 9),
        ),
      ]);
      expect(dup.duplicates, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
      // Re-approving converts nothing twice.
      expect(await senders.approve('BankMelli'), 0);
      expect(await db.select(db.bankTransactions).get(), hasLength(2));
    });

    test('rejected sender held separately, never records', () async {
      await processor.process([_sms(sender: 'SEPAH', body: _bluBody)]);
      await senders.reject('SEPAH');
      var item = await db.select(db.smsInboxItems).getSingle();
      expect(item.status, 'rejected');
      // New SMS from the rejected sender: held silently.
      final result = await processor.process([
        _sms(
          sender: 'SEPAH',
          body: _bluBody.replaceAll('۲٬۵۰۰٬۰۰۰', '۳٬۵۰۰٬۰۰۰'),
          at: DateTime.utc(2026, 12, 27),
        ),
      ]);
      expect(result.rejected, 1);
      expect(await db.select(db.bankTransactions).get(), isEmpty);
      expect(pendingSmsSenders.value, 0);
      // Review groups it under rejected only.
      final review = await senders.review();
      expect(review[SenderStatus.pending], isEmpty);
      expect(review[SenderStatus.rejected]!.single.heldCount, 2);
      item = (await db.select(db.smsInboxItems).get()).first;
      expect(item.status, 'rejected');
    });

    test('approve from rejected converts held items (R-021)', () async {
      await processor.process([_sms()]);
      await senders.reject('BankMelli');
      expect(await db.select(db.bankTransactions).get(), isEmpty);
      final recorded = await senders.approve('BankMelli');
      expect(recorded, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(1));
    });

    test('restore returns rejected sender to pending review', () async {
      await processor.process([_sms()]);
      await senders.reject('BankMelli');
      await senders.restore('BankMelli');
      final sender = await db.select(db.smsSenders).getSingle();
      expect(sender.status, 'pending');
      final item = await db.select(db.smsInboxItems).getSingle();
      expect(item.status, 'pendingReview');
      expect(pendingSmsSenders.value, 1);
      expect(await db.select(db.bankTransactions).get(), isEmpty);
    });

    test('revoke stops tracking; history stays', () async {
      await processor.process([_sms()]);
      await senders.approve('BankMelli');
      await senders.revoke('BankMelli');
      final sender = await db.select(db.smsSenders).getSingle();
      expect(sender.status, 'rejected');
      final result = await processor.process([
        _sms(
          body: _melliBody.replaceAll('-2,000,000', '-500,000'),
          at: DateTime.utc(2026, 12, 28),
        ),
      ]);
      expect(result.rejected, 1);
      // The one recorded transaction is untouched history.
      expect(await db.select(db.bankTransactions).get(), hasLength(1));
    });

    test('tail-less Blu routes to a sender-scoped account', () async {
      await processor.process([_sms(sender: 'BluBank', body: _bluBody)]);
      await senders.approve('BluBank');
      final account = await db.select(db.bankAccounts).getSingle();
      expect(account.bank, 'blu');
      expect(account.accountTail, isNull);
      expect(account.balanceRial, 12500000);
    });

    test('unparsed from approved sender still waits in review', () async {
      await processor.process([_sms()]);
      await senders.approve('BankMelli');
      final result = await processor.process([
        _sms(body: 'بانک ملی ایران\nمتن تازه نامفهوم', at: DateTime.utc(2027)),
      ]);
      expect(result.recorded, 0);
      expect(result.pendingReview, 1);
      expect(await db.select(db.bankTransactions).get(), hasLength(1));
    });

    test('review preview carries amount and tail only', () async {
      await processor.process([_sms()]);
      final review = await senders.review();
      final pending = review[SenderStatus.pending]!.single;
      expect(pending.heldCount, 1);
      expect(pending.previewAmountRial, -2000000);
      expect(pending.previewTail, '4321');
    });
  });

  group('senders page', () {
    Future<void> pumpPage(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: locketTheme(),
          locale: const Locale('fa', 'IR'),
          home: SmsSendersPage(database: db),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('pending preview, approve, then revoke', (tester) async {
      await processor.process([_sms()]);
      await pumpPage(tester);
      expect(find.text('BankMelli'), findsOneWidget);
      expect(find.textContaining('بانک ملی'), findsOneWidget);
      // Preview: -200,000 Toman from 2,000,000 Rial, tail only.
      expect(find.textContaining('۲۰۰٬۰۰۰'), findsOneWidget);
      expect(find.textContaining('••••۴۳۲۱'), findsOneWidget);
      await tester.tap(find.text('تأیید'));
      await tester.pumpAndSettle();
      expect(find.textContaining('۱ تراکنش ثبت شد'), findsOneWidget);
      expect(find.text('لغو تأیید'), findsOneWidget);
      expect(pendingSmsSenders.value, 0);
      await tester.tap(find.text('لغو تأیید'));
      await tester.pumpAndSettle();
      expect(find.text('ردشده'), findsOneWidget);
      expect(find.text('بازگردانی'), findsOneWidget);
    });

    testWidgets('hide-amounts hides the preview amount', (tester) async {
      hideAmountsSetting.value = true;
      await processor.process([_sms()]);
      await pumpPage(tester);
      expect(find.textContaining('۲۰۰٬۰۰۰'), findsNothing);
      expect(find.textContaining('••••۴۳۲۱'), findsNothing);
      expect(find.textContaining('آخرین موجودی: ••••'), findsOneWidget);
    });
  });
}
