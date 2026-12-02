import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_engine.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/features/daftarche/notebook_models.dart';
import 'package:locket/features/daftarche/notebook_store.dart';

import 'memory_backend.dart';

/// In-memory fake of [SyncTransport]: behaves like the server table
/// (upsert by entity+id, full read incl. tombstones) and can simulate
/// network failures and a signed-out state.
class FakeTransport implements SyncTransport {
  FakeTransport({this.initiallySignedIn = true});

  final bool initiallySignedIn;
  final Map<String, SyncRow> rows = {};
  bool signedIn = true;
  bool failUpserts = false;
  int upsertCalls = 0;
  int fetchCalls = 0;

  @override
  RealtimeSyncSource? get realtimeSource => null;

  @override
  Future<bool> isSignedIn() async => signedIn && initiallySignedIn;

  @override
  Future<String?> currentUserEmail() async => signedIn ? 'owner@example.com' : null;

  @override
  Future<void> signIn(String email, String password) async {
    signedIn = true;
  }

  @override
  Future<void> signUp(String email, String password) async {
    signedIn = true;
  }

  @override
  Future<void> signOut() async {
    signedIn = false;
  }

  @override
  Future<List<SyncRow>> fetchAll() async {
    fetchCalls++;
    if (!signedIn) {
      throw SyncTransportException('not signed in');
    }
    return List<SyncRow>.of(rows.values);
  }

  @override
  Future<void> upsert(List<SyncRow> newRows) async {
    upsertCalls++;
    if (failUpserts) {
      throw SyncTransportException('network down');
    }
    for (final row in newRows) {
      rows['${row.entity}|${row.id}'] = row;
    }
  }
}

/// Test support: writes a JSON list directly into the backend.
Future<void> seedList(
  MemoryBackend backend,
  String key,
  List<Map<String, dynamic>> rows,
) async {
  await backend.saveString(key, jsonEncode(rows));
}

Future<List<Map<String, dynamic>>> readList(
  MemoryBackend backend,
  String key,
) async {
  final raw = await backend.loadString(key);
  if (raw == null || raw.isEmpty) {
    return [];
  }
  final decoded = jsonDecode(raw) as List;
  return decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
}

Future<SyncResult> runSync(MemoryBackend backend, FakeTransport transport) {
  final engine = SyncEngine(
    transport: transport,
    backend: backend,
    repository: SyncRepository(backend: backend),
  );
  return engine.synchronize();
}

void main() {
  group('engine basics', () {
    test('a signed-out run reports notSignedIn', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport(initiallySignedIn: true);
      transport.signedIn = false;
      final result = await runSync(backend, transport);
      expect(result.outcome, SyncRunOutcome.notSignedIn);
    });

    test('local rows are pushed once and then left alone', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 50000,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      final first = await runSync(backend, transport);
      expect(first.ok, isTrue);
      expect(first.pushed, 1);
      expect(transport.rows['asset|a1'], isNotNull);

      final second = await runSync(backend, transport);
      expect(second.pushed, 0);
      // The engine re-reads all remote rows every run (full pull); the
      // pushed row comes back and is recognized as already applied.
      expect(second.appliedRemote, 1);
    });

    test('rows with an empty id are never pushed', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {'id': '', 'kind': 'cash', 'name': 'Legacy', 'amount': 1},
      ]);
      final transport = FakeTransport();
      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      expect(transport.rows, isEmpty);
    });

    test('remote rows are applied locally', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      transport.rows['asset|r1'] = SyncRow(
        entity: 'asset',
        id: 'r1',
        payload: {
          'kind': 'dollar',
          'name': 'USD',
          'amount': 120,
          'updatedAtMillis': 500,
        },
        updatedAtMs: 500,
      );
      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      expect(result.appliedRemote, 1);
      final assets = await readList(backend, 'other_assets');
      expect(assets.single['name'], 'USD');
      expect(assets.single['id'], 'r1');
      // The second run must not re-push the applied row.
      final second = await runSync(backend, transport);
      expect(second.pushed, 0);
    });
  });

  group('conflict resolution', () {
    test('a newer remote edit wins and is not pushed back', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Old',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      await runSync(backend, transport);

      // The other device edited the same row later.
      transport.rows['asset|a1'] = SyncRow(
        entity: 'asset',
        id: 'a1',
        payload: {
          'kind': 'cash',
          'name': 'New',
          'amount': 1.0,
          'updatedAtMillis': 200,
        },
        updatedAtMs: 200,
      );
      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      final assets = await readList(backend, 'other_assets');
      expect(assets.single['name'], 'New');
      expect(result.pushed, 0);
    });

    test('a newer local edit wins and overwrites the remote row',
        () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Old',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      await runSync(backend, transport);

      // Local edit newer than the remote edit.
      final assets = await readList(backend, 'other_assets');
      assets[0]['name'] = 'Newer';
      assets[0]['updatedAtMillis'] = 300;
      await seedList(backend, 'other_assets', assets);
      transport.rows['asset|a1'] = SyncRow(
        entity: 'asset',
        id: 'a1',
        payload: {
          'kind': 'cash',
          'name': 'Remote',
          'amount': 1.0,
          'updatedAtMillis': 200,
        },
        updatedAtMs: 200,
      );

      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      expect(result.pushed, 1);
      expect(transport.rows['asset|a1']!.payload['name'], 'Newer');
      // Converged: the next run changes nothing.
      final second = await runSync(backend, transport);
      expect(second.pushed, 0);
    });

    test('a tied timestamp keeps the local row', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Local',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      transport.rows['asset|a1'] = SyncRow(
        entity: 'asset',
        id: 'a1',
        payload: {
          'kind': 'cash',
          'name': 'Remote',
          'amount': 1.0,
          'updatedAtMillis': 100,
        },
        updatedAtMs: 100,
      );
      final result = await runSync(backend, transport);
      final assets = await readList(backend, 'other_assets');
      expect(assets.single['name'], 'Local');
      expect(result.pushed, 1);
    });
  });

  group('deletions', () {
    test('a local deletion is pushed as a tombstone', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      await runSync(backend, transport);

      // Simulate the local deletion.
      await backend.saveString('other_assets', jsonEncode([]));
      final result = await runSync(backend, transport);
      expect(result.pushed, 1);
      final tombstone = transport.rows['asset|a1']!;
      expect(tombstone.deleted, isTrue);
      // The tombstone timestamp must be newer than the live row so a
      // later pull cannot resurrect the deletion.
      expect(tombstone.updatedAtMs, greaterThan(100));
      final second = await runSync(backend, transport);
      expect(second.pushed, 0);
    });

    test('a remote tombstone removes the local row', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'r1',
          'kind': 'cash',
          'name': 'Gone',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      transport.rows['asset|r1'] = SyncRow(
        entity: 'asset',
        id: 'r1',
        payload: const {},
        updatedAtMs: 500,
        deleted: true,
      );
      final result = await runSync(backend, transport);
      expect(result.ok, isTrue);
      expect(await readList(backend, 'other_assets'), isEmpty);
      // The tombstone is mirrored, so the row is not resurrected by a
      // later run and the deletion is not re-pushed.
      final second = await runSync(backend, transport);
      expect(second.pushed, 0);
    });
  });

  group('interrupted synchronization', () {
    test('a failed push is retried and stays idempotent', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      transport.failUpserts = true;
      final failed = await runSync(backend, transport);
      expect(failed.outcome, SyncRunOutcome.failed);
      expect(failed.error, isNotNull);
      expect(transport.rows, isEmpty);

      // The network is back: the same work succeeds.
      transport.failUpserts = false;
      final retry = await runSync(backend, transport);
      expect(retry.ok, isTrue);
      expect(retry.pushed, 1);
      expect(transport.rows['asset|a1'], isNotNull);

      // And a third run has nothing to do.
      final third = await runSync(backend, transport);
      expect(third.pushed, 0);
    });

    test('a failed run leaves no half-updated mirror', () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      transport.failUpserts = true;
      await runSync(backend, transport);
      final engine = SyncEngine(
        transport: transport,
        backend: backend,
        repository: SyncRepository(backend: backend),
      );
      expect(await engine.lastSyncMs(), isNull);
      final mirror = await backend.loadString(SyncRepository.mirrorKey);
      expect(mirror, isNull);
    });
  });

  group('cross-device identity', () {
    test('the same email on two devices merges into one profile',
        () async {
      final backendA = MemoryBackend();
      final backendB = MemoryBackend();
      final transport = FakeTransport();

      // Device A migrated its own legacy row.
      await seedList(backendA, NotebookStore.profilesKey, [
        {
          'id': 'pA',
          'email': 'Me@Example.com',
          'description': 'from A',
          'hasPassword': false,
          'updatedAtMillis': 100,
        },
      ]);
      // Device B migrated the same mailbox with its own random id.
      await seedList(backendB, NotebookStore.profilesKey, [
        {
          'id': 'pB',
          'email': 'me@example.com',
          'description': 'from B',
          'hasPassword': false,
          'updatedAtMillis': 50,
        },
      ]);

      await runSync(backendA, transport);
      await runSync(backendB, transport);

      // Both pushed the same shared identity: one row on the server.
      final profileRows = transport.rows.entries
          .where((e) => e.key.startsWith('profile|'))
          .toList();
      expect(profileRows.length, 1);
      expect(profileRows.single.value.payload['description'], 'from A');

      // B pulls A's row: the older edit is replaced, the newer one
      // kept. B's version is older, so it converges to A's content.
      final third = await runSync(backendB, transport);
      final profilesB = await readList(backendB, NotebookStore.profilesKey);
      expect(profilesB.single['description'], 'from A');
      // Converged: nothing left to push.
      expect(third.pushed, 0);
    });

    test('seeded presets with the same titles never duplicate',
        () async {
      final backendA = MemoryBackend();
      final backendB = MemoryBackend();
      final transport = FakeTransport();

      final titles = ['GitHub PAT', 'Access Token', 'API Key'];
      await seedList(backendA, NotebookStore.presetsKey, [
        for (final (i, t) in titles.indexed)
          {'id': 'a$i', 'title': t, 'updatedAtMillis': 100},
      ]);
      await seedList(backendB, NotebookStore.presetsKey, [
        for (final (i, t) in titles.indexed)
          {'id': 'b$i', 'title': t, 'updatedAtMillis': 100},
      ]);

      await runSync(backendA, transport);
      await runSync(backendB, transport);
      await runSync(backendA, transport);

      final presetRows = transport.rows.entries
          .where((e) => e.key.startsWith('preset|'))
          .toList();
      expect(presetRows.length, titles.length);
    });

    test('a credential attaches when its profile appears later',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final repository = SyncRepository(backend: backend);

      final profileKey = repository.profileSyncId('me@example.com');
      // The credential arrives before its profile.
      transport.rows['credential|c1'] = SyncRow(
        entity: 'credential',
        id: 'c1',
        payload: {
          'profileKey': profileKey,
          'title': 'GitHub PAT',
          'updatedAtMillis': 100,
        },
        updatedAtMs: 100,
      );
      await runSync(backend, transport);
      expect(await readList(backend, NotebookStore.credentialsKey),
          isEmpty);

      // The profile arrives; the next run attaches the credential.
      transport.rows['profile|p1'] = SyncRow(
        entity: 'profile',
        id: profileKey,
        payload: {
          'email': 'me@example.com',
          'description': '',
          'updatedAtMillis': 90,
        },
        updatedAtMs: 90,
      );
      await runSync(backend, transport);
      final credentials =
          await readList(backend, NotebookStore.credentialsKey);
      expect(credentials, hasLength(1));
      expect(credentials.single['title'], 'GitHub PAT');
      // The value is not on this device: hasValue is false.
      expect(credentials.single['hasValue'], isFalse);
    });
  });

  group('secrecy of payloads', () {
    test('credential payloads never contain a value', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      await seedList(backend, NotebookStore.profilesKey, [
        {
          'id': 'p1',
          'email': 'me@example.com',
          'description': '',
          'hasPassword': false,
          'updatedAtMillis': 100,
        },
      ]);
      await seedList(backend, NotebookStore.credentialsKey, [
        {
          'id': 'c1',
          'profileId': 'p1',
          'title': 'GitHub PAT',
          'hasValue': true,
          'updatedAtMillis': 100,
        },
      ]);

      await runSync(backend, transport);
      for (final row in transport.rows.values) {
        final text = jsonEncode(row.payload);
        expect(text.contains('value'), isFalse,
            reason: 'credential payload must not carry value fields');
        expect(text.contains('password'), isFalse,
            reason: 'no profile password material is synced');
        expect(text.contains('hasPassword'), isFalse);
        expect(text.contains('balanceToman'), isFalse,
            reason: 'account payloads exclude the cached balance');
      }
    });

    test('account payloads exclude the balance and SMS marker',
        () async {
      final backend = MemoryBackend();
      await seedList(backend, 'bank_accounts', [
        {
          'bankName': 'Mellat',
          'cardNumber': '6037991123456789',
          'accountNumber': '',
          'iban': '',
          'balanceToman': 123456,
          'id': 'acc-x',
          'sender': 'Mellat',
          'accountClue': '1234',
          'ledgerAccountId': 'ledger-acc-x',
          'createdAtMillis': 10,
          'lastSmsDateMillis': 999,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      await runSync(backend, transport);
      final payload = transport.rows['account|acc-x']!.payload;
      expect(payload.containsKey('balanceToman'), isFalse);
      expect(payload.containsKey('lastSmsDateMillis'), isFalse);
      expect(payload['bankName'], 'Mellat');
    });
  });

  group('payload hashing', () {
    test('canonical JSON is key-order independent', () {
      final a = payloadHash({'b': 1, 'a': {'y': 2, 'x': 1}});
      final b = payloadHash({'a': {'x': 1, 'y': 2}, 'b': 1});
      expect(a, b);
    });

    test('different content produces different hashes', () {
      expect(
        payloadHash({'a': 1}),
        isNot(payloadHash({'a': 2})),
      );
    });
  });

  group('notebook store stamps', () {
    test('new notebook ids are unique enough for sync rows', () {
      final ids = {for (var i = 0; i < 1000; i++) newNotebookId()};
      expect(ids.length, 1000);
    });
  });
}
