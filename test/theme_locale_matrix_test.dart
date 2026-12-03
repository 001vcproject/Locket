import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/security/pin_setup_screen.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/qr_scanner_page.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:locket/features/daftarche/profile_detail_page.dart';
import 'package:locket/features/accounting/other_assets_page.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/more/more_page.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/features/sync/sync_page.dart';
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
    // The QR scanner's camera cannot run here; the mocked channel
    // reports a started camera with a fake texture (as in
    // qr_scanner_r069_test.dart), so the page renders its viewfinder.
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
          default:
            return null;
        }
      },
    );
  });

  const locales = ['en', 'fa'];
  const brightnesses = [Brightness.light, Brightness.dark];
  const sizes = [
    Size(320, 640), // narrow phone (U-M2/U-M3/U-M6 overflow cases)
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

        // C-S10: the matrix used to cover only 6 screens; these 8
        // complete it — every destination and every form page.
        testWidgets('Authenticator renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: AuthenticatorPage(locale: locale),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('More renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: MorePage(
                locale: locale,
                onLocaleChanged: (_) {},
                themeMode: ThemeMode.system,
                onThemeModeChanged: (_) {},
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Settings renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: SettingsPage(
                locale: locale,
                onLocaleChanged: (_) {},
                themeMode: ThemeMode.system,
                onThemeModeChanged: (_) {},
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Sync renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: SyncPage(locale: locale),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Account History renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: AccountHistoryPage(
                account: BankAccount(
                  bankName: 'Mellat',
                  cardNumber: '6037991123456789',
                  accountNumber: '',
                  iban: '',
                  balanceToman: 1200000,
                  id: 'a1',
                ),
                locale: locale,
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('Profile Detail renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: ProfileDetailPage(
                locale: locale,
                store: NotebookStore(vault: InMemorySecretVault()),
                profileId: 'p1',
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('QR Scanner renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: QrScannerPage(
                locale: locale,
                startDelay: Duration.zero,
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        });

        testWidgets('PIN setup renders without exceptions: $label',
            (tester) async {
          await pumpScreen(
            tester,
            brightness: schemeBrightness,
            schemeBrightness: schemeBrightness,
            size: size,
            builder: (_) => Scaffold(
              body: PinSetupScreen(locale: locale),
            ),
          );
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
