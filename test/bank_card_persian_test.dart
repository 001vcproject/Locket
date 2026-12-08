import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/sms/bank_detector.dart';
import 'package:material_ui/material_ui.dart';

import 'notebook_fakes.dart';

/// Bank card localization (R-060, D-038): in Persian mode the card
/// shows Persian digits and the Persian bank name; in English mode
/// everything stays Latin/English. Stored values never change, and
/// copying always copies the original Latin value.
void main() {
  group('bank card number formatting', () {
    test('groups and masks card numbers in Persian digits in fa mode',
        () {
      expect(groupCardNumber('6037991123456789', 'fa'), '۶۰۳۷ ۹۹۱۱ ۲۳۴۵ ۶۷۸۹');
      expect(groupCardNumber('6037991123456789', 'en'), '6037 9911 2345 6789');
      expect(maskNumber('6037991123456789', 'fa'), '•••• •••• •••• ۶۷۸۹');
      expect(maskNumber('6037991123456789', 'en'), '•••• •••• •••• 6789');
      expect(maskNumber('1234567890', 'fa'), '•••• •• ۷۸۹۰');
    });

    test('groups and masks IBANs with a Latin IR prefix in both modes',
        () {
      expect(
        groupIban('IR123456789012345678901234', 'fa'),
        'IR ۱۲۳۴ ۵۶۷۸ ۹۰۱۲ ۳۴۵۶ ۷۸۹۰ ۱۲۳۴',
      );
      expect(
        groupIban('IR123456789012345678901234', 'en'),
        'IR 1234 5678 9012 3456 7890 1234',
      );
      expect(
        maskIban('IR123456789012345678901234', 'fa'),
        'IR •••• •••• •••• •••• •••• ۱۲۳۴',
      );
      expect(
        maskIban('IR123456789012345678901234', 'en'),
        'IR •••• •••• •••• •••• •••• 1234',
      );
    });

    test('defaults to Latin digits, so older callers keep their output',
        () {
      expect(groupCardNumber('6037991123456789'), '6037 9911 2345 6789');
      expect(maskNumber('6037991123456789'), '•••• •••• •••• 6789');
      expect(
        groupIban('IR123456789012345678901234'),
        'IR 1234 5678 9012 3456 7890 1234',
      );
      expect(
        maskIban('IR123456789012345678901234'),
        'IR •••• •••• •••• •••• •••• 1234',
      );
    });
  });

  group('bankDisplayName', () {
    test('every registry bank has a Persian display name', () {
      expect(iranianBanks.length, 24);
      for (final bank in iranianBanks) {
        expect(bank.persianName.isNotEmpty, isTrue);
        expect(
          bankDisplayName(bank.englishName, 'fa'),
          'بانک ${bank.persianName}',
        );
        expect(bankDisplayName(bank.englishName, 'en'), bank.englishName);
      }
    });

    test('unknown and already-Persian names pass through unchanged', () {
      expect(bankDisplayName('My Custom Bank', 'fa'), 'My Custom Bank');
      expect(bankDisplayName('My Custom Bank', 'en'), 'My Custom Bank');
      expect(bankDisplayName('تجارت', 'fa'), 'بانک تجارت');
      expect(bankDisplayName('تجارت', 'en'), 'Tejarat');
      expect(bankDisplayName('', 'fa'), '');
    });
  });

  BankAccount account() {
    return BankAccount(
      bankName: 'Tejarat',
      cardNumber: '6037999988776655',
      accountNumber: '0123456789012',
      iban: 'IR120180000000001234567890',
      balanceToman: 1234567,
      sender: 'TejaratBank',
    );
  }

  Future<void> pumpCard(WidgetTester tester, String locale) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: account(),
              locale: locale,
              // In-memory vault: the real secure-storage channel never
              // answers in widget tests, so the card's CVV2 load would
              // spin its loading indicator forever.
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Persian mode shows the Persian bank name and digits',
      (WidgetTester tester) async {
    await pumpCard(tester, 'fa');

    expect(find.text('بانک تجارت'), findsOneWidget);
    expect(find.text('Tejarat'), findsNothing);
    // D-143 (supersedes the R-063 no-masking rule and R-085's
    // account-number line): the number is masked in Persian digits
    // and the account number lives on the flip back, not the face.
    expect(find.text('•••• •••• •••• ۶۶۵۵'), findsOneWidget);
    expect(find.text('۶۰۳۷ ۹۹۹۹ ۸۸۷۷ ۶۶۵۵'), findsNothing);
    expect(find.text('۰۱۲۳ ۴۵۶۷ ۸۹۰۱ ۲'), findsNothing);
    expect(find.textContaining('IR'), findsNothing);
    // Balance already followed the locale; it still does.
    expect(find.text('۱٬۲۳۴٬۵۶۷ تومان'), findsOneWidget);
    expect(find.textContaining('ثبت نشده'), findsNothing);

    // Behind the gear, the hidden values appear — with the IBAN
    // keeping its Latin IR prefix — and the never-entered CVV2 and
    // expiry show the not-registered placeholder there.
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('IR ۱۲۰۱ ۸۰۰۰ ۰۰۰۰ ۰۰۱۲ ۳۴۵۶ ۷۸۹۰'), findsOneWidget);
    expect(find.textContaining('ثبت نشده'), findsWidgets);
  });

  testWidgets('the number masks and reveals in Persian digits; the '
      'balance has no eye (R-142 R-D14, D-143)', (WidgetTester tester) async {
    await pumpCard(tester, 'fa');

    // One visibility icon: the number reveal eye (D-143). The
    // balance eye is gone (R-142 R-D14). The number starts masked in
    // Persian digits.
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.text('•••• •••• •••• ۶۶۵۵'), findsOneWidget);
    expect(find.text('6037 9999 8877 6655'), findsNothing);

    // Reveal shows the full number in Persian digits (the card
    // locale rule, R-060), then it hides itself after 5 seconds.
    await tester.tap(find.text('•••• •••• •••• ۶۶۵۵'));
    await tester.pumpAndSettle();
    expect(find.text('۶۰۳۷ ۹۹۹۹ ۸۸۷۷ ۶۶۵۵'), findsOneWidget);
    expect(find.text('6037 9999 8877 6655'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('•••• •••• •••• ۶۶۵۵'), findsOneWidget);
  });

  testWidgets('English mode still shows the English name and Latin digits',
      (WidgetTester tester) async {
    await pumpCard(tester, 'en');

    expect(find.text('Tejarat'), findsWidgets);
    expect(find.text('بانک تجارت'), findsNothing);
    // The number is masked in English digits now (D-143); the old
    // R-063 full-number face is gone.
    expect(find.text('•••• •••• •••• 6655'), findsOneWidget);
    expect(find.text('6037 9999 8877 6655'), findsNothing);
  });

  testWidgets('the SMS sender is not on the card face (R-107)',
      (WidgetTester tester) async {
    await pumpCard(tester, 'fa');

    // R-107 supersedes the old R-055 card-face expectation here:
    // the SMS sender ('TejaratBank') no longer appears on the card
    // face at all, in either locale — it lives only on the
    // Detected senders screen. The R-055 rule (identifiers stay
    // Latin) still holds where identifiers do appear: the IBAN
    // keeps its Latin IR prefix behind the gear, covered by the
    // first test in this file.
    expect(find.text('TejaratBank'), findsNothing);
  });

  testWidgets('copy copies the original Latin value in Persian mode',
      (WidgetTester tester) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });

    await pumpCard(tester, 'fa');

    // The card number row's copy button (the face's single copy
    // icon; the balance has no copy icon since R-085); the copy is
    // the Latin value even while the display is masked Persian.
    expect(find.text('•••• •••• •••• ۶۶۵۵'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.copy_outlined).at(0));
    await tester.pumpAndSettle();

    expect(copied, '6037 9999 8877 6655');
    // R-142: the copy confirms with a check on the button itself, no
    // snackbar.
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // Let the clipboard auto-clear timer (S-S3) fire so the test
    // ends with no pending timer.
    await tester.pump(const Duration(seconds: 61));
  });
}
