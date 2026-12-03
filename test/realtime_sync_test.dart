import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/core/sync/sync_engine.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_repository.dart';

import 'memory_backend.dart';
import 'sync_engine_test.dart';

/// Controllable fake of [RealtimeSyncSource]: the test emits rows and
/// states, and records start/stop calls. No live Supabase project is
/// involved in any test here.
class FakeRealtimeSource implements RealtimeSyncSource {
  final StreamController<SyncRow> _rowsController =
      StreamController<SyncRow>.broadcast();
  final StreamController<RealtimeState> _statesController =
      StreamController<RealtimeState>.broadcast();

  int startCalls = 0;
  int stopCalls = 0;

  @override
  Stream<SyncRow> get rows => _rowsController.stream;

  @override
  Stream<RealtimeState> get states => _statesController.stream;

  @override
  Future<void> start() async {
    startCalls++;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  void emitRow(SyncRow row) => _rowsController.add(row);

  void emitState(RealtimeState state) => _statesController.add(state);
}

SyncRow assetRow(String id, String name, int updatedAtMs) {
  return SyncRow(
    entity: 'asset',
    id: id,
    payload: {
      'kind': 'cash',
      'name': name,
      // A double, like the amount a local collect produces: the
      // mirror hash of the remote payload must match the local hash,
      // or the echo guard and the no-repush check cannot work.
      'amount': 1.0,
      'updatedAtMillis': updatedAtMs,
    },
    updatedAtMs: updatedAtMs,
  );
}

Future<Map<String, dynamic>> oneAsset(MemoryBackend backend) async {
  final assets = await readList(backend, 'other_assets');
  expect(assets, hasLength(1));
  return assets.single;
}

/// A signed-in controller wired to the fake source, with a short
/// debounce so tests do not wait the production 800 ms.
Future<SyncController> signedInController(
  MemoryBackend backend,
  FakeTransport transport,
  FakeRealtimeSource source,
) async {
  final controller = SyncController(
    transport: transport,
    backend: backend,
    connectivityEnabled: false,
    realtimeSource: source,
    realtimeDebounce: const Duration(milliseconds: 10),
  );
  await controller.signIn('owner@example.com', 'password');
  return controller;
}

/// Waits for the debounced realtime flush (and any fallback sync) to
/// finish. One second, not 200 ms: the flush itself takes under 50 ms
/// (10 ms debounce plus a few async store calls), but the Windows CI
/// runner shares two cores between every concurrently running test
/// file, and a 200 ms window was once starved long enough for the
/// tombstone test to assert before the flush ran (CI run 47153379994:
/// 912 passed, 1 failed on that test alone, while the same suite
/// passes locally and on the Android job). A fixed one-second wait
/// keeps the test fast locally and gives the loaded runner 20x
/// headroom.
Future<void> settle() async {
  await Future<void>.delayed(const Duration(milliseconds: 1000));
}

void main() {
  group('realtime row conversion', () {
    test('SyncRow.fromDbJson parses a database row', () {
      final row = SyncRow.fromDbJson({
        'id': 'a1',
        'entity': 'asset',
        'payload': {'kind': 'cash', 'name': 'Wallet'},
        'updated_at': '2026-12-02T10:00:00.000Z',
        'deleted': false,
      });
      expect(row.entity, 'asset');
      expect(row.id, 'a1');
      expect(row.payload['name'], 'Wallet');
      expect(
        row.updatedAtMs,
        DateTime.utc(2026, 12, 2, 10).millisecondsSinceEpoch,
      );
      expect(row.deleted, isFalse);
    });

    test('SyncRow.fromDbJson parses a tombstone row', () {
      final row = SyncRow.fromDbJson({
        'id': 'a1',
        'entity': 'asset',
        'payload': {},
        'updated_at': '2026-12-02T10:00:00.000Z',
        'deleted': true,
      });
      expect(row.deleted, isTrue);
      expect(row.updatedAtMs, greaterThan(0));
    });
  });

  group('realtime apply through the merge path', () {
    test('a realtime insert appears locally', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      source.emitRow(assetRow('r1', 'USD', 500));
      await settle();

      final assets = await readList(backend, 'other_assets');
      expect(assets, hasLength(1));
      expect(assets.single['name'], 'USD');
      expect(controller.remoteRevision, 1);
      // The applied row was recorded in the mirror, so a later full
      // sync must not push it back.
      final result = await runSync(backend, transport);
      expect(result.pushed, 0);
      controller.dispose();
    });

    test('a newer remote edit wins, an older remote edit loses',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Local',
          'amount': 1,
          'updatedAtMillis': 300,
        },
      ]);
      await controller.synchronize();

      source.emitRow(assetRow('a1', 'Older', 200));
      await settle();
      expect((await oneAsset(backend))['name'], 'Local');

      source.emitRow(assetRow('a1', 'Newer', 500));
      await settle();
      expect((await oneAsset(backend))['name'], 'Newer');
      controller.dispose();
    });

    test('a realtime delete tombstone removes the local row', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      await controller.synchronize();
      expect(await readList(backend, 'other_assets'), hasLength(1));

      source.emitRow(const SyncRow(
        entity: 'asset',
        id: 'a1',
        payload: {},
        updatedAtMs: 500,
        deleted: true,
      ));
      await settle();

      expect(await readList(backend, 'other_assets'), isEmpty);
      controller.dispose();
    });

    test('a delete without an entity falls back to a full sync',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      await controller.synchronize();

      // The other device deleted the row; the server knows.
      transport.rows['asset|a1'] = const SyncRow(
        entity: 'asset',
        id: 'a1',
        payload: {},
        updatedAtMs: 500,
        deleted: true,
      );
      // But the realtime event carries no entity: the engine must not
      // guess, so the controller falls back to a full sync, which
      // applies the tombstone correctly.
      final fetchesBefore = transport.fetchCalls;
      source.emitRow(const SyncRow(
        entity: '',
        id: 'a1',
        payload: {},
        updatedAtMs: 500,
        deleted: true,
      ));
      await settle();

      expect(await readList(backend, 'other_assets'), isEmpty);
      expect(transport.fetchCalls, greaterThan(fetchesBefore));
      controller.dispose();
    });
  });

  group('echo and duplicate guard', () {
    test('a row this device just pushed is skipped, no extra push',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      await controller.synchronize();
      expect(transport.upsertCalls, 1);

      // The server echoes the push back through realtime.
      source.emitRow(assetRow('a1', 'Wallet', 100));
      await settle();

      expect(await readList(backend, 'other_assets'), hasLength(1));
      expect(transport.upsertCalls, 1);
      controller.dispose();
    });

    test('duplicate delivery of the same row is a no-op', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      final row = assetRow('r1', 'USD', 500);
      source.emitRow(row);
      source.emitRow(row);
      await settle();

      expect(await readList(backend, 'other_assets'), hasLength(1));
      expect(transport.upsertCalls, 0);
      controller.dispose();
    });

    test('rapid rows are coalesced into one apply', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      source.emitRow(assetRow('r1', 'First', 100));
      source.emitRow(assetRow('r1', 'Second', 200));
      source.emitRow(assetRow('r2', 'Other', 150));
      await settle();

      final assets = await readList(backend, 'other_assets');
      expect(assets, hasLength(2));
      final first =
          assets.firstWhere((a) => a['id'] == 'r1');
      expect(first['name'], 'Second');
      expect(controller.remoteRevision, 1);
      controller.dispose();
    });
  });

  group('controller lifecycle', () {
    test('starts the source on sign-in and stops it on sign-out',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
        realtimeSource: source,
        realtimeDebounce: const Duration(milliseconds: 10),
      );

      await controller.signIn('owner@example.com', 'password');
      expect(source.startCalls, 1);
      expect(source.stopCalls, 0);

      await controller.signOut();
      expect(source.stopCalls, 1);
      expect(controller.realtimeState, RealtimeState.disconnected);

      // Reconnect after sign-out/sign-in works: start is called again.
      await controller.signIn('owner@example.com', 'password');
      expect(source.startCalls, 2);
      controller.dispose();
    });

    test('offline state is reported and manual sync still works',
        () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      source.emitState(RealtimeState.offline);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(controller.realtimeState, RealtimeState.offline);
      expect(controller.status().realtimeState, 'offline');

      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      await controller.synchronize();
      expect(transport.rows['asset|a1'], isNotNull);
      controller.dispose();
    });

    test('a failed realtime apply falls back to a full sync', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final source = FakeRealtimeSource();
      final controller =
          await signedInController(backend, transport, source);

      final fetchesBefore = transport.fetchCalls;
      backend.failAllSaves = true;
      source.emitRow(assetRow('r1', 'USD', 500));
      await settle();

      // The realtime apply could not store anything, so the
      // controller ran a full synchronization instead (which also
      // fails while storage is broken, and reports the failure).
      expect(transport.fetchCalls, greaterThan(fetchesBefore));
      expect(controller.error, isNotNull);

      // Storage is back: the same row now applies through realtime.
      backend.failAllSaves = false;
      controller.clearError();
      source.emitRow(assetRow('r1', 'USD', 500));
      await settle();
      expect(await readList(backend, 'other_assets'), hasLength(1));
      controller.dispose();
    });
  });

  group('engine applyRealtimeRows', () {
    test('an unknown-entity delete returns false', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      final engine = SyncEngine(
        transport: transport,
        backend: backend,
        repository: SyncRepository(backend: backend),
      );
      final handled = await engine.applyRealtimeRows([
        const SyncRow(
          entity: '',
          id: 'a1',
          payload: {},
          updatedAtMs: 500,
          deleted: true,
        ),
      ]);
      expect(handled, isFalse);
    });

    test('an echo batch is handled without changes', () async {
      final backend = MemoryBackend();
      final transport = FakeTransport();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      await runSync(backend, transport);
      final engine = SyncEngine(
        transport: transport,
        backend: backend,
        repository: SyncRepository(backend: backend),
      );
      final handled =
          await engine.applyRealtimeRows([assetRow('a1', 'Wallet', 100)]);
      expect(handled, isTrue);
      expect(await readList(backend, 'other_assets'), hasLength(1));
      expect(transport.upsertCalls, 1);
    });
  });
}
