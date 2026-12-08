import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/daftarche/secret_vault.dart';
import 'package:material_ui/material_ui.dart';

import 'notebook_fakes.dart';

/// Bank card content and actions (R-063, supersedes R-028/R-027 for
/// the card only; D-143 supersedes the R-063 no-masking rule and the
/// R-085 account-number line): the face shows the bank name, balance
/// and the MASKED card number (tap-to-reveal, 5 s auto-hide); the
/// account number, CVV2, expiry and IBAN live on the flip back and
/// in the details view behind the gear, each with a copy button; the
/// card number still copies as Latin digits from the face; the edit
/// ability stays (the five values editable, never the bank name);
/// CVV2 lives in secure storage, never in the plain JSON store.
void main() {
  group('CvvStore', () {
    test('round-trips a CVV2 through the vault', () async {
      final vault = InMemorySecretVault();
      final store = CvvStore(vault: vault);
      await store.write('acc-1', '123');
      expect(await store.read('acc-1'), '123');
      expect(vault.values['locket_cvv_acc-1'], '123');
      await store.delete('acc-1');
      expect(await store.read('acc-1'), isNull);
    });

    test('rejects CVV2s that are not 3 or 4 digits', () async {
      final store = CvvStore(vault: InMemorySecretVault());
      expect(() => store.write('acc-1', '12'), throwsArgumentError);
      expect(() => store.write('acc-1', '12345'), throwsArgumentError);
      expect(() => store.write('acc-1', '12a'), throwsArgumentError);
    });

    test('writing an empty value deletes the stored CVV2', () async {
      final vault = InMemorySecretVault();
      final store = CvvStore(vault: vault);
      await store.write('acc-1', '123');
      await store.write('acc-1', '');
      expect(await store.read('acc-1'), isNull);
    });

    test('a failing vault write throws SecretStorageException', () async {
      final vault = InMemorySecretVault()..failWrites = true;
      final store = CvvStore(vault: vault);
      expect(
        () => store.write('acc-1', '123'),
        throwsA(isA<SecretStorageException>()),
      );
    });
  });

  group('isValidExpiry', () {
    test('accepts MM/YY with a month from 01 to 12', () {
      expect(isValidExpiry('01/28'), isTrue);
      expect(isValidExpiry('09/28'), isTrue);
      expect(isValidExpiry('12/99'), isTrue);
      expect(isValidExpiry('۱۲/۲۸'), isTrue);
    });

    test('rejects bad months and bad shapes', () {
      expect(isValidExpiry('00/28'), isFalse);
      expect(isValidExpiry('13/28'), isFalse);
      expect(isValidExpiry('9/28'), isFalse);
      expect(isValidExpiry('09-28'), isFalse);
      expect(isValidExpiry('0928'), isFalse);
      expect(isValidExpiry(''), isFalse);
    });
  });

  test('BankAccount JSON never carries a CVV2', () {
    final account = BankAccount(
      id: 'acc-1',
      bankName: 'Tejarat',
      cardNumber: '6037999988776655',
      accountNumber: '0123456789012',
      iban: 'IR120180000000001234567890',
      balanceToman: 1234567,
      expiry: '09/28',
      sender: 'TejaratBank',
    );
    expect(account.toJson().containsKey('cvv2'), isFalse);
    expect(account.toJson()['expiry'], '09/28');
    expect(BankAccount.fromJson(account.toJson()).expiry, '09/28');
  });

  BankAccount account() {
    return BankAccount(
      id: 'acc-1',
      bankName: 'Tejarat',
      cardNumber: '6037999988776655',
      accountNumber: '0123456789012',
      iban: 'IR120180000000001234567890',
      balanceToman: 1234567,
      expiry: '09/28',
      sender: 'TejaratBank',
    );
  }

  Finder textFieldByLabel(String label) {
    return find.byWidgetPredicate(
      (widget) =>
          widget is TextField && widget.decoration?.labelText == label,
    );
  }

  Future<void> pumpCard(
    WidgetTester tester,
    String locale, {
    required CvvStore cvvStore,
    ValueChanged<BankAccount>? onChanged,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: account(),
              locale: locale,
              cvvStore: cvvStore,
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String? copied;
  void installClipboardMock() {
    copied = null;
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
  }

  void uninstallClipboardMock() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  }

  testWidgets('fa mode masks the number, then reveals it in Persian digits',
      (WidgetTester tester) async {
    final vault = InMemorySecretVault();
    await vault.write('locket_cvv_acc-1', '123');
    await pumpCard(tester, 'fa', cvvStore: CvvStore(vault: vault));

    // D-143 (supersedes the R-063 full-number face and R-085's
    // account-number line): the face shows the bank name, balance
    // and the MASKED card number; the account number moved to the
    // flip back. CVV2, expiry and IBAN are not on the face.
    expect(find.text('بانک تجارت'), findsOneWidget);
    expect(find.text('۱٬۲۳۴٬۵۶۷ تومان'), findsOneWidget);
    expect(find.text('•••• •••• •••• ۶۶۵۵'), findsOneWidget);
    expect(find.text('۶۰۳۷ ۹۹۹۹ ۸۸۷۷ ۶۶۵۵'), findsNothing);
    expect(find.text('۰۱۲۳ ۴۵۶۷ ۸۹۰۱ ۲'), findsNothing);
    expect(find.text('۱۲۳'), findsNothing);
    expect(find.text('۰۹/۲۸'), findsNothing);
    expect(find.textContaining('IR'), findsNothing);
    // One visibility icon on the face: the number reveal eye
    // (D-143). The balance eye is gone (R-142 R-D14).
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);

    // Tap to reveal, then it hides itself after 5 seconds.
    await tester.tap(find.text('•••• •••• •••• ۶۶۵۵'));
    await tester.pumpAndSettle();
    expect(find.text('۶۰۳۷ ۹۹۹۹ ۸۸۷۷ ۶۶۵۵'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('•••• •••• •••• ۶۶۵۵'), findsOneWidget);
    expect(find.text('۶۰۳۷ ۹۹۹۹ ۸۸۷۷ ۶۶۵۵'), findsNothing);

    // Behind the gear, the hidden values appear in full.
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('۱۲۳'), findsOneWidget);
    expect(find.text('۰۹/۲۸'), findsOneWidget);
    expect(find.text('IR ۱۲۰۱ ۸۰۰۰ ۰۰۰۰ ۰۰۱۲ ۳۴۵۶ ۷۸۹۰'), findsOneWidget);
  });

  testWidgets('copy buttons copy the Latin original in fa mode',
      (WidgetTester tester) async {
    final vault = InMemorySecretVault();
    await vault.write('locket_cvv_acc-1', '123');
    installClipboardMock();
    addTearDown(uninstallClipboardMock);
    await pumpCard(tester, 'fa', cvvStore: CvvStore(vault: vault));

    // The face has one copy button (the card number): it copies the
    // Latin value even while the number is masked.
    await tester.tap(find.byIcon(Icons.copy_outlined).at(0));
    await tester.pumpAndSettle();
    expect(copied, '6037 9999 8877 6655');

    // Flip to the back: only the back face exists now, so the copy
    // icons are CVV2(0), expiry(1), IBAN(2), account(3) — but a
    // copied row flips to a check (R-142), so after the CVV2 tap the
    // IBAN button re-indexes from at(2) to at(1).
    await tester.tap(find.text('بانک تجارت'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.copy_outlined).at(0));
    await tester.pumpAndSettle();
    expect(copied, '123');
    await tester.tap(find.byIcon(Icons.copy_outlined).at(1));
    await tester.pumpAndSettle();
    expect(copied, 'IR 1201 8000 0000 0012 3456 7890');
    // R-142: the copy confirms with a check on the button itself, no
    // snackbar (the check moves to the latest copied row).
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // Let the clipboard auto-clear timer (S-S3) fire.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('tapping the balance copies nothing (R-085)',
      (WidgetTester tester) async {
    installClipboardMock();
    addTearDown(uninstallClipboardMock);
    await pumpCard(
      tester,
      'fa',
      cvvStore: CvvStore(vault: InMemorySecretVault()),
    );

    // The balance has no copy icon and no tap action: it is display
    // only, so tapping it leaves the clipboard untouched.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is IconButton && widget.tooltip == 'کپی مقدار',
      ),
      findsNothing,
    );
    await tester.tap(find.text('۱٬۲۳۴٬۵۶۷ تومان'));
    await tester.pumpAndSettle();
    expect(copied, isNull);
    // Let the clipboard auto-clear timer (S-S3) fire.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets(
      'details view: bank name is shown but not editable, CVV2 goes to '
      'the vault and expiry is saved', (WidgetTester tester) async {
    final vault = InMemorySecretVault();
    await vault.write('locket_cvv_acc-1', '123');
    BankAccount? updated;
    await pumpCard(
      tester,
      'en',
      cvvStore: CvvStore(vault: vault),
      onChanged: (value) => updated = value,
    );

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    // The bank name field exists, shows the name, and is disabled.
    final bankField = tester.widget<TextField>(textFieldByLabel('Bank name'));
    expect(bankField.enabled, isFalse);
    expect(bankField.controller?.text, 'Tejarat');

    // The CVV2 field is pre-filled from the vault.
    expect(
      tester.widget<TextField>(textFieldByLabel('CVV2')).controller?.text,
      '123',
    );

    // Change CVV2 and expiry, then save.
    await tester.enterText(textFieldByLabel('CVV2'), '456');
    await tester.enterText(textFieldByLabel('Expiry date'), '1029');
    await tester.pumpAndSettle();
    // The expiry field auto-formats typed digits to MM/YY.
    expect(
      tester
          .widget<TextField>(textFieldByLabel('Expiry date'))
          .controller
          ?.text,
      '10/29',
    );
    // The details sheet is taller than the old edit sheet (read-only
    // rows on top of the fields), so the action row can sit below
    // the fold on the 800x600 test surface: scroll it into view
    // before tapping Save, the way a user would scroll the sheet.
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(updated, isNotNull);
    expect(updated!.bankName, 'Tejarat');
    expect(updated!.expiry, '10/29');
    expect(updated!.cardNumber, '6037999988776655');
    expect(await vault.read('locket_cvv_acc-1'), '456');
    expect(updated!.toJson().containsKey('cvv2'), isFalse);
    // The details view now shows the new CVV2 (it is not on the
    // card face since R-085). The CVV2 edit field holds the same
    // value, so match the read-only row's Text widget only.
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Text && widget.data == '456',
      ),
      findsOneWidget,
    );
  });

  testWidgets('details view rejects a 2-digit CVV2 and stays open',
      (WidgetTester tester) async {
    var changed = false;
    await pumpCard(
      tester,
      'en',
      cvvStore: CvvStore(vault: InMemorySecretVault()),
      onChanged: (_) => changed = true,
    );

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(textFieldByLabel('CVV2'), '12');
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('CVV2 must be 3 or 4 digits.'), findsOneWidget);
    expect(find.text('Account details'), findsOneWidget);
    expect(changed, isFalse);
  });

  testWidgets('details view rejects an invalid expiry and stays open',
      (WidgetTester tester) async {
    var changed = false;
    await pumpCard(
      tester,
      'en',
      cvvStore: CvvStore(vault: InMemorySecretVault()),
      onChanged: (_) => changed = true,
    );

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(textFieldByLabel('Expiry date'), '1328');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('Expiry must be MM/YY with a valid month.'),
      findsOneWidget,
    );
    expect(find.text('Account details'), findsOneWidget);
    expect(changed, isFalse);
  });

  testWidgets('a failing vault write keeps the dialog open',
      (WidgetTester tester) async {
    final vault = InMemorySecretVault()..failWrites = true;
    var changed = false;
    await pumpCard(
      tester,
      'en',
      cvvStore: CvvStore(vault: vault),
      onChanged: (_) => changed = true,
    );

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.enterText(textFieldByLabel('CVV2'), '789');
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Account details'), findsOneWidget);
    expect(changed, isFalse);
    expect(vault.values.containsKey('locket_cvv_acc-1'), isFalse);
  });
}
