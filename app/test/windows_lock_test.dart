import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/biometric.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/jalali.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/accounting/sms_import_page.dart';
import 'package:locket/features/accounting/sms_inbox.dart';
import 'package:locket/features/accounting/sms_tracking_page.dart';
import 'package:locket/features/more.dart';
import 'package:locket/features/notebook/reminders.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';

/// Step 9.3 Windows lock + sync sign-in: PIN lock is the Windows
/// lock (Windows Hello via local_auth is a boolean consent prompt
/// with no auth-bound key slot, so it is honestly unavailable
/// instead of faking a gate in front of a readable key), SMS
/// features are labelled phone-only, auto-lock fires on Windows
/// focus loss/minimize, and reminders surface in-app.
void main() {
  test('windows biometric is honestly unavailable, PIN still works', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final platform = platformBiometric();
    expect(platform.slot, isNull);
    expect(
      await platform.probe!.availability(),
      BiometricAvailability.windowsHelloUnsupported,
    );

    final service = AppLockService(
      MemorySecureStore(),
      kdfParams: PinKdfParams.test,
      biometricSlot: platform.slot,
      biometricProbe: platform.probe,
    );
    await service.setupPin('1234');
    expect(
      await service.biometricAvailability(),
      BiometricAvailability.windowsHelloUnsupported,
    );
    await expectLater(
      service.enableBiometric('1234'),
      throwsA(isA<BiometricUnavailableException>()),
    );
    expect(await service.unlock('1234'), isNotEmpty);
  });

  testWidgets('settings names Windows Hello as unsupported', (tester) async {
    final service = AppLockService(
      MemorySecureStore(),
      kdfParams: PinKdfParams.test,
      biometricProbe: const _WindowsProbe(),
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa', 'IR'),
        home: SettingsPage(lockService: service),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Windows Hello در این نسخه پشتیبانی نمی‌شود'),
      findsOneWidget,
    );
    final toggle = tester.widget<SwitchListTile>(
      find.ancestor(
        of: find.text('ورود با اثر انگشت'),
        matching: find.byType(SwitchListTile),
      ),
    );
    expect(toggle.onChanged, isNull);
    expect(toggle.value, isFalse);
  });

  testWidgets('SMS tracking page is phone-only on Windows', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa', 'IR'),
        home: SmsTrackingPage(platform: SmsPlatform(null, false)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('فقط روی گوشی اندروید'), findsWidgets);
    expect(find.textContaining('همگام‌سازی'), findsWidgets);
    expect(find.text('روشن کردن و دادن اجازه'), findsNothing);
  });

  testWidgets('SMS import page is phone-only on Windows', (tester) async {
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fa', 'IR'),
        home: SmsImportPage(database: db, platform: SmsPlatform(null, false)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('فقط روی گوشی اندروید'), findsWidgets);
    expect(find.text('شروع وارد کردن سه ماه اخیر'), findsNothing);
  });

  testWidgets('windows focus loss with immediate auto-lock locks', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final service = AppLockService(
      MemorySecureStore(),
      kdfParams: PinKdfParams.test,
    );
    await service.setupPin('1234');
    await service.setAutoLockOption(AutoLockOption.immediate);
    await tester.pumpWidget(
      LocketApp(
        onboardingGate: false,
        lockService: service,
        openDatabase: (_) async => LocketDatabase.memory(),
      ),
    );
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('خانه'), findsWidgets);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    // Back on the PIN page: digit keypad visible again.
    expect(find.text('۱'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('due reminder surfaces in-app without re-entry', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    dueReminders.value = 0;
    addTearDown(() => dueReminders.value = 0);
    LocketDatabase? captured;
    final service = AppLockService(
      MemorySecureStore(),
      kdfParams: PinKdfParams.test,
    );
    await service.setupPin('1234');
    await tester.pumpWidget(
      LocketApp(
        onboardingGate: false,
        lockService: service,
        openDatabase: (_) async => captured = LocketDatabase.memory(),
      ),
    );
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(dueReminders.value, 0);

    // A reminder that is already due appears while the app stays
    // open (Windows has no background notification): the shell's
    // periodic in-app refresh picks it up within a minute.
    final today = jalaliFromGregorian(DateTime.now());
    await RemindersService(captured!).create(
      ReminderDraft(
        kind: ReminderKind.custom,
        title: 'یادآوری آزمایشی',
        dueYear: today.year,
        dueMonth: today.month,
        dueDay: today.day,
        dueHour: 0,
        dueMinute: 0,
      ),
    );
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(dueReminders.value, 1);
  });

  test('windows runner wires the secure-window channel', () {
    final cpp = File('windows/runner/flutter_window.cpp').readAsStringSync();
    expect(cpp, contains('ir.locket.locket/secure_window'));
    expect(cpp, contains('SetWindowDisplayAffinity'));
    expect(cpp, contains('WDA_EXCLUDEFROMCAPTURE'));
  });
}

class _WindowsProbe implements BiometricProbe {
  const _WindowsProbe();
  @override
  Future<BiometricAvailability> availability() async =>
      BiometricAvailability.windowsHelloUnsupported;
}
