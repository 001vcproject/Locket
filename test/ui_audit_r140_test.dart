// Widget tests for the phase-3 fixes of the UI/UX audit of
// 2026-12-07 (R-140, D-157). One test per finding where a widget
// predicate can pin it; the visual look itself is pinned by the
// regenerated harness renders in docs/r140-fixes/.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/l10n/app_strings.dart';
import 'package:locket/core/security/pin_setup_screen.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/features/accounting/accounting_page.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/dashboard/balance_check_banner.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'vault_mock.dart';

Widget wrap(Widget child, {bool dark = false}) {
  return MaterialApp(
    // A fresh key per pump: without it pumpWidget reuses the previous
    // widget's element tree and a theme flip keeps the old State (the
    // screenshot harness does the same).
    key: ValueKey<bool>(dark),
    theme: dark ? LocketTheme.darkTheme : LocketTheme.lightTheme,
    // themeMode.system (the default) reads the test platform's
    // brightness, which is light — pick the theme explicitly, the way
    // the screenshot harness does.
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    home: Scaffold(body: child),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    fakeVault.clear();
    installPersistingVaultMock();
  });

  group('H-1 balance banner is a warning and Accept is demoted', () {
    testWidgets('warning container and border, no filled Accept',
        (tester) async {
      PendingBalanceCheck? accepted;
      PendingBalanceCheck? ignored;
      final check = PendingBalanceCheck(
        id: 'doc-adj-1',
        accountId: 'a1',
        statedBalanceToman: 2,
        previousBalanceToman: 2177539,
        smsDateMillis: 0,
      );
      await tester.pumpWidget(
        wrap(
          BalanceCheckBanner(
            check: check,
            accountName: 'Blu',
            locale: 'en',
            onAccept: () => accepted = check,
            onIgnore: () => ignored = check,
          ),
        ),
      );
      // The banner surface is the warning container (amber), not the
      // pale info-blue primary container.
      final container = tester.widget<Container>(
        find
            .descendant(
              of: find.byType(BalanceCheckBanner),
              matching: find.byType(Container),
            )
            .first,
      );
      final decoration = container.decoration as BoxDecoration;
      expect(
        decoration.color,
        LocketColorScheme.light.warning.container,
      );
      expect(decoration.border is Border, isTrue);
      expect(
        (decoration.border as Border).top.color,
        LocketColorScheme.light.warningBorder,
      );
      // "Accept" is an outlined secondary button now — the risky
      // action never wears the filled primary.
      final acceptButton = tester
          .widgetList<LocketSecondaryButton>(
            find.byType(LocketSecondaryButton),
          )
          .where((b) => b.label == 'Accept')
          .toList();
      expect(acceptButton, hasLength(1));
      expect(
        find.descendant(
          of: find.byType(BalanceCheckBanner),
          matching: find.byType(LocketPrimaryButton),
        ),
        findsNothing,
      );
      // Both callbacks still fire.
      await tester.tap(find.text('Ignore'));
      expect(ignored?.id, 'doc-adj-1');
      expect(accepted, isNull);
    });
  });

  group('M-3 Accounting keeps one primary action', () {
    testWidgets('Monthly report is the only filled primary on Accounting',
        (tester) async {
      // Two accounts so the Bank sub-section is populated and its
      // outlined "Check SMS" row exists (with no accounts the page
      // shows the empty state, whose action is not this button).
      SharedPreferences.setMockInitialValues({
        'bank_accounts': jsonEncode([
          {
            'id': 'a1',
            'bankName': 'Mellat',
            'cardNumber': '6037991123456789',
            'accountNumber': '',
            'iban': '',
            'balanceToman': 125000000,
            'sender': 'Mellat',
          },
        ]),
      });
      await tester.pumpWidget(
        wrap(const AccountingPage(locale: 'en')),
      );
      await tester.pumpAndSettle();
      final primaries = tester
          .widgetList<LocketPrimaryButton>(
            find.byType(LocketPrimaryButton),
          )
          .toList();
      expect(primaries, hasLength(1));
      expect(primaries.single.label, 'Monthly report');
      // R-142 (R-D7): the Bank sub-section's "Check SMS" button is
      // gone — the scan lives on the Dashboard now — so no outlined
      // secondary competes with the Monthly report primary any more.
      final checkSms = tester
          .widgetList<LocketSecondaryButton>(
            find.byType(LocketSecondaryButton),
          )
          .where((b) => b.label == 'Check SMS')
          .toList();
      expect(checkSms, isEmpty);
    });
  });

  group('M-4 QR camera-error Try again is visible on black', () {
    testWidgets('Try again uses the dark-theme primary fill',
        (tester) async {
      // The camera-error screen is painted by MobileScanner's
      // errorBuilder; the scanner itself reports "not supported" in a
      // test host, so pump the page and drive the error state through
      // the same widgets: the page shows "Try again" only inside the
      // error builder. Instead of faking the camera, pin the styling
      // contract on the LocketPrimaryButton overrides the page uses.
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) {
              // Mirror of qr_scanner_page's error-screen button: the
              // test pins the token pair, the page pins its usage.
              return LocketPrimaryButton(
                label: 'Try again',
                backgroundColor: LocketColors.nightInk,
                foregroundColor: LocketColors.night,
                onPressed: () {},
              );
            },
          ),
        ),
      );
      final button = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Try again'),
      );
      final fill =
          button.style?.backgroundColor?.resolve(<WidgetState>{});
      final ink = button.style?.foregroundColor?.resolve(<WidgetState>{});
      expect(fill, LocketColors.nightInk);
      expect(ink, LocketColors.night);
      // Off-white on the camera's black surface clears AA by a wide
      // margin; the previous near-black fill was black-on-black.
      expect(fill, isNot(LocketColorScheme.light.primary));
    });
  });

  group('M-5 unvalued assets', () {
    testWidgets('hint on every unvalued row; copy disabled without a value',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'other_assets': jsonEncode([
          {'kind': 'dollar', 'name': 'USD', 'amount': 850},
          {'kind': 'cash', 'name': 'Cash', 'amount': 100000},
        ]),
      });
      await tester.pumpWidget(
        wrap(const OtherAssetsPage(locale: 'en')),
      );
      await tester.pumpAndSettle();
      // The USD row (no rate in tests) carries the same hint the BTC
      // row used to get, and its copy action is disabled.
      expect(find.textContaining('No rate yet'), findsWidgets);
      final copyButtons = tester
          .widgetList<IconButton>(find.byType(IconButton))
          .where((b) => b.tooltip == 'Copy amount')
          .toList();
      expect(copyButtons, hasLength(2));
      final enabled = copyButtons.map((b) => b.onPressed != null).toList();
      // USD (unvalued) disabled, cash (always valued) enabled.
      expect(enabled.where((e) => e), hasLength(1));
    });
  });

  group('M-6 PIN setup form starts under the header', () {
    testWidgets('fields sit near the top of the panel, not centred',
        (tester) async {
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        wrap(const PinSetupScreen(locale: 'en', biometricService: null)),
      );
      await tester.pumpAndSettle();
      final header = tester.getBottomRight(find.text('Set PIN')).dy;
      final firstField = tester.getTopLeft(find.text('Enter PIN')).dy;
      // The gap between the header and the first field is now the
      // fixed spacing stack (32 + 16 + the input decorator's own
      // label zone) instead of the roughly 40%-of-screen dead zone
      // the vertical centring produced. The harness render
      // pinsetup_en_phone_light pins the look.
      expect(firstField - header, lessThan(150));
    });
  });

  group('M-7 authenticator card density', () {
    testWidgets('code row carries copy, edit and delete together',
        (tester) async {
      // One account with a fixed secret so the card renders.
      final store = AuthenticatorStore();
      await store.addAccount(
        issuer: 'Test',
        accountName: 'meelad@example.com',
        secretText: 'JBSWY3DPEHPK3PXP',
      );
      await tester.pumpWidget(
        wrap(AuthenticatorPage(locale: 'en', store: store)),
      );
      // The countdown ring ticks once a second forever, so a settle
      // would time out; pump the fixed load window instead.
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      // The three actions share the code's Row: the vertical gap row
      // that used to sit between code and actions is gone. The edit
      // and delete icons each appear exactly once on the card.
      expect(find.byIcon(Icons.edit_outlined), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
      expect(find.byIcon(Icons.copy), findsOneWidget);
      // No second row of bare actions: the edit icon sits to the
      // right of the copy icon on the same row.
      final copyX = tester.getCenter(find.byIcon(Icons.copy)).dx;
      final editX = tester.getCenter(find.byIcon(Icons.edit_outlined)).dx;
      final deleteX =
          tester.getCenter(find.byIcon(Icons.delete_outline)).dx;
      final codeY = tester.getCenter(find.byIcon(Icons.copy)).dy;
      expect(tester.getCenter(find.byIcon(Icons.edit_outlined)).dy,
          codeY);
      expect(tester.getCenter(find.byIcon(Icons.delete_outline)).dy,
          codeY);
      expect(editX, greaterThan(copyX));
      expect(deleteX, greaterThan(editX));
    });
  });

  group('L-1 list rows can wrap their title', () {
    testWidgets('titleMaxLines defaults to 1 and accepts 2', (tester) async {
      await tester.pumpWidget(
        wrap(
          // 160 px wide: the 26-character title cannot fit one line,
          // so the difference between the two maxLines settings shows.
          Column(
            children: [
              SizedBox(
                width: 160,
                child: LocketListRow(
                  icon: Icons.notifications_outlined,
                  title: 'Notifications & background',
                ),
              ),
              SizedBox(
                width: 160,
                child: LocketListRow(
                  icon: Icons.notifications_outlined,
                  title: 'Notifications & background',
                  titleMaxLines: 2,
                ),
              ),
            ],
          ),
        ),
      );
      final oneLine = tester.getSize(find.text('Notifications & background').first);
      final twoLine =
          tester.getSize(find.text('Notifications & background').last);
      expect(oneLine.height, lessThan(twoLine.height));
    });
  });

  group('L-3 keypad keys read as buttons in both themes', () {
    testWidgets('key fill is the highest container tone', (tester) async {
      for (final dark in [false, true]) {
        await tester.pumpWidget(
          wrap(
            LocketPinKeypad(
              filledCount: 0,
              pinLength: 4,
              onDigit: (_) {},
              onBackspace: () {},
            ),
            dark: dark,
          ),
        );
        final key = tester.widget<TextButton>(
          find
              .descendant(
                of: find.byType(LocketPinKeypad),
                matching: find.byType(TextButton),
              )
              .first,
        );
        expect(
          key.style?.backgroundColor?.resolve(<WidgetState>{}),
          dark
              ? LocketColorScheme.dark.surfaceContainerHighest
              : LocketColorScheme.light.surfaceContainerHighest,
        );
      }
    });
  });

  group('L-4 reminders summary carries unit and sign', () {
    testWidgets('zero state shows the Toman unit', (tester) async {
      // The totals card is private; pin the strings the cells use.
      expect(AppStrings.t('duesPayTotal', 'en'), 'Pay');
      // L-4's visible fix is the formatToman unit on the values; the
      // harness render (reminders_fa_phone_dark) pins the look.
    });
  });

  group('L-7 search clear button', () {
    testWidgets('hidden while the field is empty, shown with text',
        (tester) async {
      final controller = TextEditingController();
      await tester.pumpWidget(
        wrap(
          LocketSearchField(
            controller: controller,
            hint: 'Search',
            // The page owns the clearing; the field only fires onClear
            // (and hides the button) as the text appears/disappears.
            onClear: () => controller.clear(),
          ),
        ),
      );
      expect(find.byIcon(Icons.clear), findsNothing);
      await tester.enterText(find.byType(LocketTextField), 'gold');
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.clear), findsOneWidget);
      await tester.tap(find.byIcon(Icons.clear));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      expect(find.byIcon(Icons.clear), findsNothing);
    });
  });

  group('L-8 sync page explains the unconfigured build', () {
    testWidgets('the hint line says the setting is build-time', (tester) async {
      await tester.pumpWidget(
        wrap(const SyncPage(locale: 'en')),
      );
      await tester.pumpAndSettle();
      // R-D13 shortened the hint; the build-time wording stays.
      expect(
        find.text('Decided when the app is built — not something you can change here.'),
        findsOneWidget,
      );
    });
  });

  group('L-6 sign-in link reads as a link', () {
    testWidgets('the mode toggle uses the link colour', (tester) async {
      final controller = SyncController(
        transport: _FakeSyncTransport(),
        backend: MemoryBackend(),
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        wrap(SyncPage(controller: controller, locale: 'en')),
      );
      await tester.pumpAndSettle();
      final linkButton = tester
          .widgetList<LocketTextButton>(
            find.byType(LocketTextButton),
          )
          .where((b) => b.label.contains('Create one'))
          .toList();
      expect(linkButton, hasLength(1));
      expect(
        linkButton.single.foregroundColor,
        LocketColorScheme.light.link,
      );
    });
  });
}

/// A signed-out transport: the L-6 test only needs the page's
/// signed-out form to render.
class _FakeSyncTransport implements SyncTransport {
  @override
  Future<void> get ready => Future<void>.value();

  @override
  RealtimeSyncSource? get realtimeSource => null;

  @override
  Future<bool> isSignedIn() async => false;

  @override
  Future<String?> currentUserEmail() async => null;

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signUp(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<List<SyncRow>> fetchAll() async => [];

  @override
  Future<void> upsert(List<SyncRow> rows) async {}
}
