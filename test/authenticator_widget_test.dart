import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Widget tests for the Authenticator section (R-059): empty state,
/// code display with Latin digits, countdown, tap-to-copy, the manual
/// add/edit/delete flows, and locale behaviour (R-055).
void main() {
  late MemoryBackend backend;
  late InMemorySecretVault vault;
  late AuthenticatorStore store;
  String? clipboard;

  /// Fixed clock: 2009-02-13 23:31:30 UTC (an RFC 6238 vector time).
  var now = DateTime.fromMillisecondsSinceEpoch(1234567890 * 1000);
  DateTime clock() => now;

  const secret = 'JBSWY3DPEHPK3PXP';

  setUp(() {
    backend = MemoryBackend();
    vault = InMemorySecretVault();
    store = AuthenticatorStore(backend: backend, vault: vault);
    clipboard = null;
    now = DateTime.fromMillisecondsSinceEpoch(1234567890 * 1000);
  });

  /// Mocks the clipboard channel so copy actions can be verified
  /// without platform plugins.
  void mockClipboard(WidgetTester tester) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            final args = call.arguments as Map;
            clipboard = args['text'] as String?;
          }
          return null;
        });
  }

  String expectedCode({int digits = 6}) {
    return generateTotp(
      TotpConfig(secret: decodeBase32(secret), digits: digits),
      now,
    );
  }

  Future<void> pumpPage(
    WidgetTester tester, {
    String locale = 'en',
    bool isActive = false,
  }) async {
    mockClipboard(tester);
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: AuthenticatorPage(
          locale: locale,
          store: store,
          clock: clock,
          isActive: isActive,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> addAccount({
    String issuer = 'GitHub',
    String account = 'meelad@example.com',
    String secretText = secret,
    int digits = 6,
    int period = 30,
  }) async {
    await store.addAccount(
      issuer: issuer,
      accountName: account,
      secretText: secretText,
      digits: digits,
      period: period,
    );
  }

  testWidgets('empty state offers adding the first account', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);

    expect(find.text('No authenticator accounts yet.'), findsOneWidget);
    expect(find.text('Add account'), findsOneWidget);
    expect(find.text('Scan QR code'), findsNothing);
    // One add action only (owner request 2026-12-07): the header
    // button. There is no floating button anymore.
    expect(find.byType(FloatingActionButton), findsNothing);
  });

  testWidgets('shows the current code grouped, Latin digits, LTR', (
    WidgetTester tester,
  ) async {
    await addAccount();
    await pumpPage(tester);

    // R-130: the code is masked until tapped; the tap reveals it for
    // about ten seconds, and the auto-hide timer must be drained at
    // the end so no timer outlives the test.
    expect(find.text('••••••'), findsOneWidget);
    await tester.tap(find.text('••••••'));
    await tester.pump();

    final code = expectedCode();
    final grouped = '${code.substring(0, 3)} ${code.substring(3)}';
    expect(find.text(grouped), findsOneWidget);
    // The code is an identifier: no Persian digits anywhere on the
    // card, and the code is laid out left-to-right.
    expect(find.textContaining(RegExp(r'[۰-۹]')), findsNothing);
    final directionality = tester.widget<Directionality>(
      find
          .ancestor(
            of: find.text(grouped),
            matching: find.byType(Directionality),
          )
          .first,
    );
    expect(directionality.textDirection, TextDirection.ltr);

    // The reveal hides itself again after about ten seconds.
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('••••••'), findsOneWidget);
    expect(find.text(grouped), findsNothing);
  });

  testWidgets('shows the countdown seconds for the current period', (
    WidgetTester tester,
  ) async {
    await addAccount();
    await pumpPage(tester);

    // At 23:31:30 the 30-second period just started: 30 seconds left.
    expect(find.text('30'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsWidgets);
  });

  testWidgets('8-digit accounts show eight digits', (
    WidgetTester tester,
  ) async {
    await addAccount(digits: 8);
    await pumpPage(tester);

    // R-130: tap to reveal, then drain the auto-hide timer.
    await tester.tap(find.text('••••••'));
    await tester.pump();
    final code = expectedCode(digits: 8);
    expect(code.length, 8);
    expect(
      find.text('${code.substring(0, 4)} ${code.substring(4)}'),
      findsOneWidget,
    );
    await tester.pump(const Duration(seconds: 11));
    expect(find.text('••••••'), findsOneWidget);
  });

  testWidgets('tap-to-copy copies the ungrouped code', (
    WidgetTester tester,
  ) async {
    await addAccount();
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.copy));
    await tester.pump();
    expect(clipboard, expectedCode());
    // R-142: the copy confirms with a check on the button itself, no
    // snackbar.
    expect(find.byIcon(Icons.check), findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    // Let the clipboard auto-clear timer (S-S3) fire.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('manual add flow saves an account and shows its code', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Add account'), findsWidgets);

    // Fields in sheet order: issuer, account, secret, period.
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'GitHub');
    await tester.enterText(fields.at(1), 'meelad@example.com');
    await tester.enterText(fields.at(2), secret);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final code = expectedCode();
    // R-130: the saved account's code is masked on first paint; tap
    // to reveal, assert, then drain the auto-hide timer.
    await tester.tap(find.text('••••••'));
    await tester.pump();
    expect(
      find.text('${code.substring(0, 3)} ${code.substring(3)}'),
      findsOneWidget,
    );
    expect(find.text('GitHub'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
  });

  testWidgets('manual add rejects an invalid secret', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(1), 'meelad@example.com');
    await tester.enterText(fields.at(2), 'NOT!BASE32');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // The sheet stays open with the validation error; nothing saved.
    expect(find.text('Add account'), findsWidgets);
    expect(
      find.text('Enter a valid secret: letters A–Z and digits 2–7.'),
      findsOneWidget,
    );
    expect(await store.loadAccounts(), isEmpty);
  });

  testWidgets('edit changes the issuer and keeps the secret', (
    WidgetTester tester,
  ) async {
    await addAccount();
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.edit_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Edit account'), findsWidgets);
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'GitHub Inc.');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('GitHub Inc.'), findsOneWidget);
    expect(
      await store.readSecret((await store.loadAccounts()).first.id),
      secret,
    );
  });

  testWidgets('delete asks for confirmation and removes the account', (
    WidgetTester tester,
  ) async {
    await addAccount();
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('Delete account'), findsWidgets);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('No authenticator accounts yet.'), findsOneWidget);
    expect(await store.loadAccounts(), isEmpty);
  });

  testWidgets('deleting an account offers undo and puts it back (U-N1)', (
    WidgetTester tester,
  ) async {
    await addAccount();
    await pumpPage(tester);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(find.text('Account deleted.'), findsOneWidget);
    expect(find.text('Undo'), findsOneWidget);
    expect(await store.loadAccounts(), isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(find.text('meelad@example.com'), findsOneWidget);
    expect(await store.loadAccounts(), hasLength(1));
    // Drain the undo snackbar timer.
    await tester.pump(const Duration(seconds: 6));
  });

  testWidgets('code refreshes when the period changes', (
    WidgetTester tester,
  ) async {
    await addAccount();
    // Start one second before the period boundary (23:31:59), so a
    // two-second move crosses it.
    now = DateTime.fromMillisecondsSinceEpoch(1234567919 * 1000);
    // The ticker runs only when the tab is active; drive it with
    // explicit pumps instead of pumpAndSettle.
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: AuthenticatorPage(
          locale: 'en',
          store: store,
          clock: clock,
          isActive: true,
        ),
      ),
    );
    await tester.pump();
    // R-130: reveal the code first, so the refresh can be seen.
    await tester.tap(find.text('••••••'));
    await tester.pump();
    final firstCode = expectedCode();
    expect(
      find.text('${firstCode.substring(0, 3)} ${firstCode.substring(3)}'),
      findsOneWidget,
    );

    // Move the clock past the period boundary and let the ticker fire.
    now = now.add(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 2));
    final secondCode = expectedCode();
    expect(secondCode, isNot(firstCode));
    expect(
      find.text('${secondCode.substring(0, 3)} ${secondCode.substring(3)}'),
      findsOneWidget,
    );
    // Drain the reveal timer (10 s from the reveal, already past
    // here) so nothing stays pending.
    await tester.pump(const Duration(seconds: 12));
  });

  testWidgets('Persian mode keeps codes Latin, countdown localized', (
    WidgetTester tester,
  ) async {
    await addAccount();
    await pumpPage(tester, locale: 'fa');

    // R-130: tap to reveal — the revealed code stays Latin.
    await tester.tap(find.text('••••••'));
    await tester.pump();
    final code = expectedCode();
    final grouped = '${code.substring(0, 3)} ${code.substring(3)}';
    expect(find.text(grouped), findsOneWidget);
    // The countdown number follows the locale: 30 becomes ۳۰.
    expect(find.text('۳۰'), findsOneWidget);
    expect(find.text('30'), findsNothing);
    // The section title is Persian.
    expect(find.text('احراز هویت'), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
  });
}
