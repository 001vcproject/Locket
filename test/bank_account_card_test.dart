import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:material_ui/material_ui.dart';

import 'notebook_fakes.dart';

BankAccount _account() {
  return BankAccount(
    bankName: 'Mellat',
    cardNumber: '6037991123456789',
    accountNumber: '1234567890',
    iban: 'IR123456789012345678901234',
    balanceToman: 1200000,
    sender: 'Mellat',
  );
}

void main() {
  Future<void> pumpCard(WidgetTester tester, {VoidCallback? onHistory}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: _account(),
              locale: 'en',
              // In-memory vault: the real secure-storage channel never
              // answers in widget tests, so the card's CVV2 load would
              // spin its loading indicator forever.
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              onChanged: (_) {},
              onViewHistory: onHistory,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows bank name, full numbers and balance',
      (WidgetTester tester) async {
    await pumpCard(tester);

    expect(find.text('Mellat'), findsWidgets);
    // R-085 (supersedes R-063 on this point): the face shows only
    // the bank name, card number, account number and balance. CVV2,
    // expiry and IBAN live only in the details view behind the gear,
    // so the face shows none of them. The one eye on the face
    // belongs to the balance (R-122), not to any number.
    expect(find.text('6037 9911 2345 6789'), findsOneWidget);
    expect(find.text('1234 5678 90'), findsOneWidget);
    expect(find.text('1,200,000 Toman'), findsOneWidget);
    expect(find.textContaining('IR'), findsNothing);
    expect(find.textContaining('••'), findsNothing);
    // R-122: the balance has an eye (balances start shown); the
    // card number itself is never masked (R-063) — masking with
    // tap-to-reveal is the Phase 2 card redesign (D-143).
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    expect(find.byIcon(Icons.visibility_off_outlined), findsNothing);
    // The refresh pill and the last-update time are on the face.
    expect(find.text('Refresh'), findsOneWidget);
  });

  testWidgets('the card number never masks: it stays fully visible',
      (WidgetTester tester) async {
    await pumpCard(tester);

    expect(find.text('6037 9911 2345 6789'), findsOneWidget);
    expect(find.textContaining('••'), findsNothing);
    // The eye belongs to the balance (R-122), not the number.
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
  });

  testWidgets('gear icon opens the details view, history button works',
      (WidgetTester tester) async {
    var historyOpened = false;
    await pumpCard(tester, onHistory: () => historyOpened = true);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Account details'), findsOneWidget);
    // The hidden values live here, each with a copy button.
    expect(find.text('IR 1234 5678 9012 3456 7890 1234'), findsOneWidget);
    // The details sheet is taller than the old edit sheet, so the
    // action row can sit below the fold on the 800x600 test surface:
    // scroll it into view before tapping Cancel.
    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Account details'), findsNothing);

    await tester.tap(find.text('View history'));
    expect(historyOpened, isTrue);
  });

  testWidgets('missing values show a dotted not-registered placeholder',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: BankAccount(
                bankName: 'Mellat',
                cardNumber: '',
                accountNumber: '',
                iban: '',
                balanceToman: 0,
              ),
              locale: 'en',
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('Not registered'), findsWidgets);
  });
}
