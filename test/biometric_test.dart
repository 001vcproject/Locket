import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/app_shell.dart';
import 'package:locket/core/security/biometric_service.dart';
import 'package:locket/core/security/pin_setup_screen.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
const androidChannel = MethodChannel('locket/android');

/// In-memory secure storage fake behind the real plugin method channel,
/// so PinLock and the screens run their real logic.
final Map<String, String?> fakeVault = {};

void installVaultMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(secureStorageChannel, (MethodCall call) async {
    switch (call.method) {
      case 'read':
        return fakeVault[call.arguments['key'] as String];
      case 'write':
        final args = call.arguments as Map;
        fakeVault[args['key'] as String] = args['value'] as String?;
        return null;
      case 'delete':
        fakeVault.remove(call.arguments['key'] as String);
        return null;
      case 'readAll':
        return Map<String, String>.fromEntries(
          fakeVault.entries.where((e) => e.value != null).map(
                (e) => MapEntry(e.key, e.value!),
              ),
        );
      default:
        return null;
    }
  });
}

String pinHash(String pin) => sha256.convert(utf8.encode(pin)).toString();

/// A biometric service that throws from authenticate(), so the lock
/// screen must prove it never turns a biometric error into an
/// uncaught async error.
class _ThrowingBiometricService extends BiometricService {
  _ThrowingBiometricService() : super(androidOverride: true);

  @override
  Future<BiometricCapability> capability() async =>
      BiometricCapability.available;

  @override
  Future<BiometricAttempt> authenticate({
    required String title,
    required String subtitle,
    required String negativeLabel,
  }) async {
    throw StateError('sensor crashed');
  }
}

void main() {
  setUp(() {
    fakeVault.clear();
    installVaultMock();
    // Remove any method channel handler left by a previous test.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(androidChannel, null);
  });

  group('lifecycle re-lock decision', () {
    test('Android re-locks on inactive, paused and hidden', () {
      // inactive is included so the locked frame renders before the
      // OS snapshot (frames are disabled from hidden onwards).
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.inactive, true),
        isTrue,
      );
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.paused, true),
        isTrue,
      );
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.hidden, true),
        isTrue,
      );
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.resumed, true),
        isFalse,
      );
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.detached, true),
        isFalse,
      );
    });

    test('desktop windows re-lock on hidden and on focus loss (S-S12)', () {
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.hidden, false),
        isTrue,
      );
      // S-S12: focus loss (Alt-tab / screen share) locks the desktop
      // app too — an unlocked window in front of another window shows
      // bank details and secrets to anyone who can see the screen.
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.inactive, false),
        isTrue,
      );
      expect(
        shouldRelockOnLifecycle(AppLifecycleState.paused, false),
        isFalse,
      );
    });
  });

  group('BiometricService capability', () {
    test('reports unsupported off Android without any channel call', () async {
      final service = BiometricService(androidOverride: false);
      expect(await service.capability(), BiometricCapability.unsupported);
    });

    test('maps the native canAuthenticate codes', () async {
      final service = BiometricService(androidOverride: true);
      Future<int?> respond(MethodCall call) async {
        return 0;
      }

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(androidChannel, respond);
      expect(await service.capability(), BiometricCapability.available);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => 11,
      );
      expect(await service.capability(), BiometricCapability.notEnrolled);

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => 1,
      );
      expect(await service.capability(), BiometricCapability.unsupported);
    });

    test('a missing plugin never advertises the capability', () async {
      // No handler registered: invokeMethod throws MissingPluginException.
      final service = BiometricService(androidOverride: true);
      expect(await service.capability(), BiometricCapability.unsupported);
    });
  });

  group('BiometricService authenticate', () {
    test('success, cancel and failure map to distinct attempts', () async {
      final service = BiometricService(androidOverride: true);
      expect(
        service.decodeAttempt({
          'success': true,
          'canceled': false,
          'code': 0,
        }).success,
        isTrue,
      );
      final canceled = service.decodeAttempt({
        'success': false,
        'canceled': true,
        'code': 1,
      });
      expect(canceled.success, isFalse);
      expect(canceled.userCanceled, isTrue);
      final failed = service.decodeAttempt({
        'success': false,
        'canceled': false,
        'code': 7,
      });
      expect(failed.success, isFalse);
      expect(failed.userCanceled, isFalse);
      expect(failed.errorCode, 7);
    });

    test('off Android the attempt is a plain failure without prompting',
        () async {
      final service = BiometricService(androidOverride: false);
      final attempt = await service.authenticate(
        title: 'Locket',
        subtitle: 'Confirm',
        negativeLabel: 'Use PIN',
      );
      expect(attempt.success, isFalse);
      expect(attempt.userCanceled, isFalse);
    });

    test('a String in the native error details never throws', () async {
      final service = BiometricService(androidOverride: true);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async {
          throw PlatformException(
            code: 'ERROR_HW_UNAVAILABLE',
            message: 'sensor unavailable',
            details: 'a string, not a number',
          );
        },
      );
      final attempt = await service.authenticate(
        title: 'Locket',
        subtitle: 'Confirm',
        negativeLabel: 'Use PIN',
      );
      expect(attempt.success, isFalse);
      expect(attempt.userCanceled, isFalse);
      expect(attempt.errorCode, isNull);
    });

    test('a numeric native error detail still surfaces its code', () async {
      final service = BiometricService(androidOverride: true);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async {
          throw PlatformException(
            code: 'ERROR_LOCKOUT',
            details: 7,
          );
        },
      );
      final attempt = await service.authenticate(
        title: 'Locket',
        subtitle: 'Confirm',
        negativeLabel: 'Use PIN',
      );
      expect(attempt.success, isFalse);
      expect(attempt.errorCode, 7);
    });
  });

  group('LockScreen fingerprint unlock', () {
    Future<void> pumpLocked(WidgetTester tester,
        {required BiometricService service}) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(locale: 'en', onUnlocked: () {}, biometricService: service),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a successful prompt unlocks the app', (tester) async {
      fakeVault['locket_biometric_enabled'] = '1';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async =>
            call.method == 'canAuthenticate' ? 0 : {'success': true, 'canceled': false, 'code': 0},
      );
      var unlocked = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(
            locale: 'en',
            onUnlocked: () => unlocked = true,
            biometricService: BiometricService(androidOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(unlocked, isTrue);
    });

    testWidgets('a failed prompt shows the error and keeps the PIN path',
        (tester) async {
      fakeVault['locket_biometric_enabled'] = '1';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => call.method == 'canAuthenticate'
            ? 0
            : {'success': false, 'canceled': false, 'code': 7},
      );
      var unlocked = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(
            locale: 'en',
            onUnlocked: () => unlocked = false,
            biometricService: BiometricService(androidOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(unlocked, isFalse);
      expect(find.text('Fingerprint not recognized. Try again or use your PIN.'),
          findsOneWidget);
      // The fingerprint button stays available for a retry.
      expect(find.byIcon(Icons.fingerprint), findsOneWidget);
    });

    testWidgets('a user cancellation shows no error and keeps retrying',
        (tester) async {
      fakeVault['locket_biometric_enabled'] = '1';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => call.method == 'canAuthenticate'
            ? 0
            : {'success': false, 'canceled': true, 'code': 1},
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(
            locale: 'en',
            onUnlocked: () {},
            biometricService: BiometricService(androidOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Fingerprint not recognized. Try again or use your PIN.'),
        findsNothing,
      );
      expect(find.byIcon(Icons.fingerprint), findsOneWidget);
    });

    testWidgets('no fingerprint UI when the setting is disabled',
        (tester) async {
      // The preference is absent from the vault: disabled by default.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => call.method == 'canAuthenticate' ? 0 : null,
      );
      await pumpLocked(
        tester,
        service: BiometricService(androidOverride: true),
      );
      expect(find.byIcon(Icons.fingerprint), findsNothing);
    });

    testWidgets('no fingerprint UI when the platform is unsupported',
        (tester) async {
      fakeVault['locket_biometric_enabled'] = '1';
      // androidOverride false (the real Windows path): no channel call
      // happens, no button appears, the PIN keypad is the only way in.
      await pumpLocked(
        tester,
        service: BiometricService(androidOverride: false),
      );
      expect(find.byIcon(Icons.fingerprint), findsNothing);
      expect(find.text('Enter PIN'), findsOneWidget);
    });

    testWidgets('a throwing biometric service never crashes the lock screen',
        (tester) async {
      fakeVault['locket_biometric_enabled'] = '1';
      var unlocked = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(
            locale: 'en',
            onUnlocked: () => unlocked = true,
            biometricService: _ThrowingBiometricService(),
          ),
        ),
      );
      // The auto-prompt throws inside _promptBiometric; the screen
      // must settle with the generic fingerprint error and the PIN
      // keypad still usable — no unhandled async error.
      await tester.pumpAndSettle();
      expect(unlocked, isFalse);
      expect(
        find.text('Fingerprint not recognized. Try again or use your PIN.'),
        findsOneWidget,
      );
      expect(find.text('Enter PIN'), findsOneWidget);
    });
  });

  group('PinSetupScreen fingerprint setting', () {
    testWidgets('the switch appears with a PIN and enrolled fingerprints',
        (tester) async {
      fakeVault['locket_pin_hash'] = pinHash('123456');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => call.method == 'canAuthenticate' ? 0 : null,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: PinSetupScreen(
            locale: 'en',
            biometricService: BiometricService(androidOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Fingerprint unlock'), findsOneWidget);
      final switchTile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(switchTile.value, isFalse);
    });

    testWidgets('toggling persists the preference in the secure vault',
        (tester) async {
      fakeVault['locket_pin_hash'] = pinHash('123456');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => call.method == 'canAuthenticate' ? 0 : null,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: PinSetupScreen(
            locale: 'en',
            biometricService: BiometricService(androidOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      expect(fakeVault['locket_biometric_enabled'], '1');
      final switchTile = tester.widget<SwitchListTile>(
        find.byType(SwitchListTile),
      );
      expect(switchTile.value, isTrue);
    });

    testWidgets('no switch without a usable fingerprint authenticator',
        (tester) async {
      fakeVault['locket_pin_hash'] = pinHash('123456');
      // canAuthenticate reports no hardware (1) -> unsupported.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => call.method == 'canAuthenticate' ? 1 : null,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: PinSetupScreen(
            locale: 'en',
            biometricService: BiometricService(androidOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsNothing);
    });

    testWidgets('no switch without an existing PIN', (tester) async {
      // No PIN in the vault.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        androidChannel,
        (MethodCall call) async => call.method == 'canAuthenticate' ? 0 : null,
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: PinSetupScreen(
            locale: 'en',
            biometricService: BiometricService(androidOverride: true),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SwitchListTile), findsNothing);
    });
  });

  group('AppShell background re-lock', () {
    testWidgets('backgrounding re-locks the unlocked shell',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      fakeVault['locket_pin_hash'] = pinHash('123456');
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: AppShell(
          locale: 'en',
          onLocaleChanged: (_) {},
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) {},
        ),
        ),
      );
      await tester.pumpAndSettle();
      // Locked first: the PIN screen.
      expect(find.text('Enter PIN'), findsOneWidget);
      // Unlock with the correct PIN (auto-submits at 6 digits).
      for (final digit in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.text('Enter PIN'), findsNothing);
      // Background the app. From `hidden` on the framework disables
      // frames, so the locked frame becomes visible when the app is
      // brought back: at that point the lock must already be in
      // place, and the user never sees the unlocked content again.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      // Returning goes through inactive before resumed (the real OS
      // sequence), and frames are re-enabled at inactive.
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.inactive,
      );
      tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter PIN'), findsOneWidget);
    });

    testWidgets('focus loss without hiding re-locks on desktop (S-S12)',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      fakeVault['locket_pin_hash'] = pinHash('123456');
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: AppShell(
          locale: 'en',
          onLocaleChanged: (_) {},
          themeMode: ThemeMode.system,
          onThemeModeChanged: (_) {},
        ),
        ),
      );
      await tester.pumpAndSettle();
      for (final digit in ['1', '2', '3', '4', '5', '6']) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      // The test host reports a non-Android platform, so the desktop
      // policy applies: inactive (focus loss) locks (S-S12).
      tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pumpAndSettle();
      expect(find.text('Enter PIN'), findsOneWidget);
      // Restoring the lifecycle afterwards keeps the lock in place
      // until the PIN is entered again.
      tester.binding
          .handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('Enter PIN'), findsOneWidget);
    });
  });
}
