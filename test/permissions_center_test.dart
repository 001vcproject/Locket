// Permissions Center buttons (owner report 2026-12-07): every Fix /
// Open button did nothing on the owner's phone. Root cause: the Dart
// side used the channel name 'locket.android/permissions' (dots)
// while MainActivity registers 'locket/android/permissions'
// (slashes), so every call threw MissingPluginException and the
// silent catch swallowed it. These tests pin the slashed name and
// the per-row behaviour against a mocked native side.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/more/permissions_center_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  const channel = MethodChannel('locket/android/permissions');
  final fixTargets = <String>[];

  Future<void> installMock({
    bool notifications = true,
    bool exactAlarms = false,
    bool sms = false,
    bool batteryExempt = false,
    bool throwOnFix = false,
  }) async {
    fixTargets.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'status') {
        return <String, dynamic>{
          'notifications': notifications,
          'exactAlarms': exactAlarms,
          'sms': sms,
          'batteryExempt': batteryExempt,
        };
      }
      if (call.method == 'fix') {
        if (throwOnFix) {
          throw PlatformException(code: 'NO_HANDLER');
        }
        fixTargets.add((call.arguments as Map)['target'] as String);
        return true;
      }
      throw MissingPluginException();
    });
  }

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: PermissionsCenterPage(locale: 'en'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder fixButtonFor(String rowTitle) {
    return find.descendant(
      of: find.ancestor(
        of: find.text(rowTitle),
        matching: find.byType(LocketCard),
      ),
      matching: find.byType(LocketSecondaryButton),
    );
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('statuses come from the native channel', (tester) async {
    await installMock();
    await pumpPage(tester);

    // Notifications granted (from the channel), the rest denied.
    expect(find.text('Granted'), findsOneWidget);
    expect(find.text('Not granted'), findsNWidgets(2));
    expect(
      find.text('Denied - reminders use the background sweep'),
      findsOneWidget,
    );
    expect(find.text("Can't be checked"), findsOneWidget);
  });

  testWidgets('SMS Fix opens the SMS settings surface', (tester) async {
    await installMock();
    await pumpPage(tester);

    await tester.tap(fixButtonFor('SMS reading'));
    await tester.pumpAndSettle();

    expect(fixTargets, ['sms']);
  });

  testWidgets('exact-alarms Fix opens the exact-alarm screen',
      (tester) async {
    await installMock();
    await pumpPage(tester);

    await tester.tap(fixButtonFor('Exact alarms'));
    await tester.pumpAndSettle();

    expect(fixTargets, ['exactAlarms']);
  });

  testWidgets('granted notifications Open opens the app settings',
      (tester) async {
    await installMock();
    await pumpPage(tester);

    // The granted row offers Open, not Fix.
    expect(fixButtonFor('Notifications'), findsOneWidget);
    await tester.tap(fixButtonFor('Notifications'));
    await tester.pumpAndSettle();

    expect(fixTargets, ['notifications']);
  });

  testWidgets('a failed Fix shows a visible message instead of silence',
      (tester) async {
    await installMock(throwOnFix: true);
    await pumpPage(tester);

    await tester.tap(fixButtonFor('SMS reading'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Could not open settings. Open the app info screen from your phone settings and allow it there.',
      ),
      findsOneWidget,
    );
  });
}
