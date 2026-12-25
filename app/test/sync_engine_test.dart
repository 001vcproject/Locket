import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_engine.dart';
import 'package:locket/features/account/sync_key_service.dart';

// Step 8.4: offline queue, push/pull, conflict rule, retry and
// settings gates against a fake Supabase. Synthetic account and
// data only; nothing leaves the test process.
const _userId = 'user-1';
final _t0 = DateTime.utc(2026, 12, 25, 10);

/// Fake sync_records table with PostgREST upsert semantics and a
/// monotonic server stamp, like the real trigger (D-018).
class _FakeServer {
  final Map<String, Map<String, Object?>> records = {};
  bool offline = false;
  int failPushes = 0;
  int _tick = 0;

  String _stamp() => _t0.add(Duration(seconds: ++_tick)).toIso8601String();

  Future<AuthHttpResponse> call(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    if (offline) throw const AuthException(AuthFailure.offline);
    if (uri.path == '/auth/v1/token') {
      return AuthHttpResponse(
        200,
        jsonEncode({
          'access_token': 'access-1',
          'refresh_token': 'refresh-1',
          'expires_at': 4102444800,
          'user': {'id': _userId, 'email': 'invited@example.com'},
        }),
      );
    }
    if (uri.path == '/rest/v1/sync_records' && method == 'POST') {
      if (failPushes > 0) {
        failPushes--;
        return const AuthHttpResponse(500, '{}');
      }
      final rows = (jsonDecode(body!) as List).cast<Map<String, Object?>>();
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
            ..sort(
              (a, b) => (a['server_updated_at']! as String).compareTo(
                b['server_updated_at']! as String,
              ),
            );
      final limit = int.tryParse(uri.queryParameters['limit'] ?? '');
      final offset = int.tryParse(uri.queryParameters['offset'] ?? '') ?? 0;
      final page = rows.skip(offset).take(limit ?? rows.length).toList();
      return AuthHttpResponse(200, jsonEncode(page));
    }
    return const AuthHttpResponse(404, '{}');
  }
}

class _Device {
  _Device(this.server, this.dataKey) {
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
    engine = SyncEngine(
      db: db,
      auth: auth,
      keys: keys,
      connectivity: () async => net,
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
  NetKind net = NetKind.wifi;

  Future<void> signIn() async {
    await auth.signIn('invited@example.com', 'synthetic-pass-1');
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'sync.dataKey.v1.$_userId',
            value: base64Encode(dataKey.bytes),
            updatedAt: _t0,
          ),
        );
  }

  Future<void> addNote(String id, String title, DateTime at) => db
      .into(db.notes)
      .insert(
        NotesCompanion.insert(
          id: id,
          createdAt: at,
          updatedAt: at,
          title: Value(title),
        ),
      );

  Future<void> editNote(String id, String title, DateTime at) =>
      (db.update(db.notes)..where((t) => t.id.equals(id))).write(
        NotesCompanion(title: Value(title), updatedAt: Value(at)),
      );

  Future<String?> noteTitle(String id) async {
    final row = await (db.select(
      db.notes,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row?.title;
  }
}

void main() {
  late _FakeServer server;
  late SyncDataKey dataKey;
  late _Device a;
  late _Device b;

  setUp(() async {
    server = _FakeServer();
    dataKey = SyncDataKey.generate(Random(3));
    a = _Device(server, dataKey);
    b = _Device(server, dataKey);
    await a.signIn();
    await b.signIn();
    autoSyncSetting.value = true;
    wifiOnlySetting.value = false;
    offlineSimulationSetting.value = false;
  });

  tearDown(() async {
    await a.db.close();
    await b.db.close();
  });

  test('initial upload pushes existing data; second device pulls it', () async {
    await a.addNote('note:1', 'یادداشت نمونه', _t0);
    await a.db
        .into(a.db.vaultItems)
        .insert(
          VaultItemsCompanion.insert(
            id: 'vault:1',
            createdAt: _t0,
            updatedAt: _t0,
            title: 'سرویس نمونه',
            secret: 'synthetic-secret-value',
          ),
        );
    final result = await a.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.idle);
    expect(result.pushed, 2);
    expect(result.pending, 0);
    // Server holds ciphertext only.
    for (final record in server.records.values) {
      expect(record['ciphertext'], isNot(contains('یادداشت')));
      expect(record['ciphertext'], isNot(contains('synthetic-secret')));
    }

    final pulled = await b.engine.syncNow(manual: true);
    expect(pulled.applied, 2);
    expect(await b.noteTitle('note:1'), 'یادداشت نمونه');
    final vault = await b.db.select(b.db.vaultItems).getSingle();
    expect(vault.secret, 'synthetic-secret-value');
    // No echo: B has nothing to push back.
    final again = await b.engine.syncNow(manual: true);
    expect(again.pushed, 0);
    expect(again.pending, 0);
  });

  test('offline edits queue persistently and sync on reconnect', () async {
    await a.addNote('note:1', 'نسخه یک', _t0);
    await a.engine.syncNow(manual: true);

    server.offline = true;
    a.net = NetKind.none;
    await a.editNote(
      'note:1',
      'ویرایش آفلاین',
      _t0.add(const Duration(minutes: 5)),
    );
    await a.addNote('note:2', 'یادداشت آفلاین', _t0);
    final offline = await a.engine.syncNow(manual: true);
    expect(offline.phase, SyncPhase.offline);
    expect(offline.pending, 2);
    final queued = await a.db.select(a.db.syncOutbox).get();
    expect(queued.length, 2);
    expect(queued.map((q) => q.entityId), containsAll(['note:1', 'note:2']));

    server.offline = false;
    a.net = NetKind.wifi;
    final back = await a.engine.syncNow(manual: true);
    expect(back.phase, SyncPhase.idle);
    expect(back.pending, 0);
    expect(await a.db.select(a.db.syncOutbox).get(), isEmpty);

    await b.engine.syncNow(manual: true);
    expect(await b.noteTitle('note:1'), 'ویرایش آفلاین');
    expect(await b.noteTitle('note:2'), 'یادداشت آفلاین');
  });

  test('conflict: newer edit wins in both directions', () async {
    await a.addNote('note:1', 'پایه', _t0);
    await a.engine.syncNow(manual: true);
    await b.engine.syncNow(manual: true);

    // Both edit offline; B's edit is later.
    await a.editNote(
      'note:1',
      'ویرایش الف',
      _t0.add(const Duration(minutes: 1)),
    );
    await b.editNote('note:1', 'ویرایش ب', _t0.add(const Duration(minutes: 2)));
    await a.engine.syncNow(manual: true);
    await b.engine.syncNow(manual: true);
    expect(await b.noteTitle('note:1'), 'ویرایش ب');
    await a.engine.syncNow(manual: true);
    expect(await a.noteTitle('note:1'), 'ویرایش ب');

    // Now A's edit is later and must win on B.
    await a.editNote(
      'note:1',
      'ویرایش تازه الف',
      _t0.add(const Duration(minutes: 3)),
    );
    await a.engine.syncNow(manual: true);
    await b.engine.syncNow(manual: true);
    expect(await b.noteTitle('note:1'), 'ویرایش تازه الف');
  });

  test('delete vs older edit: tombstone wins, never resurrects', () async {
    await a.addNote('note:1', 'برای حذف', _t0);
    await a.engine.syncNow(manual: true);
    await b.engine.syncNow(manual: true);

    // B edits (older), A hard-deletes later.
    await b.editNote(
      'note:1',
      'ویرایش قدیمی',
      _t0.add(const Duration(minutes: 1)),
    );
    await (a.db.delete(a.db.notes)..where((t) => t.id.equals('note:1'))).go();
    await a.engine.syncNow(manual: true);
    final record = server.records.values.singleWhere(
      (r) => r['collection'] == 'notes',
    );
    // Server id is a derived uuid, never the local id.
    expect(record['id'], SyncEngine.serverId(_userId, 'notes', 'note:1'));
    expect(record['deleted_at'], isNotNull);

    await b.engine.syncNow(manual: true);
    expect(await b.noteTitle('note:1'), isNull);
    // And it stays deleted after more syncs both ways.
    await b.engine.syncNow(manual: true);
    await a.engine.syncNow(manual: true);
    expect(await a.noteTitle('note:1'), isNull);
    expect(await b.noteTitle('note:1'), isNull);
  });

  test('failed push keeps the queue and retries cleanly', () async {
    await a.addNote('note:1', 'تلاش دوباره', _t0);
    server.failPushes = 1;
    final failed = await a.engine.syncNow(manual: true);
    expect(failed.phase, SyncPhase.error);
    expect(failed.pending, greaterThan(0));
    final queued = await a.db.select(a.db.syncOutbox).getSingle();
    expect(queued.attempts, 1);

    final retried = await a.engine.syncNow(manual: true);
    expect(retried.phase, SyncPhase.idle);
    expect(retried.pending, 0);
    await b.engine.syncNow(manual: true);
    expect(await b.noteTitle('note:1'), 'تلاش دوباره');
  });

  test('settings gates: offline simulation, wifi-only, auto-sync', () async {
    await a.addNote('note:1', 'دروازه‌ها', _t0);

    offlineSimulationSetting.value = true;
    var result = await a.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.offline);
    expect(server.records, isEmpty);
    offlineSimulationSetting.value = false;

    wifiOnlySetting.value = true;
    a.net = NetKind.cellular;
    result = await a.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.waitingWifi);
    expect(server.records, isEmpty);
    a.net = NetKind.wifi;

    autoSyncSetting.value = false;
    result = await a.engine.syncNow(); // automatic run
    expect(result.pushed, 0);
    expect(server.records, isEmpty);
    // Manual button still syncs.
    result = await a.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.idle);
    expect(server.records, isNotEmpty);
  });

  test('raw SMS inbox is never queued or uploaded (R-047)', () async {
    await a.db
        .into(a.db.smsInboxItems)
        .insert(
          SmsInboxItemsCompanion.insert(
            id: 'sms:1',
            createdAt: _t0,
            updatedAt: _t0,
            sender: 'synthetic-sender',
            bank: 'synthetic',
            kind: 'transaction',
            fingerprint: 'fp-1',
            receivedAt: _t0,
            status: 'pending',
          ),
        );
    final result = await a.engine.syncNow(manual: true);
    expect(result.pushed, 0);
    expect(server.records, isEmpty);
    expect(await a.db.select(a.db.syncOutbox).get(), isEmpty);
  });

  test('signed-out device queues but uploads nothing', () async {
    final signedOut = _Device(server, dataKey);
    await signedOut.addNote('note:9', 'بدون حساب', _t0);
    final result = await signedOut.engine.syncNow(manual: true);
    expect(result.phase, SyncPhase.notSignedIn);
    expect(result.pending, 1);
    expect(server.records, isEmpty);
    await signedOut.db.close();
  });
}
