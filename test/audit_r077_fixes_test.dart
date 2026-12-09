import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/utils/clipboard.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/features/sms/bank_detector.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Pinning tests for the docs/audits/AUDIT_R077.md Round 2 fixes: each test pins
/// one finding so a regression fails here first.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('C-01 corrupt local JSON', () {
    test('JsonStore.loadList throws instead of returning empty', () async {
      SharedPreferences.setMockInitialValues({
        'corrupt_key': '{not json',
      });
      final store = JsonStore();
      expect(
        () => store.loadList('corrupt_key'),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('JsonStore.loadList throws on a non-list shape', () async {
      SharedPreferences.setMockInitialValues({
        'corrupt_key': '{"a": 1}',
      });
      final store = JsonStore();
      expect(
        () => store.loadList('corrupt_key'),
        throwsA(isA<CorruptStoreException>()),
      );
    });
  });

  group('S-S3 clipboard auto-clear', () {
    test('copyAndClear writes, then clears after the delay', () async {
      String? clipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform,
              (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        // R4-S2: the clear reads the clipboard back first, so the
        // mock must answer getData with what is currently on it.
        if (call.method == 'Clipboard.getData') {
          return {'text': clipboard};
        }
        return null;
      });
      await ClipboardHelper.copyAndClear(
        '123456',
        clearAfter: const Duration(milliseconds: 50),
      );
      expect(clipboard, '123456');
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(clipboard, '');
    });

    test('a newer copy is never wiped by an older timer', () async {
      String? clipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform,
              (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        // R4-S2: see the mock above.
        if (call.method == 'Clipboard.getData') {
          return {'text': clipboard};
        }
        return null;
      });
      unawaited(ClipboardHelper.copyAndClear(
        'first',
        clearAfter: const Duration(milliseconds: 50),
      ));
      await ClipboardHelper.copyAndClear(
        'second',
        clearAfter: const Duration(seconds: 60),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(clipboard, 'second');
    });
  });

  group('S-S4 SMS sender exact match', () {
    test('a longer number containing 300033 does not detect Mellat', () {
      expect(detectBank('1300033', 'مانده: ۱۰۰۰۰ تومان'), isNull);
    });

    test('the bare short code 300033 still detects Mellat', () {
      final bank = detectBank('300033', 'مانده: ۱۰۰۰۰ تومان');
      expect(bank, isNotNull);
      expect(bank!.englishName, contains('Mellat'));
    });
  });

  group('S-N3 TOTP period bound', () {
    test('a period over one day is rejected', () {
      expect(
        () => parseOtpauthUri(
          'otpauth://totp/X?secret=<redacted>&period=90000',
        ),
        throwsA(isA<TotpException>()),
      );
    });
  });

  group('U-M5 bank avatar initial', () {
    test('a Persian bank name gives the bank letter, not "ب"', () {
      expect(bankAvatarInitial('بانک تجارت'), 'ت');
      expect(bankAvatarInitial('بانک ملت'), 'م');
      expect(bankAvatarInitial('Tejarat'), 'T');
      expect(bankAvatarInitial(''), '?');
    });
  });

  group('U-S1 segmented selected colour', () {
    test('the selected segment is the accent container, not invisible',
        () {
      final theme = LocketTheme.lightTheme;
      final style = theme.segmentedButtonTheme.style;
      final selected = style?.backgroundColor?.resolve(
        {WidgetState.selected},
      );
      // D-156: a selected segment is a selected state, so it takes
      // the accent container — never the primary action fill.
      expect(selected, LocketColorScheme.light.primaryContainer);
    });
  });

  group('U-S3 theme mode round-trips', () {
    test('system survives a save/load round trip', () {
      expect(themeModeToSaved(ThemeMode.system), 'system');
      expect(themeModeFromSaved('system'), ThemeMode.system);
      expect(themeModeFromSaved(themeModeToSaved(ThemeMode.dark)),
          ThemeMode.dark);
      expect(themeModeFromSaved(themeModeToSaved(ThemeMode.light)),
          ThemeMode.light);
    });
  });

  // R-150 supersedes the brand: the app bar no longer carries the logo
  // or the word; it holds the three global actions (search,
  // notifications, profile). The logo itself still exists — the lock
  // screen shows it (see lock_screen.dart) — but the unlocked shell
  // builds no SvgPicture at all.
  group('U-N8 app-bar brand removed (R-150)', () {
    testWidgets('the app bar carries the global actions, no logo, no word',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (MethodCall call) async => null,
      );
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      expect(find.byType(SvgPicture), findsNothing);
      expect(find.text('Locket'), findsNothing);
      expect(find.byTooltip('Search'), findsOneWidget);
      expect(find.byTooltip('Notifications & background'), findsOneWidget);
      expect(find.byTooltip('Profile'), findsOneWidget);
    });
  });

  group('U-N9 app version in Settings', () {
    testWidgets('the installed version shows under the card',
        (WidgetTester tester) async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/package_info'),
        (MethodCall call) async {
          if (call.method == 'getAll') {
            return <String, dynamic>{
              'appName': 'Locket',
              'packageName': 'com.locket.locket',
              'version': '1.2.3',
              'buildNumber': '4',
              'buildSignature': '',
            };
          }
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(
          const MethodChannel('dev.fluttercommunity.plus/package_info'),
          null,
        );
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: SettingsPage(
            locale: 'en',
            onLocaleChanged: (_) {},
            themeMode: ThemeMode.light,
            onThemeModeChanged: (_) {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Locket 1.2.3 (4)'), findsOneWidget);
    });
  });

  group('U-N2 Dashboard refresh affordance', () {
    testWidgets('pull-to-refresh is the Dashboard refresh, no button',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (MethodCall call) async => null,
      );
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();
      // R-142 (R-D7): the hero refresh button is gone — the rates
      // card has no refresh button of its own either, and
      // pull-to-refresh is the page's one refresh (R-124's merged
      // work is untouched, only the affordance went).
      expect(
        find.descendant(
          of: find.byType(DashboardPage),
          matching: find.byTooltip('Refresh'),
        ),
        findsNothing,
      );
      expect(find.byType(RefreshIndicator), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('U-N12 re-tapping a tab scrolls to top', () {
    testWidgets('re-tapping Dashboard brings the hero back',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
        (MethodCall call) async => null,
      );
      tester.view.physicalSize = const Size(400, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MyApp());
      await tester.pumpAndSettle();

      expect(find.text('Total Balance'), findsOneWidget);
      // Scroll the hero off the top. R-140: the dashboard is a
      // non-lazy SingleChildScrollView now, so name IT (the shell
      // keeps the other tabs' ListViews mounted; a bare
      // find.byType(ListView) drags one of those instead).
      final dashboardScroll = find.descendant(
        of: find.byType(DashboardPage),
        matching: find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.vertical,
        ),
      );
      await tester.drag(dashboardScroll, const Offset(0, -600));
      await tester.pumpAndSettle();
      // R-140: the non-lazy dashboard builds every child, so the
      // scrolled-out hero still EXISTS in the tree — the assertion is
      // about being on screen, so check hit-testability instead of
      // existence.
      expect(find.text('Total Balance').hitTestable(), findsNothing);

      // Re-tapping the active destination rebuilds the page: the
      // hero is back at the top.
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Dashboard'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Total Balance').hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('U-N3 skeleton loaders', () {
    testWidgets('a skeleton renders at the size it stands in for',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const Scaffold(
            body: LocketSkeleton(width: 120, height: 16),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final box = tester.getSize(find.byType(LocketSkeleton));
      expect(box, const Size(120, 16));
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('a skeleton list renders three card rows',
        (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const Scaffold(body: LocketSkeletonList()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LocketSkeleton), findsNWidgets(3));
    });
  });

  group('U-S24 chart semantics label', () {
    test('every category appears with its Toman value', () {
      // R-132: the chart shows the asset categories' values in Toman.
      final label = displayKindsLabel(
        {
          'cash': 1000,
          'gold': 0,
          'coins': 0,
          'currency': 2500,
          'crypto': 0,
        },
        'en',
      );
      expect(label, contains('Cash'));
      expect(label, contains('1,000'));
      expect(label, contains('Currency'));
      expect(label, contains('2,500'));
      expect(label, contains('Toman'));
    });
  });
}
