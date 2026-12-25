import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/device_service.dart';
import 'package:locket/features/account/devices_page.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_engine.dart';
import 'package:locket/features/account/sync_key_service.dart';
import 'package:material_ui/material_ui.dart';

// Step 8.5: multi-device management against a fake Supabase that
// mirrors the server rules (D-022): sync data requires an active
// device row for the caller's session, revoked rows are frozen.
// Synthetic account only; the live rules are proven separately by
// supabase/tests/device_revocation_test.py.
const _userId = 'user-1';
final _t0 = DateTime.utc(2026, 12, 25, 10);

String _jwt(String sessionId) {
  String part(Object? value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  return '${part({'alg': 'none'})}.'
      '${part({'sub': _userId, 'session_id': sessionId})}.sig';
}

String? _sessionOf(String? bearer) =>
    bearer == null ? null : sessionIdFromToken(bearer);

class _FakeServer {
  final List<Map<String, Object?>> devices = [];
  final Map<String, Map<String, Object?>> records = {};
  final Set<String> liveRefreshTokens = {};
  final List<String> logoutScopes = [];
  bool offline = false;
  int _sessionTick = 0;
  int _recordTick = 0;

  bool _deviceActive(String? sessionId) => devices.any(
    (d) => d['session_id'] == sessionId && d['revoked_at'] == null,
  );

  Future<AuthHttpResponse> call(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    if (offline) throw const AuthException(AuthFailure.offline);
    final bearer = headers['Authorization']?.replaceFirst('Bearer ', '');
    final sessionId = _sessionOf(bearer);
    final data = body == null ? null : jsonDecode(body);

    if (uri.path == '/auth/v1/token' &&
        uri.query.contains('grant_type=password')) {
      final id = 'sess-${++_sessionTick}';
      liveRefreshTokens.add('refresh-$id');
      return AuthHttpResponse(
        200,
        jsonEncode({
          'access_token': _jwt(id),
          'refresh_token': 'refresh-$id',
          'expires_at': 4102444800,
          'user': {'id': _userId, 'email': 'invited@example.com'},
        }),
      );
    }
    if (uri.path == '/auth/v1/token' &&
        uri.query.contains('grant_type=refresh_token')) {
      final token = (data as Map)['refresh_token'];
      if (!liveRefreshTokens.contains(token)) {
        return const AuthHttpResponse(
          400,
          '{"error_code":"refresh_token_not_found"}',
        );
      }
      final id = (token as String).replaceFirst('refresh-', '');
      return AuthHttpResponse(
        200,
        jsonEncode({
          'access_token': _jwt(id),
          'refresh_token': token,
          'expires_at': 4102444800,
          'user': {'id': _userId, 'email': 'invited@example.com'},
        }),
      );
    }
    if (uri.path == '/auth/v1/logout') {
      final scope = uri.queryParameters['scope'] ?? 'global';
      logoutScopes.add(scope);
      if (scope == 'global') {
        liveRefreshTokens.clear();
      } else if (sessionId != null) {
        liveRefreshTokens.remove('refresh-$sessionId');
      }
      return const AuthHttpResponse(204, '');
    }
    if (uri.path == '/rest/v1/profiles') {
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/rest/v1/devices') {
      if (method == 'POST') {
        final row = (data as Map).cast<String, Object?>();
        if (devices.any((d) => d['session_id'] == row['session_id'])) {
          return const AuthHttpResponse(409, '{}');
        }
        devices.add({
          ...row,
          'created_at': _t0.toIso8601String(),
          'revoked_at': null,
        });
        return const AuthHttpResponse(201, '');
      }
      if (method == 'GET') {
        final filter = uri.queryParameters['session_id'];
        final onlyActive = uri.queryParameters['revoked_at'] == 'is.null';
        final rows = devices
            .where((d) => filter == null || 'eq.${d['session_id']}' == filter)
            .where((d) => !onlyActive || d['revoked_at'] == null)
            .toList();
        return AuthHttpResponse(200, jsonEncode(rows));
      }
      if (method == 'PATCH') {
        final patch = (data as Map).cast<String, Object?>();
        final idFilter = uri.queryParameters['id'];
        final onlyActive = uri.queryParameters['revoked_at'] == 'is.null';
        final changed = <Map<String, Object?>>[];
        for (final row in devices) {
          if (idFilter != null && 'eq.${row['id']}' != idFilter) continue;
          if (onlyActive && row['revoked_at'] != null) continue;
          if (row['revoked_at'] != null) {
            // Frozen revoked row (server guard trigger).
            return const AuthHttpResponse(403, '{"message":"device_revoked"}');
          }
          row.addAll(patch);
          changed.add(row);
        }
        // Step 8.6: client asks return=representation and
        // verifies a row actually changed.
        return AuthHttpResponse(200, jsonEncode(changed));
      }
    }
    if (uri.path == '/rest/v1/sync_records') {
      // RLS: no active device row for this session, no sync data.
      if (!_deviceActive(sessionId)) {
        return method == 'GET'
            ? const AuthHttpResponse(200, '[]')
            : const AuthHttpResponse(403, '{}');
      }
      if (method == 'POST') {
        final rows = (data as List).cast<Map<String, Object?>>();
        for (final row in rows) {
          records['${row['collection']}/${row['id']}'] = {
            ...row,
            'server_updated_at': _t0
                .add(Duration(seconds: ++_recordTick))
                .toIso8601String(),
          };
        }
        return const AuthHttpResponse(201, '');
      }
      if (method == 'GET') {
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
    }
    return const AuthHttpResponse(404, '{}');
  }
}

class _Device {
  _Device(this.server, this.dataKey, this.platform) {
    db = LocketDatabase(NativeDatabase.memory());
    auth = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'synthetic-publishable-key',
      ),
      store: MemorySecureStore(),
      transport: server.call,
    );
    keys = SyncKeyService(auth: auth, database: db);
    devices = DeviceService(
      auth: auth,
      database: db,
      store: MemorySecureStore(),
      platformOverride: platform,
      clock: () => _t0,
      random: Random(platform == 'android' ? 11 : 22),
    );
    engine = SyncEngine(
      db: db,
      auth: auth,
      keys: keys,
      devices: devices,
      connectivity: () async => NetKind.wifi,
      clock: () => _t0.add(const Duration(hours: 1)),
      enableRealtime: false,
    );
  }

  final _FakeServer server;
  final SyncDataKey dataKey;
  final String platform;
  late final LocketDatabase db;
  late final AuthService auth;
  late final SyncKeyService keys;
  late final DeviceService devices;
  late final SyncEngine engine;
  late AuthSession session;

  Future<void> signIn() async {
    session = await auth.signIn('invited@example.com', 'synthetic-pass-1');
    await db
        .into(db.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: 'sync.dataKey.v1.$_userId',
            value: base64Encode(dataKey.bytes),
            updatedAt: _t0,
          ),
        );
  }

  Future<void> addNote(String id, String title) => db
      .into(db.notes)
      .insert(
        NotesCompanion.insert(
          id: id,
          createdAt: _t0,
          updatedAt: _t0,
          title: Value(title),
        ),
      );
}

void main() {
  late _FakeServer server;
  late SyncDataKey dataKey;
  late _Device a;
  late _Device b;

  setUp(() async {
    server = _FakeServer();
    dataKey = SyncDataKey.generate(Random(5));
    a = _Device(server, dataKey, 'android');
    b = _Device(server, dataKey, 'windows');
    await a.signIn();
    await b.signIn();
    autoSyncSetting.value = true;
    wifiOnlySetting.value = false;
    offlineSimulationSetting.value = false;
    syncStatus.value = const SyncStatus();
  });

  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  test('register, list and rename with encrypted label', () async {
    await a.devices.ensureRegistered(a.session, dataKey: dataKey);
    await b.devices.ensureRegistered(b.session, dataKey: dataKey);

    // The server sees only the platform; the label is ciphertext.
    expect(server.devices.length, 2);
    for (final row in server.devices) {
      expect(row['label_ciphertext'], isNot(contains('گوشی')));
      expect(row['label_ciphertext'], isNot(contains('ویندوز')));
    }

    var list = await a.devices.list(a.session, dataKey: dataKey);
    expect(list.length, 2);
    final current = list.singleWhere((d) => d.isCurrent);
    final other = list.singleWhere((d) => !d.isCurrent);
    expect(current.displayName, 'گوشی اندروید');
    expect(other.displayName, 'رایانه ویندوز');
    expect(current.lastSeenAt, _t0);

    await a.devices.rename(a.session, current, 'گوشی میلاد', dataKey);
    // Re-registering (next sync) must not overwrite the rename.
    await a.devices.ensureRegistered(a.session, dataKey: dataKey);
    list = await a.devices.list(a.session, dataKey: dataKey);
    expect(list.singleWhere((d) => d.isCurrent).displayName, 'گوشی میلاد');
    // Without the data key the platform fallback shows instead.
    final locked = await a.devices.list(a.session);
    expect(locked.singleWhere((d) => d.isCurrent).label, isNull);
  });

  test('revoked device stops syncing; current cannot self-revoke', () async {
    await a.addNote('note:1', 'یادداشت');
    expect((await a.engine.syncNow(manual: true)).phase, SyncPhase.idle);
    expect((await b.engine.syncNow(manual: true)).applied, 1);

    final list = await a.devices.list(a.session, dataKey: dataKey);
    final current = list.singleWhere((d) => d.isCurrent);
    final other = list.singleWhere((d) => !d.isCurrent);
    await expectLater(
      a.devices.revoke(a.session, current),
      throwsArgumentError,
    );
    await a.devices.revoke(a.session, other);

    // B edits offline-style, then syncs: it must learn the
    // revocation, push nothing, drop the cached key and sign out.
    await b.addNote('note:2', 'نباید برسد');
    final result = await b.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.revoked);
    expect(syncStatus.value.phase, SyncPhase.revoked);
    expect(await b.auth.restoreSession(), isNull);
    expect(await b.keys.cachedKey(_userId), isNull);
    expect(server.records.length, 1);

    // A is unaffected and keeps syncing.
    await a.addNote('note:3', 'هنوز کار می‌کند');
    expect((await a.engine.syncNow(manual: true)).phase, SyncPhase.idle);
    expect(server.records.length, 2);
  });

  test('device revoked while offline stops on reconnect', () async {
    await a.engine.syncNow(manual: true);
    await b.engine.syncNow(manual: true);
    final other = (await a.devices.list(
      a.session,
      dataKey: dataKey,
    )).singleWhere((d) => !d.isCurrent);
    await a.devices.revoke(a.session, other);

    server.offline = true;
    await b.addNote('note:offline', 'آفلاین');
    final offline = await b.engine.syncNow(manual: true);
    expect(offline.phase, SyncPhase.offline);
    expect(offline.pending, greaterThan(0));

    server.offline = false;
    final back = await b.engine.syncNow(manual: true);
    expect(back.phase, SyncPhase.revoked);
    expect(server.records, isEmpty);
  });

  test('sign out everywhere revokes devices and all sessions', () async {
    await a.engine.syncNow(manual: true);
    await b.engine.syncNow(manual: true);
    expect(server.devices.length, 2);

    await a.devices.signOutEverywhere(a.session);
    expect(server.logoutScopes, ['global']);
    expect(server.devices.every((d) => d['revoked_at'] != null), isTrue);
    expect(await a.auth.restoreSession(), isNull);

    // B's refresh token is dead too: an expired access token can
    // no longer be refreshed, so the session is cleared.
    final expired = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'synthetic-publishable-key',
      ),
      store: MemorySecureStore({
        'locket.auth.session.v1': jsonEncode({
          'userId': _userId,
          'email': 'invited@example.com',
          'accessToken': b.session.accessToken,
          'refreshToken': b.session.refreshToken,
          'expiresAt': 1,
          'sessionId': b.session.sessionId,
        }),
      }),
      transport: server.call,
    );
    expect(await expired.restoreSession(), isNull);

    // Normal sign-out is local scope only (other devices stay).
    await a.signIn();
    await a.auth.signOut();
    expect(server.logoutScopes.last, 'local');
  });

  testWidgets('devices page lists current device and revokes another', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await a.devices.ensureRegistered(a.session, dataKey: dataKey);
    await b.devices.ensureRegistered(b.session, dataKey: dataKey);

    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DevicesPage(
            service: a.auth,
            database: a.db,
            devices: a.devices,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('گوشی اندروید (همین دستگاه)'), findsOneWidget);
    expect(find.text('رایانه ویندوز'), findsOneWidget);
    expect(find.text('خروج از همه دستگاه‌ها'), findsOneWidget);

    // Revoke the Windows device through its menu + confirmation.
    await tester.tap(find.byType(PopupMenuButton<String>).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف این دستگاه'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'حذف دستگاه'));
    await tester.pumpAndSettle();

    expect(find.textContaining('حذف‌شده'), findsOneWidget);
    expect(
      server.devices.singleWhere(
        (d) => d['platform'] == 'windows',
      )['revoked_at'],
      isNotNull,
    );
  });
}
