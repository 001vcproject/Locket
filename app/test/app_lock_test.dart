import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/lock.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

Widget wrap(Widget child) => MaterialApp(
  locale: const Locale('fa', 'IR'),
  home: Scaffold(body: child),
);

Future<void> tapPin(WidgetTester tester, String pin) async {
  const persian = '۰۱۲۳۴۵۶۷۸۹';
  for (final digit in pin.split('')) {
    await tester.tap(find.text(persian[int.parse(digit)]));
    await tester.pump();
  }
}

void main() {
  group('AppLockService', () {
    test('setup then unlock returns the same device key', () async {
      final store = MemorySecureStore();
      final service = testLockService(store);
      expect(await service.state(), isA<AppLockNotSetup>());

      final key = await service.setupPin('1234');
      expect(key, isNotEmpty);
      final state = await service.state();
      expect(state, isA<AppLockLocked>());
      expect((state as AppLockLocked).pinLength, 4);

      // The stored record must not contain the PIN or the raw key.
      final raw = store.values.values.single;
      expect(raw.contains('1234'), isFalse);
      expect(raw.contains(key), isFalse);

      expect(await service.unlock('1234'), key);
    });

    test('six-digit PIN and restart (new service, same store)', () async {
      final store = MemorySecureStore();
      final key = await testLockService(store).setupPin('987654');
      // A fresh service over the same store simulates an app restart.
      final restarted = testLockService(store);
      expect(((await restarted.state()) as AppLockLocked).pinLength, 6);
      expect(await restarted.unlock('987654'), key);
    });

    test('wrong PIN is rejected with a persisted delay', () async {
      final store = MemorySecureStore();
      var now = DateTime(2026, 12, 24, 20);
      AppLockService service() =>
          AppLockService(store, kdfParams: PinKdfParams.test, now: () => now);
      await service().setupPin('1234');

      await expectLater(
        service().unlock('0000'),
        throwsA(
          isA<WrongPinException>().having(
            (e) => e.lockout,
            'lockout',
            const Duration(seconds: 1),
          ),
        ),
      );
      // Even the right PIN waits out the delay, across a restart.
      await expectLater(
        service().unlock('1234'),
        throwsA(isA<PinLockoutException>()),
      );
      now = now.add(const Duration(seconds: 2));
      expect(await service().unlock('1234'), isNotEmpty);
      // Success resets the counter.
      expect(((await service().state()) as AppLockLocked).failedAttempts, 0);
    });

    test('backoff grows and caps', () {
      expect(AppLockService.lockoutForAttempt(1), const Duration(seconds: 1));
      expect(AppLockService.lockoutForAttempt(3), const Duration(seconds: 5));
      expect(AppLockService.lockoutForAttempt(99), const Duration(minutes: 5));
    });

    test('invalid PINs and double setup are refused', () async {
      final service = testLockService(MemorySecureStore());
      await expectLater(service.setupPin('123'), throwsArgumentError);
      await expectLater(service.setupPin('12345'), throwsArgumentError);
      await expectLater(service.setupPin('12a4'), throwsArgumentError);
      await service.setupPin('1234');
      await expectLater(service.setupPin('5678'), throwsStateError);
    });

    test('unlocked key opens the encrypted database', () async {
      final dir = await Directory.systemTemp.createTemp('locket_lock_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/locket.db');

      final store = MemorySecureStore();
      final key = await testLockService(store).setupPin('1234');
      var db = LocketDatabase(encryptedExecutor(file, key));
      await db
          .into(db.appMeta)
          .insert(
            AppMetaCompanion.insert(
              key: 'probe',
              value: 'ok',
              updatedAt: DateTime(2026, 12, 24),
            ),
          );
      await db.close();

      // Restart: unlock again and reopen with the unwrapped key.
      final keyAgain = await testLockService(store).unlock('1234');
      db = LocketDatabase(encryptedExecutor(file, keyAgain));
      final rows = await db.select(db.appMeta).get();
      expect(rows.single.value, 'ok');
      await db.close();
    });
  });

  group('PinLockPage', () {
    testWidgets('first run: choose length, set and confirm PIN', (
      tester,
    ) async {
      final store = MemorySecureStore();
      await tester.pumpWidget(
        wrap(
          PinLockPage(
            onboardingGate: false,
            lockService: testLockService(store),
            openDatabase: (_) async => LocketDatabase.memory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('رمز ورود بسازید'), findsOneWidget);
      await tester.tap(find.text('۶ رقم'));
      await tester.pump();
      await tapPin(tester, '123456');
      await tester.pumpAndSettle();
      expect(find.text('رمز را دوباره وارد کنید'), findsOneWidget);
      await tapPin(tester, '123456');
      await tester.pumpAndSettle();
      // Inside the shell now.
      expect(find.text('خانه'), findsWidgets);
      expect(store.values, isNotEmpty);
    });

    testWidgets('mismatched confirmation restarts setup', (tester) async {
      await tester.pumpWidget(
        wrap(
          PinLockPage(
            onboardingGate: false,
            lockService: testLockService(MemorySecureStore()),
            openDatabase: (_) async => LocketDatabase.memory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapPin(tester, '1234');
      await tester.pumpAndSettle();
      await tapPin(tester, '9999');
      await tester.pumpAndSettle();
      expect(find.text('رمز ورود بسازید'), findsOneWidget);
      expect(find.textContaining('یکسان نیستند'), findsOneWidget);
    });

    test('invalid PIN error never echoes the PIN (phase-4 audit)', () async {
      final service = testLockService(MemorySecureStore());
      await expectLater(
        service.setupPin('12a45'),
        throwsA(predicate<Object>((e) => !e.toString().contains('12a45'))),
      );
    });

    test('corrupted or tampered lock record fails closed (audit)', () async {
      final store = MemorySecureStore();
      final service = testLockService(store);
      await service.setupPin('1234');
      final key = store.values.keys.single;
      final good = store.values[key]!;

      store.values[key] = 'not json';
      await expectLater(service.state(), throwsStateError);

      // Tampered KDF memory must not reach Argon2 (DoS guard).
      final record = (jsonDecode(good) as Map).cast<String, Object?>();
      (record['kdf']! as Map)['memoryKiB'] = 999999999;
      store.values[key] = jsonEncode(record);
      await expectLater(service.unlock('1234'), throwsStateError);

      // Truncated key material is rejected too.
      final record2 = (jsonDecode(good) as Map).cast<String, Object?>();
      record2['cipherText'] = base64Encode([1, 2, 3]);
      store.values[key] = jsonEncode(record2);
      await expectLater(service.state(), throwsStateError);

      store.values[key] = good;
      expect(await service.unlock('1234'), isNotEmpty);
    });

    testWidgets('wrong PIN shows error and lockout countdown', (tester) async {
      final store = MemorySecureStore();
      final service = testLockService(store);
      await service.setupPin('1234');
      await tester.pumpWidget(
        wrap(
          PinLockPage(
            onboardingGate: false,
            lockService: service,
            openDatabase: (_) async => LocketDatabase.memory(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tapPin(tester, '0000');
      await tester.pumpAndSettle();
      expect(find.textContaining('رمز نادرست است'), findsOneWidget);
      expect(find.textContaining('ثانیه صبر کنید'), findsOneWidget);
      // Pad is disabled during the lockout.
      await tapPin(tester, '1234');
      await tester.pump();
      expect(find.text('رمز ورود را وارد کنید'), findsOneWidget);
    });
  });
}
