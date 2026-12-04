import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_mock.dart';

/// R-096 (U-S01): an Other Assets row shows its amount with its
/// unit exactly once — the amount already carries the unit, so the
/// second bare unit label next to the copy button is gone.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // A persisting vault fake (see vault_mock.dart): on Windows the
    // store encrypts, and without a vault the key read stalls the
    // save under fake async, so the write never lands.
    fakeVault.clear();
    installPersistingVaultMock();
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: const Scaffold(body: OtherAssetsPage(locale: 'en')),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the amount carries its unit exactly once per row',
      (tester) async {
    await pumpPage(tester);

    await tester.tap(find.text('Add asset'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name'),
      'Wallet',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Amount (Toman)'),
      '50000',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Wallet'), findsOneWidget);
    // The row amount and the totals card both read "50,000 Toman";
    // no second bare "Toman" label sits next to the copy button.
    expect(find.text('50,000 Toman'), findsWidgets);
    expect(find.text('Toman'), findsNothing);
  });
}
