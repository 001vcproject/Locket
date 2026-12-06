import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'notebook_fakes.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('empty state explains SMS detection and offers Check SMS',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BankAccountsPage(locale: 'en', cvvStore: CvvStore(vault: InMemorySecretVault())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No bank accounts yet.'), findsOneWidget);
    // On non-Android test platforms SMS is unavailable, so the note
    // says so instead of pointing at the SMS check.
    expect(
      find.text('SMS reading is available on Android only. '
          'It is not available on Windows.'),
      findsOneWidget,
    );
  });

  testWidgets('with accounts, the pager and refresh control appear',
      (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({
      'bank_accounts':
          '[{"id":"acc-mellat-1","bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"","balanceToman":1200000}]',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: BankAccountsPage(locale: 'en', cvvStore: CvvStore(vault: InMemorySecretVault())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Mellat'), findsOneWidget);
    expect(find.text('Check SMS'), findsOneWidget);
    // One refresh control per screen (R-124, D-146): the page-level
    // icon button; the card face has no refresh pill any more.
    expect(find.byIcon(Icons.refresh), findsOneWidget);
    expect(find.text('No bank accounts yet.'), findsNothing);
  });

  testWidgets('pager dots stay capped on a narrow phone with 12 accounts',
      (WidgetTester tester) async {
    // A 360px-wide phone: one dot per account plus the label used to
    // overflow once there were ~10+ accounts.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final accountsJson = List.generate(
      12,
      (i) =>
          '{"id":"acc-${i + 1}","bankName":"Bank ${i + 1}","cardNumber":"","accountNumber":"","iban":"","balanceToman":${1000 * (i + 1)}}',
    ).join(',');
    SharedPreferences.setMockInitialValues({
      'bank_accounts': '[$accountsJson]',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: BankAccountsPage(locale: 'en', cvvStore: CvvStore(vault: InMemorySecretVault())),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // U-S13: the pager is the card's full height now, so on this short
    // screen the dots sit just below the fold; the outer list scrolls
    // to them.
    await tester.drag(find.byType(ListView), const Offset(0, -120));
    await tester.pumpAndSettle();
    expect(find.text('1 / 12'), findsOneWidget);
    // Only a window of dots is shown, never one per account.
    expect(find.byType(AnimatedContainer).evaluate().length, lessThan(12));
    expect(tester.takeException(), isNull);
  });
}
