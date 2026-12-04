import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/security/pin_setup_screen.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/accounting/spending_report_page.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'notebook_fakes.dart';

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
          '[{"bankName":"بانک ملت","cardNumber":"6037991123456789","accountNumber":"","iban":"IR120570028180101607356101","balanceToman":125000000,"id":"a1","sender":"+989912345678"},'
          '{"bankName":"بانک تجارت","cardNumber":"6037999999999999","accountNumber":"","iban":"","balanceToman":38500000,"id":"a2","sender":"+989351234567"}]',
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
  Future<void> screenshot(
    WidgetTester tester,
    Widget child, {
    required Size size,
    required double pixelRatio,
    required Brightness brightness,
    required String name,
    String locale = 'en',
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
          builder: (_) => Scaffold(body: child),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/$name.png'),
    );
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

      // Settings takes its theme mode as a parameter (the segmented
      // control shows the selected mode), so it needs one shot per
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

      await phoneShots(
        tester,
        SyncPage(locale: locale),
        'sync_$locale',
        locale,
      );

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
            bankName: 'بانک ملت',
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
}
