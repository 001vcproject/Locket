import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/features/accounting/account_history_page.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/dashboard/dashboard_charts.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'memory_backend.dart';

/// Phase 2 of the R-075 redesign (D-052): the screens rebuilt on the
/// reworked Design System. These tests pin the outcomes of the
/// rebuild itself — the Dashboard hero and section titles (bold
/// since R-093: the quiet hero and tracked section labels of D-052
/// were superseded by the former bold direction), the neutral
/// history rows, the Settings list rows, and the neutral lock
/// screen — on top of the behaviour tests that already cover each
/// screen's flows.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  Future<void> pumpDashboard(
    WidgetTester tester, {
    required ValueChanged<int> onNavigate,
  }) async {
    tester.view.physicalSize = const Size(400, 2000); // R-131: the quick actions stack, so the page grew; everything must build at once.
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: DashboardPage(
            locale: 'en',
            onNavigate: onNavigate,
            ratesService: offlineRatesService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('Dashboard (bold hero, heavy section titles)', () {
    testWidgets('Check SMS is a quiet action that opens Accounting',
        (tester) async {
      var navigatedTo = -1;
      await pumpDashboard(
        tester,
        onNavigate: (index) => navigatedTo = index,
      );
      // R-131: "Check SMS" appears twice now — the hero button and
      // the quick-action tile; both navigate to the scan. Tap the
      // first (the hero one).
      await tester.tap(find.text('Check SMS').first);
      await tester.pumpAndSettle();
      expect(navigatedTo, 1);
    });

    testWidgets('section headers are bold titles, not quiet labels',
        (tester) async {
      await pumpDashboard(tester, onNavigate: (_) {});
      // R-131: the shortcut section became "Quick actions"; the
      // header set is otherwise unchanged.
      for (final label in ['Overview', 'Quick actions']) {
        // Bold (R-093, D-091): the D-052 quiet tracked labels are
        // superseded — sections are announced by heavy 20 px titles.
        final text = tester.widget<Text>(find.text(label).first);
        expect(
          text.style?.fontSize,
          LocketTypography.sectionTitle.fontSize,
          reason: '$label is a bold title',
        );
        expect(
          text.style?.fontWeight,
          FontWeight.w700,
        );
      }
      // R-142 (R-D6): the "Charts" section header is gone — the
      // donut lives inside the Overview fold, and its empty state
      // only shows once the fold opens.
      expect(find.text('Charts'), findsNothing);
      await tester.tap(find.text('Overview'));
      await tester.pumpAndSettle();
      final charts = tester.widget<Text>(find.text('Charts').first);
      expect(
        charts.style?.fontSize,
        LocketTypography.sectionTitle.fontSize,
        reason: 'Charts is a bold title',
      );
    });

    testWidgets('chart value labels are heavy numerals (w700)',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      await pumpDashboard(tester, onNavigate: (_) {});
      // The chart is empty without assets, so check the style the
      // chart uses by rendering it directly with data. R-131: the
      // bar chart became a donut; the legend values keep the heavy
      // numerals (R-093).
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => CategoryDonutChart(
                segments: donutSegments(
                  bankToman: 100,
                  categoryTotals: const {
                    'cash': 100,
                    'gold': 10,
                    'crypto': 2,
                  },
                  colors: donutSliceColors(LocketTheme.colorsOf(context)),
                ),
                totalToman: 212,
                locale: 'en',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Bold (R-093): chart values are heavy w700 numerals, not
      // the w600 of the quiet D-052 chart.
      final value = tester.widget<Text>(find.text('100').first);
      expect(value.style?.fontWeight, FontWeight.w700);
    });
  });

  group('Account history (neutral rows)', () {
    testWidgets('document rows are list rows, never coloured avatars',
        (tester) async {
      tester.view.physicalSize = const Size(360, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final backend = MemoryBackend();
      backend.lists[LedgerStore.documentsKey] = [
        LedgerDocument(
          id: 'd1',
          accountId: 'a1',
          kind: 'transaction',
          amountToman: -5000,
          statedBalanceToman: 95000,
          description: '',
          createdAtMillis: 1796227200000,
        ).toJson(),
        LedgerDocument(
          id: 'd2',
          accountId: 'a1',
          kind: 'opening',
          amountToman: 100000,
          description: '',
          createdAtMillis: 1796140800000,
        ).toJson(),
      ];
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: AccountHistoryPage(
              account: BankAccount(
                bankName: 'Mellat',
                cardNumber: '6037991123456789',
                accountNumber: '',
                iban: 'IR123456789012345678901234',
                balanceToman: 95000,
                id: 'a1',
              ),
              locale: 'en',
              ledgerStore: LedgerStore(backend: backend),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Both documents render as Design System list rows with a
      // neutral icon tile; the kind is told by icon and label.
      expect(find.byType(LocketListRow), findsNWidgets(2));
      expect(find.byType(CircleAvatar), findsNothing);
      expect(find.text('Transaction'), findsOneWidget);
      expect(find.text('Opening'), findsOneWidget);
      // The stated balance of the transaction row is still shown.
      expect(find.textContaining('Stated balance'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Settings (Design System list rows)', () {
    testWidgets('rows are LocketListRow; language shows its name, theme is a radio sheet (U-S2/U-S3/U-S21, R-105)',
        (tester) async {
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
      // Eight settings rows (R-119 added Import and Full backup; the
      // full backup's Restore is a button beside Backup, not a row):
      // Language, Appearance, Lock Settings, Synchronization,
      // Notifications & background, Export data, Import, Full backup.
      expect(find.byType(LocketListRow), findsNWidgets(8));
      // The export title and its action button share the label.
      expect(find.text('Export data'), findsNWidgets(2));
      expect(find.text('Import'), findsNWidgets(2));
      expect(find.byType(ListTile), findsNothing);
      // U-S21: the current language by name, not the other one's code.
      final language = tester.widget<Text>(find.text('English'));
      expect(language.style?.color, LocketColorScheme.light.onSurface);
      expect(language.style?.fontWeight, FontWeight.w600);
      expect(find.text('FA'), findsNothing);
      // U-S2/U-S3, R-105: the theme Switch is a three-way radio
      // choice in a sheet now. The row shows the short value; the
      // sheet shows the full names.
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(SegmentedButton<ThemeMode>), findsNothing);
      expect(find.text('Light'), findsOneWidget);
      expect(find.text('Follow system theme'), findsNothing);

      await tester.tap(find.text('Appearance'));
      await tester.pumpAndSettle();
      expect(find.text('Follow system theme'), findsOneWidget);
      expect(find.text('Light theme'), findsOneWidget);
      expect(find.text('Dark theme'), findsOneWidget);
    });
  });

  group('Lock screen (neutral, on the Design System keypad)', () {
    testWidgets('lock icon sits on a neutral circle, not a teal tint',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(locale: 'en', onUnlocked: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LocketPinKeypad), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Container &&
              widget.decoration is BoxDecoration &&
              (widget.decoration as BoxDecoration).color ==
                  LocketColorScheme.light.primaryContainer,
        ),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
