import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/app_shell.dart';
import 'package:locket/core/security/pin_lock.dart';
import 'package:locket/core/security/pin_setup_screen.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// In-memory secure storage fake behind the real plugin method channel,
/// so PinLock runs its real logic. Tests can make reads fail or never
/// answer to prove the fail-closed behaviour.
final Map<String, String?> fakeVault = {};
bool failReads = false;
bool neverAnswerReads = false;

String legacyPinHash(String pin) =>
    sha256.convert(pin.codeUnits).toString();

/// A v2 hash (10,000 iterations), built the way the pre-v3 code did,
/// so the migration path can be tested without the old code.
String v2PinHash(String pin) {
  final salt = List<int>.generate(16, (i) => i * 7 + 3);
  final hmac = Hmac(sha256, salt);
  var derived = hmac.convert(pin.codeUnits).bytes;
  for (var i = 1; i < 10000; i++) {
    derived = hmac.convert(derived).bytes;
  }
  return 'v2\$${base64Url.encode(salt)}\$10000\$${base64Url.encode(derived)}';
}

void installVaultMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(secureStorageChannel, (MethodCall call) async {
    switch (call.method) {
      case 'read':
        if (neverAnswerReads) {
          return Completer<String?>().future;
        }
        if (failReads) {
          throw PlatformException(code: 'read_failed');
        }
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

void main() {
  setUp(() {
    fakeVault.clear();
    failReads = false;
    neverAnswerReads = false;
    installVaultMock();
  });

  group('salted PIN hash', () {
    test('setPin stores a salted iterated hash, not the bare PIN hash',
        () async {
      final lock = PinLock();
      await lock.setPin('123456');

      final stored = fakeVault['locket_pin_hash']!;
      // v3 (S-S1/S-S2): 100,000 iterations, up from v2's 10,000.
      expect(stored, startsWith('v3\$'));
      expect(stored.split('\$')[2], '100000');
      // The bare SHA-256 of the PIN must never be the stored value.
      expect(stored, isNot(legacyPinHash('123456')));
      expect(await lock.verifyPin('123456'), isTrue);
      expect(await lock.verifyPin('123455'), isFalse);
    });

    test('the same PIN gets a different salt every time', () async {
      final lock = PinLock();
      await lock.setPin('123456');
      final first = fakeVault['locket_pin_hash']!;
      await lock.setPin('123456');
      final second = fakeVault['locket_pin_hash']!;
      expect(first, isNot(second));
      expect(await lock.verifyPin('123456'), isTrue);
    });

    test('a legacy bare hash still verifies once, then upgrades to v3',
        () async {
      fakeVault['locket_pin_hash'] = legacyPinHash('123456');
      final lock = PinLock();

      expect(await lock.verifyPin('123456'), isTrue);
      final stored = fakeVault['locket_pin_hash']!;
      expect(stored, startsWith('v3\$'));
      expect(stored, isNot(legacyPinHash('123456')));
      // The upgraded value keeps verifying.
      expect(await lock.verifyPin('123456'), isTrue);
      expect(await lock.verifyPin('000000'), isFalse);
    });

    test('a v2 hash still verifies once, then upgrades to v3', () async {
      fakeVault['locket_pin_hash'] = v2PinHash('123456');
      final lock = PinLock();

      expect(await lock.verifyPin('123456'), isTrue);
      final stored = fakeVault['locket_pin_hash']!;
      expect(stored, startsWith('v3\$'));
      expect(stored.split('\$')[2], '100000');
      expect(await lock.verifyPin('123456'), isTrue);
      expect(await lock.verifyPin('000000'), isFalse);
    });

    test('a v2 hash rejects a wrong PIN and is not upgraded', () async {
      fakeVault['locket_pin_hash'] = v2PinHash('123456');
      final lock = PinLock();

      expect(await lock.verifyPin('000000'), isFalse);
      expect(fakeVault['locket_pin_hash'], v2PinHash('123456'));
    });

    test('unlock stays well under a second at 100,000 iterations',
        () async {
      final lock = PinLock();
      await lock.setPin('123456');
      final stopwatch = Stopwatch()..start();
      expect(await lock.verifyPin('123456'), isTrue);
      stopwatch.stop();
      // Measured ~0.5 s in the test VM; the bound guards against an
      // accidental jump to OWASP's 600k (~3 s) on a real phone.
      expect(stopwatch.elapsedMilliseconds, lessThan(2000));
    });

    test('a legacy hash rejects a wrong PIN and is not upgraded',
        () async {
      fakeVault['locket_pin_hash'] = legacyPinHash('123456');
      final lock = PinLock();

      expect(await lock.verifyPin('000000'), isFalse);
      expect(fakeVault['locket_pin_hash'], legacyPinHash('123456'));
    });

    test('a malformed stored value never verifies', () async {
      fakeVault['locket_pin_hash'] = 'v2\$not-base64\$x\$y';
      expect(await PinLock().verifyPin('123456'), isFalse);
      fakeVault['locket_pin_hash'] = 'garbage';
      expect(await PinLock().verifyPin('123456'), isFalse);
    });
  });

  group('fail-closed PIN state', () {
    test('hasPin throws instead of reporting "no PIN" on a read error',
        () async {
      fakeVault['locket_pin_hash'] = legacyPinHash('123456');
      failReads = true;
      await expectLater(
        PinLock().hasPin(),
        throwsA(isA<PinStorageException>()),
      );
    });

    test('hasPin throws on a storage timeout instead of opening the app',
        () async {
      fakeVault['locket_pin_hash'] = legacyPinHash('123456');
      neverAnswerReads = true;
      await expectLater(
        PinLock().hasPin(),
        throwsA(isA<PinStorageException>()),
      );
    }, timeout: const Timeout(Duration(seconds: 15)));

    test('verifyPin never unlocks when storage fails', () async {
      fakeVault['locket_pin_hash'] = legacyPinHash('123456');
      failReads = true;
      expect(await PinLock().verifyPin('123456'), isFalse);
    });
  });

  group('attempt limiting', () {
    test('five wrong PINs lock the screen out', () async {
      final lock = PinLock();
      await lock.setPin('123456');

      for (var i = 0; i < 5; i++) {
        expect(await lock.verifyPin('000000'), isFalse);
      }
      final remaining = await lock.lockoutRemaining();
      expect(remaining, greaterThan(Duration.zero));
      expect(remaining.inSeconds, lessThanOrEqualTo(30));
      // Even the correct PIN does not unlock during the lockout.
      expect(await lock.verifyPin('123456'), isFalse);
    });

    test('the lockout delay grows after each further failure', () async {
      final lock = PinLock();
      await lock.setPin('123456');
      for (var i = 0; i < 5; i++) {
        await lock.verifyPin('000000');
      }
      final first = await lock.lockoutRemaining();
      expect(first.inSeconds, lessThanOrEqualTo(30));

      // Simulate the lockout expiring, then one more wrong PIN.
      fakeVault['locket_pin_lockout_until'] =
          (DateTime.now().millisecondsSinceEpoch - 1000).toString();
      expect(await lock.verifyPin('000000'), isFalse);
      final second = await lock.lockoutRemaining();
      expect(second.inSeconds, greaterThan(30));
      expect(second.inSeconds, lessThanOrEqualTo(60));
    });

    test('a correct PIN resets the failed-attempt counter', () async {
      final lock = PinLock();
      await lock.setPin('123456');
      for (var i = 0; i < 4; i++) {
        await lock.verifyPin('000000');
      }
      expect(await lock.verifyPin('123456'), isTrue);
      // One more wrong PIN after the reset must not lock out.
      expect(await lock.verifyPin('000000'), isFalse);
      expect(await lock.lockoutRemaining(), Duration.zero);
    });

    test('an expired lockout lets the correct PIN through', () async {
      final lock = PinLock();
      await lock.setPin('123456');
      for (var i = 0; i < 5; i++) {
        await lock.verifyPin('000000');
      }
      expect(await lock.lockoutRemaining(), greaterThan(Duration.zero));
      fakeVault['locket_pin_lockout_until'] =
          (DateTime.now().millisecondsSinceEpoch - 1000).toString();
      expect(await lock.lockoutRemaining(), Duration.zero);
      expect(await lock.verifyPin('123456'), isTrue);
    });
  });

  group('AppShell fail-closed', () {
    testWidgets('a PIN check failure shows an error, never the app',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      fakeVault['locket_pin_hash'] = legacyPinHash('123456');
      failReads = true;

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

      expect(
        find.text('The lock could not be checked. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      // Nothing behind the lock is visible.
      expect(find.text('Dashboard'), findsNothing);
      expect(find.text('Enter PIN'), findsNothing);
    });

    testWidgets('retry after a PIN check failure reaches the lock screen',
        (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      fakeVault['locket_pin_hash'] = legacyPinHash('123456');
      failReads = true;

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
      expect(find.text('Try again'), findsOneWidget);

      failReads = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Enter PIN'), findsOneWidget);
    });
  });

  group('PinSetupScreen fail-closed', () {
    testWidgets('a PIN check failure shows an error, not the form',
        (tester) async {
      failReads = true;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const PinSetupScreen(locale: 'en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('The lock could not be checked. Please try again.'),
        findsOneWidget,
      );
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Save'), findsNothing);
    });

    testWidgets('the lock circle is centred above the hint text',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const PinSetupScreen(locale: 'en'),
        ),
      );
      await tester.pumpAndSettle();

      // The 64x64 circle carries the 30px password icon; the text
      // fields use smaller prefix icons, so this icon is unique.
      final circleIcon = find.byWidgetPredicate(
        (widget) =>
            widget is Icon &&
            widget.icon == Icons.password &&
            widget.size == 30,
      );
      expect(circleIcon, findsOneWidget);
      // The test surface is 800 wide, so a centred circle sits at
      // x = 400; in the stretch column it used to sit at the start
      // edge (x ≈ 132).
      final center = tester.getCenter(circleIcon);
      expect(center.dx, moreOrLessEquals(400.0, epsilon: 1.0));
    });
  });
}
