import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Theme switch in More -> Settings (R-061, R-012): the switch flips
/// the whole app between dark and light immediately, and the choice
/// is remembered across restarts.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    // flutter_secure_storage has no test implementation; answer its
    // method channel so PinLock.hasPin() resolves to "no PIN set".
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (MethodCall call) async => null,
    );
  });

  group('themeModeFromSaved', () {
    test('maps the saved string to a ThemeMode', () {
      expect(themeModeFromSaved('dark'), ThemeMode.dark);
      expect(themeModeFromSaved('light'), ThemeMode.light);
      expect(themeModeFromSaved(null), ThemeMode.system);
      expect(themeModeFromSaved('bogus'), ThemeMode.system);
    });

    test('stores dark and light as plain strings', () {
      expect(themeModeToSaved(ThemeMode.dark), 'dark');
      expect(themeModeToSaved(ThemeMode.light), 'light');
      // U-S3: 'system' round-trips instead of collapsing to 'light'.
      expect(themeModeToSaved(ThemeMode.system), 'system');
      expect(themeModeFromSaved('system'), ThemeMode.system);
    });
  });

  Future<void> pumpSettings(
    WidgetTester tester, {
    required ThemeMode themeMode,
    required ValueChanged<ThemeMode> onChanged,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            locale: 'en',
            onLocaleChanged: (_) {},
            themeMode: themeMode,
            onThemeModeChanged: onChanged,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('theme choice in Settings flips between dark and light (U-S2/U-S3)',
      (WidgetTester tester) async {
    var reported = ThemeMode.system;
    await pumpSettings(
      tester,
      themeMode: ThemeMode.light,
      onChanged: (mode) => reported = mode,
    );

    // U-S2/U-S3: the Switch is a three-way segmented choice now
    // (System / Light / Dark), so "follow system" is reachable and
    // the row tap can no longer toggle twice.
    expect(find.text('Follow system theme'), findsOneWidget);
    expect(find.text('Light theme'), findsOneWidget);
    expect(find.text('Dark theme'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    var selected =
        tester.widget<SegmentedButton<ThemeMode>>(
          find.byType(SegmentedButton<ThemeMode>),
        ).selected;
    expect(selected, {ThemeMode.light});

    await tester.tap(find.text('Dark theme'));
    await tester.pumpAndSettle();
    expect(reported, ThemeMode.dark);
  });

  testWidgets('theme choice reports light when tapped from dark',
      (WidgetTester tester) async {
    var reported = ThemeMode.system;
    await pumpSettings(
      tester,
      themeMode: ThemeMode.dark,
      onChanged: (mode) => reported = mode,
    );

    final selected =
        tester.widget<SegmentedButton<ThemeMode>>(
          find.byType(SegmentedButton<ThemeMode>),
        ).selected;
    expect(selected, {ThemeMode.dark});

    await tester.tap(find.text('Light theme'));
    await tester.pumpAndSettle();
    expect(reported, ThemeMode.light);
  });

  testWidgets('theme choice offers following the system theme',
      (WidgetTester tester) async {
    var reported = ThemeMode.system;
    await pumpSettings(
      tester,
      themeMode: ThemeMode.dark,
      onChanged: (mode) => reported = mode,
    );

    await tester.tap(find.text('Follow system theme'));
    await tester.pumpAndSettle();
    expect(reported, ThemeMode.system);
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    // U-S12: More IS the settings page now; there is no second tap.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
  }

  testWidgets('switch in the app changes the theme and persists it',
      (WidgetTester tester) async {
    await pumpApp(tester);
    await openSettings(tester);

    expect(find.text('Dark theme'), findsOneWidget);
    final appBefore = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(appBefore.themeMode, ThemeMode.system);

    await tester.tap(find.text('Dark theme'));
    await tester.pumpAndSettle();

    final appAfter = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(appAfter.themeMode, ThemeMode.dark);
    // The choice reached storage, so the next cold start restores it.
    // Read through the store: on Windows the raw value is encrypted
    // (S-S7), so the plaintext is only visible through JsonStore.
    expect(await JsonStore().loadString('themeMode'), 'dark');
  });

  testWidgets('a saved dark choice is restored on a cold start',
      (WidgetTester tester) async {
    // Simulate the previous run having saved the choice.
    final store = JsonStore();
    await store.saveString('themeMode', 'dark');

    // A cold start reads the saved value through the same path main()
    // uses, and the app opens in the dark theme.
    final saved = await JsonStore().loadString('themeMode');
    await tester.pumpWidget(
      MyApp(
        initialThemeMode: themeModeFromSaved(saved),
      ),
    );
    await tester.pumpAndSettle();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });
}
