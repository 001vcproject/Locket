import 'dart:io';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/features/lock.dart' show pinDigitForKeyLabel;
import 'package:locket/main.dart';
import 'package:locket/ui/components.dart' show LocketCard;
import 'package:material_ui/material_ui.dart' show Icons, Size;

void main() {
  testWidgets('PIN lock opens the five-tab shell', (tester) async {
    await tester.pumpWidget(const LocketApp());
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    for (final label in ['خانه', 'حساب‌ها', 'دفترچه', 'گاوصندوق', 'بیشتر']) {
      expect(find.text(label), findsWidgets);
    }
    expect(find.textContaining('تومان'), findsWidgets);
  });

  testWidgets('PIN keypad keeps phone order in RTL', (tester) async {
    await tester.pumpWidget(const LocketApp());
    // 1 left of 3, backspace bottom-right of 0 (design system 7).
    expect(
      tester.getCenter(find.text('۱')).dx,
      lessThan(tester.getCenter(find.text('۳')).dx),
    );
    expect(
      tester.getCenter(find.byIcon(Icons.backspace_outlined)).dx,
      greaterThan(tester.getCenter(find.text('۰')).dx),
    );
  });

  testWidgets('notebook and vault rows are not dead controls', (tester) async {
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    await tester.tap(find.text('دفترچه').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادآوری نمونه'));
    await tester.pumpAndSettle();
    expect(find.textContaining('داده نمونه'), findsWidgets);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    await tester.tap(find.text('گاوصندوق').last);
    await tester.pumpAndSettle();
    // Main tab screens do not repeat the section name as a large
    // title (R-051); only the tab label carries it (audit).
    expect(find.text('گاوصندوق'), findsOneWidget);
    await tester.tap(find.text('کد یک‌بارمصرف'));
    await tester.pumpAndSettle();
    expect(find.textContaining('داده نمونه'), findsWidgets);
  });

  testWidgets('tab state survives switching tabs (audit)', (tester) async {
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    // Home profile header is not a dead control (audit).
    await tester.tap(find.text('سلام، میلاد'));
    await tester.pumpAndSettle();
    expect(find.textContaining('داده نمونه'), findsWidgets);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    await tester.tap(find.text('حساب‌ها').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('پنهان کردن مبالغ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('••••••'), findsWidgets);
    await tester.tap(find.text('خانه').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حساب‌ها').last);
    await tester.pumpAndSettle();
    // Hidden amounts stay hidden after a tab round-trip.
    expect(find.textContaining('••••••'), findsWidgets);
    expect(find.byTooltip('نمایش مبالغ'), findsOneWidget);
    // Restore shared state for other tests.
    await tester.tap(find.byTooltip('نمایش مبالغ'));
    await tester.pumpAndSettle();
  });

  testWidgets('audit: hiding amounts also hides home and card number', (
    tester,
  ) async {
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('حساب‌ها').last);
    await tester.pumpAndSettle();
    // No large repeated section title (R-051).
    expect(find.text('حساب‌ها'), findsOneWidget);
    await tester.tap(find.byTooltip('پنهان کردن مبالغ'));
    await tester.pumpAndSettle();
    // Eye hides the card number too, keeping the last group (R-051).
    expect(find.textContaining('۶۲۱۹'), findsNothing);
    expect(find.textContaining('۰۰۰۱'), findsWidgets);
    await tester.tap(find.text('خانه').last);
    await tester.pumpAndSettle();
    // Home total, summary and transactions must not leak amounts.
    expect(find.textContaining('۵۰٬۱۱۵٬۰۰۰'), findsNothing);
    expect(find.textContaining('۱۸٬۵۰۰٬۰۰۰'), findsNothing);
    expect(find.textContaining('••••••'), findsWidgets);
    // Restore shared state for other tests.
    await tester.tap(find.text('حساب‌ها').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نمایش مبالغ'));
    await tester.pumpAndSettle();
  });

  testWidgets('audit: lock page fits landscape height', (tester) async {
    tester.view.physicalSize = const Size(844, 390);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const LocketApp());
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
  });

  testWidgets('audit: card number stays one line at 320dp and 200% text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('حساب‌ها').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final number = find.textContaining('۶۲۱۹');
    expect(number, findsOneWidget);
    // One scaled-down line, not a wrapped last group.
    expect(tester.getRect(number).height, lessThan(70));
    expect(tester.getRect(number).width, lessThanOrEqualTo(256));
  });

  testWidgets('audit: physical keyboard enters and edits the PIN', (
    tester,
  ) async {
    await tester.pumpWidget(const LocketApp());
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    // Only one digit remains, so three more open the shell.
    for (final key in [
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit5,
    ]) {
      await tester.sendKeyEvent(key);
    }
    await tester.pumpAndSettle();
    expect(find.text('سلام، میلاد'), findsOneWidget);
  });

  testWidgets('audit: system back from a tab returns Home', (tester) async {
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('دفترچه').last);
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('سلام، میلاد'), findsOneWidget);
  });

  testWidgets('audit: wide window caps content at 720', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const LocketApp());
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byType(LocketCard).first).width,
      lessThanOrEqualTo(720),
    );
  });

  test('audit: Android identity is Locket, light, no auto-backup', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(manifest, contains('android:label="Locket"'));
    expect(manifest, contains('android:allowBackup="false"'));
    final night = File('android/app/src/main/res/values-night/styles.xml')
        .readAsStringSync();
    expect(night, isNot(contains('Theme.Black')));
    expect(
      File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml')
          .existsSync(),
      isTrue,
    );
  });

  test('audit: PIN keyboard accepts Persian and Arabic digits', () {
    expect(pinDigitForKeyLabel('1'), '1');
    expect(pinDigitForKeyLabel('۱'), '1');
    expect(pinDigitForKeyLabel('٩'), '9');
    expect(pinDigitForKeyLabel('۰'), '0');
    expect(pinDigitForKeyLabel('a'), isNull);
    expect(pinDigitForKeyLabel(''), isNull);
  });

  testWidgets('audit: PIN progress is announced, digits are not', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const LocketApp());
    await tester.tap(find.text('۷'));
    await tester.pump();
    expect(find.bySemanticsLabel('۱ رقم از ۴ رقم وارد شده'), findsOneWidget);
    handle.dispose();
  });

  test('audit: Windows identity is Locket', () {
    expect(
      File('windows/runner/main.cpp').readAsStringSync(),
      contains('L"Locket"'),
    );
    final rc = File('windows/runner/Runner.rc').readAsStringSync();
    expect(rc, contains('"ProductName", "Locket"'));
    expect(rc, contains('"FileDescription", "Locket"'));
  });
}
