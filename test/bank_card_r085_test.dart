import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:material_ui/material_ui.dart';

import 'notebook_fakes.dart';

/// Bank card redesign (R-111, D-143): a 1.586:1 card with a per-bank
/// gradient; the face shows the bank name, the MASKED card number
/// (tap-to-reveal, 5 s auto-hide), the balance (display only, not
/// copyable) with the last-update date/time and the balance
/// sparkline, plus the gear. The refresh pill is gone from the face
/// (R-124 Phase 2 decision): the page keeps the one refresh per
/// screen. CVV2, expiry, IBAN and the account number live on the
/// flip back and in the details view behind the gear, each with a
/// copy button. The balance eye is gone (R-142 R-D14) — the Dashboard
/// hero is the only balance toggle; the number keeps its own reveal
/// eye (D-143). No account-type line: no account-type
/// field exists (D-084). All values below are synthetic.
void main() {
  BankAccount account({
    int? lastSmsDateMillis,
    int updatedAtMillis = 0,
  }) {
    return BankAccount(
      id: 'acc-1',
      bankName: 'Tejarat',
      cardNumber: '6037999988776655',
      accountNumber: '0123456789012',
      iban: 'IR120180000000001234567890',
      balanceToman: 1234567,
      expiry: '09/28',
      sender: 'TejaratBank',
      lastSmsDateMillis: lastSmsDateMillis,
      updatedAtMillis: updatedAtMillis,
    );
  }

  Future<void> pumpCard(
    WidgetTester tester,
    String locale, {
    BankAccount? accountOverride,
    CvvStore? cvvStore,
    ValueChanged<BankAccount>? onChanged,
    // False skips pumpAndSettle: a spinning loading indicator never
    // settles, so the loading-state test pumps manually instead.
    bool settle = true,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: accountOverride ?? account(),
              locale: locale,
              cvvStore: cvvStore ?? CvvStore(vault: InMemorySecretVault()),
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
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

  testWidgets('face shows only the listed fields', (tester) async {
    final vault = InMemorySecretVault();
    await vault.write('locket_cvv_acc-1', '123');
    await pumpCard(
      tester,
      'en',
      accountOverride: account(lastSmsDateMillis: 1796227200000),
      cvvStore: CvvStore(vault: vault),
    );

    expect(find.text('Tejarat'), findsWidgets);
    // The number is masked by default (D-143) and the account number
    // is on the back, not the face.
    expect(find.text('•••• •••• •••• 6655'), findsOneWidget);
    expect(find.text('6037 9999 8877 6655'), findsNothing);
    expect(find.text('0123 4567 8901 2'), findsNothing);
    expect(find.text('1,234,567 Toman'), findsOneWidget);
    // Last-update time from the last applied SMS.
    expect(
      find.text(formatDateTimeMillis(1796227200000, 'en')),
      findsOneWidget,
    );
    expect(find.text('Refresh'), findsNothing);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    // Hidden values are nowhere on the face.
    expect(find.text('123'), findsNothing);
    expect(find.text('09/28'), findsNothing);
    expect(find.textContaining('IR'), findsNothing);
    // One visibility icon on the face: the number reveal eye
    // (D-143). The balance eye is gone (R-142 R-D14).
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
  });

  testWidgets('balance is not copyable: no copy icon, tap copies nothing',
      (tester) async {
    installClipboardMock();
    addTearDown(uninstallClipboardMock);
    await pumpCard(tester, 'en');

    // Only the card number has a copy button on the face now (the
    // account number copies from the back).
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(1));
    await tester.tap(find.text('1,234,567 Toman'));
    await tester.pumpAndSettle();
    expect(copied, isNull);
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('numbers copy as Latin: the card from the face, the account '
      'number from the back (fa)', (tester) async {
    installClipboardMock();
    addTearDown(uninstallClipboardMock);
    await pumpCard(tester, 'fa');

    // The face's copy button copies the Latin number even masked.
    await tester.tap(find.byIcon(Icons.copy_outlined).at(0));
    await tester.pumpAndSettle();
    expect(copied, '6037 9999 8877 6655');

    // Flip: the account number copies from its back row. The vault
    // is empty here, so the back copy icons are expiry(0), IBAN(1),
    // account(2).
    await tester.tap(find.text('بانک تجارت'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.copy_outlined).at(2));
    await tester.pumpAndSettle();
    expect(copied, '0123 4567 8901 2');
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('hidden fields appear in the details view with copy buttons',
      (tester) async {
    final vault = InMemorySecretVault();
    await vault.write('locket_cvv_acc-1', '123');
    installClipboardMock();
    addTearDown(uninstallClipboardMock);
    await pumpCard(
      tester,
      'fa',
      cvvStore: CvvStore(vault: vault),
    );

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('جزئیات حساب'), findsOneWidget);
    expect(find.text('۱۲۳'), findsOneWidget);
    expect(find.text('۰۹/۲۸'), findsOneWidget);
    expect(find.text('IR ۱۲۰۱ ۸۰۰۰ ۰۰۰۰ ۰۰۱۲ ۳۴۵۶ ۷۸۹۰'), findsOneWidget);

    // The details rows add three copy buttons to the face's one.
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(4));
    await tester.tap(find.byIcon(Icons.copy_outlined).at(1));
    await tester.pumpAndSettle();
    expect(copied, '123');
    // R-142: the tapped row's button flips to a check (no snackbar),
    // so the remaining copy buttons re-index: the IBAN button is now
    // at(2), and exactly one check shows — the latest copied row.
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(3));
    expect(find.byType(SnackBar), findsNothing);
    await tester.tap(find.byIcon(Icons.copy_outlined).at(2));
    await tester.pumpAndSettle();
    expect(copied, 'IR 1201 8000 0000 0012 3456 7890');
    expect(find.byIcon(Icons.check), findsOneWidget);
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('missing hidden values show the placeholder in details',
      (tester) async {
    await pumpCard(
      tester,
      'en',
      accountOverride: account().copyWith(iban: '', expiry: ''),
    );

    // The face shows no placeholder for the hidden values (they are
    // not on the face at all any more).
    expect(find.textContaining('Not registered'), findsNothing);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    // CVV2, expiry and IBAN are all missing here.
    expect(find.textContaining('Not registered'), findsNWidgets(3));
    // A missing value has no copy button: only the face's one.
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(1));
  });

  testWidgets('no refresh control on the face (R-124 Phase 2, D-146)',
      (tester) async {
    await pumpCard(tester, 'en');

    // The refresh pill is gone from the card face: the page keeps
    // the one refresh per screen (pull-to-refresh plus its own
    // button), so the card has no second refresh anywhere.
    expect(find.text('Refresh'), findsNothing);
    expect(find.byIcon(Icons.refresh), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('no last-update time is shown when neither date exists',
      (tester) async {
    await pumpCard(tester, 'en');

    // The account has no last-SMS date and updatedAtMillis is 0, so
    // the face shows the balance but no date/time text at all.
    expect(find.text('1,234,567 Toman'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            RegExp(r'^\d{4}/\d{2}/\d{2} \d{2}:\d{2}$')
                .hasMatch(widget.data ?? ''),
      ),
      findsNothing,
    );
  });

  testWidgets('last-update falls back to updatedAtMillis without an SMS',
      (tester) async {
    await pumpCard(
      tester,
      'en',
      accountOverride: account(updatedAtMillis: 1796227200000),
    );

    expect(
      find.text(formatDateTimeMillis(1796227200000, 'en')),
      findsOneWidget,
    );
  });
}
