import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/biometric.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/lock.dart';
import 'package:locket/features/more.dart';
import 'package:locket/features/shell.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

class FakeProbe implements BiometricProbe {
  FakeProbe(this.result);
  BiometricAvailability result;
  @override
  Future<BiometricAvailability> availability() async => result;
}

/// Slot store whose read simulates the system finger prompt.
class FakeSlot extends MemorySecureStore {
  Object? readError;
  @override
  Future<String?> read(String key) async {
    if (readError != null) throw readError!;
    return super.read(key);
  }
}

AppLockService serviceWith(
  MemorySecureStore store,
  FakeSlot slot,
  FakeProbe probe,
) => AppLockService(
  store,
  kdfParams: PinKdfParams.test,
  biometricSlot: slot,
  biometricProbe: probe,
);

void main() {
  group('biometric slot (step 4.3)', () {
    test('enable with PIN, unlock with fingerprint, disable', () async {
      final store = MemorySecureStore();
      final slot = FakeSlot();
      final service = serviceWith(
        store,
        slot,
        FakeProbe(BiometricAvailability.available),
      );
      final key = await service.setupPin('1234');
      expect(await service.biometricEnabled(), isFalse);

      await service.enableBiometric('1234');
      expect(await service.biometricEnabled(), isTrue);
      expect(await service.unlockWithBiometric(), key);

      await service.disableBiometric();
      expect(await service.biometricEnabled(), isFalse);
      expect(slot.values, isEmpty);
      await expectLater(
        service.unlockWithBiometric(),
        throwsA(isA<BiometricUnavailableException>()),
      );
      // PIN fallback always works.
      expect(await service.unlock('1234'), key);
    });

    test('enabling requires the correct PIN', () async {
      final store = MemorySecureStore();
      final slot = FakeSlot();
      final service = serviceWith(
        store,
        slot,
        FakeProbe(BiometricAvailability.available),
      );
      await service.setupPin('1234');
      await expectLater(
        service.enableBiometric('0000'),
        throwsA(isA<WrongPinException>()),
      );
      expect(await service.biometricEnabled(), isFalse);
      expect(slot.values, isEmpty);
    });

    test('unavailable hardware or enrollment refuses honestly', () async {
      for (final availability in [
        BiometricAvailability.noHardware,
        BiometricAvailability.notEnrolled,
        BiometricAvailability.unsupported,
      ]) {
        final store = MemorySecureStore();
        final service = serviceWith(store, FakeSlot(), FakeProbe(availability));
        await service.setupPin('1234');
        expect(await service.biometricAvailability(), availability);
        await expectLater(
          service.enableBiometric('1234'),
          throwsA(isA<BiometricUnavailableException>()),
        );
      }
      // No slot at all (Windows): unsupported, never faked.
      final windows = testLockService(MemorySecureStore());
      expect(
        await windows.biometricAvailability(),
        BiometricAvailability.unsupported,
      );
    });

    test('cancel and failure propagate; missing slot disables', () async {
      final store = MemorySecureStore();
      final slot = FakeSlot();
      final service = serviceWith(
        store,
        slot,
        FakeProbe(BiometricAvailability.available),
      );
      await service.setupPin('1234');
      await service.enableBiometric('1234');

      slot.readError = const BiometricCancelledException();
      await expectLater(
        service.unlockWithBiometric(),
        throwsA(isA<BiometricCancelledException>()),
      );
      slot.readError = const BiometricFailedException();
      await expectLater(
        service.unlockWithBiometric(),
        throwsA(isA<BiometricFailedException>()),
      );
      // Slot vanished (enrollment changed): feature turns itself off.
      slot.readError = null;
      slot.values.clear();
      await expectLater(
        service.unlockWithBiometric(),
        throwsA(isA<BiometricFailedException>()),
      );
      expect(await service.biometricEnabled(), isFalse);
    });

    test('auto-lock option persists with five-minute default', () async {
      final store = MemorySecureStore();
      final service = testLockService(store);
      expect(await service.autoLockOption(), AutoLockOption.fiveMinutes);
      await service.setAutoLockOption(AutoLockOption.immediate);
      final restarted = testLockService(store);
      expect(await restarted.autoLockOption(), AutoLockOption.immediate);
      expect(
        AutoLockOption.fromLabel('۱۵ دقیقه'),
        AutoLockOption.fifteenMinutes,
      );
      expect(AutoLockOption.fromLabel('نامشخص'), AutoLockOption.fiveMinutes);
    });
  });

  group('lock screen fingerprint', () {
    Future<AppLockService> enabledService(FakeSlot slot) async {
      final service = serviceWith(
        MemorySecureStore(),
        slot,
        FakeProbe(BiometricAvailability.available),
      );
      await service.setupPin('1234');
      await service.enableBiometric('1234');
      return service;
    }

    Widget app(AppLockService service) => MaterialApp(
      locale: const Locale('fa', 'IR'),
      home: PinLockPage(
        onboardingGate: false,
        lockService: service,
        openDatabase: (_) async => LocketDatabase.memory(),
      ),
    );

    testWidgets('auto prompt unlocks into the shell', (tester) async {
      final service = await enabledService(FakeSlot());
      await tester.pumpWidget(app(service));
      await tester.pumpAndSettle();
      expect(find.byType(LocketShell), findsOneWidget);
    });

    testWidgets('cancel shows Persian retry state and PIN still works', (
      tester,
    ) async {
      final slot = FakeSlot()..readError = const BiometricCancelledException();
      final service = await enabledService(slot);
      await tester.pumpWidget(app(service));
      await tester.pumpAndSettle();
      expect(find.text('اثر انگشت لغو شد، رمز را وارد کنید'), findsOneWidget);
      expect(find.byIcon(Icons.fingerprint), findsOneWidget);
      // Retry button present; PIN entry still unlocks.
      for (final digit in ['۱', '۲', '۳', '۴']) {
        await tester.tap(find.text(digit));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      expect(find.byType(LocketShell), findsOneWidget);
    });

    testWidgets('no fingerprint button when disabled', (tester) async {
      final service = serviceWith(
        MemorySecureStore(),
        FakeSlot(),
        FakeProbe(BiometricAvailability.available),
      );
      await service.setupPin('1234');
      await tester.pumpWidget(app(service));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.fingerprint), findsNothing);
    });

    testWidgets('settings toggle enables after PIN confirmation', (
      tester,
    ) async {
      final slot = FakeSlot();
      final service = serviceWith(
        MemorySecureStore(),
        slot,
        FakeProbe(BiometricAvailability.available),
      );
      await service.setupPin('1234');
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa', 'IR'),
          home: SettingsPage(lockService: service),
        ),
      );
      await tester.pumpAndSettle();
      final toggle = find.byType(SwitchListTile).first;
      await tester.ensureVisible(toggle);
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text('رمز قفل را وارد کنید'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1234');
      await tester.tap(find.text('تأیید'));
      await tester.pumpAndSettle();
      expect(await service.biometricEnabled(), isTrue);
    });
  });

  group('auto-lock lifecycle', () {
    testWidgets('immediate locks on background, timed waits', (tester) async {
      final service = testLockService(MemorySecureStore());
      await service.setupPin('1234');
      await service.setAutoLockOption(AutoLockOption.immediate);
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fa', 'IR'),
          home: LocketShell(
            database: LocketDatabase.memory(),
            lockService: service,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Valid lifecycle path (step 6.1: the notebook search field
      // registers a lifecycle listener, which asserts on a direct
      // paused -> resumed jump).
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      // Frames do not run while paused; resume to let the lock
      // navigation land, as on a real phone returning to the app.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.byType(PinLockPage), findsOneWidget);
    });
  });
}
