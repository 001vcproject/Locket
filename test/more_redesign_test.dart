import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/features/more/settings_page.dart';
import 'package:locket/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'sync_engine_test.dart';

/// The More redesign (R-105): a grouped premium list — Preferences
/// (Language, Appearance as a radio sheet), Lock settings,
/// Synchronization with a warning dot on failure, Notifications &
/// background, Data export, version — and no duplicated header card.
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

  Future<void> pumpShell(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const MyApp());
    await tester.pumpAndSettle();
  }

  Future<void> openSettings(WidgetTester tester) async {
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
  }

  testWidgets('More is a grouped list with all five groups',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await openSettings(tester);

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Preferences'), findsOneWidget);
    expect(find.text('Language'), findsOneWidget);
    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('Lock Settings'), findsOneWidget);
    expect(find.text('Synchronization'), findsOneWidget);
    expect(find.text('Notifications & background'), findsOneWidget);
    // R-119: the data section is "Data & backup" now.
    expect(find.text('Data & backup'), findsOneWidget);
    expect(find.text('Data'), findsNothing);
    // R-142 (R-D8): the export/import/backup rows live on the
    // sub-page now — the Settings page keeps only the one row.
    expect(find.text('Export data'), findsNothing);
    expect(find.text('Import'), findsNothing);
    expect(find.text('Full backup'), findsNothing);
    await tester.ensureVisible(find.text('Data & backup'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Data & backup'));
    await tester.pumpAndSettle();
    expect(find.text('Export data'), findsWidgets);
    expect(find.text('Import'), findsWidgets);
    expect(find.text('Full backup'), findsWidgets);
    // No Support, Profile, Addresses or Payment rows: Locket has
    // none of those.
    expect(find.text('Support'), findsNothing);
    expect(find.text('Profile'), findsNothing);
    expect(find.text('Addresses'), findsNothing);
    expect(find.text('Payment methods'), findsNothing);
  });

  testWidgets('Appearance opens a radio sheet and applies the choice',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await openSettings(tester);

    // The row shows the short value; the sheet shows the full names.
    expect(find.text('System'), findsOneWidget);

    await tester.tap(find.text('Appearance'));
    await tester.pumpAndSettle();

    // The sheet lists the three choices by name — real strings, not
    // the raw keys the old segments fell back to.
    expect(find.text('Follow system theme'), findsOneWidget);
    expect(find.text('Light theme'), findsOneWidget);
    expect(find.text('Dark theme'), findsOneWidget);
    expect(find.text('system'), findsNothing);

    await tester.tap(find.text('Dark theme'));
    await tester.pumpAndSettle();

    // The sheet closed and the row now shows the chosen short value.
    expect(find.text('Follow system theme'), findsNothing);
    expect(find.text('Dark'), findsOneWidget);
    // The app itself went dark.
    expect(Theme.of(tester.element(find.text('Settings'))).brightness,
        Brightness.dark);
  });

  testWidgets('Notifications & background opens the settings page',
      (WidgetTester tester) async {
    await pumpShell(tester, const Size(400, 800));

    await openSettings(tester);
    await tester.tap(find.text('Notifications & background'));
    await tester.pumpAndSettle();

    // R-128 (Phase 3): the real settings page with the per-category
    // toggles, quiet hours and the Permissions Center link.
    expect(find.text('Notifications & background'), findsWidgets);
    expect(find.text('Due reminders'), findsOneWidget);
    expect(find.text('New transaction alerts'), findsOneWidget);
    expect(find.text('Quiet hours'), findsOneWidget);
    expect(find.text('Permissions Center'), findsOneWidget);
  });

  Future<void> pumpSettings(
    WidgetTester tester,
    SyncController? controller,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SettingsPage(
            locale: 'en',
            onLocaleChanged: (_) {},
            themeMode: ThemeMode.system,
            onThemeModeChanged: (_) {},
            syncController: controller,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a failed sync shows a warning dot on the Sync row',
      (WidgetTester tester) async {
    final backend = MemoryBackend();
    // Seed one row so the initial sync has something to push — and
    // fail pushing it, so the controller records an error.
    await backend.saveList('other_assets', [
      {
        'id': 'a1',
        'kind': 'cash',
        'name': 'Wallet',
        'amount': 1,
        'updatedAtMillis': 100,
      },
    ]);
    final transport = FakeTransport()..failUpserts = true;
    final controller = SyncController(
      transport: transport,
      backend: backend,
      connectivityEnabled: false,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.error, isNotNull);

    await pumpSettings(tester, controller);

    expect(find.text('Synchronization needs attention.'), findsOneWidget);
    // The dot: an 8 px error-coloured circle next to the chevron.
    final dot = find.descendant(
      of: find.ancestor(
        of: find.text('Synchronization'),
        matching: find.byType(LocketListRow),
      ),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle,
      ),
    );
    expect(dot, findsOneWidget);
  });

  testWidgets('a healthy sync shows no warning dot',
      (WidgetTester tester) async {
    final controller = SyncController(
      transport: FakeTransport(),
      backend: MemoryBackend(),
      connectivityEnabled: false,
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    expect(controller.error, isNull);

    await pumpSettings(tester, controller);

    expect(
      find.text('Keep your data the same on all your devices.'),
      findsOneWidget,
    );
    expect(find.text('Synchronization needs attention.'), findsNothing);
  });
}
