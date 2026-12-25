// Phase-8 audit regression tests (R-069). Synthetic data only.
import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/account/auth_page.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/device_service.dart';
import 'package:locket/features/account/devices_page.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_engine.dart';
import 'package:locket/features/account/sync_key_service.dart';
import 'package:locket/features/sample_pages.dart';
import 'package:material_ui/material_ui.dart';

const _session = AuthSession(
  userId: 'user-1',
  email: 'owner@example.com',
  accessToken: 'synthetic-access',
  refreshToken: 'synthetic-refresh',
  expiresAt: 4102444800,
  sessionId: 'session-1',
);

class _Auth extends AuthService {
  _Auth({this.signedIn = false, this.calls})
    : super(
        config: const AuthConfig(
          url: 'https://example.supabase.co',
          publishableKey: 'synthetic-key',
        ),
        store: MemorySecureStore(),
        transport: (method, uri, headers, body) async {
          calls?.add(uri.path);
          return const AuthHttpResponse(200, '{}');
        },
      );
  final bool signedIn;
  final List<String>? calls;
  @override
  Future<AuthSession?> restoreSession({bool forceRefresh = false}) async =>
      signedIn ? _session : null;
}

class _Keys extends SyncKeyService {
  _Keys(this.state) : super(auth: _Auth(signedIn: true));
  final SyncKeyStatus state;
  @override
  Future<SyncKeyStatus> status(AuthSession session) async => state;
  @override
  Future<SyncDataKey?> cachedKey(String userId) async => null;
  @override
  Future<SyncKeySetupResult> setupOrUnlock(
    AuthSession session,
    String password,
  ) async => SyncKeySetupResult(
    dataKey: SyncDataKey(List<int>.filled(32, 7)),
    recoveryKeyText: 'ABCD-EFGH-JKMN-PQRS-TUVW-XYZ2-3456',
  );
}

class _FailingDevices extends DeviceService {
  _FailingDevices()
    : super(auth: _Auth(signedIn: true), store: MemorySecureStore());
  @override
  Future<void> ensureRegistered(
    AuthSession session, {
    SyncDataKey? dataKey,
  }) async => throw const AuthException(AuthFailure.offline);
}

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('fa', 'IR'),
  theme: locketTheme(),
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

AuthPage _page(SyncKeyStatus state) => AuthPage(
  key: UniqueKey(),
  service: _Auth(signedIn: true),
  syncKeys: _Keys(state),
  devices: _FailingDevices(),
);

void main() {
  tearDown(() => syncStatus.value = const SyncStatus());

  testWidgets('recovery key cannot be left by back without confirming', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _page(SyncKeyStatus.needsSetup),
                  ),
                ),
                child: const Text('باز کن'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'synthetic-pass-1');
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('راه‌اندازی رمزنگاری همگام‌سازی'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ABCD-EFGH'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('بدون ذخیره کلید خارج می‌شوید؟'), findsOneWidget);
    await tester.tap(find.text('می‌مانم و ذخیره می‌کنم'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ABCD-EFGH'), findsOneWidget);
  });

  testWidgets('account switch wipe needs confirmation, no false success', (
    tester,
  ) async {
    syncStatus.value = const SyncStatus(phase: SyncPhase.accountSwitchBlocked);
    await tester.pumpWidget(_app(_page(SyncKeyStatus.ready)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('داده‌های این دستگاه پاک شود'));
    await tester.pumpAndSettle();
    expect(find.text('داده‌های این دستگاه پاک شود؟'), findsOneWidget);
    await tester.tap(find.text('انصراف'));
    await tester.pumpAndSettle();
    expect(find.textContaining('پاک شد'), findsNothing);
    // Confirming with no database must report failure, not success.
    await tester.tap(find.text('داده‌های این دستگاه پاک شود'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بله، پاک شود'));
    await tester.pumpAndSettle();
    expect(find.text('انجام نشد؛ دوباره تلاش کنید.'), findsOneWidget);
  });

  testWidgets('revoked phase collapses signed-in page to sign-in form', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_page(SyncKeyStatus.ready)));
    await tester.pumpAndSettle();
    expect(find.text('وارد حساب هستید'), findsOneWidget);
    syncStatus.value = const SyncStatus(phase: SyncPhase.revoked);
    await tester.pumpAndSettle();
    expect(find.text('وارد حساب هستید'), findsNothing);
    expect(find.widgetWithText(FilledButton, 'ورود'), findsOneWidget);
    expect(find.textContaining('از حساب حذف شده'), findsWidgets);
  });

  testWidgets('unknown key status offers retry, not just reopen advice', (
    tester,
  ) async {
    await tester.pumpWidget(_app(_page(SyncKeyStatus.unknownOffline)));
    await tester.pumpAndSettle();
    // One in the encryption section, one in the devices section.
    expect(find.text('تلاش دوباره'), findsWidgets);
  });

  testWidgets('devices load failure is not empty and blocks sign-out-all', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(
        DevicesPage(service: _Auth(signedIn: true), devices: _FailingDevices()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('فهرست دستگاه‌ها خوانده نشد.'), findsOneWidget);
    expect(find.text('هنوز دستگاهی ثبت نشده است.'), findsNothing);
    expect(find.text('تلاش دوباره'), findsOneWidget);
    final button = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'خروج از همه دستگاه‌ها'),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('password visibility resets when switching mode', (tester) async {
    await tester.pumpWidget(_app(AuthPage(service: _Auth())));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نمایش رمز عبور'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('پنهان کردن رمز عبور'), findsOneWidget);
    await tester.tap(find.text('ثبت‌نام'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('نمایش رمز عبور'), findsOneWidget);
  });

  test('resend confirmation hits the resend endpoint', () async {
    final calls = <String>[];
    await _Auth(calls: calls).resendConfirmation(' Owner@Example.com ');
    expect(calls, ['/auth/v1/resend']);
  });

  testWidgets('recovery explainer never promises viewing the key', (
    tester,
  ) async {
    await tester.pumpWidget(_app(samplePageFor('کلید بازیابی')));
    await tester.pumpAndSettle();
    expect(find.textContaining('فقط یک بار نشان داده می‌شود'), findsWidgets);
    expect(find.textContaining('مشاهده کلید'), findsNothing);
  });

  test('server regression is repaired by re-push of local winner', () async {
    final server = _FakeSyncServer();
    final db = LocketDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final auth = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'synthetic-key',
      ),
      store: MemorySecureStore(),
      transport: server.call,
    );
    final dataKey = SyncDataKey(List<int>.filled(32, 9));
    final engine = SyncEngine(
      db: db,
      auth: auth,
      keys: SyncKeyService(auth: auth, database: db),
      connectivity: () async => NetKind.wifi,
      clock: () => DateTime.utc(2026, 12, 25, 11),
      enableRealtime: false,
    );
    await auth.signIn('owner@example.com', 'synthetic-pass-1');
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'sync.dataKey.v1.user-1',
            value: base64Encode(dataKey.bytes),
            updatedAt: DateTime.utc(2026, 12, 25, 10),
          ),
        );
    final at = DateTime.utc(2026, 12, 25, 10);
    await db
        .into(db.notes)
        .insert(
          NotesCompanion.insert(
            id: 'note:1',
            createdAt: at,
            updatedAt: at,
            title: const Value('newer'),
          ),
        );
    await engine.syncNow(manual: true);
    final key = server.records.keys.firstWhere((k) => k.startsWith('notes/'));
    final sid = key.split('/').last;
    // Simulate a concurrent older push landing last on the server.
    final olderRow = <String, Object?>{
      'id': 'note:1',
      'title': 'older',
      'body': '',
      'kind': 'text',
      'pinned': 0,
      'archived': 0,
      'created_at': at.millisecondsSinceEpoch ~/ 1000,
      'updated_at':
          at.subtract(const Duration(hours: 1)).millisecondsSinceEpoch ~/ 1000,
      'deleted_at': null,
      'version': 1,
    };
    server.records[key] = {
      'user_id': 'user-1',
      'collection': 'notes',
      'id': sid,
      'ciphertext': await dataKey.encryptRecord(
        userId: 'user-1',
        collection: 'notes',
        id: sid,
        version: 1,
        plaintext: {'v': 1, 'schema': db.schemaVersion, 'row': olderRow},
      ),
      'client_updated_at': at
          .subtract(const Duration(hours: 1))
          .toIso8601String(),
      'deleted_at': null,
      'version': 1,
      'server_updated_at': DateTime.utc(2026, 12, 25, 12).toIso8601String(),
    };
    await engine.syncNow(manual: true);
    final repaired = server.records[key]!;
    final payload = await dataKey.decryptRecord(
      userId: 'user-1',
      collection: 'notes',
      id: sid,
      version: repaired['version']! as int,
      envelope: repaired['ciphertext']! as String,
    );
    expect((payload['row']! as Map)['title'], 'newer');
  });

  test('transient refresh 5xx keeps the stored session', () async {
    final store = MemorySecureStore();
    var failRefresh = false;
    final auth = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'synthetic-key',
      ),
      store: store,
      transport: (method, uri, headers, body) async {
        if (uri.query.contains('grant_type=refresh_token') && failRefresh) {
          return const AuthHttpResponse(503, '{}');
        }
        return AuthHttpResponse(
          200,
          jsonEncode({
            'access_token': 'a',
            'refresh_token': 'r',
            'expires_at': 1000,
            'user': {'id': 'user-1', 'email': 'owner@example.com'},
          }),
        );
      },
    );
    await auth.signIn('owner@example.com', 'synthetic-pass-1');
    failRefresh = true;
    final kept = await auth.restoreSession();
    expect(kept?.userId, 'user-1');
    expect(store.values, isNotEmpty);
  });
}

// --- Logic regressions -------------------------------------------------

class _FakeSyncServer {
  final Map<String, Map<String, Object?>> records = {};
  var _tick = 0;
  String _stamp() => DateTime.utc(
    2026,
    12,
    25,
    10,
  ).add(Duration(seconds: ++_tick)).toIso8601String();

  Future<AuthHttpResponse> call(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    if (uri.path == '/auth/v1/token') {
      return AuthHttpResponse(
        200,
        '{"access_token":"a","refresh_token":"r",'
        '"expires_at":4102444800,'
        '"user":{"id":"user-1","email":"owner@example.com"}}',
      );
    }
    if (uri.path == '/rest/v1/sync_records' && method == 'POST') {
      for (final row
          in (jsonDecode(body!) as List).cast<Map<String, Object?>>()) {
        records['${row['collection']}/${row['id']}'] = {
          ...row,
          'server_updated_at': _stamp(),
        };
      }
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/rest/v1/sync_records' && method == 'GET') {
      final filter = uri.queryParameters['server_updated_at'];
      final since = filter?.substring(3);
      final rows =
          records.values
              .where(
                (r) =>
                    since == null ||
                    (r['server_updated_at']! as String).compareTo(since) > 0,
              )
              .toList()
            ..sort(
              (a, b) => (a['server_updated_at']! as String).compareTo(
                b['server_updated_at']! as String,
              ),
            );
      return AuthHttpResponse(200, jsonEncode(rows));
    }
    return const AuthHttpResponse(404, '{}');
  }
}
