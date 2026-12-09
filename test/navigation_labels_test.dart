import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/widgets/page_header.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Verifies the navigation labels (R-051, R-121) and the page-title
/// behaviour of the shell (R-052 section A): the third section is
/// "Reminders" and the fourth is "Vault" in English ("یادآورها" /
/// "گاوصندوق" in Persian). Notebook lives inside the Vault tab, and
/// no user-facing English label says "Daftarche".
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // flutter_secure_storage has no test implementation; answer its
    // method channel so PinLock.hasPin() resolves to "no PIN set".
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  Future<void> pumpShell(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
  }

  testWidgets('English navigation shows Reminders and Vault, never Daftarche',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    // The bottom navigation shows the sections; Notebook lives
    // inside the Vault tab (segment + page header, mounted but
    // offstage until Vault is opened — finders skip offstage
    // widgets by default, so the lookup opts out).
    expect(find.text('Reminders'), findsWidgets);
    expect(find.text('Vault'), findsOneWidget);
    expect(find.text('Notebook', skipOffstage: false), findsWidgets);
    expect(find.text('Daftarche'), findsNothing);
  });

  testWidgets('Persian navigation shows یادآورها and گاوصندوق',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    // Switch the language the way the user does: More (which IS
    // Settings, U-S12) -> the language row (U-S21: the current
    // language by name, not the other one's code).
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();

    expect(find.text('یادآورها'), findsWidgets);
    expect(find.text('گاوصندوق'), findsOneWidget);
    // Notebook is دفترچه inside the Vault tab (offstage until
    // Vault is opened — see above).
    expect(find.text('دفترچه', skipOffstage: false), findsWidgets);
    expect(find.text('Notebook'), findsNothing);
    expect(find.text('Daftarche'), findsNothing);
  });

  testWidgets('page titles appear once and not in the app bar',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    // R-150: the app bar carries only the three global actions (search,
    // notifications, profile) — no brand, no page title. The Dashboard
    // title lives in the page header exactly once (visible).
    expect(find.text('Locket'), findsNothing);
    expect(
      find.descendant(
        of: find.byType(PageHeader),
        matching: find.text('Dashboard'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Dashboard'),
      ),
      findsNothing,
    );
    expect(find.byTooltip('Search'), findsOneWidget);
    expect(find.byTooltip('Notifications & background'), findsOneWidget);
    expect(find.byTooltip('Profile'), findsOneWidget);
  });

  testWidgets('compact layout navigates from the bottom bar',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Accounting'),
      ),
    );
    await tester.pumpAndSettle();

    // The Accounting page shows the segmented sub-section switcher.
    // The Vault tab's switcher is also mounted (offstage), so only
    // the visible one is counted.
    expect(find.text('Bank Accounts'), findsWidgets);
    expect(find.byType(SegmentedButton<int>).hitTestable(), findsOneWidget);
  });

  testWidgets('expanded layout navigates from the rail',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(1280, 800));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('Accounting'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bank Accounts'), findsWidgets);
    expect(find.byType(SegmentedButton<int>).hitTestable(), findsOneWidget);
  });
}
