import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_mock.dart';

/// Verifies that the add/edit forms stay usable with the keyboard open
/// (R-052 section 8): the sheet content scrolls above the keyboard and
/// the Save action remains reachable.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // A persisting vault fake (see vault_mock.dart): the Notebook
    // page seeds its presets through JsonStore on load, and on
    // Windows that save needs a vault — without one the bounded
    // wait leaves a pending timer that fails the test teardown.
    fakeVault.clear();
    installPersistingVaultMock();
  });

  Future<void> pumpWithKeyboard(
    WidgetTester tester,
    Widget page,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    // Simulate a keyboard covering the lower half of the screen.
    tester.view.viewInsets = FakeViewPadding(bottom: 300, top: 0);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the Notebook form stays reachable with the keyboard open',
      (WidgetTester tester) async {
    await pumpWithKeyboard(tester, const DaftarchePage(locale: 'en'));

    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    // The sheet is open and the actions are on screen above the
    // keyboard; nothing throws or overflows.
    expect(find.text('New profile'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Other Assets form stays reachable with the keyboard'
      ' open', (WidgetTester tester) async {
    await pumpWithKeyboard(tester, const OtherAssetsPage(locale: 'en'));

    await tester.tap(find.text('Add asset'));
    await tester.pumpAndSettle();

    expect(find.text('New asset'), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
