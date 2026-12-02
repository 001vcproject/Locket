import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/sms/bank_detector.dart';
import 'package:locket/features/sms/sms_models.dart';
import 'package:locket/features/sms/sms_service.dart';

import 'memory_backend.dart';

/// Fake SMS service: pretends to be Android with permission granted and
/// a small canned inbox. No plugin, no platform channel.
class FakeSmsService extends SmsService {
  @override
  bool get supportsSms => true;

  @override
  Future<bool> get isPermissionGranted async => true;

  @override
  Future<List<SmsRecord>> readInbox({int limit = 500}) async {
    return [
      SmsRecord(
        sender: 'Mellat',
        body: 'واریز ۲۰۰٬۰۰۰ تومان، موجودی: ۱٬۲۰۰٬۰۰۰ تومان، کارت 6037991123456789',
        dateMillis: 2000,
      ),
      SmsRecord(
        sender: 'Mellat',
        body: 'برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۱٬۰۰۰٬۰۰۰ تومان',
        dateMillis: 1000,
      ),
      SmsRecord(
        sender: 'Promo',
        body: 'تخفیف ویژه جشنواره! حراج بزرگ',
        dateMillis: 1500,
      ),
    ];
  }
}

/// Fake SMS service with two cards behind one sender. The newest
/// message (card A) states no balance; an older message for the other
/// card (card B) states a balance — the opening balance of card A
/// must never come from card B's message.
class TwoClueFakeSmsService extends SmsService {
  @override
  bool get supportsSms => true;

  @override
  Future<bool> get isPermissionGranted async => true;

  @override
  Future<List<SmsRecord>> readInbox({int limit = 500}) async {
    return [
      SmsRecord(
        sender: 'Mellat',
        body: 'برداشت ۱۰۰٬۰۰۰ تومان، کارت 6037991123456789',
        dateMillis: 3000,
      ),
      SmsRecord(
        sender: 'Mellat',
        body: 'واریز ۵۰٬۰۰۰ تومان، موجودی: ۵۰۰٬۰۰۰ تومان، '
            'کارت 6037999987654321',
        dateMillis: 2000,
      ),
      SmsRecord(
        sender: 'Mellat',
        body: 'برداشت ۱۰٬۰۰۰ تومان، مانده: ۹۰۰٬۰۰۰ تومان، '
            'کارت 6037991123456789',
        dateMillis: 1000,
      ),
    ];
  }
}

void main() {
  group('DetectedSenderCard', () {
    testWidgets('shows bank, sender, sample and count, with actions',
        (WidgetTester tester) async {
      var confirmed = false;
      var ignored = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DetectedSenderCard(
              candidate: DetectedSender(
                sender: 'Mellat',
                bankName: 'Mellat',
                sampleBody: 'برداشت ۱۰۰٬۰۰۰ تومان، مانده: ۵۰۰٬۰۰۰ تومان',
                sampleDateMillis: 1000,
                messageCount: 3,
              ),
              locale: 'en',
              dateText: '2026/12/01 10:00',
              onConfirm: () => confirmed = true,
              onIgnore: () => ignored = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // "Mellat" appears as the bank title and as the sender address.
      expect(find.text('Mellat'), findsNWidgets(2));
      expect(find.textContaining('Mellat'), findsWidgets);
      expect(find.textContaining('برداشت'), findsOneWidget);
      expect(find.text('Confirm'), findsOneWidget);
      expect(find.text('Ignore'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      expect(confirmed, isTrue);
      await tester.tap(find.text('Ignore'));
      expect(ignored, isTrue);
    });
  });

  group('DetectedSendersPage with a fake SMS service', () {
    testWidgets('lists the bank sender and creates the account on Confirm',
        (WidgetTester tester) async {
      final backend = MemoryBackend();
      final ledgerStore = LedgerStore(backend: backend);
      await tester.pumpWidget(
        MaterialApp(
          home: DetectedSendersPage(
            locale: 'en',
            smsService: FakeSmsService(),
            ledgerStore: ledgerStore,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // The Mellat sender is a candidate; the promo sender is not.
      expect(find.text('Mellat'), findsWidgets);
      expect(find.textContaining('Promo'), findsNothing);
      expect(find.text('Confirm'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      final accounts = await ledgerStore.loadAccounts();
      expect(accounts.length, 1);
      expect(accounts.first.bankName, 'Mellat');
      // Opening balance is the newest stated balance (1,200,000).
      expect(accounts.first.balanceToman, 1200000);
      expect(accounts.first.cardNumber, '6037991123456789');
      expect(
        await ledgerStore.loadMonitoredSenders(),
        contains('Mellat'),
      );
      // The confirmed sender leaves the candidate list.
      expect(find.text('Confirm'), findsNothing);
    });

    testWidgets('Ignore saves the sender and removes it from the list',
        (WidgetTester tester) async {
      final backend = MemoryBackend();
      final ledgerStore = LedgerStore(backend: backend);
      await tester.pumpWidget(
        MaterialApp(
          home: DetectedSendersPage(
            locale: 'en',
            smsService: FakeSmsService(),
            ledgerStore: ledgerStore,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Ignore'));
      await tester.pumpAndSettle();

      expect(
        await ledgerStore.loadIgnoredSenders(),
        contains('Mellat'),
      );
      expect(find.text('Confirm'), findsNothing);
    });

    testWidgets(
        'a second account for the same sender re-appears after a rescan',
        (WidgetTester tester) async {
      final backend = MemoryBackend();
      final ledgerStore = LedgerStore(backend: backend);
      await tester.pumpWidget(
        MaterialApp(
          home: DetectedSendersPage(
            locale: 'en',
            smsService: TwoClueFakeSmsService(),
            ledgerStore: ledgerStore,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // First confirm: card A. Its newest message states no balance,
      // so the opening balance comes from card A's older message
      // (900,000) — never from card B's message (500,000).
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      var accounts = await ledgerStore.loadAccounts();
      expect(accounts.length, 1);
      expect(accounts.first.cardNumber, '6037991123456789');
      expect(accounts.first.balanceToman, 900000);

      // A rescan shows the sender again: card B is a new clue with
      // no account yet. Confirming it creates the second account
      // with card B's own balance.
      await tester.tap(find.byIcon(Icons.refresh));
      await tester.pumpAndSettle();
      expect(find.text('Confirm'), findsOneWidget);

      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();

      accounts = await ledgerStore.loadAccounts();
      expect(accounts.length, 2);
      final second = accounts.firstWhere(
        (a) => a.cardNumber == '6037999987654321',
      );
      expect(second.balanceToman, 500000);
      expect(second.id, isNot(accounts.first.id));
    });
  });
}
