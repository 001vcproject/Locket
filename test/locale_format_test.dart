import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    hide GlobalCupertinoLocalizations, GlobalMaterialLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/app_shell.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/bank_accounts_page.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:locket/features/accounting/detected_senders_page.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:locket/features/daftarche/profile_detail_page.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';
import 'notebook_fakes.dart';
import 'test_channel_mocks.dart';

/// Locale behaviour for R-055: the selected locale is the single
/// source of truth for direction, digits, dates and currency, while
/// technical identifiers stay Latin and LTR, and formatting never
/// changes the underlying numeric value.
void main() {

  mockSecureStorageChannel();
  group('central formatting', () {
    test('formatToman follows the locale', () {
      expect(formatToman(1234567, 'fa'), '۱٬۲۳۴٬۵۶۷ تومان');
      expect(formatToman(1234567, 'en'), '1,234,567 Toman');
      expect(formatToman(0, 'en'), '0 Toman');
      expect(formatToman(-5000, 'en'), '-5,000 Toman');
      expect(formatToman(-5000, 'fa'), '-۵٬۰۰۰ تومان');
      // The default stays Persian, preserving the previous behaviour
      // of the old Persian-only callers.
      expect(formatToman(1000, 'fa'), '۱٬۰۰۰ تومان');
    });

    test('formatNumber groups with the locale separator and digits', () {
      expect(formatNumber(1234567, 'fa'), '۱٬۲۳۴٬۵۶۷');
      expect(formatNumber(1234567, 'en'), '1,234,567');
      expect(formatNumber(42, 'fa'), '۴۲');
      expect(formatNumber(42, 'en'), '42');
      expect(formatNumber(-7, 'fa'), '-۷');
    });

    test('formatDecimal trims zeros and localizes the separator', () {
      expect(formatDecimal(100.0, 'en'), '100');
      expect(formatDecimal(100.5, 'fa'), '۱۰۰٫۵');
      expect(formatDecimal(1234.56, 'en'), '1,234.56');
      expect(formatDecimal(1234.56, 'fa'), '۱٬۲۳۴٫۵۶');
    });

    test('digit helpers convert both ways', () {
      expect(toLatinDigits('۱۲۳۴۵۶۷۸۹۰'), '1234567890');
      expect(toLatinDigits('١٢٣٤٥'), '12345');
      expect(toLocalizedDigits('123', 'fa'), '۱۲۳');
      expect(toLocalizedDigits('۱۲۳', 'en'), '123');
      expect(toLocalizedDigits('abc۱۲۳', 'en'), 'abc123');
      expect(isFaLocale('fa'), isTrue);
      expect(isFaLocale('en'), isFalse);
      expect(isFaLocale('xx'), isFalse);
    });

    test('formatDateTime follows the locale calendar (R-117)', () {
      // 2026-12-02 is 11 Azar 1405.
      final date = DateTime(2026, 12, 2, 15, 4);
      expect(formatDateTime(date, 'en'), '2026/12/02 15:04');
      expect(formatDateTime(date, 'fa'), '۱۴۰۵/۰۹/۱۱ ۱۵:۰۴');
      expect(
        formatDateTimeMillis(date.millisecondsSinceEpoch, 'fa'),
        '۱۴۰۵/۰۹/۱۱ ۱۵:۰۴',
      );
    });

    test('parseLocalizedNumber accepts Persian, Arabic and Latin digits',
        () {
      expect(parseLocalizedNumber('۱۲۳۴'), 1234);
      expect(parseLocalizedNumber('١٢٣٤'), 1234);
      expect(parseLocalizedNumber('1234'), 1234);
      expect(parseLocalizedNumber('۱٬۲۳۴٫۵'), 1234.5);
      expect(parseLocalizedNumber('1,234.5'), 1234.5);
      expect(parseLocalizedNumber('۵۰۰۰۰'), 50000);
      expect(parseLocalizedNumber('-۱۲۳'), -123);
      expect(parseLocalizedNumber('−۱۲۳'), -123);
      expect(parseLocalizedNumber(''), isNull);
      expect(parseLocalizedNumber('abc'), isNull);
      expect(parseLocalizedNumber('1.2.3'), isNull);
      expect(parseLocalizedNumber('12a'), isNull);
    });

    test('formatting never changes the underlying numeric value', () {
      const amount = 1234567;
      expect(formatToman(amount, 'fa'), isNot(contains('1234567')));
      expect(formatToman(amount, 'en'), contains('1,234,567'));
      // Round-tripping the displayed Persian text recovers the value.
      expect(parseLocalizedNumber(toPersianDigits('$amount')), amount);
      expect(parseLocalizedInt('۱۲۳۴'), 1234);
      expect(parseLocalizedInt('۱۲٫۵'), isNull);
    });

    test('identifiers are never digit-converted', () {
      // Even Persian-digit input normalizes to Latin identifiers.
      expect(groupCardNumber('۶۰۳۷۹۹۱۱۲۳۴۵۶۷۸۹'), '6037 9911 2345 6789');
      expect(maskNumber('۶۰۳۷۹۹۱۱۲۳۴۵۶۷۸۹'), '•••• •••• •••• 6789');
      expect(
        groupIban('IR۱۲۳۴۵۶۷۸۹۰۱۲۳۴۵۶۷۸۹۰۱۲۳۴'),
        'IR 1234 5678 9012 3456 7890 1234',
      );
      expect(
        maskIban('IR123456789012345678901234'),
        'IR •••• •••• •••• •••• •••• 1234',
      );
      expect(isValidIban('IR۱۲۳۴۵۶۷۸۹۰۱۲۳۴۵۶۷۸۹۰۱۲۳۴'), isTrue);
      // Latin identifiers pass through untouched in both locales.
      expect(toLocalizedDigits('IR1234', 'fa'), 'IR۱۲۳۴');
      expect(groupIban('IR123456789012345678901234'), contains('IR'));
    });
  });

  group('direction and icons', () {
    test('navigation chevrons mirror with the text direction', () {
      // Icons.chevron_right flips automatically in RTL (its
      // matchTextDirection is true), so the same icon points forward
      // in both locales; no per-locale icon swap is needed.
      expect(Icons.chevron_right.matchTextDirection, isTrue);
      expect(Icons.arrow_back.matchTextDirection, isTrue);
      expect(Icons.arrow_forward.matchTextDirection, isTrue);
    });

    testWidgets('fa locale activates RTL direction', (tester) async {
      await tester.pumpWidget(
        testApp(
          locale: 'fa',
          home: DashboardPage(locale: 'fa', onNavigate: _noop, ratesService: offlineRatesService()),
        ),
      );
      await tester.pumpAndSettle();
      expect(Directionality.of(tester.element(find.byType(DashboardPage))),
          TextDirection.rtl);
    });

    testWidgets('en locale activates LTR direction', (tester) async {
      await tester.pumpWidget(
        testApp(
          locale: 'en',
          home: DashboardPage(locale: 'en', onNavigate: _noop, ratesService: offlineRatesService()),
        ),
      );
      await tester.pumpAndSettle();
      expect(Directionality.of(tester.element(find.byType(DashboardPage))),
          TextDirection.ltr);
    });
  });

  group('screens in both locales', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({
        'bank_accounts':
            '[{"bankName":"Mellat","cardNumber":"6037991123456789","accountNumber":"","iban":"IR123456789012345678901234","balanceToman":1200000,"id":"a1"}]',
        'other_assets':
            '[{"kind":"cash","name":"Wallet","amount":50000},{"kind":"dollar","name":"USD","amount":100}]',
      });
    });

    testWidgets('Dashboard shows Persian digits in fa, Latin in en',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          locale: const Locale('fa'),
          home: Scaffold(
            body: DashboardPage(locale: 'fa', onNavigate: _noop, ratesService: offlineRatesService()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The same formatted total appears twice — the hero balance and
      // the donut centre. With the old lazy ListView the donut sat
      // below the fold and was never built; the dashboard is a
      // non-lazy SingleChildScrollView now (R-140), so both are in
      // the tree and findsWidgets is the honest pin.
      expect(find.text('۱٬۲۵۰٬۰۰۰ تومان'), findsWidgets);
      expect(find.text('1,250,000 Toman'), findsNothing);

      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          locale: const Locale('en'),
          home: Scaffold(
            body: DashboardPage(locale: 'en', onNavigate: _noop, ratesService: offlineRatesService()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Hero balance + donut centre, both built (non-lazy dashboard,
      // R-140).
      expect(find.text('1,250,000 Toman'), findsWidgets);
      expect(find.text('۱٬۲۵۰٬۰۰۰ تومان'), findsNothing);
    });

    testWidgets('Bank account card localizes numbers in fa, IR stays Latin',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          locale: const Locale('fa'),
          home: Scaffold(
            body: BankAccountCard(
              account: BankAccount(
                bankName: 'Mellat',
                cardNumber: '6037991123456789',
                accountNumber: '',
                iban: 'IR123456789012345678901234',
                balanceToman: 1200000,
              ),
              locale: 'fa',
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              onChanged: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Balance and card number are localized (R-060); the number is
      // masked by default now (D-143), so its Persian mask shows and
      // the IBAN is nowhere on the face — it keeps its Latin IR
      // prefix in the details view instead.
      expect(find.text('۱٬۲۰۰٬۰۰۰ تومان'), findsOneWidget);
      expect(find.text('•••• •••• •••• ۶۷۸۹'), findsOneWidget);
      expect(find.textContaining('IR'), findsNothing);
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      // The IBAN edit field holds the same value, so match the
      // read-only row's Text widget only.
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Text &&
              (widget.data ?? '').startsWith('IR'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('Bank Accounts pager label localizes in both locales',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          locale: const Locale('fa'),
          home: Scaffold(
              body: BankAccountsPage(
            locale: 'fa',
            cvvStore: CvvStore(vault: InMemorySecretVault()),
          )),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('۱ / ۱'), findsNothing); // single account: no dots
      expect(find.text('۱٬۲۰۰٬۰۰۰ تومان'), findsOneWidget);
    });

    testWidgets('Detected senders and sync page render in both locales',
        (tester) async {
      for (final locale in ['en', 'fa']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: LocketTheme.lightTheme,
            home: Scaffold(body: DetectedSendersPage(locale: locale)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(
          MaterialApp(
            theme: LocketTheme.lightTheme,
            home: Scaffold(body: SyncPage(locale: locale)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Notebook list keeps the email Latin in fa',
        (tester) async {
      final store = NotebookStore(
        backend: MemoryBackend(),
        vault: InMemorySecretVault(),
      );
      final profile = await store.addProfile(
        email: 'meelad@example.com',
        description: '',
      );
      await store.addCredential(
        profileId: profile.id,
        title: 'GitHub PAT',
        value: 'ghp_exampletokenvalue',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          locale: const Locale('fa'),
          home: Scaffold(
            body: DaftarchePage(locale: 'fa', store: store),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('meelad@example.com'), findsOneWidget);
      // One credential, counted in Persian digits.
      expect(find.text('۱ اعتبارنامه'), findsOneWidget);
      expect(find.text('1 credentials'), findsNothing);
    });

    testWidgets('Notebook profile detail renders in both locales',
        (tester) async {
      final store = NotebookStore(
        backend: MemoryBackend(),
        vault: InMemorySecretVault(),
      );
      final profile = await store.addProfile(
        email: 'meelad@example.com',
        description: 'Main inbox',
      );
      await store.addCredential(
        profileId: profile.id,
        title: 'GitHub PAT',
        value: 'ghp_exampletokenvalue',
      );
      for (final locale in ['en', 'fa']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: LocketTheme.lightTheme,
            locale: Locale(locale),
            home: Scaffold(
              body: ProfileDetailPage(
                locale: locale,
                store: store,
                profileId: profile.id,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('meelad@example.com'), findsOneWidget);
        expect(find.text('GitHub PAT'), findsOneWidget);
      }
    });

    testWidgets('mixed Persian and English text renders readably',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          locale: const Locale('fa'),
          home: Scaffold(
            body: Column(
              children: [
                Text(toLocalizedDigits('Balance 1234', 'fa')),
                const Text('meelad@example.com'),
                const Text('IR123456789012345678901234'),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Balance ۱۲۳۴'), findsOneWidget);
      expect(find.text('meelad@example.com'), findsOneWidget);
      expect(find.text('IR123456789012345678901234'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('language switching', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      // flutter_secure_storage has no test implementation; answer its
      // method channel so PinLock.hasPin() resolves to "no PIN set"
      // and the shell gets past its PIN check. Without this the
      // harness stays on the PIN spinner and no page ever renders.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel(
            'plugins.it_nomads.com/flutter_secure_storage'),
        (MethodCall call) async => null,
      );
    });

    testWidgets('switching locale updates direction and digits at once',
        (tester) async {
      // Mirror main.dart: the harness owns the locale, passes it to
      // MaterialApp (which sets the ambient direction) and to the
      // shell (which passes the string down to the screens).
      await tester.pumpWidget(const _SwitchingHarness());
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsWidgets);
      expect(find.text('داشبورد'), findsNothing);

      // The language row in More (which IS Settings, U-S12) toggles
      // en <-> fa (U-S21: the current language by name). The
      // Dashboard page is offstage in the stack while More is
      // selected, so the direction check runs after selecting the
      // Dashboard again.
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      // The harness runs at the default 800x600 size, so the shell
      // shows the rail, not the bottom bar: tap the destination label
      // directly (the Dashboard page header is offstage, so only the
      // navigation label matches).
      await tester.tap(find.text('داشبورد'));
      await tester.pumpAndSettle();
      expect(find.text('داشبورد'), findsWidgets);
      expect(find.text('Dashboard'), findsNothing);
      expect(
        Directionality.of(tester.element(find.byType(DashboardPage))),
        TextDirection.rtl,
      );

      // U-S12/U-S21: More is Settings; the language row shows 'فارسی'.
      await tester.tap(find.text('بیشتر'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('فارسی'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      expect(find.text('Dashboard'), findsWidgets);
      expect(
        Directionality.of(tester.element(find.byType(DashboardPage))),
        TextDirection.ltr,
      );
    });
  });
}

/// Test app wired like the real app: localization delegates and both
/// supported locales, so a fa locale really activates RTL.
MaterialApp testApp({required String locale, required Widget home}) {
  return MaterialApp(
    theme: LocketTheme.lightTheme,
    locale: Locale(locale),
    supportedLocales: const [Locale('en'), Locale('fa')],
    localizationsDelegates: const [
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Scaffold(body: home),
  );
}

void _noop(int _) {}

/// Minimal mirror of main.dart's locale ownership for the switching
/// test: one stateful locale drives both MaterialApp.locale and the
/// shell's locale string.
class _SwitchingHarness extends StatefulWidget {
  const _SwitchingHarness();

  @override
  State<_SwitchingHarness> createState() => _SwitchingHarnessState();
}

class _SwitchingHarnessState extends State<_SwitchingHarness> {
  String _locale = 'en';

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: LocketTheme.lightTheme,
      locale: Locale(_locale),
      supportedLocales: const [Locale('en'), Locale('fa')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: AppShell(
        locale: _locale,
        onLocaleChanged: (next) {
          setState(() {
            _locale = next;
          });
        },
        themeMode: ThemeMode.system,
        onThemeModeChanged: (_) {},
      ),
    );
  }
}
