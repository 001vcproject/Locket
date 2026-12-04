import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/l10n/app_strings.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';
import 'sync_engine_test.dart';

/// A transport the test controls: sign-in / sign-up succeed unless
/// told to fail with a specific [SyncAuthException], so the page's
/// error mapping can be checked against the real transport's
/// messages (SupabaseTransport._authMessage) without a live call.
class SignUpFakeTransport implements SyncTransport {
  bool signedIn = false;
  int signInCalls = 0;
  int signUpCalls = 0;
  SyncAuthException? failSignInWith;
  SyncAuthException? failSignUpWith;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  RealtimeSyncSource? get realtimeSource => null;

  @override
  Future<bool> isSignedIn() async => signedIn;

  @override
  Future<String?> currentUserEmail() async =>
      signedIn ? 'owner@example.com' : null;

  @override
  Future<void> signIn(String email, String password) async {
    signInCalls++;
    if (failSignInWith != null) throw failSignInWith!;
    signedIn = true;
  }

  @override
  Future<void> signUp(String email, String password) async {
    signUpCalls++;
    if (failSignUpWith != null) throw failSignUpWith!;
    signedIn = true;
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
  }

  @override
  Future<List<SyncRow>> fetchAll() async => [];

  @override
  Future<void> upsert(List<SyncRow> rows) async {}
}

void main() {
  Future<SyncController> pumpPage(
    WidgetTester tester, {
    required SignUpFakeTransport transport,
    String locale = 'en',
  }) async {
    final controller = SyncController(
      transport: transport,
      backend: MemoryBackend(),
      connectivityEnabled: false,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SyncPage(controller: controller, locale: locale),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    return controller;
  }

  Future<void> fillAuthForm(WidgetTester tester) async {
    await tester.enterText(
      find.byType(TextFormField).first,
      'owner@example.com',
    );
    await tester.enterText(
      find.byType(TextFormField).last,
      'secret123',
    );
  }

  Future<void> switchToSignUp(WidgetTester tester, String locale) async {
    await tester.tap(find.text(AppStrings.t('syncNoAccount', locale)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  group('sign-up mode toggle (R-097)', () {
    testWidgets('the page starts in sign-in mode and switches to '
        'sign-up mode and back', (tester) async {
      final transport = SignUpFakeTransport();
      await pumpPage(tester, transport: transport);

      // Sign-in mode: the button signs in, the link offers sign-up.
      expect(find.text('Sign in'), findsOneWidget);
      expect(
        find.text("Don't have an account? Create one"),
        findsOneWidget,
      );
      expect(find.text('Create account'), findsNothing);

      await switchToSignUp(tester, 'en');
      expect(find.text('Create account'), findsOneWidget);
      expect(find.text('Already have an account? Sign in'), findsOneWidget);
      expect(find.text('Sign in'), findsNothing);

      await tester.tap(find.text('Already have an account? Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Sign in'), findsOneWidget);
      expect(
        find.text("Don't have an account? Create one"),
        findsOneWidget,
      );
      expect(transport.signInCalls, 0);
      expect(transport.signUpCalls, 0);
    });

    testWidgets('the toggle reads clearly in Persian too', (tester) async {
      final transport = SignUpFakeTransport();
      await pumpPage(tester, transport: transport, locale: 'fa');

      expect(find.text('ورود'), findsOneWidget);
      await switchToSignUp(tester, 'fa');
      expect(find.text('ساخت حساب'), findsOneWidget);
      expect(find.text('حساب دارید؟ وارد شوید'), findsOneWidget);
    });
  });

  group('sign-up success (R-097)', () {
    testWidgets('sign-up signs the user in and shows the status card',
        (tester) async {
      final transport = SignUpFakeTransport();
      final controller = await pumpPage(tester, transport: transport);

      await switchToSignUp(tester, 'en');
      await fillAuthForm(tester);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(transport.signUpCalls, 1);
      expect(transport.signInCalls, 0);
      expect(controller.signedIn, isTrue);
      expect(controller.email, 'owner@example.com');
      // The signed-in status card, exactly as after a sign-in.
      // ('Signed in as' is a RichText span, so the email text and
      // the Sync button are the stable finders here.)
      expect(find.text('owner@example.com'), findsOneWidget);
      expect(find.text('Sync now'), findsOneWidget);
    });

    test('controller.signUp signs in and runs a sync', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);

      await controller.signUp('owner@example.com', 'secret123');

      expect(controller.signedIn, isTrue);
      expect(controller.email, 'owner@example.com');
      expect(transport.fetchCalls, greaterThanOrEqualTo(1));
    });
  });

  group('sign-up validation (R-097)', () {
    testWidgets('an invalid email is rejected before any sign-up call',
        (tester) async {
      final transport = SignUpFakeTransport();
      await pumpPage(tester, transport: transport);

      await switchToSignUp(tester, 'en');
      await tester.enterText(
        find.byType(TextFormField).first,
        'not-an-email',
      );
      await tester.enterText(
        find.byType(TextFormField).last,
        'secret123',
      );
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(transport.signUpCalls, 0);
      expect(find.text(AppStrings.t('invalidEmail', 'en')), findsOneWidget);
    });

    testWidgets('a short password is rejected before any sign-up call',
        (tester) async {
      final transport = SignUpFakeTransport();
      await pumpPage(tester, transport: transport);

      await switchToSignUp(tester, 'en');
      await tester.enterText(
        find.byType(TextFormField).first,
        'owner@example.com',
      );
      await tester.enterText(find.byType(TextFormField).last, '12345');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();

      expect(transport.signUpCalls, 0);
      expect(
        find.text(AppStrings.t('syncPasswordTooShort', 'en')),
        findsOneWidget,
      );
    });
  });

  group('sign-up failures (R-097)', () {
    testWidgets('a generic failure shows the sign-up error, not the '
        'sign-in error', (tester) async {
      final transport = SignUpFakeTransport()
        ..failSignUpWith =
            SyncAuthException('Could not create the account.');
      final controller = await pumpPage(tester, transport: transport);

      await switchToSignUp(tester, 'en');
      await fillAuthForm(tester);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(controller.signedIn, isFalse);
      expect(
        find.text(AppStrings.t('syncSignUpFailed', 'en')),
        findsOneWidget,
      );
      expect(find.text(AppStrings.t('syncSignInFailed', 'en')), findsNothing);
    });

    testWidgets('a closed-registration failure shows the closed '
        'message from the transport mapping', (tester) async {
      final transport = SignUpFakeTransport()
        ..failSignUpWith =
            SyncAuthException('Sign-ups are closed on this project.');
      await pumpPage(tester, transport: transport);

      await switchToSignUp(tester, 'en');
      await fillAuthForm(tester);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // The exact wording of the transport's signup_disabled
      // mapping, only localized. In English the localized text is
      // the same string as the transport's message, so the "never
      // raw English" check lives in the Persian test below.
      expect(
        find.text(AppStrings.t('syncSignUpClosed', 'en')),
        findsOneWidget,
      );
    });

    testWidgets('a closed-registration failure is localized in '
        'Persian too', (tester) async {
      final transport = SignUpFakeTransport()
        ..failSignUpWith =
            SyncAuthException('Sign-ups are closed on this project.');
      await pumpPage(tester, transport: transport, locale: 'fa');

      await switchToSignUp(tester, 'fa');
      await fillAuthForm(tester);
      await tester.tap(find.text('ساخت حساب'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(
        find.text(AppStrings.t('syncSignUpClosed', 'fa')),
        findsOneWidget,
      );
      expect(find.text('Sign-ups are closed on this project.'),
          findsNothing);
    });

    testWidgets('an already-registered email tells the user to sign '
        'in instead', (tester) async {
      final transport = SignUpFakeTransport()
        ..failSignUpWith = SyncAuthException(
          'An account with this email already exists. Sign in instead.',
        );
      final controller = await pumpPage(tester, transport: transport);

      await switchToSignUp(tester, 'en');
      await fillAuthForm(tester);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(controller.signedIn, isFalse);
      expect(
        find.text(AppStrings.t('syncSignUpExists', 'en')),
        findsOneWidget,
      );
    });

    testWidgets('switching modes clears a stale error banner',
        (tester) async {
      final transport = SignUpFakeTransport()
        ..failSignUpWith =
            SyncAuthException('Could not create the account.');
      await pumpPage(tester, transport: transport);

      await switchToSignUp(tester, 'en');
      await fillAuthForm(tester);
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(
        find.text(AppStrings.t('syncSignUpFailed', 'en')),
        findsOneWidget,
      );

      await tester.tap(find.text('Already have an account? Sign in'));
      await tester.pumpAndSettle();
      expect(
        find.text(AppStrings.t('syncSignUpFailed', 'en')),
        findsNothing,
      );
      expect(find.text('Sign in'), findsOneWidget);
    });
  });

  group('sign-in regression (R-097)', () {
    testWidgets('sign-in still works exactly as before', (tester) async {
      final transport = SignUpFakeTransport();
      final controller = await pumpPage(tester, transport: transport);

      await fillAuthForm(tester);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(transport.signInCalls, 1);
      expect(transport.signUpCalls, 0);
      expect(controller.signedIn, isTrue);
      expect(find.text('owner@example.com'), findsOneWidget);
      expect(find.text('Sync now'), findsOneWidget);
    });

    testWidgets('a failed sign-in still shows the sign-in error',
        (tester) async {
      final transport = SignUpFakeTransport()
        ..failSignInWith = SyncAuthException('Wrong email or password.');
      final controller = await pumpPage(tester, transport: transport);

      await fillAuthForm(tester);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(controller.signedIn, isFalse);
      expect(
        find.text(AppStrings.t('syncSignInFailed', 'en')),
        findsOneWidget,
      );
      expect(find.text(AppStrings.t('syncSignUpFailed', 'en')), findsNothing);
    });
  });
}
