import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/backup.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_engine.dart';
import 'package:locket/features/account/sync_key_service.dart';

// Step 8.6 security review gate regression tests. Synthetic
// account/data only; transport faked, nothing leaves the process.
const _userId = 'user-1';
const _email = 'invited@example.com';
const _password = 'synthetic-pass-1';
final _t0 = DateTime.utc(2026, 12, 25, 10);

class _FakeServer {
  final Map<String, Map<String, Object?>> records = {};
  final Map<String, Map<String, Object?>> wraps = {};
  String password = _password;
  int refreshCalls = 0;
  Map<String, Object?>? lastSignup;
  int _tick = 0;

  String _stamp() => _t0.add(Duration(seconds: ++_tick)).toIso8601String();

  Future<AuthHttpResponse> call(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    final decoded = body == null ? null : jsonDecode(body);
    final data = decoded is Map
        ? decoded.cast<String, Object?>()
        : const <String, Object?>{};
    if (uri.path == '/auth/v1/signup') {
      lastSignup = data;
      return const AuthHttpResponse(200, '{}');
    }
    if (uri.path == '/auth/v1/token') {
      if (uri.queryParameters['grant_type'] == 'refresh_token') {
        refreshCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 30));
      } else if (data['password'] != password) {
        return const AuthHttpResponse(
          400,
          '{"error_code":"invalid_credentials"}',
        );
      }
      return AuthHttpResponse(
        200,
        jsonEncode({
          'access_token': 'access-1',
          'refresh_token': 'refresh-2',
          'expires_at': 4102444800,
          'user': {'id': _userId, 'email': _email},
        }),
      );
    }
    if (uri.path == '/auth/v1/logout') {
      return const AuthHttpResponse(204, '');
    }
    if (uri.path == '/rest/v1/profiles') {
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/rest/v1/key_wraps' && method == 'GET') {
      return AuthHttpResponse(200, jsonEncode(wraps.values.toList()));
    }
    if (uri.path == '/rest/v1/key_wraps' && method == 'POST') {
      if (decoded is List) {
        for (final row in decoded.cast<Map<String, Object?>>()) {
          if (wraps.containsKey(row['kind'])) {
            return const AuthHttpResponse(409, '{}');
          }
        }
        for (final row in decoded.cast<Map<String, Object?>>()) {
          wraps[row['kind']! as String] = row;
        }
        return const AuthHttpResponse(201, '');
      }
      wraps[data['kind']! as String] = data;
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/rest/v1/sync_records' && method == 'POST') {
      final rows = (decoded as List).cast<Map<String, Object?>>();
      for (final row in rows) {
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
            ..sort((a, b) {
              final byStamp = (a['server_updated_at']! as String).compareTo(
                b['server_updated_at']! as String,
              );
              return byStamp != 0
                  ? byStamp
                  : (a['id']! as String).compareTo(b['id']! as String);
            });
      final limit = int.tryParse(uri.queryParameters['limit'] ?? '');
      final offset = int.tryParse(uri.queryParameters['offset'] ?? '') ?? 0;
      return AuthHttpResponse(
        200,
        jsonEncode(rows.skip(offset).take(limit ?? rows.length).toList()),
      );
    }
    return const AuthHttpResponse(404, '{}');
  }
}

AuthService _auth(_FakeServer server, {MemorySecureStore? store}) =>
    AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'synthetic-publishable-key',
      ),
      store: store ?? MemorySecureStore(),
      transport: server.call,
    );

Map<String, Object?> _noteRow(String id, String title, DateTime at) => {
  'id': id,
  'user_id': null,
  'created_at': at.millisecondsSinceEpoch ~/ 1000,
  'updated_at': at.millisecondsSinceEpoch ~/ 1000,
  'deleted_at': null,
  'kind': 'text',
  'title': title,
  'body': '',
  'pinned': 0,
  'archived': 0,
};

Future<void> _plantRemoteNote(
  _FakeServer server,
  SyncDataKey key,
  String id,
  String title,
  DateTime at, {
  String? serverStamp,
}) async {
  final sid = SyncEngine.serverId(_userId, 'notes', id);
  server.records['notes/$sid'] = {
    'user_id': _userId,
    'collection': 'notes',
    'id': sid,
    'ciphertext': await key.encryptRecord(
      userId: _userId,
      collection: 'notes',
      id: sid,
      version: 1,
      plaintext: {'v': 1, 'schema': 16, 'row': _noteRow(id, title, at)},
    ),
    'client_updated_at': at.toIso8601String(),
    'deleted_at': null,
    'version': 1,
    'server_updated_at': serverStamp ?? _t0.toIso8601String(),
  };
}

class _Device {
  _Device(this.server, this.dataKey) {
    db = LocketDatabase(NativeDatabase.memory());
    auth = _auth(server);
    keys = SyncKeyService(
      auth: auth,
      database: db,
      kdfParams: PinKdfParams.test,
      random: Random(3),
    );
    engine = SyncEngine(
      db: db,
      auth: auth,
      keys: keys,
      connectivity: () async => NetKind.wifi,
      clock: () => _t0.add(const Duration(hours: 1)),
      enableRealtime: false,
    );
  }

  final _FakeServer server;
  final SyncDataKey dataKey;
  late final LocketDatabase db;
  late final AuthService auth;
  late final SyncKeyService keys;
  late final SyncEngine engine;

  Future<AuthSession> signIn() async {
    final session = await auth.signIn(_email, _password);
    await db
        .into(db.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: 'sync.dataKey.v1.$_userId',
            value: base64Encode(dataKey.bytes),
            updatedAt: _t0,
          ),
        );
    return session;
  }
}

void main() {
  test('config requires https and a publishable key (8.6)', () {
    expect(
      const AuthConfig(
        url: 'http://example.supabase.co',
        publishableKey: 'synthetic',
      ).isConfigured,
      isFalse,
    );
    expect(
      const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'sb_secret_synthetic',
      ).isConfigured,
      isFalse,
    );
    expect(
      const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'sb_publishable_synthetic',
      ).isConfigured,
      isTrue,
    );
  });

  test('register sends the invite token as metadata (8.6)', () async {
    final server = _FakeServer();
    await _auth(server).register(_email, _password, inviteToken: 'ABCD-EFGH');
    expect((server.lastSignup!['data'] as Map)['invite_token'], 'ABCD-EFGH');
  });

  test('backup never carries the sync data key or raw SMS (8.6)', () async {
    final db = LocketDatabase.memory();
    final dataKey = SyncDataKey.generate(Random(5));
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'sync.dataKey.v1.$_userId',
            value: base64Encode(dataKey.bytes),
            updatedAt: _t0,
          ),
        );
    await db.customStatement(
      "INSERT INTO sms_inbox_items (id, created_at, updated_at, sender, "
      "bank, kind, fingerprint, received_at, status, description) "
      "VALUES ('sms:1', 0, 0, 'BANK', 'melli', 'transaction', 'fp1', "
      "0, 'pending', 'raw-secret-sms');",
    );
    final service = BackupService(db, kdfParams: PinKdfParams.test);
    final bytes = await service.exportEncrypted('correct horse battery');
    // Restore over the same DB: key and pending SMS must be gone,
    // not re-planted from the file.
    await service.restore(bytes, 'correct horse battery');
    final meta = await db.select(db.appMeta).get();
    // Only the unknown-owner sentinel may remain (phase-8 audit):
    // no cached key, watermark or owner binding from the backup.
    expect(
      meta.where((r) => r.key.startsWith('sync.')).map((r) => r.value),
      ['unknown-restored'],
    );
    final sms = await db
        .customSelect('SELECT COUNT(*) AS c FROM sms_inbox_items;')
        .getSingle();
    expect(sms.read<int>('c'), 0);
    await db.close();
  });

  test('one poison record is quarantined, sync continues (8.6)', () async {
    final server = _FakeServer();
    final key = SyncDataKey.generate(Random(6));
    final device = _Device(server, key);
    await device.signIn();
    // Garbage ciphertext first (earliest server stamp), then a
    // good remote note.
    server.records['notes/poison'] = {
      'user_id': _userId,
      'collection': 'notes',
      'id': '00000000-0000-5000-8000-0000000000aa',
      'ciphertext': '{"v":1,"n":"AAAA","m":"AAAA","c":"AAAA"}',
      'client_updated_at': _t0.toIso8601String(),
      'deleted_at': null,
      'version': 1,
      'server_updated_at': _t0.toIso8601String(),
    };
    await _plantRemoteNote(
      server,
      key,
      'note:good',
      'good note',
      _t0,
      serverStamp: _t0.add(const Duration(seconds: 5)).toIso8601String(),
    );
    final result = await device.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.idle);
    expect(syncStatus.value.unreadableCount, 1);
    final notes = await device.db.select(device.db.notes).get();
    expect(notes.map((n) => n.title), contains('good note'));
    await device.db.close();
  });

  test('pull pages past 500 rows sharing one stamp (8.6)', () async {
    final server = _FakeServer();
    final key = SyncDataKey.generate(Random(7));
    final device = _Device(server, key);
    await device.signIn();
    for (var i = 0; i < 501; i++) {
      await _plantRemoteNote(server, key, 'note:$i', 'n$i', _t0);
    }
    final result = await device.engine
        .syncNow(manual: true)
        .timeout(const Duration(seconds: 60));
    expect(result.phase, SyncPhase.idle);
    final notes = await device.db.select(device.db.notes).get();
    expect(notes.length, 501);
    await device.db.close();
  });

  test('future-dated remote stamp is clamped (8.6)', () async {
    final server = _FakeServer();
    final key = SyncDataKey.generate(Random(8));
    final device = _Device(server, key);
    await device.signIn();
    await _plantRemoteNote(
      server,
      key,
      'note:future',
      'from the future',
      DateTime.utc(9999),
    );
    await device.engine.syncNow(manual: true);
    final note = await (device.db.select(
      device.db.notes,
    )..where((t) => t.id.equals('note:future'))).getSingle();
    expect(note.updatedAt.year, lessThan(2027));
    await device.db.close();
  });

  test('account switch blocks sync until owner decides (8.6)', () async {
    final server = _FakeServer();
    final key = SyncDataKey.generate(Random(9));
    final device = _Device(server, key);
    await device.signIn();
    // Device was bound to a previous account and holds its data.
    await device.db
        .into(device.db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'sync.ownerUserId',
            value: 'previous-user',
            updatedAt: _t0,
          ),
        );
    await device.db
        .into(device.db.notes)
        .insert(
          NotesCompanion.insert(
            id: 'note:old',
            createdAt: _t0,
            updatedAt: _t0,
            title: const Value('previous account note'),
          ),
        );
    final blocked = await device.engine.syncNow(manual: true);
    expect(blocked.phase, SyncPhase.accountSwitchBlocked);
    expect(server.records, isEmpty);
    await device.engine.resolveAccountSwitch(merge: false);
    expect(await device.db.select(device.db.notes).get(), isEmpty);
    expect(server.records, isEmpty);
    await device.db.close();
  });

  test('setup verifies password and repairs missing recovery wrap', () async {
    final server = _FakeServer();
    final device = _Device(server, SyncDataKey.generate(Random(10)));
    final session = await device.auth.signIn(_email, _password);
    // Typo'd password must not mint wraps.
    await expectLater(
      device.keys.setupOrUnlock(session, 'synthetic-pass-TYPO'),
      throwsA(isA<AuthException>()),
    );
    expect(server.wraps, isEmpty);
    final setup = await device.keys.setupOrUnlock(session, _password);
    expect(setup.recoveryKeyText, isNotNull);
    expect(server.wraps.keys, containsAll(['password', 'recovery']));
    // Simulate an interrupted legacy setup: recovery wrap gone.
    server.wraps.remove('recovery');
    final repaired = await device.keys.setupOrUnlock(session, _password);
    expect(repaired.recoveryKeyText, isNotNull);
    expect(server.wraps.keys, containsAll(['password', 'recovery']));
    await device.db.close();
  });

  test('setup refuses to mint a key over existing records (8.6)', () async {
    final server = _FakeServer();
    final key = SyncDataKey.generate(Random(11));
    final device = _Device(server, key);
    final session = await device.auth.signIn(_email, _password);
    await _plantRemoteNote(server, key, 'note:orphan', 'orphan', _t0);
    await expectLater(
      device.keys.setupOrUnlock(session, _password),
      throwsA(isA<SyncCryptoException>()),
    );
    expect(server.wraps, isEmpty);
    await device.db.close();
  });

  test('refresh is single-flight across instances (8.6)', () async {
    final server = _FakeServer();
    final store = MemorySecureStore({
      'locket.auth.session.v1': jsonEncode({
        'userId': _userId,
        'email': _email,
        'accessToken': 'access-old',
        'refreshToken': 'refresh-unique-8-6',
        'expiresAt': 1,
        'sessionId': null,
      }),
    });
    final a = _auth(server, store: store);
    final b = _auth(server, store: store);
    final results = await Future.wait([a.restoreSession(), b.restoreSession()]);
    expect(server.refreshCalls, 1);
    expect(results[0]?.accessToken, 'access-1');
    expect(results[1]?.accessToken, 'access-1');
  });
}
