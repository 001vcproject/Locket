import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme/app_theme.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:material_ui/material_ui.dart';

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
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: _account(),
              locale: 'en',
              onChanged: (_) {},
              onViewHistory: onHistory,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows bank name, masked numbers and balance',
      (WidgetTester tester) async {
    await pumpCard(tester);

    expect(find.text('Mellat'), findsWidgets);
    // Card number masked, only the last 4 digits visible.
    expect(find.text('•••• •••• •••• 6789'), findsOneWidget);
    expect(find.text('6037 9911 2345 6789'), findsNothing);
    // IBAN masked but keeps the IR prefix.
    expect(
      find.text('IR •••• •••• •••• •••• •••• 1234'),
      findsOneWidget,
    );
    expect(find.text('1,200,000 Toman'), findsOneWidget);
  });

  testWidgets('eye icon reveals the full numbers',
      (WidgetTester tester) async {
    await pumpCard(tester);

    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();

    expect(find.text('6037 9911 2345 6789'), findsOneWidget);
    expect(find.text('IR 1234 5678 9012 3456 7890 1234'), findsOneWidget);
    expect(find.text('•••• •••• •••• 6789'), findsNothing);
  });

  testWidgets('gear icon opens the edit dialog, history button works',
      (WidgetTester tester) async {
    var historyOpened = false;
    await pumpCard(tester, onHistory: () => historyOpened = true);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Edit'), findsNothing);

    await tester.tap(find.text('View history'));
    expect(historyOpened, isTrue);
  });

  testWidgets('missing values show a dotted not-registered placeholder',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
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
