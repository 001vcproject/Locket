/// Beta-1 feedback round (R-072..R-079): onboarding gate,
/// double-back-to-exit, admin bootstrap client behavior.
library;

import 'dart:convert';

import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart' show MemorySecureStore;
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/onboarding/onboarding_page.dart';
import 'package:locket/features/accounting/sms_import.dart';
import 'package:locket/features/accounting/sms_inbox.dart' show RawSms;
import 'package:locket/features/onboarding/permissions.dart';
import 'package:material_ui/material_ui.dart';

import 'lock_test_support.dart';

class _FakePermissions implements PermissionsPlatform {
  bool sms = false;
  bool notifications = false;
  bool exactAlarm = false;
  bool battery = false;
  bool persistentShown = false;

  @override
  Future<PermissionStatus> status() async => PermissionStatus(
    sms: sms,
    notifications: notifications,
    exactAlarm: exactAlarm,
    batteryExempt: battery,
    manufacturer: 'Xiaomi',
    isXiaomi: true,
    supported: true,
  );

  @override
  Future<bool> requestSms() async => sms = true;
  @override
  Future<bool> requestNotifications() async => notifications = true;
  @override
  Future<void> openExactAlarmSettings() async => exactAlarm = true;
  @override
  Future<void> requestBatteryExemption() async => battery = true;
  @override
  Future<bool> openAutostartSettings() async => true;
  @override
  Future<void> openAppSettings() async {}
  @override
  Future<void> setPersistentNotification(bool show) async =>
      persistentShown = show;
}

class _FakeInbox implements SmsInboxProvider {
  @override
  Future<int?> count({required DateTime since}) async => null;
  @override
  Future<List<RawSms>> fetchPage({
    required DateTime since,
    required int offset,
    required int limit,
  }) async => offset > 0
      ? const []
      : [
          RawSms(
            sender: '5000',
            body:
                'بانک پاسارگاد\nحساب 1234567890\nخرید 500,000 ریال\n'
                'مانده 9,500,000 ریال\n1405/10/03 10:00',
            receivedAt: DateTime.now().subtract(const Duration(days: 1)),
          ),
        ];
}

Widget _wrap(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

void main() {
  testWidgets('onboarding: required permissions gate the continue '
      'button, Xiaomi autostart can be confirmed', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final permissions = _FakePermissions();
    var done = false;
    await tester.pumpWidget(
      _wrap(
        OnboardingPage(
          database: db,
          permissions: permissions,
          authService: AuthService(store: MemorySecureStore()),
          onDone: () => done = true,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('پیامک‌های بانکی'), findsWidgets);
    expect(find.textContaining('بدون دسترسی پیامک'), findsWidgets);
    // Continue is disabled until SMS + notifications + exact alarm.
    await tester.scrollUntilVisible(find.text('ادامه: ساختن حساب'), 200);
    final continueButton = find.widgetWithText(
      FilledButton,
      'ادامه: ساختن حساب',
    );
    expect(tester.widget<FilledButton>(continueButton).onPressed, isNull);
    await tester.scrollUntilVisible(find.text('پیامک‌های بانکی'), -200);

    await tester.tap(find.text('دادن دسترسی').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('دادن دسترسی').first);
    await tester.pumpAndSettle();
    expect(permissions.persistentShown, isTrue);
    await tester.scrollUntilVisible(find.text('دادن دسترسی').first, 200);
    await tester.tap(find.text('دادن دسترسی').first);
    await tester.pumpAndSettle();
    // Returning from system settings re-checks statuses.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    // Battery + autostart are strongly prompted but skippable.
    await tester.scrollUntilVisible(find.text('بعداً انجام می‌دهم').first, 200);
    await tester.tap(find.text('بعداً انجام می‌دهم').first);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('روشنش کردم'), 200);
    await tester.tap(find.text('روشنش کردم'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('ادامه: ساختن حساب'), 200);
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'ادامه: ساختن حساب'),
          )
          .onPressed,
      isNotNull,
    );
    await tester.tap(find.text('ادامه: ساختن حساب'));
    await tester.pumpAndSettle();
    expect(find.text('ساختن حساب'), findsWidgets);
    expect(done, isFalse);
  });

  testWidgets('double back on home shows hint, second back exits '
      '(R-076)', (tester) async {
    var exitCalls = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemNavigator.pop') exitCalls++;
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await tester.pumpWidget(await testLockApp(seedAccounts: true));
    await tester.pumpAndSettle();
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('سلام، میلاد'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('برای خروج دوباره برگشت را بزنید'), findsOneWidget);
    expect(exitCalls, 0);

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(exitCalls, 1);
  });

  test('register without invite returns the bootstrap session and '
      'sends no invite metadata (R-073)', () async {
    Map<String, Object?>? sentBody;
    final service = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_test',
      ),
      store: MemorySecureStore(),
      transport: (method, uri, headers, body) async {
        sentBody = jsonDecode(body!) as Map<String, Object?>;
        return AuthHttpResponse(
          200,
          jsonEncode({
            'access_token': 'access',
            'refresh_token': 'refresh',
            'expires_at': 9999999999,
            'user': {'id': 'user-1', 'email': 'owner@example.com'},
          }),
        );
      },
    );
    final session = await service.register(
      'owner@example.com',
      'long-password-1',
    );
    expect(session?.userId, 'user-1');
    expect(sentBody?['data'], isNull);
  });

  test('createInvite parses the grouped code and fetchRole reads '
      'admin (R-073)', () async {
    final service = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_test',
      ),
      store: MemorySecureStore(),
      transport: (method, uri, headers, body) async {
        if (uri.path.endsWith('/rpc/create_invite')) {
          expect(jsonDecode(body!), {'email': 'friend@example.com'});
          return const AuthHttpResponse(
            200,
            '"0123ABCD-4567EF89-89ABCDEF-01234567"',
          );
        }
        return const AuthHttpResponse(200, '[{"role":"admin"}]');
      },
    );
    const session = AuthSession(
      userId: 'user-1',
      email: 'owner@example.com',
      accessToken: 'access',
      refreshToken: 'refresh',
      expiresAt: 9999999999,
    );
    expect(
      await service.createInvite(session, 'friend@example.com'),
      '0123ABCD-4567EF89-89ABCDEF-01234567',
    );
    expect(await service.fetchRole(session), 'admin');
  });

  testWidgets('resuming at step 3 runs import, never blank (R-080/R-082)', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = LocketDatabase.memory();
    addTearDown(db.close);
    final permissions = _FakePermissions()
      ..sms = true
      ..notifications = true
      ..exactAlarm = true
      ..battery = true;
    await tester.pumpWidget(
      _wrap(
        OnboardingPage(
          database: db,
          permissions: permissions,
          importProvider: _FakeInbox(),
          startStep: 2,
          onDone: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('شناسایی پیامک'), findsWidgets);
    await tester.pumpAndSettle();
    expect(find.textContaining('پیامک بررسی شد'), findsWidgets);
    expect(find.textContaining('آخرین موجودی'), findsWidgets);
    expect(find.textContaining('۹۵۰٬۰۰۰'), findsWidgets);
    await tester.scrollUntilVisible(find.text('ورود به لاکت'), 200);
    expect(find.text('ورود به لاکت'), findsOneWidget);
  });
}
