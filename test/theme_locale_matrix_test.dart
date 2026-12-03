import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/core/security/pin_lock.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'notebook_fakes.dart';

/// Renders every main screen across the full language / theme / width
/// matrix and asserts that nothing throws or overflows (R-052
/// sections 5-8). Screens with SMS behaviour run in their not-available
/// state here, which is the state they show on Windows.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'bank_accounts':
          '[{"bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"","balanceToman":1200000,"id":"a1"}]',
      'other_assets':
          '[{"kind":"cash","name":"Wallet","amount":50000},{"kind":"dollar","name":"USD","amount":100}]',
      // The redesigned Notebook model: one profile with an email
      // password and one credential; secrets live in the vault, so the
      // structure only carries the masked display flags.
      'daftarche_profiles_v2':
          '[{"id":"p1","email":"meelad@example.com","description":"n","hasPassword":true}]',
      'daftarche_credentials_v2':
          '[{"id":"c1","profileId":"p1","title":"GitHub PAT","hasValue":true}]',
      'daftarche_model_v2': '1',
      'daftarche_presets_seeded': '1',
    });
    // flutter_secure_storage has no test implementation.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  const locales = ['en', 'fa'];
  const brightnesses = [Brightness.light, Brightness.dark];
  const sizes = [
    Size(360, 740), // compact phone
    Size(430, 900), // large phone
    Size(780, 850), // tablet / narrow desktop
    Size(1280, 800), // desktop
  ];

  Future<void> pumpScreen(
    WidgetTester tester, {
    required Brightness brightness,
    required Size size,
    required Brightness schemeBrightness,
    required WidgetBuilder builder,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.platformBrightnessTestValue =
        schemeBrightness;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(
      tester.platformDispatcher.clearPlatformBrightnessTestValue,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        darkTheme: LocketTheme.darkTheme,
        themeMode:
            brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
        home: Builder(builder: builder),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final locale in locales) {
    for (final schemeBrightness in brightnesses) {
      for (final size in sizes) {
        final label =
            '$locale ${schemeBrightness.name} ${size.width.toInt()}x${size.height.toInt()}';

        testWidgets('Dashboard renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: DashboardPage(
                locale: locale,
                onNavigate: (_) {},
                ratesService: offlineRatesService(),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Bank Accounts renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) =>
                Scaffold(
                    body: BankAccountsPage(
                      locale: locale,
                      cvvStore: CvvStore(vault: InMemorySecretVault()),
                    )),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Other Assets renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: OtherAssetsPage(locale: locale),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Notebook renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: DaftarchePage(locale: locale),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Lock screen renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: LockScreen(locale: locale, onUnlocked: () {}),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Detected senders renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: DetectedSendersPage(locale: locale),
            ),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
