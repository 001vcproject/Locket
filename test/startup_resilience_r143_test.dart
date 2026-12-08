import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/app_shell.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'vault_mock.dart';

/// R-143 (D-161): the v0.14.0 black screen. main() awaited every
/// piece of startup work — store reads, the notification plugin, the
/// app-start reschedule and sweep, the Paid-action drain, workmanager
/// — before runApp(). One throw or one hang anywhere on that path
/// left the native window black forever: no Flutter frame, no touch,
/// no back button. These tests pin the whole failure class: the first
/// screen paints no matter what the startup work does.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeVault.clear();
    installPersistingVaultMock();
  });

  void phoneSize(WidgetTester tester) {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  Future<void> pumpUntilShell(WidgetTester tester) async {
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(seconds: 1));
      if (find.byType(AppShell).evaluate().isNotEmpty) {
        // The shell's entrance motion schedules a delayed animation
        // start (LocketEntrance, core/design_system/motion.dart) on
        // mount. Advance fake time past that delay so the test does
        // not end with a pending timer.
        await tester.pump(const Duration(seconds: 1));
        return;
      }
    }
  }

  testWidgets('first screen paints when every startup step throws',
      (WidgetTester tester) async {
    phoneSize(tester);
    final ran = <String>[];
    unawaited(startLocket(
      readString: (_) async => throw StateError('store unreadable'),
      loadBalanceVisibility: () async => throw StateError('balance'),
      loadFlagSecure: () async => throw StateError('flag secure'),
      deferredSteps: [
        StartupStep('plugin', () async {
          ran.add('plugin');
          throw StateError('notification plugin');
        }),
        StartupStep('after', () async {
          ran.add('after');
        }),
      ],
    ));
    await pumpUntilShell(tester);
    expect(find.byType(MyApp), findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(ran, ['plugin', 'after']);
  });

  testWidgets('first screen paints when startup steps hang forever',
      (WidgetTester tester) async {
    phoneSize(tester);
    var reachedAfterHang = false;
    unawaited(startLocket(
      readString: (_) => Completer<String?>().future,
      loadBalanceVisibility: () => Completer<void>().future,
      loadFlagSecure: () => Completer<void>().future,
      deferredSteps: [
        StartupStep('hangs', () => Completer<void>().future),
        StartupStep('after', () async {
          reachedAfterHang = true;
        }),
      ],
    ));
    await pumpUntilShell(tester);
    expect(find.byType(MyApp), findsOneWidget);
    expect(find.byType(AppShell), findsOneWidget);
    expect(reachedAfterHang, isFalse);
  });

  testWidgets('saved locale and theme still apply before the first frame',
      (WidgetTester tester) async {
    phoneSize(tester);
    final saved = {'locale': 'fa', 'themeMode': 'dark'};
    unawaited(startLocket(
      readString: (key) async => saved[key],
      loadBalanceVisibility: () async {},
      loadFlagSecure: () async {},
      deferredSteps: const [],
    ));
    await pumpUntilShell(tester);
    final app = tester.widget<MyApp>(find.byType(MyApp));
    expect(app.initialLocale, 'fa');
    expect(app.initialThemeMode, ThemeMode.dark);
  });

  test('guardedStartupStep returns the fallback on a throw or a hang',
      () async {
    expect(
      await guardedStartupStep<String?>(
        'throws',
        () async => throw StateError('x'),
        fallback: 'fallback',
      ),
      'fallback',
    );
    expect(
      await guardedStartupStep<String?>(
        'hangs',
        () => Completer<String?>().future,
        fallback: 'fallback',
        timeout: const Duration(milliseconds: 10),
      ),
      'fallback',
    );
    expect(
      await guardedStartupStep<String?>(
        'ok',
        () async => 'value',
        fallback: 'fallback',
      ),
      'value',
    );
  });

  test('notification start-up keeps its order and runs after runApp', () {
    expect(notificationStartupSteps().map((s) => s.name).toList(), [
      'notifications.initialize',
      'notifications.setForegroundRouter',
      'notifications.rescheduleAll',
      'notifications.drainPaidActions',
      'registerBackgroundSweep',
    ]);
  });

  test('nothing before runApp is awaited without the startup guard', () {
    final source = File('lib/main.dart').readAsStringSync();
    final start = source.indexOf('Future<void> startLocket(');
    expect(start, isNonNegative);
    final runAppAt = source.indexOf('runApp(', start);
    expect(runAppAt, greaterThan(start));
    final beforeRunApp = source.substring(start, runAppAt);
    final awaits = RegExp(r'await\s+([A-Za-z_.]+)')
        .allMatches(beforeRunApp)
        .map((m) => m.group(1))
        .toList();
    expect(awaits, isNotEmpty);
    expect(awaits.every((name) => name == 'guardedStartupStep'), isTrue,
        reason: 'unguarded await before runApp(): $awaits');
    expect(beforeRunApp.contains('notifications.'), isFalse);
    expect(beforeRunApp.contains('registerBackgroundSweep'), isFalse);
  });
}
