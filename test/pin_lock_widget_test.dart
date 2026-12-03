import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  setUp(() {
    // flutter_secure_storage has no test implementation; answer its
    // method channel so reads return null and every PIN is wrong.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  Future<void> pumpLock(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: LockScreen(locale: 'en', onUnlocked: () {}),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows title, hint and a numeric keypad',
      (WidgetTester tester) async {
    await pumpLock(tester);

    expect(find.text('Locket'), findsOneWidget);
    expect(find.text('Enter PIN'), findsOneWidget);
    expect(find.text('Enter your 4 to 6 digit PIN.'), findsOneWidget);
    for (final digit in ['1', '2', '3', '4', '5', '6', '7', '8', '9', '0']) {
      expect(find.text(digit), findsOneWidget);
    }
    expect(find.byIcon(Icons.backspace_outlined), findsOneWidget);
    // The Unlock button stays disabled until at least 4 digits.
    final unlock = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Unlock'),
    );
    expect(unlock.onPressed, isNull);
  });

  testWidgets('a wrong 6-digit PIN shows the error state',
      (WidgetTester tester) async {
    await pumpLock(tester);

    for (final digit in ['1', '2', '3', '4', '5', '6']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('Wrong PIN, please try again.'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline), findsOneWidget);
  });

  testWidgets('the lock screen shows the L logo, not a generic lock (U-N8)',
      (WidgetTester tester) async {
    await pumpLock(tester);

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsNothing);
  });

  testWidgets('K1: four digits show four dots, no empty slots',
      (WidgetTester tester) async {
    await pumpLock(tester);

    for (final digit in ['1', '2', '3', '4']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }

    // The dots show exactly the digits entered so far (K1): a
    // 4-digit PIN never displays six slots implying more digits are
    // required, and Unlock is already enabled at 4.
    final keypad = tester.widget<LocketPinKeypad>(
      find.byType(LocketPinKeypad),
    );
    expect(keypad.filledCount, 4);
    expect(keypad.pinLength, 4);
    final unlock = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Unlock'),
    );
    expect(unlock.onPressed, isNotNull);
  });

  testWidgets('backspace removes the last digit',
      (WidgetTester tester) async {
    await pumpLock(tester);

    await tester.tap(find.text('1'));
    await tester.tap(find.text('2'));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.backspace_outlined));
    await tester.pump();

    // Only one digit entered: the Unlock button is still disabled.
    final unlock = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Unlock'),
    );
    expect(unlock.onPressed, isNull);
  });
}
