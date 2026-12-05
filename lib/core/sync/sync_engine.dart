import 'dart:convert';

import '../../features/daftarche/secret_vault.dart';
import '../storage/local_store.dart';
import 'sync_models.dart';
import 'sync_repository.dart';
import 'sync_transport.dart';

/// The synchronization protocol (R-026, D-030). One run:
///
/// 1. PULL: read every remote row and apply it into the local stores.
///    Conflicts (the same row changed on two devices since the last
///    run) are resolved by last-write-wins on the row's modification
///    time: the newer edit wins, a tie keeps the local row. Financial
///    records (ledger documents) are append-only with deterministic
///    ids, so they never truly conflict and no financial data can be
///    lost by this rule.
/// 2. DIFF: compare the local rows against the mirror — the record of
///    what the server last knew — so only real local changes (new,
///    changed or deleted rows) are pushed, and a deletion is pushed as
///    a tombstone.
/// 3. PUSH: upsert the dirty rows. The remote primary key makes
///    repeated pushes of the same rows a no-op, so an interrupted run
///    (no mirror update) simply retries the same safe work next time.
/// 4. BOOKKEEPING: the mirror is written only after the corresponding
///    work succeeded, so a crash or a network failure at any point
///    leaves the next run to repeat exactly the unfinished part.
///
/// The mirror and the last-synced marker live in the local JSON store;
/// they are device-local processing state, like the processed-SMS
/// cache, and are never synchronized themselves.
class SyncEngine {
  SyncEngine({
    required this.transport,
    required this.backend,
    SyncRepository? repository,
    SecretVault? vault,
  })  : repository = repository ??
            SyncRepository(backend: backend, vault: vault);

  final SyncTransport transport;
  final LedgerBackend backend;
  final SyncRepository repository;

  Future<Map<String, Map<String, dynamic>>> _loadMirror() async {
    // R4-S1: the mirror is read strictly. A missing mirror means
    // "never synced"; a stored-but-unreadable one (Windows, vault
    // dead) must fail the run — reading it as empty would forget
    // every pending deletion and resurrect deleted rows from the
    // server, the C-S11 hazard through the vault-failure path.
    final String? raw;
    try {
      raw = await backend.loadStringStrict(SyncRepository.mirrorKey);
    } on CorruptStoreException {
      throw SyncLocalException(
        'sync mirror could not be read',
        failure: SyncLocalFailure.unreadable,
      );
    }
    if (raw == null || raw.isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecodeMap(raw);
      return decoded.map(
        (k, v) => MapEntry(k, Map<String, dynamic>.from(v as Map)),
      );
    } catch (_) {
      // A corrupt mirror is not "never synced": decoding it as empty
      // would forget every pending deletion and resurrect deleted
      // rows from the server (C-S11). Fail the run instead; the next
      // run retries with the mirror still intact.
      throw SyncLocalException(
        'sync mirror could not be parsed',
        failure: SyncLocalFailure.unreadable,
      );
    }
  }

  /// Exposed for tests and for callers that want to decode the mirror
  /// without re-implementing it.
  static Map<String, Map<String, dynamic>> jsonDecodeMap(String raw) {
    final decoded = const JsonDecoder().convert(raw) as Map;
    return decoded.map(
      (k, v) => MapEntry(k.toString(), Map<String, dynamic>.from(v as Map)),
    );
  }

  Future<bool> _saveMirror(Map<String, Map<String, dynamic>> mirror) async {
    return backend.saveString(
      SyncRepository.mirrorKey,
      const JsonEncoder().convert(mirror),
    );
  }

  String _mirrorKeyOf(SyncRow row) => '${row.entity}|${row.id}';

  Map<String, dynamic> _mirrorEntry(SyncRow row) {
    return {
      'u': row.updatedAtMs,
      'h': row.deleted ? SyncRepository.deletedHash : payloadHash(row.payload),
    };
  }

  /// True when [row] carries information this device does not know
  /// yet, judged against the PRE-pull mirror (R-102): the mirror has
  /// no entry for the row, or knows it with a different timestamp or
  /// a different content hash. Rows already known unchanged are
  /// repeats of an earlier reception and do not count as received —
  /// the counter must expose a silent no-op sync, not the table's
  /// steady-state size. A row whose payload cannot be hashed the way
  /// the mirror stores it (a tombstone hashes to the deleted marker)
  /// follows the same rule through [_mirrorEntry]'s hash choice.
  bool _isNewOrChangedAgainst(
    Map<String, Map<String, dynamic>> mirror,
    SyncRow row,
  ) {
    final known = mirror[_mirrorKeyOf(row)];
    if (known == null) {
      return true;
    }
    final knownHash = row.deleted
        ? SyncRepository.deletedHash
        : payloadHash(row.payload);
    return known['u'] != row.updatedAtMs || known['h'] != knownHash;
  }

  /// Runs one full synchronization. Never throws: every failure is
  /// reported through the result with a short, safe message.
  Future<SyncResult> synchronize() async {
    try {
      // Session restore may still be running (the transport starts
      // it in its constructor): never decide "signed out" before it
      // finished, or the run would skip the sync it was supposed
      // to do.
      await transport.ready;
      if (!await transport.isSignedIn()) {
        return const SyncResult(outcome: SyncRunOutcome.notSignedIn);
      }
    } catch (_) {
      return const SyncResult(
        outcome: SyncRunOutcome.failed,
        error: 'Could not reach the sync service.',
        errorKey: 'syncErrorNetwork',
      );
    }

    try {
      // 1. PULL: apply the remote rows and record them in the mirror
      // BEFORE the diff. Rows that were just applied must not look
      // like fresh local changes, or they would be echoed back to the
      // server on every run. A row that the last-write-wins merge
      // kept locally (the local edit is newer) keeps a different
      // hash in the mirror and is correctly pushed as the newer edit.
      // The pre-pull mirror is passed in so the repository can
      // recognize rows this device deleted since the last sync (the
      // server still has them live): those are NOT re-inserted — the
      // pending deletion wins and the diff step pushes a tombstone.
      final remote = await transport.fetchAll();
      final mirror = await _loadMirror();
      // Received count (R-102): judged against the pre-pull mirror,
      // before applyRemote records the remote rows in it.
      final received =
          remote.where((row) => _isNewOrChangedAgainst(mirror, row)).length;
      final remoteMirrorUpdates =
          await repository.applyRemote(remote, knownMirror: mirror);
      for (final row in remoteMirrorUpdates) {
        mirror[_mirrorKeyOf(row)] = _mirrorEntry(row);
      }

      // 2. DIFF against the mirror
      final local = await repository.collectLocal();
      final dirty = <SyncRow>[];
      final now = DateTime.now().millisecondsSinceEpoch;

      for (final entry in local.entries) {
        for (final row in entry.value) {
          if (row.id.isEmpty) {
            // Legacy rows without a stable id cannot be addressed by
            // the sync yet; the owning store backfills the id on the
            // next save.
            continue;
          }
          final key = _mirrorKeyOf(row);
          final known = mirror[key];
          final hash = payloadHash(row.payload);
          if (known == null || known['h'] != hash) {
            dirty.add(row);
          }
        }
      }

      // Tombstones for rows the server knows but this device no
      // longer has: the row was deleted locally since the last sync.
      for (final entry in mirror.entries) {
        if (entry.value['h'] == SyncRepository.deletedHash) {
          continue;
        }
        // Split on the FIRST separator only (C-N08): the entity
        // never contains '|', but an id could, and splitting on
        // every '|' would silently skip that tombstone.
        final separator = entry.key.indexOf('|');
        if (separator < 0) {
          continue;
        }
        final entity = entry.key.substring(0, separator);
        final id = entry.key.substring(separator + 1);
        final rows = local[entity] ?? const <SyncRow>[];
        final stillLocal = rows.any((r) => r.id == id && r.id.isNotEmpty);
        if (!stillLocal) {
          final previous = entry.value['u'] as int? ?? 0;
          dirty.add(SyncRow(
            entity: entity,
            id: id,
            payload: const {},
            updatedAtMs: now > previous ? now : previous + 1,
            deleted: true,
          ));
        }
      }

      // 3. PUSH
      var pushed = 0;
      if (dirty.isNotEmpty) {
        await transport.upsert(dirty);
        pushed = dirty.length;
        for (final row in dirty) {
          mirror[_mirrorKeyOf(row)] = _mirrorEntry(row);
        }
      }

      // 4. BOOKKEEPING: the mirror now holds the applied remote rows
      // and the pushed dirty rows; persist it with the last-synced
      // marker only after everything succeeded.
      if (!await _saveMirror(mirror)) {
        return const SyncResult(
          outcome: SyncRunOutcome.failed,
          error: 'Synchronization data could not be stored locally.',
          errorKey: 'syncErrorLocalSave',
        );
      }
      await backend.saveString(
        'sync_last_sync',
        now.toString(),
      );
      return SyncResult(
        outcome: SyncRunOutcome.success,
        pushed: pushed,
        appliedRemote: remote.length,
        received: received,
      );
    } on SyncAuthException catch (error) {
      return SyncResult(
        outcome: SyncRunOutcome.failed,
        error: error.message,
        errorKey: 'syncErrorAuth',
      );
    } on SyncTransportException catch (error) {
      return SyncResult(
        outcome: SyncRunOutcome.failed,
        error: error.message,
        errorKey: 'syncErrorNetwork',
      );
    } on SyncLocalException catch (error) {
      // A stored list that could not be read (corruption) is
      // reported differently from a save that failed: the first
      // means the local data is damaged, the second that the device
      // refused to store the result.
      return SyncResult(
        outcome: SyncRunOutcome.failed,
        error: 'Local storage refused the synchronized data.',
        errorKey: error.failure == SyncLocalFailure.unreadable
            ? 'syncErrorLocalRead'
            : 'syncErrorLocalSave',
      );
    } catch (error) {
      // The raw failure is kept (truncated) in the diagnostic detail
      // (R-100): an unexpected throw anywhere in the run — a row the
      // merge could not read, a local store that failed mid-run —
      // would otherwise be invisible behind the generic message.
      final detail = '$error';
      final short = detail.length > 120
          ? '${detail.substring(0, 120)}…'
          : detail;
      return SyncResult(
        outcome: SyncRunOutcome.failed,
        error: 'Synchronization failed. It will retry later. ($short)',
        errorKey: 'syncErrorGeneric',
      );
    }
  }

  /// Applies a batch of rows pushed by the realtime channel (R-057).
  /// Never throws. Returns true when the batch was handled — rows
  /// applied, or every row safely skipped as an echo or duplicate.
  /// Returns false only when the caller must fall back to a full
  /// [synchronize] instead:
  /// - a DELETE event without an entity cannot identify its row, so
  ///   it is never guessed at — the full run resolves it correctly;
  /// - a storage failure means the mirror could not be updated, so
  ///   the full run retries the same work.
  ///
  /// The batch goes through the SAME merge path as a full run's pull
  /// step ([SyncRepository.applyRemote] with the pre-apply mirror, so
  /// the pending-deletion guard still applies), and only the mirror
  /// and the last-synced marker are updated — nothing is pushed.
  /// Rows the mirror already knows with the same timestamp and the
  /// same content hash are echoes of this device's own pushes or
  /// redeliveries and are skipped, so a realtime event can never
  /// duplicate a row or cause an extra push.
  Future<bool> applyRealtimeRows(List<SyncRow> rows) async {
    try {
      if (rows.isEmpty) {
        return true;
      }
      // A tombstone without an entity identifies nothing: resync.
      if (rows.any((row) => row.deleted && row.entity.isEmpty)) {
        return false;
      }
      final mirror = await _loadMirror();

      // Echo / duplicate guard, then dedupe keeping the latest edit.
      final fresh = <SyncRow>[];
      final seen = <String, SyncRow>{};
      for (final row in rows) {
        final key = _mirrorKeyOf(row);
        final known = mirror[key];
        final hash =
            row.deleted ? SyncRepository.deletedHash : payloadHash(row.payload);
        if (known != null &&
            known['u'] == row.updatedAtMs &&
            known['h'] == hash) {
          continue;
        }
        final previous = seen[key];
        if (previous == null || row.updatedAtMs > previous.updatedAtMs) {
          seen[key] = row;
        }
      }
      fresh.addAll(seen.values);
      if (fresh.isEmpty) {
        // Every row was an echo or a redelivery the mirror already
        // knows: handled, nothing to do, no resync needed.
        return true;
      }

      final updates =
          await repository.applyRemote(fresh, knownMirror: mirror);
      for (final row in updates) {
        mirror[_mirrorKeyOf(row)] = _mirrorEntry(row);
      }
      if (updates.isNotEmpty && !await _saveMirror(mirror)) {
        return false;
      }
      if (!await backend.saveString(
        'sync_last_sync',
        DateTime.now().millisecondsSinceEpoch.toString(),
      )) {
        return false;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// The last successful synchronization time, or null.
  Future<int?> lastSyncMs() async {
    final raw = await backend.loadString('sync_last_sync');
    if (raw == null || raw.isEmpty) {
      return null;
    }
    return int.tryParse(raw);
  }
}
