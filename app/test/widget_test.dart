import 'lock_test_support.dart';

import 'dart:io';
import 'dart:ui' show Tristate;

import 'package:flutter/services.dart' show LogicalKeyboardKey, MethodChannel;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/lock.dart' show pinDigitForKeyLabel;
import 'package:locket/ui/components.dart' show LocketCard;

import 'package:material_ui/material_ui.dart'
    show Icons, ListView, MediaQuery, Offset, Size;

void main() {
  testWidgets('PIN lock opens the five-tab shell', (tester) async {
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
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
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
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
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();

    await tester.tap(find.text('دفترچه').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('یادآوری‌ها'));
    await tester.pumpAndSettle();
    // Real reminders page since step 6.2, no sample data.
    expect(find.text('یادآوری جدید'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.arrow_back));
    await tester.pumpAndSettle();

    await tester.tap(find.text('گاوصندوق').last);
    await tester.pumpAndSettle();
    // Main tab screens do not repeat the section name as a large
    // title (R-051); only the tab label carries it (audit).
    expect(find.text('گاوصندوق'), findsOneWidget);
    // Real vault since step 7.1: empty state + add actions, no
    // sample items.
    expect(find.textContaining('هنوز چیزی در گاوصندوق نیست'), findsOneWidget);
    expect(find.text('رمز جدید'), findsOneWidget);
    expect(find.text('رمز نمونه'), findsNothing);
  });

  testWidgets('tab state survives switching tabs (audit)', (tester) async {
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    // Home profile header is not a dead control (audit).
    await tester.tap(find.text('سلام، میلاد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // Phase-9 audit: profile opens the real account page.
    expect(find.textContaining('حساب کاربری'), findsWidgets);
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
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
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
    // Eye hides the card tail too (only the tail is stored, R-047).
    expect(find.textContaining('0001'), findsNothing);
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
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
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
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('حساب‌ها').last);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Taller prototype header pushes the number below the fold at
    // 320dp/200%; scroll to it like a user would (R-064).
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    final number = find.textContaining('0001');
    expect(number, findsOneWidget);
    // One scaled-down line, not a wrapped last group.
    expect(tester.getRect(number).height, lessThan(70));
    expect(tester.getRect(number).width, lessThanOrEqualTo(256));
  });

  testWidgets('audit: physical keyboard enters and edits the PIN', (
    tester,
  ) async {
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await tester.pump();
    // Only one digit remains; 2-3-4 completes the real PIN 1234.
    for (final key in [
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.digit4,
    ]) {
      await tester.sendKeyEvent(key);
    }
    await tester.pumpAndSettle();
    expect(find.text('سلام، میلاد'), findsOneWidget);
  });

  testWidgets('audit: system back from a tab returns Home', (tester) async {
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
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
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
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
    pendingSmsSenders.value = 2;
    openDiscrepancies.value = 1;
    addTearDown(() {
      pendingSmsSenders.value = 0;
      openDiscrepancies.value = 0;
    });
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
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

  testWidgets('audit: Escape pops a pushed page, not the shell', (
    tester,
  ) async {
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('سلام، میلاد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('حساب کاربری'), findsWidgets);
    // Windows keyboard: Esc goes back (design system 10); it did
    // nothing on pushed pages (audit).
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('سلام، میلاد'), findsOneWidget);
    expect(find.textContaining('حساب کاربری'), findsNothing);
  });

  testWidgets('audit: accessible navigation disables animations', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    // Design system 6.2: reduced motion includes accessibleNavigation.
    final media = MediaQuery.of(
      tester.element(find.text('رمز ورود را وارد کنید')),
    );
    expect(media.disableAnimations, isTrue);
  });

  testWidgets('audit: PIN and vault request a secure window', (tester) async {
    final calls = <Object?>[];
    const channel = MethodChannel('ir.locket.locket/secure_window');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'setSecure') calls.add(call.arguments);
          return null;
        });
    addTearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null),
    );
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    await tester.pump();
    // Design system 12: FLAG_SECURE on PIN and vault screens.
    expect(calls, [true]);
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(calls, [true, false]);
    await tester.tap(find.text('گاوصندوق').last);
    await tester.pumpAndSettle();
    expect(calls, [true, false, true]);
    await tester.tap(find.text('خانه').last);
    await tester.pumpAndSettle();
    expect(calls, [true, false, true, false]);
  });

  testWidgets('audit: notification count, copy labels, account state', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    addTearDown(() {
      pendingSmsSenders.value = 0;
      openDiscrepancies.value = 0;
    });
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    // After unlock (its drain refreshes the real counters).
    pendingSmsSenders.value = 2;
    openDiscrepancies.value = 1;
    await tester.pump();
    // The badge count belongs in the button label, not a bare «۳».
    // Real count: pending senders + open discrepancies (audit).
    expect(find.byTooltip('اعلان‌ها، ۳ مورد نیازمند توجه'), findsOneWidget);
    await tester.tap(find.text('حساب‌ها').last);
    await tester.pumpAndSettle();
    final expanded = tester.getSemantics(find.text('بلوبانک'));
    expect(
      expanded.getSemanticsData().flagsCollection.isExpanded,
      Tristate.isTrue,
    );
    final collapsed = tester.getSemantics(find.text('بانک ملت'));
    expect(
      collapsed.getSemanticsData().flagsCollection.isExpanded,
      Tristate.isFalse,
    );
    await tester.tap(find.text('گاوصندوق').last);
    await tester.pumpAndSettle();
    // Real vault since step 7.1: no sample items and no copy
    // buttons yet (copy with auto-clear is step 7.2). The masked
    // secret semantics are covered in vault_test.
    expect(find.text('رمز نمونه'), findsNothing);
    expect(find.byTooltip('کپی رمز'), findsNothing);
    expect(find.text('رمز جدید'), findsOneWidget);
    handle.dispose();
  });
}
