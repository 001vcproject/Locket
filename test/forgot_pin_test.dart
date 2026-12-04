import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/security/pin_lock.dart';
import 'package:locket/core/security/pin_recovery.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:material_ui/material_ui.dart';

import 'vault_mock.dart';

/// Fake of [SyncTransport] with per-account passwords, so the recovery
/// proof can be tested exactly: the right password, a wrong password,
/// a different account, a fresh account with no rows, and a dead
/// network. Messages copy the real transport's so the service's
/// offline/wrong-credentials split is genuinely exercised.
class FakeRecoveryTransport implements SyncTransport {
  FakeRecoveryTransport({
    this.signedInEmail,
    Map<String, String>? accounts,
    List<SyncRow>? rows,
    this.failNetwork = false,
    this.signInThrowsMessage,
    this.throwUnexpected = false,
  })  : accounts = accounts ??
            const {'owner@example.com': 'owner-password'},
        rows = rows ??
            [
              const SyncRow(
                entity: 'asset',
                id: 'a1',
                payload: {'name': 'Cash'},
                updatedAtMs: 1,
              ),
            ];

  String? signedInEmail;
  final Map<String, String> accounts;
  final List<SyncRow> rows;
  bool failNetwork;

  /// When set, signIn throws a [SyncAuthException] with exactly this
  /// message, so the offline/wrong-credentials split can be tested
  /// against wordings other than the real transport's.
  final String? signInThrowsMessage;

  /// When true, signIn throws a raw (non-auth) error, as a transport
  /// failure outside the sign-in call would.
  final bool throwUnexpected;
  int signInCalls = 0;

  @override
  RealtimeSyncSource? get realtimeSource => null;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  Future<bool> isSignedIn() async => signedInEmail != null;

  @override
  Future<String?> currentUserEmail() async => signedInEmail;

  @override
  Future<void> signIn(String email, String password) async {
    signInCalls++;
    if (throwUnexpected) {
      throw StateError('transport blew up');
    }
    if (signInThrowsMessage != null) {
      throw SyncAuthException(signInThrowsMessage!);
    }
    if (failNetwork) {
      throw SyncAuthException('Could not sign in. Check the connection.');
    }
    if (accounts[email] != password) {
      throw SyncAuthException('Wrong email or password.');
    }
    signedInEmail = email;
  }

  @override
  Future<void> signUp(String email, String password) async {
    accounts[email] = password;
    signedInEmail = email;
  }

  @override
  Future<void> signOut() async {
    signedInEmail = null;
  }

  @override
  Future<List<SyncRow>> fetchAll() async {
    if (failNetwork) {
      throw SyncTransportException('Could not read the data.');
    }
    return List<SyncRow>.of(rows);
  }

  @override
  Future<void> upsert(List<SyncRow> rows) async {}
}

void main() {
  group('PinRecoveryService', () {
    test('signed-in owner + right password succeeds', () async {
      var verified = false;
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
      );
      final service = PinRecoveryService(
        transport,
        onVerified: () async {
          verified = true;
        },
      );

      expect(
        await service.verifyOwner(
          'owner@example.com',
          'owner-password',
        ),
        PinRecoveryOutcome.success,
      );
      expect(transport.signedInEmail, 'owner@example.com');
      expect(verified, isTrue);
    });

    test('signed-in owner + wrong password fails and keeps the session',
        () async {
      var verified = false;
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
      );
      final service = PinRecoveryService(
        transport,
        onVerified: () async {
          verified = true;
        },
      );

      expect(
        await service.verifyOwner('owner@example.com', 'not-the-password'),
        PinRecoveryOutcome.wrongCredentials,
      );
      // The failed sign-in must not sign the owner out.
      expect(transport.signedInEmail, 'owner@example.com');
      expect(verified, isFalse);
    });

    test('a different email is refused without ever calling sign-in',
        () async {
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        accounts: {
          'owner@example.com': 'owner-password',
          'attacker@example.com': 'attacker-password',
        },
      );
      final service = PinRecoveryService(transport);

      expect(
        await service.verifyOwner(
          'attacker@example.com',
          'attacker-password',
        ),
        PinRecoveryOutcome.wrongAccount,
      );
      expect(transport.signInCalls, 0);
      expect(transport.signedInEmail, 'owner@example.com');
    });

    test('signed-out owner with synced rows succeeds', () async {
      final transport = FakeRecoveryTransport();
      final service = PinRecoveryService(transport);

      expect(
        await service.verifyOwner(
          'owner@example.com',
          'owner-password',
        ),
        PinRecoveryOutcome.success,
      );
      expect(transport.signedInEmail, 'owner@example.com');
    });

    test('a fresh account with no synced rows is refused and signed out',
        () async {
      final transport = FakeRecoveryTransport(
        accounts: {
          'owner@example.com': 'owner-password',
          'fresh@example.com': 'fresh-password',
        },
        rows: const [],
      );
      final service = PinRecoveryService(transport);

      expect(
        await service.verifyOwner('fresh@example.com', 'fresh-password'),
        PinRecoveryOutcome.noSyncedData,
      );
      // The temporary session is dropped again.
      expect(transport.signedInEmail, isNull);
    });

    test('signed-out + wrong password fails and stays signed out',
        () async {
      final transport = FakeRecoveryTransport();
      final service = PinRecoveryService(transport);

      expect(
        await service.verifyOwner('owner@example.com', 'wrong'),
        PinRecoveryOutcome.wrongCredentials,
      );
      expect(transport.signedInEmail, isNull);
    });

    test('a dead network reports offline, never success', () async {
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        failNetwork: true,
      );
      final service = PinRecoveryService(transport);

      expect(
        await service.verifyOwner(
          'owner@example.com',
          'owner-password',
        ),
        PinRecoveryOutcome.offline,
      );
      expect(transport.signedInEmail, 'owner@example.com');
    });

    test('offline is decided by connectivity, not the error wording',
        () async {
      // R-096 S-N04: the failure message carries no "connection"
      // wording at all, yet the device is offline — the outcome
      // must still be offline.
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        signInThrowsMessage: 'Something went wrong.',
      );
      final service = PinRecoveryService(
        transport,
        isOnline: () async => false,
      );

      expect(
        await service.verifyOwner(
          'owner@example.com',
          'owner-password',
        ),
        PinRecoveryOutcome.offline,
      );
    });

    test('an oddly worded failure is wrong credentials when online',
        () async {
      // R-096 S-N04: the same oddly worded failure with the device
      // online is an authentication failure, not an offline one.
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        signInThrowsMessage: 'Something went wrong.',
      );
      final service = PinRecoveryService(
        transport,
        isOnline: () async => true,
      );

      expect(
        await service.verifyOwner(
          'owner@example.com',
          'owner-password',
        ),
        PinRecoveryOutcome.wrongCredentials,
      );
    });

    test('when connectivity cannot answer, the message wording decides',
        () async {
      // The plugin check returns null (for example under test, where
      // no plugin is registered): the old wording fallback still
      // applies, so a "connection" message is offline and anything
      // else is wrong credentials.
      final offlineTransport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        signInThrowsMessage: 'Could not sign in. Check the connection.',
      );
      expect(
        await PinRecoveryService(
          offlineTransport,
          isOnline: () async => null,
        ).verifyOwner('owner@example.com', 'owner-password'),
        PinRecoveryOutcome.offline,
      );
      final authTransport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        signInThrowsMessage: 'Wrong email or password.',
      );
      expect(
        await PinRecoveryService(
          authTransport,
          isOnline: () async => null,
        ).verifyOwner('owner@example.com', 'owner-password'),
        PinRecoveryOutcome.wrongCredentials,
      );
    });

    test('ownerEmail returns the signed-in account, null when signed out',
        () async {
      expect(
        await PinRecoveryService(
          FakeRecoveryTransport(signedInEmail: 'owner@example.com'),
        ).ownerEmail(),
        'owner@example.com',
      );
      expect(
        await PinRecoveryService(FakeRecoveryTransport()).ownerEmail(),
        isNull,
      );
    });
  });

  group('LockScreen forgot-PIN flow', () {
    setUp(() {
      installPersistingVaultMock();
      fakeVault.clear();
    });

    Future<void> pumpLock(
      WidgetTester tester, {
      PinRecoveryService? recovery,
      required void Function() onUnlocked,
      String locale = 'en',
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(
            locale: locale,
            onUnlocked: onUnlocked,
            recoveryService: recovery,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> openSheet(WidgetTester tester) async {
      // The link sits below the keypad, off-screen in the 800x600
      // test window: scroll it into view first (the real screen
      // scrolls the same way).
      await tester.ensureVisible(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Forgot PIN?'));
      await tester.pumpAndSettle();
      expect(find.text('Reset PIN'), findsOneWidget);
    }

    testWidgets('no recovery service means no forgot-PIN link',
        (WidgetTester tester) async {
      await pumpLock(tester, onUnlocked: () {});
      expect(find.text('Forgot PIN?'), findsNothing);
    });

    testWidgets('a recovery service shows the forgot-PIN link',
        (WidgetTester tester) async {
      await pumpLock(
        tester,
        recovery: PinRecoveryService(
          FakeRecoveryTransport(signedInEmail: 'owner@example.com'),
        ),
        onUnlocked: () {},
      );
      expect(find.text('Forgot PIN?'), findsOneWidget);
    });

    testWidgets('wrong password keeps the app locked',
        (WidgetTester tester) async {
      var unlocked = false;
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
      );
      await pumpLock(
        tester,
        recovery: PinRecoveryService(transport),
        onUnlocked: () => unlocked = true,
      );
      await openSheet(tester);

      // The owner's email is prefilled and locked.
      expect(find.text('owner@example.com'), findsOneWidget);
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'not-the-password',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Sign-in failed. Please try again.'), findsOneWidget);
      expect(find.text('Reset PIN'), findsOneWidget);
      expect(unlocked, isFalse);
      expect(transport.signedInEmail, 'owner@example.com');
    });

    testWidgets(
        'a throwing recovery service shows an error and leaves the sheet usable',
        (WidgetTester tester) async {
      // R-096 C-S03: verifyOwner throwing used to leave _busy set
      // forever with no error shown, bricking the sheet on the lock
      // screen. The sheet must report the failure and re-enable.
      var unlocked = false;
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        throwUnexpected: true,
      );
      await pumpLock(
        tester,
        recovery: PinRecoveryService(transport),
        onUnlocked: () => unlocked = true,
      );
      await openSheet(tester);

      await tester.enterText(
        find.byType(TextFormField).at(1),
        'owner-password',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Could not reach the sync service. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(find.text('Reset PIN'), findsOneWidget);
      expect(unlocked, isFalse);
      // The sheet is usable again: a second tap reports the same
      // error instead of sitting disabled forever.
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Could not reach the sync service. Check your connection and try again.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('right password then a new PIN unlocks the app',
        (WidgetTester tester) async {
      var unlocked = false;
      // The old PIN is set first, so the test proves the new PIN
      // really replaces it (checked after unlock).
      await PinLock().setPin('1234');
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
      );
      await pumpLock(
        tester,
        recovery: PinRecoveryService(transport),
        onUnlocked: () => unlocked = true,
      );
      await openSheet(tester);

      await tester.enterText(
        find.byType(TextFormField).at(1),
        'owner-password',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(find.text('Choose a new PIN'), findsOneWidget);

      // Mismatched PINs do not unlock.
      await tester.enterText(
        find.byType(TextFormField).at(0),
        '5678',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        '8765',
      );
      await tester.tap(find.text('Set PIN'));
      await tester.pumpAndSettle();
      expect(find.text('PINs do not match.'), findsOneWidget);
      expect(unlocked, isFalse);

      // Matching PINs replace the old PIN and unlock.
      await tester.enterText(
        find.byType(TextFormField).at(1),
        '5678',
      );
      await tester.tap(find.text('Set PIN'));
      await tester.pumpAndSettle();
      expect(unlocked, isTrue);

      expect(await PinLock().verifyPin('5678'), isTrue);
      expect(await PinLock().verifyPin('1234'), isFalse);
    });

    testWidgets('a fresh account with no synced data cannot reset the PIN',
        (WidgetTester tester) async {
      var unlocked = false;
      final transport = FakeRecoveryTransport(
        accounts: {
          'owner@example.com': 'owner-password',
          'fresh@example.com': 'fresh-password',
        },
        rows: const [],
      );
      await pumpLock(
        tester,
        recovery: PinRecoveryService(transport),
        onUnlocked: () => unlocked = true,
      );
      await openSheet(tester);

      // No session: the email field is editable.
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'fresh@example.com',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'fresh-password',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'This account has no synchronized data, so it cannot prove it owns this device. Sign in with the account you use for sync.',
        ),
        findsOneWidget,
      );
      expect(find.text('Choose a new PIN'), findsNothing);
      expect(unlocked, isFalse);
      expect(transport.signedInEmail, isNull);
    });

    testWidgets('offline sign-in keeps the app locked',
        (WidgetTester tester) async {
      var unlocked = false;
      final transport = FakeRecoveryTransport(
        signedInEmail: 'owner@example.com',
        failNetwork: true,
      );
      await pumpLock(
        tester,
        recovery: PinRecoveryService(transport),
        onUnlocked: () => unlocked = true,
      );
      await openSheet(tester);

      await tester.enterText(
        find.byType(TextFormField).at(1),
        'owner-password',
      );
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Could not reach the sync service. Check your connection and try again.',
        ),
        findsOneWidget,
      );
      expect(unlocked, isFalse);
    });

    testWidgets('the sheet is bilingual (Persian)',
        (WidgetTester tester) async {
      await pumpLock(
        tester,
        recovery: PinRecoveryService(
          FakeRecoveryTransport(signedInEmail: 'owner@example.com'),
        ),
        onUnlocked: () {},
        locale: 'fa',
      );
      expect(find.text('رمز را فراموش کردید؟'), findsOneWidget);
      await tester.ensureVisible(find.text('رمز را فراموش کردید؟'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('رمز را فراموش کردید؟'));
      await tester.pumpAndSettle();
      expect(find.text('بازنشانی رمز'), findsOneWidget);
      expect(
        find.text(
          'با ایمیل و رمز عبور حساب همگام‌سازی خود وارد شوید تا ثابت شود خودتان هستید؛ سپس یک رمز جدید انتخاب کنید. داده‌ها و رمزهای شما دقیقاً همان‌طور که هستند باقی می‌مانند.',
        ),
        findsOneWidget,
      );
    });
  });
}
