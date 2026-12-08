import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/l10n/app_strings.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/security/pin_recovery.dart';
import 'package:locket/core/security/pin_setup_screen.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/accounting_page.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/spending_report_page.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/qr_scanner_page.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/more/data_backup_page.dart';
import 'package:locket/features/more/notifications_settings_page.dart';
import 'package:locket/features/more/permissions_center_page.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/features/reminders/reminders_page.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'sync_engine_test.dart';

/// Screenshot generator for the redesign review. This test only runs
/// when the LOCKET_SCREENSHOTS environment variable is set:
///
///   LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart --update-goldens
///
/// It writes PNG renders of the main screens in Persian and English,
/// in light and dark themes, at phone and desktop widths, into
/// test/goldens/. The folder is intentionally not committed: the
/// renders depend on the environment that produced them. `flutter test`
/// without the variable skips this file, so CI is unaffected.
void main() {
  final enabled = Platform.environment.containsKey('LOCKET_SCREENSHOTS');

  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // Render text with the real bundled Vazirmatn font instead of the
    // test placeholder font, so the screenshots look like the app.
    const weights = [
      'Thin',
      'ExtraLight',
      'Light',
      'Regular',
      'Medium',
      'SemiBold',
      'Bold',
      'ExtraBold',
      'Black',
    ];
    final loader = FontLoader('Vazirmatn');
    for (final weight in weights) {
      loader.addFont(
        rootBundle.load('assets/fonts/Vazirmatn-$weight.ttf'),
      );
    }
    await loader.load();
    // The Material Icons font, so icon glyphs render instead of boxes.
    // With uses-material-design the font ships inside the asset bundle.
    final iconsLoader = FontLoader('MaterialIcons');
    iconsLoader.addFont(
      rootBundle.load('fonts/MaterialIcons-Regular.otf'),
    );
    await iconsLoader.load();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'bank_accounts':
          '[{"bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"IR120570028180101607356101","balanceToman":125000000,"id":"a1","sender":"+989912345678"},'
          '{"bankName":"Tejarat","cardNumber":"6037999999999999","accountNumber":"","iban":"","balanceToman":38500000,"id":"a2","sender":"+989351234567"}]',
      'other_assets':
          '[{"kind":"cash","name":"کیف پول","amount":35000000},{"kind":"dollar","name":"USD","amount":850},{"kind":"gold","name":"طلای ۱۸","amount":12.5},{"kind":"cryptocurrency","name":"BTC","amount":0.42}]',
      // The redesigned Notebook model: profiles and credential titles
      // only; secret values stay in the vault and are masked in the UI.
      'daftarche_profiles_v2':
          '[{"id":"p1","email":"meelad@example.com","description":"Personal email with 2FA.","hasPassword":true},'
          '{"id":"p2","email":"octocat@github.com","description":"Work account.","hasPassword":true}]',
      'daftarche_credentials_v2':
          '[{"id":"c1","profileId":"p1","title":"GitHub PAT","hasValue":true},'
          '{"id":"c2","profileId":"p1","title":"SSH Private Key","hasValue":true},'
          '{"id":"c3","profileId":"p2","title":"Access Token","hasValue":true}]',
      'daftarche_model_v2': '1',
      'daftarche_presets_seeded': '1',
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  /// Pumps one full-screen render and saves it as a golden PNG.
  /// [textScale] emulates the OS large-text setting; [interact] runs
  /// after the first settle (open a sheet, tap a button) so overlays
  /// and dialogs can be captured too.
  Future<void> screenshot(
    WidgetTester tester,
    Widget child, {
    required Size size,
    required double pixelRatio,
    required Brightness brightness,
    required String name,
    String locale = 'en',
    double textScale = 1.0,
    Future<void> Function(WidgetTester)? interact,
  }) async {
    tester.view.physicalSize =
        Size(size.width * pixelRatio, size.height * pixelRatio);
    tester.view.devicePixelRatio = pixelRatio;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      tester.platformDispatcher.clearPlatformBrightnessTestValue,
    );
    await tester.pumpWidget(
      MaterialApp(
        // A fresh key per render forces a new element tree: without
        // it pumpWidget reuses the previous page's State (the
        // Dashboard kept its SMS banner across renders) and its
        // Navigator routes.
        key: ValueKey(name),
        debugShowCheckedModeBanner: false,
        theme: LocketTheme.lightTheme,
        darkTheme: LocketTheme.darkTheme,
        themeMode:
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        locale: Locale(locale),
        supportedLocales: const [Locale('en'), Locale('fa')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: Builder(
          // Dashboard and Bank Accounts render inside the shell's
          // Scaffold in the real app; wrap here so the scaffold
          // background matches both themes in the renders.
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(textScale),
            ),
            child: Scaffold(body: child),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    if (interact != null) {
      await interact(tester);
      await tester.pumpAndSettle();
    }
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
    if (interact != null) {
      // Modal routes survive a root-widget update (pumpWidget reuses
      // the MaterialApp element, so its Navigator and its routes
      // stay), and would leak over the next render. Pop anything the
      // interaction opened before moving on.
      final navigator =
          tester.state<NavigatorState>(find.byType(Navigator).first);
      navigator.popUntil((route) => route.isFirst);
      await tester.pumpAndSettle();
    }
  }

  const phone = Size(390, 844);

  Future<void> phoneShots(
    WidgetTester tester,
    Widget child,
    String base,
    String locale,
  ) async {
    await screenshot(
      tester,
      child,
      size: phone,
      pixelRatio: 2,
      brightness: Brightness.light,
      locale: locale,
      name: '${base}_phone_light',
    );
    await screenshot(
      tester,
      child,
      size: phone,
      pixelRatio: 2,
      brightness: Brightness.dark,
      locale: locale,
      name: '${base}_phone_dark',
    );
  }

  Future<void> runShots(WidgetTester tester) async {
    // Whole-app shell, compact, English then Persian via More
    // (which IS Settings, U-S12) -> the language row (U-S21: the
    // current language by name); back to the Dashboard for the
    // Persian capture so both goldens show the same shell.
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/shell_en_phone_light.png'),
    );
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('داشبورد'),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/shell_fa_phone_light.png'),
    );

    for (final locale in ['en', 'fa']) {
      await phoneShots(
        tester,
        DashboardPage(locale: locale, onNavigate: (_) {}, ratesService: offlineRatesService()),
        'dashboard_$locale',
        locale,
      );
      await phoneShots(
        tester,
        BankAccountsPage(
          locale: locale,
          cvvStore: CvvStore(vault: InMemorySecretVault()),
        ),
        'bank_$locale',
        locale,
      );
      // R-109: the Accounting page itself, with the segmented
      // switcher (Bank Accounts / Other Assets) — the harness had
      // no render of the switcher, so the selected-segment text
      // colour had no after-proof. The first segment is selected.
      await phoneShots(
        tester,
        AccountingPage(locale: locale),
        'accounting_$locale',
        locale,
      );
      await phoneShots(
        tester,
        OtherAssetsPage(locale: locale),
        'assets_$locale',
        locale,
      );
      await phoneShots(
        tester,
        DaftarchePage(locale: locale),
        'notebook_$locale',
        locale,
      );
      // R-121: the Vault tab (Notebook + Authenticator behind a
      // segmented control) and the Reminders placeholder page.
      // isActive is false so the Authenticator ticker never runs
      // while the harness settles; the Notebook segment is shown.
      await phoneShots(
        tester,
        VaultPage(locale: locale, isActive: false),
        'vault_$locale',
        locale,
      );
      await phoneShots(
        tester,
        RemindersPage(locale: locale),
        'reminders_$locale',
        locale,
      );
      await phoneShots(
        tester,
        LockScreen(locale: locale, onUnlocked: () {}),
        'lock_$locale',
        locale,
      );

      // R-093/R-095: the pages the first harness did not cover, so
      // the audit sees every screen. Authenticator is seeded with
      // two accounts and a fixed clock (an RFC 6238 vector time) so
      // the codes are stable; history and the spending report share
      // one seeded ledger (October 2026 documents).
      final authStore = AuthenticatorStore(
        backend: MemoryBackend(),
        vault: InMemorySecretVault(),
      );
      await authStore.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: 'JBSWY3DPEHPK3PXP',
        digits: 6,
        period: 30,
      );
      await authStore.addAccount(
        issuer: 'Google',
        accountName: 'meelad@example.com',
        secretText: 'JBSWY3DPEHPK3PXP',
        digits: 6,
        period: 30,
      );
      final fixedNow = DateTime.fromMillisecondsSinceEpoch(1234567890 * 1000);
      await phoneShots(
        tester,
        AuthenticatorPage(
          locale: locale,
          store: authStore,
          clock: () => fixedNow,
        ),
        'authenticator_$locale',
        locale,
      );

      // Settings takes its theme mode as a parameter (the Appearance
      // row shows the selected mode), so it needs one shot per
      // brightness with the matching mode instead of phoneShots.
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final mode = brightness == Brightness.dark
            ? ThemeMode.dark
            : ThemeMode.light;
        await screenshot(
          tester,
          SettingsPage(
            locale: locale,
            onLocaleChanged: (_) {},
            themeMode: mode,
            onThemeModeChanged: (_) {},
          ),
          size: phone,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'settings_${locale}_phone_${brightness.name}',
        );
      }

      // R-142: the two pushed settings pages get renders too (both
      // pages x light/dark x fa/en = 8), so the new back affordance
      // is visible in the harness.
      await phoneShots(
        tester,
        NotificationsSettingsPage(locale: locale),
        'notifications_$locale',
        locale,
      );
      // The permissions page reads its statuses through the native
      // channel; unmocked the read never resolves and the renders
      // stay on the skeleton list (the same hang the widget tests
      // mock around). Answer it with a fixed status set so the rows
      // render; cleared after the shots.
      const permissionsChannel =
          MethodChannel('locket/android/permissions');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissionsChannel, (call) async {
        if (call.method == 'status') {
          return <String, dynamic>{
            'notifications': true,
            'exactAlarms': false,
            'sms': false,
            'batteryExempt': false,
          };
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(permissionsChannel, null);
      });
      await phoneShots(
        tester,
        PermissionsCenterPage(locale: locale),
        'permissions_$locale',
        locale,
      );
      // R-142 R-D8: the new Data & backup sub-page gets renders too
      // (light/dark x fa/en = 4), so the moved Export/Import/Full
      // backup/Restore cards are visible in the harness.
      await phoneShots(
        tester,
        DataBackupPage(locale: locale),
        'data_backup_$locale',
        locale,
      );

      await phoneShots(
        tester,
        SyncPage(locale: locale),
        'sync_$locale',
        locale,
      );

      // R-097: the sync page in sign-up mode (the toggle tapped), so
      // the "Create account" form is visible in both themes and
      // locales. A signed-out fake transport keeps the auth form up.
      final signUpController = SyncController(
        transport: FakeTransport(initiallySignedIn: false),
        backend: MemoryBackend(),
        connectivityEnabled: false,
      );
      addTearDown(signUpController.dispose);
      for (final brightness in [Brightness.light, Brightness.dark]) {
        await screenshot(
          tester,
          SyncPage(controller: signUpController, locale: locale),
          size: phone,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'sync_signup_${locale}_phone_${brightness.name}',
          interact: (t) async {
            await t.tap(find.text(AppStrings.t('syncNoAccount', locale)));
          },
        );
      }

      final ledger = LedgerStore(backend: MemoryBackend());
      // The history page loads documents for the account's id
      // (R-095): the seeded documents must carry it, or the page
      // renders its empty state.
      await ledger.saveDocuments([
        LedgerDocument(
          id: 't1',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: -50000,
          description: 'Test',
          createdAtMillis: DateTime(2026, 10, 5, 12).millisecondsSinceEpoch,
        ),
        LedgerDocument(
          id: 't2',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: 200000,
          description: 'Test',
          createdAtMillis: DateTime(2026, 10, 7, 12).millisecondsSinceEpoch,
        ),
      ]);
      await phoneShots(
        tester,
        AccountHistoryPage(
          account: BankAccount(
            bankName: 'Mellat',
            cardNumber: '6037991123456789',
            accountNumber: '1234567890',
            iban: 'IR120570028180101607356101',
            balanceToman: 125000000,
            id: 'a1',
            ledgerAccountId: 'acc-1',
          ),
          locale: locale,
          ledgerStore: ledger,
        ),
        'history_$locale',
        locale,
      );
      await phoneShots(
        tester,
        SpendingReportPage(
          locale: locale,
          ledgerStore: ledger,
          initialMonth: DateTime(2026, 10),
        ),
        'report_$locale',
        locale,
      );
      await phoneShots(
        tester,
        PinSetupScreen(locale: locale),
        'pinsetup_$locale',
        locale,
      );
    }

    // Desktop renders: Persian dashboard and English Notebook.
    await screenshot(
      tester,
      DashboardPage(locale: 'fa', onNavigate: (_) {}, ratesService: offlineRatesService()),
      size: const Size(1280, 800),
      pixelRatio: 1,
      brightness: Brightness.light,
      locale: 'fa',
      name: 'dashboard_fa_desktop_light',
    );
    await screenshot(
      tester,
      DaftarchePage(locale: 'en'),
      size: const Size(1280, 800),
      pixelRatio: 1,
      brightness: Brightness.light,
      locale: 'en',
      name: 'notebook_en_desktop_light',
    );

    // Detected senders (renders its Windows state in the test env);
    // the page owns its own Scaffold and app bar.
    await screenshot(
      tester,
      DetectedSendersPage(locale: 'fa'),
      size: phone,
      pixelRatio: 2,
      brightness: Brightness.light,
      locale: 'fa',
      name: 'senders_fa_phone_light',
    );
  }

  if (!enabled) {
    test('screenshots are skipped without LOCKET_SCREENSHOTS=1', () {
      // Placeholder so the file stays green in normal test runs.
      expect(true, isTrue);
    });
    return;
  }

  testWidgets('generates the redesign screenshot set', (tester) async {
    await runShots(tester);
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('generates the R-096 extended screenshot set',
      (tester) async {
    const narrow = Size(320, 844);
    const short = Size(390, 600);
    final fixedNow = DateTime.fromMillisecondsSinceEpoch(1234567890 * 1000);

    Future<AuthenticatorStore> seededAuthStore() async {
      final store = AuthenticatorStore(
        backend: MemoryBackend(),
        vault: InMemorySecretVault(),
      );
      await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: 'JBSWY3DPEHPK3PXP',
        digits: 6,
        period: 30,
      );
      await store.addAccount(
        issuer: 'Google',
        accountName: 'meelad@example.com',
        secretText: 'JBSWY3DPEHPK3PXP',
        digits: 6,
        period: 30,
      );
      return store;
    }

    Future<LedgerStore> seededLedger() async {
      final ledger = LedgerStore(backend: MemoryBackend());
      await ledger.saveDocuments([
        LedgerDocument(
          id: 't1',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: -50000,
          description: 'Test',
          createdAtMillis: DateTime(2026, 10, 5, 12).millisecondsSinceEpoch,
        ),
        LedgerDocument(
          id: 't2',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: 200000,
          description: 'Test',
          createdAtMillis: DateTime(2026, 10, 7, 12).millisecondsSinceEpoch,
        ),
      ]);
      return ledger;
    }

    // 1. Narrow 320 px renders for the overflow-prone screens.
    for (final locale in ['en', 'fa']) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final authStore = await seededAuthStore();
        await screenshot(
          tester,
          AuthenticatorPage(
            locale: locale,
            store: authStore,
            clock: () => fixedNow,
          ),
          size: narrow,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'r096_narrow_authenticator_${locale}_${brightness.name}',
        );
        final ledger = await seededLedger();
        await screenshot(
          tester,
          AccountHistoryPage(
            account: BankAccount(
              bankName: 'Mellat',
              cardNumber: '6037991123456789',
              accountNumber: '1234567890',
              iban: 'IR120570028180101607356101',
              balanceToman: 125000000,
              id: 'a1',
              ledgerAccountId: 'acc-1',
            ),
            locale: locale,
            ledgerStore: ledger,
          ),
          size: narrow,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'r096_narrow_history_${locale}_${brightness.name}',
        );
        await screenshot(
          tester,
          OtherAssetsPage(locale: locale),
          size: narrow,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'r096_narrow_assets_${locale}_${brightness.name}',
        );
        final mode =
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light;
        await screenshot(
          tester,
          SettingsPage(
            locale: locale,
            onLocaleChanged: (_) {},
            themeMode: mode,
            onThemeModeChanged: (_) {},
          ),
          size: narrow,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'r096_narrow_settings_${locale}_${brightness.name}',
        );
      }
    }

    // 2. Dashboard with the SMS transaction banner (R-088): one
    // pending SMS transaction on the seeded bank account.
    for (final locale in ['en', 'fa']) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final ledger = LedgerStore(backend: MemoryBackend());
        await ledger.saveDocuments([
          LedgerDocument(
            id: 'p1',
            accountId: 'a1',
            kind: 'transaction',
            amountToman: -150000,
            description: 'Test purchase',
            createdAtMillis:
                DateTime(2026, 12, 4, 10).millisecondsSinceEpoch,
          ),
        ]);
        await ledger.enqueuePendingReason('p1');
        await screenshot(
          tester,
          DashboardPage(
            locale: locale,
            onNavigate: (_) {},
            ratesService: offlineRatesService(),
            ledgerStore: ledger,
          ),
          size: phone,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'r096_dashboard_banner_${locale}_${brightness.name}',
        );
      }
    }

    // 2b. Dashboard with the held-balance banner (R-116): one
    // pending balance check on the seeded Mellat account (id a1,
    // the same account the SharedPreferences mock holds, so the
    // banner names the bank). The ledger backend needs the account
    // row too, or pendingBalanceChecks() filters the check out.
    for (final locale in ['en', 'fa']) {
      for (final brightness in [Brightness.light, Brightness.dark]) {
        final ledger = LedgerStore(backend: MemoryBackend());
        await ledger.saveAccounts([
          BankAccount(
            bankName: 'Mellat',
            cardNumber: '6037991123456789',
            accountNumber: '',
            iban: 'IR120570028180101607356101',
            balanceToman: 125000000,
            id: 'a1',
            sender: '+989912345678',
            ledgerAccountId: 'ledger-a1',
            createdAtMillis: 1000,
            updatedAtMillis: 1000,
          ),
        ]);
        await ledger.enqueuePendingBalanceCheck(
          PendingBalanceCheck(
            id: 'doc-adj-banner',
            accountId: 'a1',
            statedBalanceToman: 2,
            previousBalanceToman: 125000000,
            smsDateMillis: 2000,
          ),
        );
        await screenshot(
          tester,
          DashboardPage(
            locale: locale,
            onNavigate: (_) {},
            ratesService: offlineRatesService(),
            ledgerStore: ledger,
          ),
          size: phone,
          pixelRatio: 2,
          brightness: brightness,
          locale: locale,
          name: 'r096_dashboard_balance_${locale}_${brightness.name}',
        );
      }
    }

    // 3. Short-height Dashboard (390x600).
    await screenshot(
      tester,
      DashboardPage(
        locale: 'en',
        onNavigate: (_) {},
        ratesService: offlineRatesService(),
      ),
      size: short,
      pixelRatio: 2,
      brightness: Brightness.light,
      locale: 'en',
      name: 'r096_dashboard_short_en_light',
    );
    await screenshot(
      tester,
      DashboardPage(
        locale: 'fa',
        onNavigate: (_) {},
        ratesService: offlineRatesService(),
      ),
      size: short,
      pixelRatio: 2,
      brightness: Brightness.dark,
      locale: 'fa',
      name: 'r096_dashboard_short_fa_dark',
    );

    // 4. Large-text (1.3x) renders.
    await screenshot(
      tester,
      DashboardPage(
        locale: 'fa',
        onNavigate: (_) {},
        ratesService: offlineRatesService(),
      ),
      size: phone,
      pixelRatio: 2,
      brightness: Brightness.light,
      locale: 'fa',
      textScale: 1.3,
      name: 'r096_textscale_dashboard_fa_light',
    );
    await screenshot(
      tester,
      SettingsPage(
        locale: 'en',
        onLocaleChanged: (_) {},
        themeMode: ThemeMode.light,
        onThemeModeChanged: (_) {},
      ),
      size: phone,
      pixelRatio: 2,
      brightness: Brightness.light,
      locale: 'en',
      textScale: 1.3,
      name: 'r096_textscale_settings_en_light',
    );

    // 5. Forgot-PIN sheet (R-082), opened from the lock screen.
    for (final locale in ['en', 'fa']) {
      final forgotLabel =
          locale == 'fa' ? 'رمز را فراموش کردید؟' : 'Forgot PIN?';
      await screenshot(
        tester,
        LockScreen(
          locale: locale,
          onUnlocked: () {},
          recoveryService: PinRecoveryService(_FakeRecoveryTransport()),
        ),
        size: phone,
        pixelRatio: 2,
        brightness: Brightness.light,
        locale: locale,
        name: 'r096_forgotpin_${locale}_light',
        interact: (t) async {
          await t.ensureVisible(find.text(forgotLabel));
          await t.tap(find.text(forgotLabel));
        },
      );
    }

    // 6. QR camera-error screen (R-069): the scanner's start call
    // throws, so the page shows its retry screen. The real camera
    // cannot run here, so the mobile_scanner channel is mocked.
    // The plugin also subscribes to two event channels; mock those
    // too, or their MissingPluginExceptions fail the test.
    for (final channelName in [
      'dev.steenbakker.mobile_scanner/scanner/event',
      'dev.steenbakker.mobile_scanner/scanner/deviceOrientation',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockStreamHandler(
        EventChannel(channelName),
        _NullStreamHandler(),
      );
    }
    addTearDown(() {
      for (final channelName in [
        'dev.steenbakker.mobile_scanner/scanner/event',
        'dev.steenbakker.mobile_scanner/scanner/deviceOrientation',
      ]) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockStreamHandler(EventChannel(channelName), null);
      }
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() {
      debugDefaultTargetPlatformOverride = null;
    });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('dev.steenbakker.mobile_scanner/scanner/method'),
      (MethodCall call) async {
        switch (call.method) {
          case 'state':
            return 1;
          case 'request':
            return true;
          case 'start':
            throw PlatformException(
              code: 'camera_error',
              message: 'Camera unavailable.',
            );
          default:
            return null;
        }
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel(
          'dev.steenbakker.mobile_scanner/scanner/method',
        ),
        null,
      );
    });
    for (final locale in ['en', 'fa']) {
      await screenshot(
        tester,
        QrScannerPage(locale: locale, startDelay: Duration.zero),
        size: phone,
        pixelRatio: 2,
        brightness: Brightness.light,
        locale: locale,
        name: 'r096_qrerror_${locale}_light',
      );
    }

    // 7. Authenticator backup (new password) and restore sheets
    // (R-091), opened from a host button.
    Widget sheetHost(String locale, bool isRestore) => Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => showBackupPasswordSheet(
                context: context,
                locale: locale,
                isRestore: isRestore,
                fileName: isRestore
                    ? 'locket-auth-backup-2026-12-04.locketbak'
                    : null,
              ),
              child: const Text('Open sheet'),
            ),
          ),
        );
    await screenshot(
      tester,
      sheetHost('en', false),
      size: phone,
      pixelRatio: 2,
      brightness: Brightness.light,
      locale: 'en',
      name: 'r096_backup_en_light',
      interact: (t) async {
        await t.tap(find.text('Open sheet'));
      },
    );
    await screenshot(
      tester,
      sheetHost('fa', true),
      size: phone,
      pixelRatio: 2,
      brightness: Brightness.light,
      locale: 'fa',
      name: 'r096_restore_fa_light',
      interact: (t) async {
        await t.tap(find.text('Open sheet'));
      },
    );

    // 8. Data-export confirmation dialog (R-090) over the Data &
    // backup sub-page. R-D8 moved Export out of the Settings main
    // page, so the interaction opens the sub-page first.
    for (final locale in ['en', 'fa']) {
      final exportLabel = locale == 'fa'
          ? 'خروجی گرفتن از داده‌ها'
          : 'Export data';
      final dataBackupLabel = locale == 'fa'
          ? 'داده و پشتیبان‌گیری'
          : 'Data & backup';
      await screenshot(
        tester,
        SettingsPage(
          locale: locale,
          onLocaleChanged: (_) {},
          themeMode: ThemeMode.light,
          onThemeModeChanged: (_) {},
        ),
        size: phone,
        pixelRatio: 2,
        brightness: Brightness.light,
        locale: locale,
        name: 'r096_export_${locale}_light',
        interact: (t) async {
          await t.ensureVisible(find.text(dataBackupLabel));
          await t.tap(find.text(dataBackupLabel));
          await t.pumpAndSettle();
          await t.ensureVisible(find.text(exportLabel).last);
          await t.tap(find.text(exportLabel).last);
        },
      );
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

/// Minimal fake sync transport for the forgot-PIN sheet render: the
/// device is signed in as owner@example.com and owns one synced row,
/// so the sheet prefills and locks the email field.
class _FakeRecoveryTransport implements SyncTransport {
  String? signedInEmail = 'owner@example.com';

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
    if (password != 'owner-password') {
      throw SyncAuthException('Wrong email or password.');
    }
    signedInEmail = email;
  }

  @override
  Future<void> signUp(String email, String password) async {
    signedInEmail = email;
  }

  @override
  Future<void> signOut() async {
    signedInEmail = null;
  }

  @override
  Future<List<SyncRow>> fetchAll() async => const [
        SyncRow(
          entity: 'asset',
          id: 'a1',
          payload: {'name': 'Cash'},
          updatedAtMs: 1,
        ),
      ];

  @override
  Future<void> upsert(List<SyncRow> rows) async {}
}

/// Accepts (and drops) the mobile_scanner event-channel subscriptions
/// so the QR-error render does not fail on MissingPluginException.
class _NullStreamHandler extends MockStreamHandler {
  @override
  void onListen(Object? arguments, MockStreamHandlerEventSink events) {}

  @override
  void onCancel(Object? arguments) {}
}
