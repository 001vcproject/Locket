import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/core/windows_store_guard.dart';
import 'package:locket/features/vault/password_tools.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

/// Phase-9 audit regression tests (Windows/desktop).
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

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
  }

  testWidgets('Ctrl+L locks from a pushed page, Ctrl+2 returns to tab', (
    tester,
  ) async {
    await unlock(tester, const Size(1280, 800));
    await tester.tap(find.text('بیشتر').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تنظیمات').first);
    await tester.pumpAndSettle();
    expect(find.text('همه تنظیمات برنامه'), findsWidgets);
    await ctrl(tester, LogicalKeyboardKey.digit2);
    expect(find.text('همه تنظیمات برنامه'), findsNothing);
    await tester.tap(find.text('بیشتر').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('تنظیمات').first);
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.keyL);
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
  });

  testWidgets('shortcuts do not steal keys while typing, Ctrl+L does', (
    tester,
  ) async {
    await unlock(tester, const Size(1280, 800));
    await ctrl(tester, LogicalKeyboardKey.digit3);
    final search = find.byType(TextField).first;
    await tester.tap(search);
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.digit1);
    // Still on notebook: its search field is still there/focused.
    expect(find.text('یادداشت جدید'), findsWidgets);
    await ctrl(tester, LogicalKeyboardKey.keyL);
    expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
  });

  testWidgets('home new-note opens the real editor and saves', (tester) async {
    await unlock(tester, const Size(1280, 800));
    await tester.tap(find.text('یادداشت جدید').first);
    await tester.pumpAndSettle();
    expect(find.text('ذخیره شد (نمونه)'), findsNothing);
    expect(find.byType(TextField), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'یادداشت آزمایشی');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.byIcon(Icons.arrow_back).first);
    await tester.pumpAndSettle();
    await ctrl(tester, LogicalKeyboardKey.digit3);
    expect(find.text('یادداشت آزمایشی'), findsWidgets);
  });

  testWidgets('sidebar shows attention badge', (tester) async {
    addTearDown(() => dueReminders.value = 0);
    await unlock(tester, const Size(1280, 800));
    dueReminders.value = 3;
    await tester.pumpAndSettle();
    expect(find.text('3'), findsWidgets);
  });

  testWidgets('resize across 600 keeps notebook search text', (tester) async {
    await unlock(tester, const Size(1280, 800));
    await ctrl(tester, LogicalKeyboardKey.digit3);
    await tester.enterText(find.byType(TextField).first, 'جست‌وجوی من');
    await tester.pumpAndSettle();
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(find.text('جست‌وجوی من'), findsOneWidget);
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.text('جست‌وجوی من'), findsOneWidget);
  });

  test('windows store guard backs up and restores', () async {
    final dir = await Directory.systemTemp.createTemp('locket_guard');
    addTearDown(() => dir.delete(recursive: true));
    final store = File('${dir.path}/flutter_secure_storage.dat');
    await store.writeAsString('ciphertext');
    await guardWindowsSecureStore(supportDir: dir);
    expect(
      await File('${dir.path}/flutter_secure_storage.dat.bak').exists(),
      isTrue,
    );
    await store.delete();
    await guardWindowsSecureStore(supportDir: dir);
    expect(await store.readAsString(), 'ciphertext');
  });

  test('clipboard clearNow during in-flight copy still clears', () async {
    var clipboard = '';
    final vault = VaultClipboard(
      read: () async => clipboard,
      write: (value) async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        clipboard = value;
      },
    );
    final copying = vault.copy(
      'synthetic-secret',
      clearAfter: const Duration(minutes: 1),
    );
    await vault.clearNow();
    await copying;
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(clipboard, isNot('synthetic-secret'));
    vault.cancelPendingClear();
  });

  test('windows runner single-instance and capture errors', () {
    final main = File('windows/runner/main.cpp').readAsStringSync();
    expect(main, contains('CreateMutexW'));
    expect(main, contains('ERROR_ALREADY_EXISTS'));
    final window = File('windows/runner/flutter_window.cpp').readAsStringSync();
    expect(window, contains('affinity_failed'));
    final win32 = File('windows/runner/win32_window.cpp').readAsStringSync();
    expect(win32, contains('GetDpiForWindow'));
  });
}
