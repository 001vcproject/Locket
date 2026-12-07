import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/l10n/app_strings.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';

/// Phase 2 of the redesign (R-072) as reworked by R-075 (D-052):
/// the Design System is wired into the app and every screen is built
/// on it. These tests pin the outcomes that the older screen tests do
/// not: the live theme, the Dashboard hero, the absence of module
/// accent bars, the Design System lock keypad, and the fixed sync
/// copy (R-070).
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
          (MethodCall call) async => null,
        );
  });

  group('the Design System is wired into the app (D-048 superseded)', () {
    testWidgets('MyApp runs on LocketTheme, not the old theme', (tester) async {
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(app.theme?.colorScheme.surface, LocketColors.paper);
      expect(
          app.theme?.colorScheme.primary, const Color(0xFF141414));
      expect(app.darkTheme?.colorScheme.surface, LocketColors.night);
      expect(
          app.darkTheme?.colorScheme.primary, const Color(0xFFF3F3F0));
    });
  });

  group('Dashboard hero (D-052)', () {
    Future<void> pumpDashboard(WidgetTester tester) async {
      tester.view.physicalSize = const Size(400, 1400);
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
    }

    testWidgets(
      'hero has no decorative pill, only a quiet secondary action (U-N10)',
      (tester) async {
        await pumpDashboard(tester);
        // U-N10: the "Active" pill never changed, so it was decoration;
        // the hero shows the counts as chips instead.
        expect(find.byType(LocketStatusPill), findsNothing);
        expect(find.text('Active'), findsNothing);
        // The Dashboard action is a quiet outlined button, not a large
        // fully-rounded primary one: the hero is information, not a
        // banner. The empty chart state below it has its own primary
        // button, so pick out the secondary one by label.
        final secondary = tester
            .widgetList<LocketSecondaryButton>(
              find.byType(LocketSecondaryButton),
            )
            .where((b) => b.label == 'Check SMS')
            .toList();
        expect(secondary, hasLength(1));
        expect(
          tester
              .widgetList<LocketPrimaryButton>(find.byType(LocketPrimaryButton))
              .where((b) => b.rounded && b.expanded),
          isEmpty,
        );
        // No progress bar in the hero: the bank share is shown by the
        // bank-total summary card instead.
        expect(find.byType(LinearProgressIndicator), findsNothing);
      },
    );

    testWidgets('Dashboard cards carry no module accent bar', (tester) async {
      await pumpDashboard(tester);
      expect(find.byType(LocketCard), findsWidgets);
      // The old 4 px accent bar was a Container with a fixed height
      // of 4; no such bar exists anywhere on the Dashboard now.
      expect(
        find.byWidgetPredicate(
          (widget) => widget is Container && widget.constraints?.maxHeight == 4,
        ),
        findsNothing,
      );
    });

    testWidgets('hero balance is the very large heavy style', (tester) async {
      await pumpDashboard(tester);
      final balance = tester.widget<Text>(find.text('0 Toman').first);
      expect(balance.style?.fontSize, LocketTypography.balanceHero.fontSize);
      // R-093: the hero balance is w800 in the bold direction (was w300).
      expect(balance.style?.fontWeight, FontWeight.w800);
    });
  });

  group('lock screen uses the Design System keypad', () {
    testWidgets('LockScreen renders LocketPinKeypad', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(locale: 'en', onUnlocked: () {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LocketPinKeypad), findsOneWidget);
      expect(find.text('Enter PIN'), findsOneWidget);
      // The Unlock action is the Design System primary button.
      expect(find.byType(LocketPrimaryButton), findsOneWidget);
    });
  });

  group('sync copy no longer says secrets never leave the device (R-070)', () {
    test('syncPrivacyNote says secrets sync through the private sync', () {
      for (final locale in ['en', 'fa']) {
        final note = AppStrings.t('syncPrivacyNote', locale);
        expect(note, isNot(contains('never leave')));
        expect(note, isNot(contains('هرگز')));
      }
      expect(
        AppStrings.t('syncPrivacyNote', 'en').toLowerCase(),
        contains('sync'),
      );
      expect(AppStrings.t('syncPrivacyNote', 'fa'), contains('همگام'));
      expect(AppStrings.t('syncPrivacyNote', 'en'), contains('Authenticator'));
    });

    test('deleteAccountBody says the deletion reaches synced devices', () {
      expect(
        AppStrings.t('deleteAccountBody', 'en'),
        contains('other synced devices'),
      );
      expect(
        AppStrings.t('deleteAccountBody', 'fa'),
        contains('دستگاه‌های دیگر'),
      );
    });
  });
}
