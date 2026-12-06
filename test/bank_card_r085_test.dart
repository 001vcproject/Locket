import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:material_ui/material_ui.dart';

import 'notebook_fakes.dart';

/// Bank card redesign (R-085, supersedes R-063 on the card face):
/// the face shows only the bank name, card number (large, grouped),
/// account number, balance (display only, not copyable) with the
/// last-update date/time, and an outlined refresh pill, plus the
/// gear. CVV2, expiry and IBAN live only in the details view behind
/// the gear, each with a copy button. The one eye on the face
/// belongs to the balance (R-122); no account-type line is shown:
/// no account-type field exists (D-084). All values below are
/// synthetic.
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
    VoidCallback? onRefresh,
    bool isRefreshing = false,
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
              onViewHistory: () {},
              onRefresh: onRefresh,
              isRefreshing: isRefreshing,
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
      onRefresh: () {},
    );

    expect(find.text('Tejarat'), findsWidgets);
    expect(find.text('6037 9999 8877 6655'), findsOneWidget);
    expect(find.text('0123 4567 8901 2'), findsOneWidget);
    expect(find.text('1,234,567 Toman'), findsOneWidget);
    // Last-update time from the last applied SMS.
    expect(
      find.text(formatDateTimeMillis(1796227200000, 'en')),
      findsOneWidget,
    );
    expect(find.text('Refresh'), findsOneWidget);
    expect(find.byIcon(Icons.settings_outlined), findsOneWidget);
    // Hidden values are nowhere on the face.
    expect(find.text('123'), findsNothing);
    expect(find.text('09/28'), findsNothing);
    expect(find.textContaining('IR'), findsNothing);
    // R-122: the balance eye is on the face (balances start shown).
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
  });

  testWidgets('balance is not copyable: no copy icon, tap copies nothing',
      (tester) async {
    installClipboardMock();
    addTearDown(uninstallClipboardMock);
    await pumpCard(tester, 'en', onRefresh: () {});

    // Only the card number and account number have copy buttons.
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(2));
    await tester.tap(find.text('1,234,567 Toman'));
    await tester.pumpAndSettle();
    expect(copied, isNull);
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('card and account numbers tap-to-copy as Latin in fa mode',
      (tester) async {
    installClipboardMock();
    addTearDown(uninstallClipboardMock);
    await pumpCard(tester, 'fa', onRefresh: () {});

    await tester.tap(find.text('۶۰۳۷ ۹۹۹۹ ۸۸۷۷ ۶۶۵۵'));
    await tester.pumpAndSettle();
    expect(copied, '6037 9999 8877 6655');

    await tester.tap(find.byIcon(Icons.copy_outlined).at(1));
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
      onRefresh: () {},
    );

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('جزئیات حساب'), findsOneWidget);
    expect(find.text('۱۲۳'), findsOneWidget);
    expect(find.text('۰۹/۲۸'), findsOneWidget);
    expect(find.text('IR ۱۲۰۱ ۸۰۰۰ ۰۰۰۰ ۰۰۱۲ ۳۴۵۶ ۷۸۹۰'), findsOneWidget);

    // The details rows add three copy buttons to the face's two.
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(5));
    await tester.tap(find.byIcon(Icons.copy_outlined).at(2));
    await tester.pumpAndSettle();
    expect(copied, '123');
    await tester.tap(find.byIcon(Icons.copy_outlined).at(4));
    await tester.pumpAndSettle();
    expect(copied, 'IR 1201 8000 0000 0012 3456 7890');
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('missing hidden values show the placeholder in details',
      (tester) async {
    await pumpCard(
      tester,
      'en',
      accountOverride: account().copyWith(iban: '', expiry: ''),
      onRefresh: () {},
    );

    // The face shows no placeholder for the hidden values.
    expect(find.textContaining('Not registered'), findsNothing);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    // CVV2, expiry and IBAN are all missing here.
    expect(find.textContaining('Not registered'), findsNWidgets(3));
    // A missing value has no copy button: only the two face icons.
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(2));
  });

  testWidgets('refresh pill triggers the re-scan and shows a loading state',
      (tester) async {
    var refreshed = 0;
    await pumpCard(tester, 'en', onRefresh: () => refreshed++);

    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    expect(refreshed, 1);

    // While a refresh runs, the pill shows a spinner and is disabled.
    // A spinning indicator never settles, so pump manually here.
    await pumpCard(
      tester,
      'en',
      onRefresh: () => refreshed++,
      isRefreshing: true,
      settle: false,
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.text('Refresh'));
    await tester.pump();
    expect(refreshed, 1);
  });

  testWidgets('no last-update time is shown when neither date exists',
      (tester) async {
    await pumpCard(tester, 'en', onRefresh: () {});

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
      onRefresh: () {},
    );

    expect(
      find.text(formatDateTimeMillis(1796227200000, 'en')),
      findsOneWidget,
    );
  });
}
