import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/spending_report_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notebook_fakes.dart';
import 'vault_mock.dart';

/// Bank Accounts redesign (R-149, Blu model adapted to Locket):
/// the bank cards stay first (the swipe pager), then a unified
/// transaction list for all accounts in the Blu row shape (icon,
/// title, date, signed amount). Each row names its bank and
/// account; a recorded reason shows small under the title, and a
/// transaction with no reason shows a 'waiting for reason' line in
/// the row detail — tapping the row opens the reason sheet. The
/// Monthly Report button moved here from the Accounting tab, and
/// the View history / Record transaction buttons are gone.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeVault.clear();
    installPersistingVaultMock();
  });

  /// The page's outer scrollable: the only Scrollable that is an
  /// ancestor of the card pager. The default find.byType(Scrollable)
  /// also matches the pager's own Scrollable, and a ListView is not
  /// itself a Scrollable, so scrollUntilVisible needs this target.
  Finder pageScroll() => find.ancestor(
        of: find.byType(PageView),
        matching: find.byType(Scrollable),
      );

  Future<void> pumpPage(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'bank_accounts':
          '[{"id":"acc-blu-1","bankName":"Blu","cardNumber":"6104331234567890","accountNumber":"","iban":"","balanceToman":2558093},'
          '{"id":"acc-mellat-1","bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"","balanceToman":1200000}]',
      'ledger_documents':
          '[{"id":"doc-tx-blu","accountId":"acc-blu-1","kind":"transaction","amountToman":-538290,"description":"Internet purchase","createdAtMillis":1700000000000,"smsDateMillis":1700000000000,"reason":"","source":"sms"},'
          '{"id":"doc-tx-mellat","accountId":"acc-mellat-1","kind":"transaction","amountToman":3000000,"description":"Gift from friends","createdAtMillis":1699900000000,"smsDateMillis":1699900000000,"reason":"Birthday gift","source":"sms"},'
          '{"id":"doc-adj-blu","accountId":"acc-blu-1","kind":"adjustment","amountToman":1000,"description":"Balance adjustment","createdAtMillis":1700000100000,"reason":"","source":"sms"},'
          '{"id":"doc-open-mellat","accountId":"acc-mellat-1","kind":"opening","amountToman":1200000,"description":"Opening balance","createdAtMillis":1699800000000,"reason":"","source":"sms"}]',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: BankAccountsPage(
            locale: 'en',
            cvvStore: CvvStore(vault: InMemorySecretVault()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets(
      'transactions section lists all accounts newest first, with bank, '
      'account, reason and signed amount on each row', (tester) async {
    await pumpPage(tester);

    // The section header is there; the old one-line
    // last-transaction card is gone.
    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Last transaction'), findsNothing);

    // The Monthly Report button moved here; the View history and
    // Record transaction buttons are gone.
    expect(find.text('Monthly report'), findsOneWidget);
    expect(find.text('View history'), findsNothing);
    expect(find.text('Add transaction'), findsNothing);

    // The list is lazy (ListView.builder): scroll each row into
    // view before asserting on it.
    await tester.scrollUntilVisible(
      find.text('Internet purchase'),
      300,
      scrollable: pageScroll(),
    );
    await tester.scrollUntilVisible(
      find.text('Gift from friends'),
      300,
      scrollable: pageScroll(),
    );
    await tester.pumpAndSettle();

    // Both transactions appear; adjustment and opening do not.
    expect(find.text('Internet purchase'), findsOneWidget);
    expect(find.text('Gift from friends'), findsOneWidget);
    expect(find.text('Balance adjustment'), findsNothing);
    expect(find.text('Opening balance'), findsNothing);

    // Newest first: the Blu transaction sits above the Mellat one.
    final bluTop = tester.getTopLeft(find.text('Internet purchase')).dy;
    final mellatTop = tester.getTopLeft(find.text('Gift from friends')).dy;
    expect(bluTop, lessThan(mellatTop));

    // Bank + account on each row (last four digits).
    expect(find.textContaining('Blu • •••• 7890'), findsOneWidget);
    expect(find.textContaining('Mellat • •••• 6789'), findsOneWidget);

    // Reason shown small under the title; the no-reason row waits.
    expect(find.textContaining('Reason: Birthday gift'), findsOneWidget);
    expect(find.textContaining('Waiting for a reason'), findsOneWidget);

    // Signed amounts with the unit, never colour alone.
    expect(find.text('−538,290 Toman'), findsOneWidget);
    expect(find.text('+3,000,000 Toman'), findsOneWidget);
  });

  testWidgets(
      'tapping the waiting row opens the reason sheet; saving a reason '
      'replaces the waiting line with the reason', (tester) async {
    await pumpPage(tester);

    await tester.scrollUntilVisible(
      find.textContaining('Waiting for a reason'),
      300,
      scrollable: pageScroll(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Waiting for a reason'));
    await tester.pumpAndSettle();
    expect(find.text('Transaction reason'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'Groceries');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Reason: Groceries'), findsOneWidget);
    expect(find.textContaining('Waiting for a reason'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Monthly report button opens the spending report page',
      (tester) async {
    await pumpPage(tester);

    await tester.scrollUntilVisible(
      find.text('Monthly report'),
      300,
      scrollable: pageScroll(),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Monthly report'));
    await tester.pumpAndSettle();

    expect(find.byType(SpendingReportPage), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty transaction list shows the no-history state',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'bank_accounts':
          '[{"id":"acc-blu-1","bankName":"Blu","cardNumber":"6104331234567890","accountNumber":"","iban":"","balanceToman":2558093}]',
      'ledger_documents': '[]',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: BankAccountsPage(
            locale: 'en',
            cvvStore: CvvStore(vault: InMemorySecretVault()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Transactions'), findsOneWidget);
    expect(find.text('Monthly report'), findsOneWidget);
    expect(find.text('No history yet.'), findsOneWidget);
    expect(find.textContaining('Waiting for a reason'), findsNothing);
  });
}
