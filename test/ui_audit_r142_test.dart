// Widget pins for the R-142 de-clutter round (R-D1..R-D15, D-160).
// One group per recommendation where a widget predicate can pin it;
// the visual look itself is pinned by the regenerated harness renders
// in docs/r142-declutter/.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/src/platform_flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/l10n/app_strings.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/security/pin_setup_screen.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/utils/session_notice.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/core/utils/balance_visibility.dart';
import 'package:locket/core/widgets/edit_sheet.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/qr_scanner_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/more/data_backup_page.dart';
import 'package:locket/features/more/notifications_settings_page.dart';
import 'package:locket/features/more/permissions_center_page.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/features/notifications/notification_service.dart';
import 'package:locket/features/notifications/notification_settings.dart';
import 'package:locket/features/reminders/dues.dart';
import 'package:locket/features/reminders/reminders_page.dart';
import 'package:locket/features/sms/bank_detector.dart';
import 'package:locket/features/sms/sms_service.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'test_channel_mocks.dart';
import 'vault_mock.dart' as vault_mock;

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

/// Minimal fake transport: the session is already restored and
/// sign-in always succeeds. No realtime source of its own.
class _FakeTransport implements SyncTransport {
  bool _signedIn = true;

  @override
  RealtimeSyncSource? get realtimeSource => null;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  Future<bool> isSignedIn() async => _signedIn;

  @override
  Future<String?> currentUserEmail() async =>
      _signedIn ? 'owner@example.com' : null;

  @override
  Future<void> signIn(String email, String password) async {
    _signedIn = true;
  }

  @override
  Future<void> signUp(String email, String password) async {
    _signedIn = true;
  }

  @override
  Future<void> signOut() async {
    _signedIn = false;
  }

  @override
  Future<List<SyncRow>> fetchAll() async => [];

  @override
  Future<void> upsert(List<SyncRow> rows) async {}
}

/// Controllable fake realtime source: the test emits states.
class _FakeRealtimeSource implements RealtimeSyncSource {
  final StreamController<SyncRow> _rowsController =
      StreamController<SyncRow>.broadcast();
  final StreamController<RealtimeState> _statesController =
      StreamController<RealtimeState>.broadcast();

  @override
  Stream<SyncRow> get rows => _rowsController.stream;

  @override
  Stream<RealtimeState> get states => _statesController.stream;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  void emitState(RealtimeState state) => _statesController.add(state);
}

void main() {
  group('R-D3 dead weight: one status pill', () {
    testWidgets('semantic pill keeps the sync pill colours and contrast', (
      tester,
    ) async {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final scheme = LocketColors.scheme(brightness);
        final pairs = {
          'success': scheme.success,
          'warning': scheme.warning,
          'error': scheme.error,
        };
        for (final entry in pairs.entries) {
          await tester.pumpWidget(
            wrap(
              LocketStatusPill(label: entry.key, semantic: entry.value),
              dark: brightness == Brightness.dark,
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text(entry.key), findsOneWidget);
          final pill = tester.widget<Container>(
            find.byWidgetPredicate(
              (widget) =>
                  widget is Container &&
                  widget.decoration is BoxDecoration &&
                  (widget.decoration as BoxDecoration).color ==
                      entry.value.container,
            ),
          );
          expect(
            (pill.decoration as BoxDecoration).color,
            entry.value.container,
          );
          // The documented sync-pill pairs clear 4.5:1 in both
          // themes (light 4.58 / 6.19 / 5.11, dark 7.62 / 7.97 /
          // 5.59); the fold must preserve them exactly.
          expect(
            contrastRatio(entry.value.onContainer, entry.value.container),
            greaterThanOrEqualTo(4.5),
          );
        }
      }
    });

    testWidgets('sync page renders the shared pill when live', (tester) async {
      final backend = MemoryBackend();
      final source = _FakeRealtimeSource();
      final controller = SyncController(
        transport: _FakeTransport(),
        backend: backend,
        connectivityEnabled: false,
        realtimeSource: source,
        realtimeDebounce: const Duration(milliseconds: 10),
      );
      addTearDown(controller.dispose);
      await controller.signIn('owner@example.com', 'password');
      source.emitState(RealtimeState.connected);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: SyncPage(controller: controller, locale: 'en'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LocketStatusPill), findsOneWidget);
      expect(find.text(AppStrings.t('syncRealtimeLive', 'en')), findsOneWidget);
    });

    testWidgets('senders count badge is not a chip', (tester) async {
      await tester.pumpWidget(
        wrap(
          DetectedSenderCard(
            candidate: DetectedSender(
              sender: 'Mellat',
              bankName: 'Mellat',
              sampleBody: 'sample',
              sampleDateMillis: 1000,
              messageCount: 3,
            ),
            locale: 'en',
            dateText: '2026/12/01 10:00',
            onConfirm: () {},
            onIgnore: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byWidgetPredicate(
          (widget) => widget.runtimeType.toString() == 'LocketChip',
        ),
        findsNothing,
      );
      expect(find.textContaining('3'), findsOneWidget);
      expect(find.textContaining('Messages'), findsOneWidget);
    });

    test('dynamic-prefix keys resolve after capitalization', () {
      // The construction sites build 'dueKind' + kind and 'coin' +
      // symbol with a lowercase suffix; the maps define the
      // capitalized names, so the lookup must use the capitalized
      // form or the raw key leaks into the UI.
      for (final kind in ['cheque', 'installment', 'loan', 'other', 'task']) {
        final key = 'dueKind${kind[0].toUpperCase()}${kind.substring(1)}';
        expect(AppStrings.t(key, 'en'), isNot(startsWith('dueKind')));
        expect(AppStrings.t(key, 'fa'), isNot(startsWith('dueKind')));
      }
      for (final symbol in ['emami', 'bahar', 'half', 'quarter']) {
        final key = 'coin${symbol[0].toUpperCase()}${symbol.substring(1)}';
        expect(AppStrings.t(key, 'en'), isNot(startsWith('coin')));
        expect(AppStrings.t(key, 'fa'), isNot(startsWith('coin')));
      }
      // dueStatus* has no construction site anywhere: the keys are
      // dead and must stay out of the maps.
      expect(AppStrings.t('dueStatusPaid', 'en'), 'dueStatusPaid');
      expect(AppStrings.t('dueStatusBounced', 'en'), 'dueStatusBounced');
    });
  });

  group('R-D1 feedback policy: no self-evident snackbars', () {
    testWidgets('copying an authenticator code flips the icon, no snackbar', (
      tester,
    ) async {
      final backend = MemoryBackend();
      final vault = InMemorySecretVault();
      final store = AuthenticatorStore(backend: backend, vault: vault);
      String? clipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
            if (call.method == 'Clipboard.setData') {
              clipboard = (call.arguments as Map)['text'] as String?;
            }
            return null;
          });
      await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: 'JBSWY3DPEHPK3PXP',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: AuthenticatorPage(
            locale: 'en',
            store: store,
            clock: () => DateTime.fromMillisecondsSinceEpoch(1234567890 * 1000),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(AppStrings.t('copyCode', 'en')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(clipboard, isNotNull);
      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      // The check flips back after ~1.5 s.
      await tester.pump(const Duration(seconds: 2));
      expect(find.byIcon(Icons.check), findsNothing);
      // Let the clipboard auto-clear timer (S-S3) fire so the test
      // ends with no pending timer.
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
    });

    Future<void> pumpDashboardWithPendingReason(
      WidgetTester tester,
      MemoryBackend backend, {
      bool failSaves = false,
    }) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      final ledger = LedgerStore(backend: backend);
      await ledger.saveDocuments([
        LedgerDocument(
          id: 'doc-1',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: 1000,
          description: 'Test',
          createdAtMillis: 1,
        ),
      ]);
      await ledger.enqueuePendingReason('doc-1');
      backend.failAllSaves = failSaves;
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: DashboardPage(
              locale: 'en',
              onNavigate: (_) {},
              ratesService: offlineRatesService(),
              ledgerStore: ledger,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('saving a reason closes the sheet with no snackbar', (
      tester,
    ) async {
      final backend = MemoryBackend();
      await pumpDashboardWithPendingReason(tester, backend);
      await tester.tap(find.text(AppStrings.t('addReason', 'en')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reason'),
        'Groceries',
      );
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('a failed reason save still shows the error snackbar', (
      tester,
    ) async {
      final backend = MemoryBackend();
      await pumpDashboardWithPendingReason(tester, backend, failSaves: true);
      await tester.tap(find.text(AppStrings.t('addReason', 'en')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Reason'),
        'Groceries',
      );
      await tester.tap(find.text('Save'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text(AppStrings.t('saveFailed', 'en')), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('deleting an asset still offers undo', (tester) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(wrap(const OtherAssetsPage(locale: 'en')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add asset'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'Wallet',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (Toman)'),
        '50000',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Wallet'), findsOneWidget);
      await tester.tap(find.byTooltip(AppStrings.t('moreActions', 'en')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.t('delete', 'en')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(AppStrings.t('delete', 'en')));
      await tester.pumpAndSettle();
      expect(find.byType(SnackBar), findsOneWidget);
      expect(find.text(AppStrings.t('undo', 'en')), findsOneWidget);
      // Undo puts the asset back.
      await tester.tap(find.text(AppStrings.t('undo', 'en')));
      await tester.pumpAndSettle();
      expect(find.text('Wallet'), findsOneWidget);
    });
  });

  group('R-D5 session-gated store error', () {
    setUp(SessionNotice.reset);

    testWidgets('two tabs in one run show the notice once', (tester) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => SessionNotice.showOnce(
                    context,
                    'syncErrorLocalRead',
                    'Cannot read local data.',
                  ),
                  child: const Text('Tab A'),
                ),
                TextButton(
                  onPressed: () => SessionNotice.showOnce(
                    context,
                    'syncErrorLocalRead',
                    'Cannot read local data.',
                  ),
                  child: const Text('Tab B'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.text('Tab A'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      await tester.tap(find.text('Tab B'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('a fresh run shows the notice again', (tester) async {
      await tester.pumpWidget(
        wrap(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => SessionNotice.showOnce(
                context,
                'syncErrorLocalRead',
                'Cannot read local data.',
              ),
              child: const Text('Show'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
      // A fresh app start re-arms the gate.
      SessionNotice.reset();
      await tester.tap(find.text('Show'));
      await tester.pump();
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('corrupt store on two dashboard loads shows one snackbar', (
      tester,
    ) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({'bank_accounts': '{bad json'});
      Future<void> pumpDashboard(int key) async {
        tester.view.physicalSize = const Size(400, 2000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(
          MaterialApp(
            theme: LocketTheme.lightTheme,
            home: Scaffold(
              body: DashboardPage(
                key: ValueKey(key),
                locale: 'en',
                onNavigate: (_) {},
                ratesService: offlineRatesService(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpDashboard(1);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        find.text(AppStrings.t('syncErrorLocalRead', 'en')),
        findsOneWidget,
      );
      await pumpDashboard(2);
      expect(find.byType(SnackBar), findsOneWidget);
    });
  });

  group('R-D2 chrome consistency: back affordance on pushed pages', () {
    Future<void> pumpPushed(WidgetTester tester, Widget page) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => page));
                  },
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    testWidgets('notifications settings shows a back button that pops', (
      tester,
    ) async {
      await pumpPushed(tester, const NotificationsSettingsPage(locale: 'en'));
      expect(find.byType(BackButton), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(find.text(AppStrings.t('notificationsTitle', 'en')), findsNothing);
    });

    testWidgets('permissions center shows a back button that pops', (
      tester,
    ) async {
      await pumpPushed(tester, const PermissionsCenterPage(locale: 'en'));
      expect(find.byType(BackButton), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(find.text(AppStrings.t('permissionsCenter', 'en')), findsNothing);
    });
  });

  group('R-D4 honest notification settings', () {
    testWidgets('price-alerts row is hidden until Phase 5 ships a producer', (
      tester,
    ) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        wrap(const NotificationsSettingsPage(locale: 'en')),
      );
      await tester.pumpAndSettle();
      expect(find.text(AppStrings.t('notifCategoryPrice', 'en')), findsNothing);
      // The other categories stay.
      expect(
        find.text(AppStrings.t('notifCategoryDues', 'en')),
        findsOneWidget,
      );
      expect(
        find.text(AppStrings.t('notifCategoryTransactions', 'en')),
        findsOneWidget,
      );
      expect(
        find.text(AppStrings.t('notifCategorySecurity', 'en')),
        findsOneWidget,
      );
    });

    test('priceAlertsEnabled still round-trips through the store', () async {
      final store = NotificationSettingsStore(backend: MemoryBackend());
      await store.save(const NotificationSettings(priceAlertsEnabled: false));
      final loaded = await store.load();
      expect(loaded.priceAlertsEnabled, isFalse);
      await store.save(const NotificationSettings(priceAlertsEnabled: true));
      expect((await store.load()).priceAlertsEnabled, isTrue);
    });

    test(
      'notifyLowBalance still exists and completes without a plugin',
      () async {
        // No plugin is initialized in tests (and Windows never has
        // one): the call is a no-op, never a throw — Phase 5 wires a
        // caller to this function, it is not deleted by R-D4.
        await notifyLowBalance(
          account: BankAccount(
            id: 'a1',
            bankName: 'Mellat',
            cardNumber: '6037991123456789',
            accountNumber: '',
            iban: '',
            balanceToman: 100,
          ),
          locale: 'en',
        );
      },
    );
  });

  group('R-D6 dashboard restructure: collapsible Overview, 3 tiles', () {
    Future<void> pumpDashboard(
      WidgetTester tester, {
      Map<String, Object> prefs = const {},
      double width = 400,
      double textScale = 1.0,
    }) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues(prefs);
      tester.view.physicalSize = Size(width, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: Scaffold(
                body: DashboardPage(
                  locale: 'en',
                  onNavigate: (_) {},
                  ratesService: offlineRatesService(),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('first paint shows hero, rates and dues — Overview folded', (
      tester,
    ) async {
      await pumpDashboard(tester);
      expect(find.text('Total Balance'), findsOneWidget);
      expect(find.text('Overview'), findsOneWidget);
      // The folded content is not on the first paint.
      expect(find.text('Bank total'), findsNothing);
      expect(find.text('Assets Count'), findsNothing);
      expect(
        find.text('No asset data yet. Add assets to see the chart.'),
        findsNothing,
      );
      expect(find.text('Charts'), findsNothing);
    });

    testWidgets('expanding Overview reveals the summary cards and donut', (
      tester,
    ) async {
      await pumpDashboard(tester);
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      expect(find.text('Bank total'), findsOneWidget);
      expect(find.text('Assets Count'), findsOneWidget);
      expect(
        find.text('No asset data yet. Add assets to see the chart.'),
        findsOneWidget,
      );
      // Tapping again folds it back.
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      expect(find.text('Bank total'), findsNothing);
    });

    testWidgets('persisted expanded state survives a re-pump', (tester) async {
      await pumpDashboard(tester, prefs: {'dashboard_overview_expanded': '1'});
      expect(find.text('Bank total'), findsOneWidget);
    });

    testWidgets('exactly three shortcut tiles', (tester) async {
      await pumpDashboard(tester);
      expect(find.text('New transaction'), findsOneWidget);
      expect(find.text('New reminder'), findsOneWidget);
      // "Check SMS" is the hero button plus the tile.
      expect(find.text('Check SMS'), findsNWidgets(2));
      expect(find.text('Notebook'), findsNothing);
      expect(find.text('Monthly report'), findsNothing);
    });

    testWidgets('Overview header holds at 320 px and 1.3x text scale', (
      tester,
    ) async {
      await pumpDashboard(tester, width: 320, textScale: 1.3);
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('R-D7 one door per room', () {
    Future<void> pumpDashboardR7(
      WidgetTester tester, {
      VoidCallback? onOpenDetectedSenders,
    }) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: DashboardPage(
              locale: 'en',
              onNavigate: (_) {},
              ratesService: offlineRatesService(),
              onOpenDetectedSenders: onOpenDetectedSenders,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pumpBankAccounts(
      WidgetTester tester, {
      List<Map<String, Object>>? accounts,
      SmsService? smsService,
    }) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({
        if (accounts != null) 'bank_accounts': jsonEncode(accounts),
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: BankAccountsPage(
              locale: 'en',
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              smsService: smsService,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('hero has no refresh icon; pull-to-refresh stays', (
      tester,
    ) async {
      await pumpDashboardR7(tester);
      expect(find.byTooltip('Refresh'), findsNothing);
      expect(find.byIcon(Icons.refresh), findsNothing);
      expect(find.byType(RefreshIndicator), findsOneWidget);
    });

    testWidgets(
      'Bank page with accounts shows no scan button and no refresh icon',
      (tester) async {
        await pumpBankAccounts(
          tester,
          accounts: [
            {
              'id': 'acc-mellat-1',
              'bankName': 'Mellat',
              'cardNumber': '6037991123456789',
              'accountNumber': '',
              'iban': '',
              'balanceToman': 1200000,
            },
          ],
        );
        expect(find.text('Mellat'), findsOneWidget);
        expect(find.text('Check SMS'), findsNothing);
        expect(find.byIcon(Icons.refresh), findsNothing);
      },
    );

    testWidgets('Bank empty state is text-only, no scan button', (
      tester,
    ) async {
      await pumpBankAccounts(tester);
      expect(find.text('No bank accounts yet.'), findsOneWidget);
      expect(find.text('Check SMS'), findsNothing);
      expect(find.byType(LocketPrimaryButton), findsNothing);
    });

    testWidgets('Bank permission banner action still opens the scan', (
      tester,
    ) async {
      // The SMS permission check goes over the permission_handler
      // method channel, which has no native side in widget tests:
      // answer it as denied, so the page load finishes and the
      // banner shows (the sms_native_channel_test pattern).
      const permissionsChannel = MethodChannel(
        'flutter.baseflow.com/permissions/methods',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            permissionsChannel,
            (MethodCall call) async => 0, // denied
          );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissionsChannel, null);
      });
      await pumpBankAccounts(
        tester,
        accounts: [
          {
            'id': 'acc-mellat-1',
            'bankName': 'Mellat',
            'cardNumber': '6037991123456789',
            'accountNumber': '',
            'iban': '',
            'balanceToman': 1200000,
          },
        ],
        smsService: SmsService(forAndroidOverride: true),
      );
      expect(find.text('Grant permission'), findsOneWidget);
      await tester.tap(find.text('Grant permission'));
      await tester.pumpAndSettle();
      expect(find.byType(DetectedSendersPage), findsOneWidget);
    });

    testWidgets(
      'no-accounts New transaction opens detected senders, no snackbar',
      (tester) async {
        var openedSenders = false;
        await pumpDashboardR7(
          tester,
          onOpenDetectedSenders: () => openedSenders = true,
        );
        await tester.tap(find.text('New transaction'));
        await tester.pumpAndSettle();
        expect(openedSenders, isTrue);
        expect(find.byType(SnackBar), findsNothing);
      },
    );
  });

  group('R-D8 data & backup sub-page', () {
    Future<void> pumpSettingsR8(WidgetTester tester) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: SettingsPage(
              locale: 'en',
              onLocaleChanged: (_) {},
              themeMode: ThemeMode.light,
              onThemeModeChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> pumpDataBackup(WidgetTester tester) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(body: DataBackupPage(locale: 'en')),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('Settings main page has no export/import/backup rows', (
      tester,
    ) async {
      await pumpSettingsR8(tester);
      expect(find.text('Data & backup'), findsOneWidget);
      expect(find.text('Export data'), findsNothing);
      expect(find.text('Import'), findsNothing);
      expect(find.text('Full backup'), findsNothing);
      expect(find.text('Restore backup'), findsNothing);
    });

    testWidgets('tapping the Data & backup row pushes the sub-page', (
      tester,
    ) async {
      await pumpSettingsR8(tester);
      await tester.ensureVisible(find.text('Data & backup'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Data & backup'));
      await tester.pumpAndSettle();
      expect(find.byType(DataBackupPage), findsOneWidget);
    });

    testWidgets('sub-page has one warning line and the four actions', (
      tester,
    ) async {
      await pumpDataBackup(tester);
      expect(
        find.text(
          'Exports contain your accounts, transactions and Notebook — no passwords, secrets or CVV2 codes.',
        ),
        findsOneWidget,
      );
      // Each action's label appears twice — the row title and the
      // button below it — so the count pins both halves of the row.
      // "Restore backup" is the exception: it is only the second
      // button of the Full backup card, whose row is titled
      // "Full backup".
      expect(find.text('Export data'), findsNWidgets(2));
      expect(find.text('Import'), findsNWidgets(2));
      expect(find.text('Full backup'), findsNWidgets(2));
      expect(find.text('Restore backup'), findsOneWidget);
    });
  });

  group('R-D13 copy diet: short strings keep the facts', () {
    Future<void> pumpDataBackup13(WidgetTester tester) async {
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(body: DataBackupPage(locale: 'en')),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('sub-page warning line is short, keeps no-passwords', (
      tester,
    ) async {
      await pumpDataBackup13(tester);
      // The material fact survives the cut, as a substring.
      expect(find.textContaining('no passwords'), findsOneWidget);
      expect(
        find.text(
          'Exports contain your accounts, transactions and Notebook — no passwords, secrets or CVV2 codes.',
        ),
        findsOneWidget,
      );
      // The full warning lives only in the confirm dialog now, not
      // on the page.
      expect(
        find.text(
          'This file contains your accounts, transactions and Notebook structure, but no passwords, secrets or CVV2 codes. Keep the file safe and do not send it to anyone you do not trust.',
        ),
        findsNothing,
      );
    });

    testWidgets('sub-page subtitles are one line each', (tester) async {
      await pumpDataBackup13(tester);
      expect(
        find.text('Save your accounts, transactions and Notebook as a file.'),
        findsOneWidget,
      );
      expect(
        find.text(
          'Read a Locket export back in. Matching items are replaced, nothing is written until you confirm.',
        ),
        findsOneWidget,
      );
      expect(
        find.text(
          'Everything the export has, plus your secrets — encrypted with a password you choose. Without it the file is unreadable.',
        ),
        findsOneWidget,
      );
    });

    test('sync banner copy is short and keeps the facts', () {
      expect(
        AppStrings.t('syncNotConfiguredHint', 'en'),
        'Decided when the app is built — not something you can change here.',
      );
      expect(
        AppStrings.t('syncPrivacyNote', 'en'),
        'Your accounting data, Notebook and Authenticator secrets sync through your private sync to your other devices.',
      );
      expect(AppStrings.t('syncPrivacyNote', 'fa'), contains('همگام'));
    });
  });

  group('R-D9 notification diet (D-160)', () {
    Due due({
      String id = 'due-1',
      String title = 'Rent',
      DateTime? date,
      bool remindThreeDaysBefore = false,
    }) {
      return Due(
        id: id,
        kind: 'other',
        direction: 'pay',
        title: title,
        amountToman: 100000,
        dueDateMillis: (date ?? DateTime(2026, 12, 20)).millisecondsSinceEpoch,
        remindThreeDaysBefore: remindThreeDaysBefore,
      );
    }

    test('2 fire times by default, 3 with the -3d opt-in', () {
      final fires = reminderFireTimes(
        due(),
        nowMillis: DateTime(2026, 12, 1).millisecondsSinceEpoch,
      );
      expect(fires, hasLength(2));
      final optIn = reminderFireTimes(
        due(remindThreeDaysBefore: true),
        nowMillis: DateTime(2026, 12, 1).millisecondsSinceEpoch,
      );
      expect(optIn, hasLength(3));
    });

    test('opt-in round-trips through Due JSON', () {
      final restored = Due.fromJson(due(remindThreeDaysBefore: true).toJson());
      expect(restored.remindThreeDaysBefore, isTrue);
      expect(Due.fromJson(due().toJson()).remindThreeDaysBefore, isFalse);
    });

    /// Arms the plugin mock: the flutter_local_notifications channel
    /// answers every call (the native side cannot run in tests) and
    /// records it, the platform override makes [supported] true, and
    /// quiet hours are off so the sweep never defers. Returns the
    /// recorded calls.
    Future<List<MethodCall>> armPlugin() async {
      final calls = <MethodCall>[];
      const channel = MethodChannel(
        'dexterous.com/flutter/local_notifications',
      );
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            calls.add(call);
            // The plugin's initialize awaits a bool; everything else is
            // fire-and-forget.
            if (call.method == 'initialize') {
              return true;
            }
            return null;
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      // The test harness never runs the generated plugin registrant,
      // so the platform interface's instance is unset — register the
      // Android method-channel implementation the way registerWith()
      // does.
      AndroidFlutterLocalNotificationsPlugin.registerWith();
      // D-072: the sweep's once-a-day gate key is stored encrypted on
      // Windows (S-S7) and must survive across JsonStore instances —
      // the null-answering mock drops the key, so every instance
      // generates a fresh one and the gate never sees its own key
      // (Windows CI run 48089524500: the second rescheduleAll
      // re-posted the digest). Use the persisting fake vault, the way
      // the real platform vault behaves.
      TestWidgetsFlutterBinding.ensureInitialized();
      vault_mock.fakeVault.clear();
      vault_mock.installPersistingVaultMock();
      SharedPreferences.setMockInitialValues({});
      await NotificationSettingsStore().save(
        const NotificationSettings(quietStartHour: 0, quietEndHour: 0),
      );
      await initialize();
      return calls;
    }

    Future<DuesStore> seedOverdues(MemoryBackend backend, int count) async {
      final store = DuesStore(backend: backend);
      final now = DateTime.now().millisecondsSinceEpoch;
      for (var i = 0; i < count; i++) {
        await store.add(
          due(
            id: 'due-$i',
            title: 'Bill $i',
            date: DateTime.fromMillisecondsSinceEpoch(
              now - (i + 1) * 24 * 60 * 60 * 1000,
            ),
          ),
        );
      }
      return store;
    }

    test('3 overdue dues post exactly one digest, no actions', () async {
      final calls = await armPlugin();
      final store = await seedOverdues(MemoryBackend(), 3);
      await sweepForOverdues(locale: 'en', duesStore: store);

      final shows = calls.where((c) => c.method == 'show').toList();
      expect(shows, hasLength(1));
      final show = shows.single;
      expect(show.arguments['id'], dailySweepNotificationId);
      expect(show.arguments['body'], contains('3'));
      // Pure digest (Q3): no per-due Paid/Snooze actions on it.
      expect(show.arguments.toString(), isNot(contains('locket_paid')));
      expect(show.arguments.toString(), isNot(contains('locket_snooze')));
      // The digest tap routes to the Reminders tab, not one due.
      expect(decodeNotificationPayload(show.arguments['payload'] as String?), {
        'type': 'due',
      });
    });

    test('second rescheduleAll on the same day posts nothing', () async {
      final calls = await armPlugin();
      final store = await seedOverdues(MemoryBackend(), 2);
      await rescheduleAll(locale: 'en', duesStore: store);
      await rescheduleAll(locale: 'en', duesStore: store);

      final shows = calls.where((c) => c.method == 'show').toList();
      expect(shows, hasLength(1));
    });

    test('first reschedule cancels the stale id+2 schedule', () async {
      final calls = await armPlugin();
      final future = due(date: DateTime.now().add(const Duration(days: 10)));
      await scheduleDueReminders(future, locale: 'en');

      final cancels = calls
          .where((c) => c.method == 'cancel')
          .map((c) => c.arguments['id'] as int)
          .toList();
      final id = reminderNotificationId(future.id);
      expect(cancels, containsAll([id, id + 1, id + 2]));
      // Two zoned schedules now (day-before + morning-of), not three.
      final scheduled = calls
          .where((c) => c.method == 'zonedSchedule')
          .toList();
      expect(scheduled, hasLength(2));
    });

    testWidgets('sheet toggle persists the opt-in', (tester) async {
      Due? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  saved = await showEditSheet<Due>(
                    context: context,
                    builder: (_) => DueEditSheet(existing: due(), locale: 'en'),
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Remind 3 days before'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remind 3 days before'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saved?.remindThreeDaysBefore, isTrue);
    });
  });

  group('R-D10 one flood-hero (F-D4)', () {
    testWidgets('the lock screen renders through LocketFloodScreen', (
      tester,
    ) async {
      // Without it PinLock's secure-storage read never resolves and
      // its .timeout() timer stays pending at teardown (the same
      // mock pin_lock_widget_test.dart sets up).
      mockSecureStorageChannel();
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(locale: 'en', onUnlocked: () {}),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LocketFloodScreen), findsOneWidget);
      // The flood still holds the header and the keypad panel.
      expect(find.text('Locket'), findsOneWidget);
      expect(find.text('Unlock'), findsOneWidget);
    });

    testWidgets('the PIN setup screen renders through LocketFloodScreen', (
      tester,
    ) async {
      mockSecureStorageChannel();
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const PinSetupScreen(locale: 'en'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(LocketFloodScreen), findsOneWidget);
      // The flood still holds the setup form.
      expect(find.text('Set PIN'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });
  });

  group('R-D11 hairline + chartLabel (F-D3)', () {
    test('hairline is the 2 px gap token', () {
      expect(LocketSpacing.hairline, 2);
    });

    test('chartLabel is 10 px w600 in the app font', () {
      expect(LocketTypography.chartLabel.fontSize, 10);
      expect(LocketTypography.chartLabel.fontWeight, FontWeight.w600);
      expect(
        LocketTypography.chartLabel.fontFamily,
        LocketTypography.fontFamily,
      );
    });
  });

  group('R-D12 scanner reads the dark scheme (F-D5)', () {
    testWidgets('the scanner keeps the dark scheme in light theme', (
      tester,
    ) async {
      // The camera cannot run here: mock the mobile_scanner channel
      // the way qr_scanner_r069_test.dart does, so the delayed start
      // completes instead of leaving its timer pending at teardown.
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      const channelName = 'dev.steenbakker.mobile_scanner/scanner/method';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel(channelName),
            (call) async {
              if (call.method == 'start') {
                return <String, Object?>{
                  'textureId': 1,
                  'cameraDirection': 0,
                  'numberOfCameras': 1,
                  'currentTorchState': 0,
                  'size': <String, double>{'width': 640, 'height': 480},
                  'handlesCropAndRotation': true,
                  'naturalDeviceOrientation': 'PORTRAIT_UP',
                  'sensorOrientation': 90,
                };
              }
              if (call.method == 'state') {
                return 1;
              }
              return null;
            },
          );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(const MethodChannel(channelName), null);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const QrScannerPage(locale: 'en', startDelay: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();

      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      expect(appBar.backgroundColor, LocketColorScheme.dark.surface);
      expect(appBar.foregroundColor, LocketColorScheme.dark.onSurface);
      // The values are the dark scheme's, not the light one under
      // test: the camera surface stays dark in both themes (Q4).
      expect(appBar.backgroundColor, isNot(LocketColorScheme.light.surface));
    });
  });

  group('R-D14 hero-only balance-hide eye (F-D6)', () {
    Future<void> pumpCard(WidgetTester tester) async {
      mockSecureStorageChannel();
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: BankAccountCard(
                account: BankAccount(
                  bankName: 'Mellat',
                  cardNumber: '6037991123456789',
                  accountNumber: '1234567890',
                  iban: 'IR123456789012345678901234',
                  balanceToman: 1200000,
                  sender: 'Mellat',
                ),
                locale: 'en',
                cvvStore: CvvStore(vault: InMemorySecretVault()),
                onChanged: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the bank card has no eye toggle', (tester) async {
      BalanceVisibility.hidden.value = false;
      addTearDown(() => BalanceVisibility.hidden.value = false);
      await pumpCard(tester);

      expect(find.byTooltip('Hide balances'), findsNothing);
      expect(find.byTooltip('Show balances'), findsNothing);
      // The card-number reveal eye stays (D-143): a different toggle
      // with its own tooltip, not the balance eye.
      expect(find.byTooltip('Show card number'), findsOneWidget);
      // The balance itself still shows — the card displays the
      // masked state passively, it just cannot toggle it.
      expect(find.text('1,200,000 Toman'), findsOneWidget);
    });

    testWidgets('the bank card follows the hero toggle', (tester) async {
      BalanceVisibility.hidden.value = true;
      addTearDown(() => BalanceVisibility.hidden.value = false);
      await pumpCard(tester);

      expect(find.text('•••'), findsOneWidget);
      expect(find.text('1,200,000 Toman'), findsNothing);
    });

    testWidgets('the hero keeps the only eye toggle', (tester) async {
      BalanceVisibility.hidden.value = false;
      addTearDown(() => BalanceVisibility.hidden.value = false);
      mockSecureStorageChannel();
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(400, 2000);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: DashboardPage(
              locale: 'en',
              onNavigate: (_) {},
              ratesService: offlineRatesService(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Hide balances'), findsOneWidget);
    });
  });
}
