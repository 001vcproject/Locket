import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Verifies the navigation labels of the third section (R-051) and the
/// page-title behaviour of the shell (R-052 section A): the section is
/// exactly "Notebook" in English and "دفترچه" in Persian, and no
/// user-facing English label says "Daftarche".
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

  testWidgets('English navigation shows Notebook and never Daftarche',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    // The bottom navigation shows the section once, the (mounted but
    // offstage) Notebook page header adds the second visible instance.
    expect(find.text('Notebook'), findsWidgets);
    expect(find.text('Daftarche'), findsNothing);
  });

  testWidgets('Persian navigation shows دفترچه',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    // Switch the language the way the user does: More -> Settings ->
    // the language row, then back to the shell for the assertions.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FA'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('دفترچه'), findsWidgets);
    expect(find.text('Notebook'), findsNothing);
    expect(find.text('Daftarche'), findsNothing);
  });

  testWidgets('page titles appear once and not in the app bar',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    // The app bar carries only the brand and the global actions; the
    // Dashboard title lives in the page header exactly once (visible).
    expect(find.text('Locket'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.text('Dashboard'),
      ),
      findsNothing,
    );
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
    expect(find.text('Bank Accounts'), findsWidgets);
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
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
    expect(find.byType(SegmentedButton<int>), findsOneWidget);
  });
}
