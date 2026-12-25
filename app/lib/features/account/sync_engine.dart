import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';

import '../../core/db/database.dart';
import '../../core/settings.dart';
import 'auth_service.dart';
import 'device_service.dart';
import 'sync_crypto.dart';
import 'sync_key_service.dart';
import 'sync_realtime.dart';

/// Offline queue + encrypted sync engine (step 8.4, R-006,
/// R-020, R-048; decision D-021).
///
/// Change tracking diffs the 14 syncable tables against the
/// last-synced shadow (`sync_shadow`), so offline edits, hard
/// deletes and backup restores are detected with no triggers and
/// remote applies never echo back. Detected changes are written
/// to the persistent offline queue (`sync_outbox`) before any
/// network attempt, then pushed as AES-256-GCM envelopes (8.3) in
/// batches; the server only ever sees ciphertext (D-018).
/// Phone-only tables (sms_inbox_items, sync_outbox, app_meta,
/// sync_shadow) have no collection and can never be queued, so
/// raw SMS never leaves the phone (R-047).
///
/// Conflict rule (documented, deterministic): last writer wins
/// by the record's client edit stamp (`updated_at`), then by
/// sync version, then tombstone over alive, then payload hash.
/// A delete therefore never resurrects from an older edit, and a
/// genuinely later edit (e.g. restoring from trash) wins over an
/// older tombstone. Pull runs before push so a stale offline
/// device cannot blindly overwrite newer server state; a race
/// during push converges on the next pull because the losing
/// side re-pushes with a higher version.
///
/// Settings gates: offline simulation pretends there is no
/// network, Wi-Fi-only waits for Wi-Fi (unknown transport, e.g.
/// wired Windows, does not block), and auto-sync off means only
/// the manual button syncs. Failures retry with backoff; the
/// queue and shadow survive restarts inside the encrypted DB.
enum SyncPhase {
  idle,
  syncing,
  offline,
  waitingWifi,
  notSignedIn,
  locked,
  revoked,
  error,
}

enum SyncErrorKind { offline, server, corrupted, unknown }

class SyncStatus {
  const SyncStatus({
    this.phase = SyncPhase.idle,
    this.pendingCount = 0,
    this.lastSyncAt,
    this.errorKind,
  });

  final SyncPhase phase;
  final int pendingCount;
  final DateTime? lastSyncAt;
  final SyncErrorKind? errorKind;

  SyncStatus copyWith({
    SyncPhase? phase,
    int? pendingCount,
    DateTime? lastSyncAt,
    SyncErrorKind? errorKind,
    bool clearError = false,
  }) => SyncStatus(
    phase: phase ?? this.phase,
    pendingCount: pendingCount ?? this.pendingCount,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    errorKind: clearError ? null : (errorKind ?? this.errorKind),
  );
}

/// Live sync status for the account page / settings.
final syncStatus = ValueNotifier<SyncStatus>(const SyncStatus());

/// Bumped after remote changes were applied locally, so the
/// shell can rebuild tab pages that load in initState.
final syncAppliedRevision = ValueNotifier<int>(0);

enum NetKind { wifi, cellular, none, unknown }

typedef ConnectivityProbe = Future<NetKind> Function();

Future<NetKind> _platformConnectivity() async {
  try {
    final results = await Connectivity().checkConnectivity();
    if (results.contains(ConnectivityResult.wifi) ||
        results.contains(ConnectivityResult.ethernet)) {
      return NetKind.wifi;
    }
    if (results.contains(ConnectivityResult.mobile)) {
      return NetKind.cellular;
    }
    if (results.contains(ConnectivityResult.none)) return NetKind.none;
    return NetKind.unknown;
  } catch (_) {
    return NetKind.unknown;
  }
}

class SyncRunResult {
  const SyncRunResult({
    required this.phase,
    this.pushed = 0,
    this.applied = 0,
    this.pending = 0,
  });

  final SyncPhase phase;
  final int pushed;
  final int applied;
  final int pending;
}

class _Change {
  _Change({
    required this.collection,
    required this.id,
    required this.payload,
    required this.hash,
    required this.updatedAt,
    required this.deleted,
    required this.version,
  });

  final String collection;
  final String id;

  /// Plaintext payload map encrypted before upload.
  final Map<String, Object?> payload;
  final String hash;
  final DateTime updatedAt;
  final bool deleted;
  final int version;
}

class _Shadow {
  _Shadow(this.hash, this.version, this.updatedAt, this.deleted);
  final String hash;
  final int version;
  final DateTime updatedAt;
  final bool deleted;
}

class SyncEngine {
  SyncEngine({
    required this._db,
    required this._auth,
    required this._keys,
    ConnectivityProbe? connectivity,
    DateTime Function()? clock,
    this.onApplied,
    this.enableRealtime = true,
    DeviceService? devices,
  }) : _connectivity = connectivity ?? _platformConnectivity,
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _devicesOverride = devices;

  final LocketDatabase _db;
  final AuthService _auth;
  final SyncKeyService _keys;
  final ConnectivityProbe _connectivity;
  final DateTime Function() _clock;

  /// Called after remote changes landed locally (badges,
  /// settings and reminder schedules refresh in the shell).
  final Future<void> Function()? onApplied;
  final bool enableRealtime;
  final DeviceService? _devicesOverride;
  late final DeviceService _devices =
      _devicesOverride ?? DeviceService(auth: _auth, database: _db);

  static const _batchSize = 100;
  static const _pullPageSize = 500;

  bool _running = false;
  bool _started = false;
  Timer? _periodic;
  Timer? _retry;
  Timer? _debounce;
  int _failures = 0;
  SyncRealtime? _realtime;
  String? _realtimeUserId;

  /// Begin automatic sync: one run now, a queue check every
  /// minute, and a realtime subscription once signed in.
  void start() {
    if (_started) return;
    _started = true;
    _periodic = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(syncNow());
    });
    unawaited(syncNow());
  }

  void stop() {
    _started = false;
    _periodic?.cancel();
    _retry?.cancel();
    _debounce?.cancel();
    _realtime?.stop();
    _realtime = null;
    _realtimeUserId = null;
  }

  /// A remote change arrived (realtime) or connectivity may have
  /// returned: pull soon, debounced.
  void nudge() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(syncNow());
    });
  }

  Future<SyncRunResult> syncNow({bool manual = false}) async {
    if (_running) {
      return SyncRunResult(
        phase: SyncPhase.syncing,
        pending: syncStatus.value.pendingCount,
      );
    }
    if (!manual && !autoSyncSetting.value) {
      return const SyncRunResult(phase: SyncPhase.idle);
    }
    _running = true;
    try {
      return await _run(manual: manual);
    } finally {
      _running = false;
    }
  }

  Future<SyncRunResult> _run({required bool manual}) async {
    // Queue first: offline edits must be recorded even when the
    // network, session or key is unavailable right now.
    final changes = await _scanAndQueue();
    _setStatus(pendingCount: changes.length);

    if (!_auth.isConfigured) {
      return _finish(SyncPhase.notSignedIn, changes.length);
    }
    if (offlineSimulationSetting.value) {
      return _finish(SyncPhase.offline, changes.length);
    }
    final net = await _connectivity();
    if (net == NetKind.none) {
      return _finish(SyncPhase.offline, changes.length);
    }
    if (wifiOnlySetting.value && net == NetKind.cellular) {
      return _finish(SyncPhase.waitingWifi, changes.length);
    }

    final session = await _auth.restoreSession();
    if (session == null) {
      _realtime?.stop();
      _realtime = null;
      _realtimeUserId = null;
      return _finish(SyncPhase.notSignedIn, changes.length);
    }
    await _bindAccount(session.userId);
    final dataKey = await _keys.cachedKey(session.userId);
    // Step 8.5: register this device for the session and check
    // revocation before any sync data moves. Server RLS enforces
    // the same rule; this check lets the app stop cleanly, drop
    // the cached key and sign out with an honest message. A
    // device revoked while offline learns it here on reconnect.
    try {
      await _devices.ensureRegistered(session, dataKey: dataKey);
    } on AuthException catch (e) {
      if (e.failure == AuthFailure.deviceRevoked) {
        return _handleRevoked(session, changes.length);
      }
      return _fail(
        e.failure == AuthFailure.offline
            ? SyncErrorKind.offline
            : SyncErrorKind.server,
        changes.length,
      );
    }
    if (dataKey == null) {
      // Signed in but encryption not set up / not unlocked on
      // this device: the account page guides the owner; nothing
      // may upload without the data key.
      return _finish(SyncPhase.locked, changes.length);
    }

    _setStatus(phase: SyncPhase.syncing, clearError: true);
    try {
      var applied = await _pull(session, dataKey);
      final fresh = await _scanAndQueue();
      final pushed = await _push(session, dataKey, fresh);
      if (pushed > 0) {
        // Catch anything another device pushed while we did.
        applied += await _pull(session, dataKey);
      }
      final pending = (await _scanAndQueue()).length;
      _failures = 0;
      _retry?.cancel();
      await _setMeta(
        'sync.lastSyncAt.${session.userId}',
        _clock().toIso8601String(),
      );
      _setStatus(
        phase: SyncPhase.idle,
        pendingCount: pending,
        lastSyncAt: _clock(),
        clearError: true,
      );
      if (applied > 0) {
        syncAppliedRevision.value++;
        await onApplied?.call();
      }
      _ensureRealtime(session);
      return SyncRunResult(
        phase: SyncPhase.idle,
        pushed: pushed,
        applied: applied,
        pending: pending,
      );
    } on AuthException catch (e) {
      if (e.failure == AuthFailure.deviceRevoked) {
        return _handleRevoked(session, changes.length);
      }
      final kind = e.failure == AuthFailure.offline
          ? SyncErrorKind.offline
          : SyncErrorKind.server;
      return _fail(kind, changes.length);
    } on SyncCryptoException {
      return _fail(SyncErrorKind.corrupted, changes.length);
    } catch (_) {
      return _fail(SyncErrorKind.unknown, changes.length);
    }
  }

  /// This device was revoked from another device (step 8.5):
  /// stop realtime, drop the cached sync key and sign out
  /// locally. Local data stays on the device (per-device PIN
  /// lock untouched, R-019); queued changes stay queued and can
  /// sync after signing in again with the account password.
  Future<SyncRunResult> _handleRevoked(AuthSession session, int pending) async {
    _realtime?.stop();
    _realtime = null;
    _realtimeUserId = null;
    _retry?.cancel();
    await _keys.clearCachedKey(session.userId);
    await _auth.signOut();
    _setStatus(phase: SyncPhase.revoked, pendingCount: pending);
    return SyncRunResult(phase: SyncPhase.revoked, pending: pending);
  }

  SyncRunResult _finish(SyncPhase phase, int pending) {
    _setStatus(phase: phase, pendingCount: pending);
    return SyncRunResult(phase: phase, pending: pending);
  }

  SyncRunResult _fail(SyncErrorKind kind, int pending) {
    _failures++;
    _setStatus(
      phase: kind == SyncErrorKind.offline
          ? SyncPhase.offline
          : SyncPhase.error,
      pendingCount: pending,
      errorKind: kind,
    );
    if (_started) {
      // 15s, 30s, 60s ... capped at 10 minutes.
      final seconds = _failures >= 6 ? 600 : 15 << (_failures - 1);
      _retry?.cancel();
      _retry = Timer(Duration(seconds: seconds), () {
        unawaited(syncNow());
      });
    }
    return SyncRunResult(phase: syncStatus.value.phase, pending: pending);
  }

  void _setStatus({
    SyncPhase? phase,
    int? pendingCount,
    DateTime? lastSyncAt,
    SyncErrorKind? errorKind,
    bool clearError = false,
  }) {
    syncStatus.value = syncStatus.value.copyWith(
      phase: phase,
      pendingCount: pendingCount,
      lastSyncAt: lastSyncAt,
      errorKind: errorKind,
      clearError: clearError,
    );
  }

  void _ensureRealtime(AuthSession session) {
    if (!enableRealtime || !_started) return;
    if (_realtimeUserId == session.userId && _realtime != null) return;
    _realtime?.stop();
    _realtimeUserId = session.userId;
    _realtime = SyncRealtime(
      projectUrl: _auth.projectUrl,
      publishableKey: _auth.publishableKey,
      userId: session.userId,
      accessToken: () async => (await _auth.restoreSession())?.accessToken,
      onRemoteChange: nudge,
    )..start();
  }

  /// The shadow/queue describe one account's server state. A
  /// different account signing in on this device starts clean,
  /// so nothing is silently assumed already synced.
  Future<void> _bindAccount(String userId) async {
    final owner = await _getMeta('sync.ownerUserId');
    if (owner == userId) return;
    await _db.transaction(() async {
      await _db.delete(_db.syncShadow).go();
      await _db.delete(_db.syncOutbox).go();
    });
    if (owner != null) {
      await (_db.delete(
        _db.appMeta,
      )..where((t) => t.key.equals('sync.watermark.$owner'))).go();
    }
    await _setMeta('sync.ownerUserId', userId);
  }

  // ------------------------------------------------------------------
  // Change tracking

  Future<Map<String, List<String>>> _tableColumns() async {
    final columns = <String, List<String>>{};
    for (final table in syncCollections) {
      final info = await _db.customSelect('PRAGMA table_info("$table");').get();
      columns[table] = [for (final c in info) c.read<String>('name')];
    }
    return columns;
  }

  Future<Map<String, _Shadow>> _shadow() async {
    final rows = await _db.select(_db.syncShadow).get();
    return {
      for (final r in rows)
        '${r.collection}/${r.entityId}': _Shadow(
          r.payloadHash,
          r.version,
          r.clientUpdatedAt.toUtc(),
          r.deleted,
        ),
    };
  }

  /// Diff live tables against the shadow, persist the result as
  /// the offline queue, and return the pending changes.
  Future<List<_Change>> _scanAndQueue() async {
    final columns = await _tableColumns();
    final shadow = await _shadow();
    final changes = <_Change>[];
    final seen = <String>{};

    for (final collection in syncCollections) {
      final cols = columns[collection]!;
      final rows = await _db.customSelect('SELECT * FROM "$collection";').get();
      for (final row in rows) {
        final map = <String, Object?>{
          for (final col in cols) col: _encodeCell(row.data[col]),
        };
        final id = map['id'];
        if (id is! String) continue;
        final key = '$collection/$id';
        seen.add(key);
        final hash = _payloadHash(map);
        final known = shadow[key];
        if (known != null && known.hash == hash) continue;
        changes.add(
          _Change(
            collection: collection,
            id: id,
            payload: {'v': 1, 'schema': _db.schemaVersion, 'row': map},
            hash: hash,
            updatedAt: _rowStamp(map),
            deleted: map['deleted_at'] != null,
            version: (known?.version ?? 0) + 1,
          ),
        );
      }
    }
    // Hard deletes: in the shadow, gone locally, not already a
    // synced tombstone.
    for (final entry in shadow.entries) {
      if (seen.contains(entry.key) || entry.value.deleted) continue;
      final slash = entry.key.indexOf('/');
      final collection = entry.key.substring(0, slash);
      final id = entry.key.substring(slash + 1);
      final payload = <String, Object?>{
        'v': 1,
        'schema': _db.schemaVersion,
        'tombstone': true,
        'id': id,
      };
      changes.add(
        _Change(
          collection: collection,
          id: id,
          payload: payload,
          hash: _payloadHash(payload),
          updatedAt: _clock(),
          deleted: true,
          version: entry.value.version + 1,
        ),
      );
    }

    await _persistQueue(changes);
    return changes;
  }

  Future<void> _persistQueue(List<_Change> changes) async {
    final existing = await _db.select(_db.syncOutbox).get();
    final attempts = {
      for (final r in existing) '${r.entityType}/${r.entityId}': r,
    };
    final now = _clock();
    await _db.transaction(() async {
      await _db.delete(_db.syncOutbox).go();
      for (final change in changes) {
        final prior = attempts['${change.collection}/${change.id}'];
        await _db
            .into(_db.syncOutbox)
            .insert(
              SyncOutboxCompanion.insert(
                id: 'outbox:${change.collection}:${change.id}',
                entityType: change.collection,
                entityId: change.id,
                operation: change.deleted ? 'delete' : 'upsert',
                payload: change.hash,
                attempts: Value(prior?.attempts ?? 0),
                lastError: Value(prior?.lastError),
                createdAt: prior?.createdAt ?? now,
                updatedAt: now,
              ),
            );
      }
    });
  }

  /// Server rows are keyed by uuid (D-018) while local ids are
  /// prefixed text (`note:...`, `tx:<fingerprint>`). The server
  /// id is a deterministic name-based uuid of collection+local
  /// id, so every device derives the same row for the same
  /// record with no mapping table; the original local id travels
  /// inside the encrypted payload.
  static String serverId(String collection, String localId) {
    final digest = crypto.sha256
        .convert(utf8.encode('locket.sync-id.v1|$collection|$localId'))
        .bytes;
    final bytes = digest.sublist(0, 16);
    bytes[6] = (bytes[6] & 0x0f) | 0x50; // version 5 style
    bytes[8] = (bytes[8] & 0x3f) | 0x80; // RFC 4122 variant
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-'
        '${hex(10, 16)}';
  }

  // ------------------------------------------------------------------
  // Push

  Future<int> _push(
    AuthSession session,
    SyncDataKey dataKey,
    List<_Change> changes,
  ) async {
    var pushed = 0;
    for (var i = 0; i < changes.length; i += _batchSize) {
      final batch = changes.skip(i).take(_batchSize).toList();
      final body = <Map<String, Object?>>[];
      for (final change in batch) {
        final sid = serverId(change.collection, change.id);
        body.add({
          'user_id': session.userId,
          'collection': change.collection,
          'id': sid,
          'ciphertext': await dataKey.encryptRecord(
            userId: session.userId,
            collection: change.collection,
            id: sid,
            version: change.version,
            plaintext: change.payload,
          ),
          'client_updated_at': change.updatedAt.toUtc().toIso8601String(),
          'deleted_at': change.deleted
              ? change.updatedAt.toUtc().toIso8601String()
              : null,
          'version': change.version,
        });
      }
      final response = await _auth.rest(
        'POST',
        '/rest/v1/sync_records?on_conflict=user_id,collection,id',
        session,
        body: body,
        extraHeaders: const {
          'Prefer': 'resolution=merge-duplicates,return=minimal',
        },
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        await _noteQueueFailure(batch);
        // 401/403 after registration passed means the device was
        // revoked (or the session died) mid-run: RLS refused.
        throw AuthException(
          response.statusCode == 401 || response.statusCode == 403
              ? AuthFailure.deviceRevoked
              : AuthFailure.unknown,
        );
      }
      await _db.transaction(() async {
        for (final change in batch) {
          await _writeShadow(
            change.collection,
            change.id,
            change.hash,
            change.version,
            change.updatedAt,
            change.deleted,
          );
          await (_db.delete(_db.syncOutbox)..where(
                (t) =>
                    t.entityType.equals(change.collection) &
                    t.entityId.equals(change.id),
              ))
              .go();
        }
      });
      pushed += batch.length;
    }
    return pushed;
  }

  Future<void> _noteQueueFailure(List<_Change> batch) async {
    for (final change in batch) {
      await _db.customStatement(
        'UPDATE sync_outbox SET attempts = attempts + 1, '
        'last_error = ? WHERE entity_type = ? AND entity_id = ?;',
        ['push_failed', change.collection, change.id],
      );
    }
  }

  // ------------------------------------------------------------------
  // Pull + apply

  Future<int> _pull(AuthSession session, SyncDataKey dataKey) async {
    final watermarkKey = 'sync.watermark.${session.userId}';
    var watermark = await _getMeta(watermarkKey);
    var applied = 0;
    while (true) {
      // Overlap two seconds behind the watermark: server stamps
      // can tie across a page boundary, and applying is
      // idempotent, so re-seeing a row is harmless while missing
      // one would diverge.
      final since = watermark == null
          ? null
          : DateTime.parse(watermark)
                .subtract(const Duration(seconds: 2))
                .toUtc()
                .toIso8601String();
      final filter = since == null
          ? ''
          : '&server_updated_at=gt.${Uri.encodeComponent(since)}';
      final response = await _auth.rest(
        'GET',
        '/rest/v1/sync_records?select=collection,id,ciphertext,'
            'client_updated_at,deleted_at,version,server_updated_at'
            '&order=server_updated_at.asc&limit=$_pullPageSize$filter',
        session,
      );
      if (response.statusCode != 200) {
        throw AuthException(
          response.statusCode == 401 || response.statusCode == 403
              ? AuthFailure.deviceRevoked
              : AuthFailure.unknown,
        );
      }
      final decoded = jsonDecode(response.body);
      if (decoded is! List || decoded.isEmpty) break;
      for (final raw in decoded) {
        if (raw is! Map) continue;
        if (await _applyRemote(session, dataKey, raw)) applied++;
        final stamp = raw['server_updated_at'];
        if (stamp is String &&
            (watermark == null || stamp.compareTo(watermark) > 0)) {
          watermark = stamp;
        }
      }
      if (decoded.length < _pullPageSize) break;
    }
    if (watermark != null) await _setMeta(watermarkKey, watermark);
    return applied;
  }

  /// Apply one remote record if it wins the conflict rule.
  /// Returns true when local data changed.
  Future<bool> _applyRemote(
    AuthSession session,
    SyncDataKey dataKey,
    Map<dynamic, dynamic> record,
  ) async {
    final collection = record['collection'];
    final id = record['id'];
    final ciphertext = record['ciphertext'];
    final version = record['version'];
    final stampText = record['client_updated_at'];
    if (collection is! String ||
        id is! String ||
        ciphertext is! String ||
        version is! int ||
        stampText is! String ||
        !syncCollections.contains(collection)) {
      return false;
    }
    final remoteStamp = DateTime.tryParse(stampText)?.toUtc();
    if (remoteStamp == null) return false;
    final payload = await dataKey.decryptRecord(
      userId: session.userId,
      collection: collection,
      id: id,
      version: version,
      envelope: ciphertext,
    );
    final remoteDeleted = record['deleted_at'] != null;
    final rowMap = payload['row'];
    // The local id travels inside the encrypted payload (server
    // rows are keyed by derived uuid, see serverId).
    final localId = rowMap is Map ? rowMap['id'] : payload['id'];
    if (localId is! String) return false;
    if (serverId(collection, localId) != id) return false;
    final remoteHash = rowMap is Map
        ? _payloadHash(rowMap.cast<String, Object?>())
        : _payloadHash(payload);

    final shadow = (await _shadow())['$collection/$localId'];
    if (shadow != null &&
        shadow.hash == remoteHash &&
        shadow.version >= version) {
      return false; // Our own echo or already applied.
    }

    final local = await _localRow(collection, localId);
    final localStamp = local != null ? _rowStamp(local) : shadow?.updatedAt;
    final localVersion = shadow?.version ?? 0;
    final localDeleted = local == null
        ? (shadow?.deleted ?? false)
        : local['deleted_at'] != null;
    final localHash = local == null ? null : _payloadHash(local);

    final remoteWins = _remoteWins(
      remoteStamp: remoteStamp,
      remoteVersion: version,
      remoteDeleted: remoteDeleted,
      remoteHash: remoteHash,
      localStamp: localStamp,
      localVersion: localVersion,
      localDeleted: localDeleted,
      localHash: localHash,
    );
    if (!remoteWins) {
      // Local state is newer: remember the remote version so the
      // re-push outranks it in tie-breaks on other devices.
      if (shadow != null && version > shadow.version) {
        await _writeShadow(
          collection,
          localId,
          shadow.hash,
          version,
          shadow.updatedAt,
          shadow.deleted,
        );
      }
      return false;
    }

    await _db.transaction(() async {
      if (payload['tombstone'] == true || rowMap is! Map) {
        await _db.customStatement('DELETE FROM "$collection" WHERE id = ?;', [
          localId,
        ]);
      } else {
        await _upsertRow(collection, rowMap.cast<String, Object?>());
      }
      await _writeShadow(
        collection,
        localId,
        remoteHash,
        version,
        remoteStamp,
        remoteDeleted,
      );
      await (_db.delete(_db.syncOutbox)..where(
            (t) => t.entityType.equals(collection) & t.entityId.equals(localId),
          ))
          .go();
    });
    return true;
  }

  static bool _remoteWins({
    required DateTime remoteStamp,
    required int remoteVersion,
    required bool remoteDeleted,
    required String remoteHash,
    required DateTime? localStamp,
    required int localVersion,
    required bool localDeleted,
    required String? localHash,
  }) {
    if (localStamp == null) return true;
    final byStamp = remoteStamp.compareTo(localStamp);
    if (byStamp != 0) return byStamp > 0;
    if (remoteVersion != localVersion) return remoteVersion > localVersion;
    if (remoteDeleted != localDeleted) return remoteDeleted;
    if (localHash == null) return true;
    return remoteHash.compareTo(localHash) > 0;
  }

  Future<Map<String, Object?>?> _localRow(String collection, String id) async {
    final rows = await _db
        .customSelect(
          'SELECT * FROM "$collection" WHERE id = ?;',
          variables: [Variable<String>(id)],
        )
        .get();
    if (rows.isEmpty) return null;
    return {
      for (final entry in rows.first.data.entries)
        entry.key: _encodeCell(entry.value),
    };
  }

  Future<void> _upsertRow(String collection, Map<String, Object?> row) async {
    final info = await _db
        .customSelect('PRAGMA table_info("$collection");')
        .get();
    final known = {for (final c in info) c.read<String>('name')};
    // Only columns this schema knows: a newer device may send
    // columns this build predates; they are ignored, not fatal.
    final columns = row.keys.where(known.contains).toList();
    if (!columns.contains('id')) return;
    final assignments = columns
        .where((c) => c != 'id')
        .map((c) => '"$c" = excluded."$c"')
        .join(', ');
    final sql =
        'INSERT INTO "$collection" '
        '(${columns.map((c) => '"$c"').join(', ')}) '
        'VALUES (${List.filled(columns.length, '?').join(', ')}) '
        'ON CONFLICT(id) DO UPDATE SET $assignments;';
    await _db.customStatement(sql, [
      for (final col in columns) _decodeCell(row[col]),
    ]);
  }

  Future<void> _writeShadow(
    String collection,
    String id,
    String hash,
    int version,
    DateTime updatedAt,
    bool deleted,
  ) async {
    await _db
        .into(_db.syncShadow)
        .insertOnConflictUpdate(
          SyncShadowCompanion.insert(
            collection: collection,
            entityId: id,
            payloadHash: hash,
            version: Value(version),
            clientUpdatedAt: updatedAt.toUtc(),
            deleted: Value(deleted),
          ),
        );
  }

  // ------------------------------------------------------------------
  // Encoding helpers

  /// JSON-safe cell encoding, same shape as encrypted backups:
  /// blobs tagged, drift DateTime/bool already ints in SQLite.
  static Object? _encodeCell(Object? value) {
    if (value is List<int>) return {'\$blob': base64Encode(value)};
    return value;
  }

  static Object? _decodeCell(Object? value) {
    if (value is Map && value['\$blob'] is String) {
      return base64Decode(value['\$blob'] as String);
    }
    if (value is bool) return value ? 1 : 0;
    return value;
  }

  /// Canonical hash: sorted keys, so sender and receiver agree
  /// regardless of column order.
  static String _payloadHash(Map<String, Object?> map) {
    Object? canonical(Object? value) {
      if (value is Map) {
        final keys = value.keys.map((k) => '$k').toList()..sort();
        return {for (final k in keys) k: canonical(value[k])};
      }
      if (value is List) return [for (final v in value) canonical(v)];
      return value;
    }

    return crypto.sha256
        .convert(utf8.encode(jsonEncode(canonical(map))))
        .toString();
  }

  /// Row edit stamp: drift stores DateTime as unix seconds.
  static DateTime _rowStamp(Map<String, Object?> row) {
    final raw = row['updated_at'];
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
    }
    if (raw is String) {
      return DateTime.tryParse(raw)?.toUtc() ?? DateTime.utc(2020);
    }
    return DateTime.utc(2020);
  }

  Future<String?> _getMeta(String key) async {
    final row = await (_db.select(
      _db.appMeta,
    )..where((t) => t.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _setMeta(String key, String value) async {
    await _db
        .into(_db.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(key: key, value: value, updatedAt: _clock()),
        );
  }
}
