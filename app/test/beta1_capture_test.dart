// Screenshot audit harness (R-075). Inert unless LOCKET_CAPTURE_DIR
// is set; then renders every section at 390x844 with the real
// Vazirmatn + MaterialIcons fonts and writes PNGs there. Widget
// rendering, not a real phone; say so in reports.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader;

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/core/app_lock.dart' show MemorySecureStore;
import 'package:locket/features/account/auth_page.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/accounting/accounts_page.dart';
import 'package:locket/features/accounting/monthly_report_page.dart';
import 'package:locket/features/accounting/notifications_page.dart';
import 'package:locket/features/accounting/senders_page.dart';
import 'package:locket/features/accounting/transactions_page.dart';
import 'package:locket/features/backup.dart';
import 'package:locket/features/home.dart';
import 'package:locket/features/more.dart';
import 'package:locket/core/sample_state.dart';
import 'package:locket/features/notebook/notebook_page.dart';
import 'package:locket/features/notebook/notes.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/notebook/obligations_page.dart';
import 'package:locket/features/notebook/reminders_page.dart';
import 'package:locket/features/onboarding/onboarding_page.dart';
import 'package:locket/features/onboarding/permissions.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:locket/ui/components.dart' show AmbientBackground;
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

class _FakePermissions implements PermissionsPlatform {
  @override
  Future<PermissionStatus> status() async => const PermissionStatus(
    sms: false,
    notifications: true,
    exactAlarm: false,
    batteryExempt: false,
    manufacturer: 'Xiaomi',
    isXiaomi: true,
  );
  @override
  Future<bool> requestSms() async => false;
  @override
  Future<bool> requestNotifications() async => true;
  @override
  Future<void> openExactAlarmSettings() async {}
  @override
  Future<void> requestBatteryExemption() async {}
  @override
  Future<bool> openAutostartSettings() async => true;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> setPersistentNotification(bool show) async {}
}

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // Fonts are loaded inside the test via tester.runAsync below;
    // loading them in setUpAll hangs under fake async.
  });
  testWidgets('beta1 screenshot audit capture', (tester) async {
    if (dir == null || dir.isEmpty) return;
    await tester.runAsync(() async {
      Future<void> load(String family, List<String> paths) async {
        final loader = FontLoader(family);
        for (final path in paths) {
          final bytes = await File(path).readAsBytes();
          loader.addFont(Future.value(ByteData.view(bytes.buffer)));
        }
        await loader.load();
      }

      await load('Vazirmatn', [
        'assets/fonts/Vazirmatn-Regular.ttf',
        'assets/fonts/Vazirmatn-Medium.ttf',
        'assets/fonts/Vazirmatn-SemiBold.ttf',
        'assets/fonts/Vazirmatn-Bold.ttf',
      ]);
      final flutterRoot = Platform.environment['FLUTTER_ROOT'] ??
          File(Platform.resolvedExecutable).parent.parent.parent.path;
      await load('MaterialIcons', [
        '$flutterRoot/bin/cache/artifacts/material_fonts/'
            'MaterialIcons-Regular.otf',
      ]);
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final out = Directory(dir);
    out.createSync(recursive: true);
    final boundaryKey = GlobalKey();
    var index = 0;

    Future<void> capture(String name, Widget page) async {
      // ignore: avoid_print
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: locketTheme(),
          locale: const Locale('fa', 'IR'),
          home: RepaintBoundary(
            key: boundaryKey,
            child: AmbientBackground(
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: Scaffold(
                  backgroundColor: Colors.transparent,
                  body: KeyedSubtree(key: ValueKey(name), child: page),
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 400));
      }
      await expectLater(
        find.byKey(boundaryKey),
        matchesGoldenFile(
          '${out.absolute.path}/${index.toString().padLeft(2, '0')}-$name.png',
        ),
      );
      index++;
    }

    final empty = LocketDatabase.memory();
    final seeded = LocketDatabase.memory();
    await seedSyntheticAccounts(seeded);
    // R-090: seed bento/spotlight/deck surfaces for capture.
    final notes = NotesService(seeded);
    final pinned = await notes.create(title: 'ایده‌های سفر', body: 'رزرو هتل و بلیت');
    await notes.setPinned(pinned.note.id, true);
    await notes.create(kind: NoteKind.checklist, title: 'خرید هفتگی', checklistItems: ['شیر', 'نان', 'میوه']);
    await notes.create(title: 'یادداشت جلسه', body: 'پیگیری قرارداد');
    final vault = VaultService(seeded);
    await vault.create(kind: VaultKind.password, title: 'ایمیل کاری', username: 'me@example.com', secret: 'synthetic-fake-123', favorite: true);
    await vault.create(kind: VaultKind.totp, title: 'GitHub', secret: 'JBSWY3DPEHPK3PXP', favorite: true);
    await vault.create(kind: VaultKind.token, title: 'توکن سرور', secret: 'synthetic-token-123');
    pendingSmsSenders.value = 2;
    openDiscrepancies.value = 1;

    await capture(
      'onboarding-permissions',
      OnboardingPage(
        database: empty,
        onDone: () {},
        permissions: _FakePermissions(),
      ),
    );
    await capture(
      'onboarding-account',
      OnboardingPage(
        database: empty,
        onDone: () {},
        permissions: _FakePermissions(),
        authService: AuthService(store: MemorySecureStore()),
        startStep: 1,
      ),
    );
    await capture('home-empty', HomePage(database: empty, onGoToTab: (_) {}));
    await capture('home-seeded', HomePage(database: seeded, onGoToTab: (_) {}));
    await capture('accounts-empty', AccountsPage(database: empty));
    await capture('accounts-seeded', AccountsPage(database: seeded));
    await capture('transactions', TransactionsPage(database: seeded));
    await capture('monthly-report', MonthlyReportPage(database: seeded));
    await capture('senders', SmsSendersPage(database: seeded));
    await capture('notifications', NotificationsPage(database: seeded));
    await capture('notebook', NotebookPage(database: seeded));
    await capture('reminders', RemindersPage(database: seeded));
    await capture('obligations', ObligationsPage(database: seeded));
    await capture('vault', VaultPage(database: seeded));
    await capture('more', MorePage(database: seeded));
    await capture('settings', SettingsPage(database: seeded));
    await capture(
      'account',
      AuthPage(
        database: seeded,
        service: AuthService(store: MemorySecureStore()),
      ),
    );
    await capture('backup', BackupPage(database: seeded));
    await empty.close();
    await seeded.close();
  });
}
