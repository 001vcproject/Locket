import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Verifies the More section (R-056): a fourth main destination that
/// holds Settings, and that the top app bar no longer carries the
/// language, sync, and lock buttons — they moved into More/Settings.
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

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
  }

  testWidgets('More is a fourth destination in the bottom navigation',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('More'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('the app bar carries no settings buttons',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    // No language toggle, sync, or lock button at the top anymore.
    expect(
      find.descendant(
        of: find.byType(AppBar),
        matching: find.byType(IconButton),
      ),
      findsNothing,
    );
    expect(find.text('FA'), findsNothing);
    expect(find.text('Locket'), findsOneWidget);
  });

  testWidgets('More shows a Settings entry that opens the settings area',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Settings and app options'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Lock Settings'), findsOneWidget);
    expect(find.text('Synchronization'), findsOneWidget);
  });

  testWidgets('language toggle in Settings switches to Persian',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await openSettings(tester);

    await tester.tap(find.text('FA'));
    await tester.pumpAndSettle();
    // Back to the shell: the route underneath is offstage while
    // Settings is on top, so assertions on shell labels run here.
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // The whole UI is Persian now, including the More destination.
    expect(find.text('بیشتر'), findsWidgets);
    expect(find.text('Dashboard'), findsNothing);

    await tester.tap(find.text('تنظیمات'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.text('More'), findsWidgets);
    expect(find.text('بیشتر'), findsNothing);
  });

  testWidgets('lock settings row opens the PIN settings screen',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await openSettings(tester);
    await tester.tap(find.text('Lock Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Set PIN'), findsOneWidget);
  });

  testWidgets('sync row opens the sync page',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await openSettings(tester);
    await tester.tap(find.text('Synchronization'));
    await tester.pumpAndSettle();

    expect(
      find.text('Synchronization is not configured in this build.'),
      findsOneWidget,
    );
  });

  testWidgets('expanded layout shows More in the rail',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(1280, 800));

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('More'),
      ),
      findsOneWidget,
    );

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationRail),
        matching: find.text('More'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsOneWidget);
  });
}
