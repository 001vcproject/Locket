import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Verifies the navigation order with the Authenticator section
/// (R-059): Dashboard / Accounting / Notebook / Authenticator / More
/// in both the bottom navigation bar and the navigation rail.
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

  const expectedOrder = [
    'Dashboard',
    'Accounting',
    'Notebook',
    'Authenticator',
    'More',
  ];

  testWidgets('bottom bar order is Dashboard, Accounting, Notebook, '
      'Authenticator, More', (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final labels = bar.destinations.map((d) => (d as NavigationDestination).label).toList();
    expect(labels, expectedOrder);
    expect(labels.indexOf('Authenticator'), 3);
    expect(labels.indexOf('More'), 4);
  });

  testWidgets('navigation rail order is the same on wide screens',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(1280, 800));

    final rail =
        tester.widget<NavigationRail>(find.byType(NavigationRail));
    final labels = rail.destinations
        .map((d) => (d.label as Text).data!)
        .toList();
    expect(labels, expectedOrder);
  });

  testWidgets('tapping Authenticator opens its page',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await tester.tap(find.text('Authenticator'));
    // The Authenticator ticker runs while its tab is active, so the
    // page is driven with explicit pumps instead of pumpAndSettle.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('No authenticator accounts yet.'), findsOneWidget);
    expect(find.text('One-time codes for your accounts'), findsOneWidget);
  });

  testWidgets('Persian navigation shows احراز هویت fourth',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('FA'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final bar = tester.widget<NavigationBar>(find.byType(NavigationBar));
    final labels = bar.destinations.map((d) => (d as NavigationDestination).label).toList();
    expect(labels, [
      'داشبورد',
      'حسابداری',
      'دفترچه',
      'احراز هویت',
      'بیشتر',
    ]);

    await tester.tap(find.text('احراز هویت'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(
      find.text('هنوز حسابی برای احراز هویت ثبت نشده است.'),
      findsOneWidget,
    );
  });
}
