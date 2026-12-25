import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_parser.dart';
import 'package:locket/features/accounting/sms_tracking_page.dart';

/// Step 5.2 tests. All message values are synthetic.
const _txBody =
    'بلوبانک\n'
    'واریز به حساب\n'
    'مبلغ ۲٬۵۰۰٬۰۰۰ ریال به حساب شما واریز شد\n'
    'موجودی: ۱۲٬۵۰۰٬۰۰۰ ریال\n'
    '۱۴.۳۲\n'
    '۱۴۰۵.۱۰.۰۳';

RawSms _sms({String sender = 'BluBank', String body = _txBody, DateTime? at}) =>
    RawSms(
      sender: sender,
      body: body,
      receivedAt: at ?? DateTime.utc(2026, 12, 24, 11),
    );

void main() {
  group('multipart assembly', () {
    test('same-sender segments concatenate in order', () {
      final at = DateTime.utc(2026, 12, 24, 11);
      final result = assembleMultipart([
        SmsSegment(sender: 'BluBank', body: 'بلوبانک\nواریز ', receivedAt: at),
        SmsSegment(
          sender: 'BluBank',
          body: 'مبلغ 100 ریال',
          receivedAt: at.add(const Duration(seconds: 2)),
        ),
        SmsSegment(sender: 'Other', body: 'سلام', receivedAt: at),
        SmsSegment(sender: 'BluBank', body: '', receivedAt: at),
      ]);
      expect(result, hasLength(2));
      expect(result.first.body, 'بلوبانک\nواریز مبلغ 100 ریال');
      expect(result.first.receivedAt, at);
      expect(result.last.sender, 'Other');
    });
  });

  group('background inbox encryption', () {
    test('round-trip, and envelope holds no plaintext', () async {
      final crypto = SmsInboxCrypto(List<int>.filled(32, 7));
      final envelope = await crypto.encrypt(_sms());
      expect(envelope, isNot(contains('BluBank')));
      expect(
        utf8.decode(base64Decode(envelope.split('.')[1]), allowMalformed: true),
        isNot(contains('واریز')),
      );
      final back = await crypto.decrypt(envelope);
      expect(back.sender, 'BluBank');
      expect(back.body, _txBody);
      expect(back.receivedAt, _sms().receivedAt);
    });

    test('wrong key and tampered envelope are rejected', () async {
      final envelope = await SmsInboxCrypto(List<int>.filled(32, 7))
          .encrypt(_sms());
      expect(
        () => SmsInboxCrypto(List<int>.filled(32, 9)).decrypt(envelope),
        throwsA(anything),
      );
      final parts = envelope.split('.');
      final tampered = '${parts[0]}.${base64Encode([1, 2, 3])}.${parts[2]}';
      expect(
        () => SmsInboxCrypto(List<int>.filled(32, 7)).decrypt(tampered),
        throwsA(anything),
      );
    });
  });

  group('notification policy (R-028)', () {
    const policy = SmsNotificationPolicy(
      silentEnabled: true,
      hideAmounts: false,
    );

    test('quiet hours 23-07 suppress, daytime allows', () {
      expect(policy.shouldNotify(DateTime(2026, 12, 24, 23, 30)), isFalse);
      expect(policy.shouldNotify(DateTime(2026, 12, 24, 3)), isFalse);
      expect(policy.shouldNotify(DateTime(2026, 12, 24, 7)), isTrue);
      expect(policy.shouldNotify(DateTime(2026, 12, 24, 14)), isTrue);
      const off = SmsNotificationPolicy(
        silentEnabled: false,
        hideAmounts: false,
      );
      expect(off.shouldNotify(DateTime(2026, 12, 24, 14)), isFalse);
    });

    test('hide-amounts removes amount; background is always generic', () {
      final parsed = parseBankSms(_txBody, sender: 'BluBank');
      final shown = policy.content(parsed);
      expect(shown.$2, contains('تومان'));
      const hidden = SmsNotificationPolicy(
        silentEnabled: true,
        hideAmounts: true,
      );
      expect(hidden.content(parsed).$2, isNot(contains('۲۵۰')));
      expect(policy.backgroundContent.$2, isNot(contains('تومان')));
    });
  });

  group('inbox processor (pending review only)', () {
    late LocketDatabase db;
    setUp(() => db = LocketDatabase.memory());
    tearDown(() => db.close());

    test('transaction queues pending-review, dedupes on re-drain', () async {
      final processor = SmsInboxProcessor(db);
      final first = await processor.process([_sms()]);
      expect(first.pendingReview, 1);
      final again = await processor.process([_sms()]);
      expect(again.duplicates, 1);
      final rows = await db.select(db.smsInboxItems).get();
      expect(rows, hasLength(1));
      expect(rows.single.status, 'pendingReview');
      expect(rows.single.amountRial, 2500000);
      expect(rows.single.bank, 'blu');
    });

    test('unknown sender never creates a transaction row', () async {
      // Bank-shaped transaction from an unregistered sender waits
      // for approval; a personal text is ignored entirely
      // (phase-5 audit, see phase5_audit_test.dart).
      final result = await SmsInboxProcessor(db).process([
        _sms(
          sender: '+989120000000',
          body:
              'برداشت از حساب 1234567890123\nمبلغ: 2,000,000 ریال\n'
              'موجودی: 8,000,000 ریال',
        ),
      ]);
      expect(result.pendingReview, 1);
      final rows = await db.select(db.smsInboxItems).get();
      expect(rows.single.status, 'pendingReview');
      expect(rows.single.bank, 'unknown');
    });

    test('OTP code is nowhere in the stored row', () async {
      await SmsInboxProcessor(db).process([
        _sms(
          body:
              'بلوبانک\nرمز پویا\nخرید از فروشگاه نمونه\n'
              'مبلغ: 750,000 ریال\nکد: 123456',
        ),
      ]);
      final row = await db.select(db.smsInboxItems).getSingle();
      expect(row.kind, 'otp');
      expect(row.merchant, 'فروشگاه نمونه');
      expect(row.toString(), isNot(contains('123456')));
    });

    test('non-transaction is ignored, schema is v5', () async {
      final result = await SmsInboxProcessor(db)
          .process([_sms(body: 'بلوبانک\nورود شما به اپلیکیشن ثبت شد')]);
      expect(result.ignored, 1);
      expect(await db.schemaVersionQuery(), 17);
    });
  });

  group('permission page', () {
    SmsPlatform fakePlatform({required bool granted}) {
      const channel = MethodChannel('test/sms');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            return switch (call.method) {
              'hasPermission' => false,
              'requestPermission' => granted,
              _ => null,
            };
          });
      return SmsPlatform(channel);
    }

    Widget app(SmsPlatform platform) => MaterialApp(
      theme: locketTheme(),
      locale: const Locale('fa', 'IR'),
      home: SmsTrackingPage(platform: platform),
    );

    setUp(() => smsTrackingSetting.value = false);
    tearDown(() => smsTrackingSetting.value = false);

    testWidgets('explains first, requests only on tap, enables on grant', (
      tester,
    ) async {
      await tester.pumpWidget(app(fakePlatform(granted: true)));
      await tester.pump();
      expect(find.textContaining('متن خام پیامک'), findsOneWidget);
      expect(smsTrackingSetting.value, isFalse);
      await tester.tap(find.text('روشن کردن و دادن اجازه'));
      await tester.pump();
      await tester.pump();
      expect(smsTrackingSetting.value, isTrue);
      expect(find.text('پیگیری پیامک بانکی روشن است'), findsOneWidget);
    });

    testWidgets('denied permission keeps tracking off', (tester) async {
      await tester.pumpWidget(app(fakePlatform(granted: false)));
      await tester.pump();
      await tester.tap(find.text('روشن کردن و دادن اجازه'));
      await tester.pump();
      await tester.pump();
      expect(smsTrackingSetting.value, isFalse);
      expect(find.text('روشن کردن و دادن اجازه'), findsOneWidget);
    });
  });
}
