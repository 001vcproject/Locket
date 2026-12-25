import 'lock_test_support.dart';

import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/ui/components.dart'
    show LocketSideNav, LocketTabBar, showLocketSheet;

import 'package:material_ui/material_ui.dart'
    show
        Builder,
        Center,
        Dialog,
        MaterialApp,
        Scaffold,
        Scrollbar,
        Size,
        Text,
        TextButton;

/// Step 9.2 desktop layout: sidebar/rail breakpoints, keyboard
/// shortcuts, visible scrollbar, centred wide sheet, and the
/// phone layout unchanged.
void main() {
  Future<void> unlock(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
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
  }

  testWidgets('wide window shows sidebar, no bottom tab bar', (tester) async {
    // R-083: scrollbar is desktop-platform only, never Android.
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await unlock(tester, const Size(1280, 800));
    expect(find.byType(LocketSideNav), findsOneWidget);
    expect(find.byType(LocketTabBar), findsNothing);
    // Sidebar sits at the start edge: right side in RTL.
    final nav = tester.getRect(find.byType(LocketSideNav));
    expect(nav.width, 264);
    expect(nav.right, 1280);
    expect(find.text('Locket'), findsOneWidget);
    // Content column capped at 720 beside the sidebar.
    expect(find.byType(Scrollbar), findsWidgets);
  });

  testWidgets('medium window shows the 80 rail', (tester) async {
    await unlock(tester, const Size(800, 700));
    expect(find.byType(LocketSideNav), findsOneWidget);
    expect(find.byType(LocketTabBar), findsNothing);
    expect(tester.getRect(find.byType(LocketSideNav)).width, 80);
  });

  testWidgets('phone width keeps the floating tab bar', (tester) async {
    await unlock(tester, const Size(390, 844));
    expect(find.byType(LocketTabBar), findsOneWidget);
    expect(find.byType(LocketSideNav), findsNothing);
  });

  testWidgets('Ctrl+3 switches to notebook, Ctrl+F opens search', (
    tester,
  ) async {
    await unlock(tester, const Size(1280, 800));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('یادداشت جدید'), findsWidgets);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.textContaining('جست‌وجو'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Ctrl+L locks back to the PIN page', (tester) async {
    await unlock(tester, const Size(1280, 800));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
  });

  testWidgets('wide sheet becomes a centred dialog capped at 560', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showLocketSheet<void>(context, child: const Text('برگه')),
                child: const Text('باز کن'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('برگه'), findsOneWidget);
    expect(tester.getRect(find.text('برگه')).width, lessThanOrEqualTo(560));
  });
}
