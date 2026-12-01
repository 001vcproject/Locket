import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:locket/main.dart';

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

  testWidgets('MyApp shows the Dashboard title', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    expect(find.text('Dashboard'), findsWidgets);
    expect(find.text('Total Balance'), findsOneWidget);
  });

  testWidgets('Bottom navigation switches to Accounting',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Accounting'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bank Accounts'), findsWidgets);
    expect(find.text('Other Assets'), findsWidgets);
  });
}
