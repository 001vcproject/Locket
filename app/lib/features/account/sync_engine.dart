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

  /// Step 8.6: a different account signed in while this device
  /// holds the previous account's data. Nothing syncs until the
  /// owner chooses merge vs wipe on the account page.
  accountSwitchBlocked,
}

enum SyncErrorKind { offline, server, corrupted, unknown }

class SyncStatus {
  const SyncStatus({
    this.phase = SyncPhase.idle,
    this.pendingCount = 0,
    this.lastSyncAt,
    this.errorKind,
    this.unreadableCount = 0,
  });

  final SyncPhase phase;
  final int pendingCount;
  final DateTime? lastSyncAt;
  final SyncErrorKind? errorKind;

  /// Records skipped as unreadable in the last pull (step 8.6
  /// quarantine): one corrupt record must never wedge all sync.
  final int unreadableCount;

  SyncStatus copyWith({
    SyncPhase? phase,
    int? pendingCount,
    DateTime? lastSyncAt,
    SyncErrorKind? errorKind,
    int? unreadableCount,
    bool clearError = false,
  }) => SyncStatus(
    phase: phase ?? this.phase,
    pendingCount: pendingCount ?? this.pendingCount,
    lastSyncAt: lastSyncAt ?? this.lastSyncAt,
    errorKind: clearError ? null : (errorKind ?? this.errorKind),
    unreadableCount: unreadableCount ?? this.unreadableCount,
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

class _UnsupportedRecord implements Exception {
  const _UnsupportedRecord();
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

  /// One run at a time across every engine instance (shell
  /// periodic/realtime + account-page manual): concurrent runs
  /// race queue/shadow/watermark writes (phase-8 audit).
  static Future<SyncRunResult>? _inFlight;
  int _runUnreadable = 0;
  bool _started = false;
  int _generation = 0;

  /// Every live engine (shell + manual account-page runs), so
  /// app lock can stop all of them, not just the shell's (8.6).
  static final Set<SyncEngine> _live = {};

  static void stopAll() {
    for (final engine in _live.toList()) {
      engine.stop();
    }
  }

  /// Derived local-only columns excluded from sync payloads and
  /// hashes (step 10.2): bank_transactions.chain_seq is ordering
  /// each device recomputes by reconciliation; syncing it made
  /// every reconcile re-push the account history.
  static const _derivedColumns = <String, Set<String>>{
    'bank_transactions': {'chain_seq'},
  };

  static Map<String, Object?> _stripDerived(
    String collection,
    Map<String, Object?> row,
  ) {
    final derived = _derivedColumns[collection];
    if (derived == null) return row;
    return {
      for (final e in row.entries)
        if (!derived.contains(e.key)) e.key: e.value,
    };
  }

  /// Schema shape is fixed for the life of the process; caching
  /// avoids 14 PRAGMA round-trips per scan/apply (step 10.2).
  Map<String, List<String>>? _columnsCache;
  Map<String, Map<String, String>>? _typesCache;
  Map<String, Set<String>>? _notNullCache;
  DateTime? _lastPushAt;
  bool _repairQueued = false;

  Timer? _periodic;
  Timer? _retry;
  Timer? _debounce;
  int _failures = 0;
  SyncRealtime? _realtime;
  String? _realtimeUserId;

  /// Begin automatic sync: one run now, a queue check every
  /// minute, and a realtime subscription once signed in.
  void start() {
    _live.add(this);
    if (_started) return;
    _started = true;
    _periodic = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(syncNow());
    });
    unawaited(syncNow());
  }

  /// R-078 battery: backgrounding pauses the periodic check and
  /// the realtime socket; resume catches up immediately.
  void pause() {
    if (!_started) return;
    _periodic?.cancel();
    _periodic = null;
    _retry?.cancel();
    _realtime?.stop();
    _realtime = null;
    _realtimeUserId = null;
  }

  void resume() {
    if (!_started || _periodic != null) return;
    _periodic = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(syncNow());
    });
    unawaited(syncNow());
  }

  void stop() {
    _live.remove(this);
    _generation++;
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
    // Realtime echoes our own push back to us; a nudge inside
    // the push window is that echo, not a peer change. A real
    // peer change in the same window is caught by the periodic
    // run a minute later (step 10.2).
    final pushedAt = _lastPushAt;
    if (pushedAt != null &&
        _clock().difference(pushedAt) < const Duration(seconds: 2)) {
      return;
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 600), () {
      unawaited(syncNow());
    });
  }

  Future<SyncRunResult> syncNow({bool manual = false}) async {
    _live.add(this);
    if (!manual && !autoSyncSetting.value) {
      return const SyncRunResult(phase: SyncPhase.idle);
    }
    final inFlight = _inFlight;
    if (inFlight != null) {
      // Serialize instead of dropping the wakeup: after the
      // current run, run once more so manual/realtime changes
      // are not lost (phase-8 audit).
      try {
        await inFlight;
      } catch (_) {}
      return syncNow(manual: manual);
    }
    _runUnreadable = 0;
    final future = _run(manual: manual);
    _inFlight = future;
    try {
      return await future;
    } finally {
      if (identical(_inFlight, future)) _inFlight = null;
    }
  }

  Future<SyncRunResult> _run({required bool manual}) async {
    // Queue first: offline edits must be recorded even when the
    // network, session or key is unavailable right now.
    var changes = await _scanAndQueue();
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
    if (await _accountSwitchBlocked(session.userId)) {
      return _finish(SyncPhase.accountSwitchBlocked, changes.length);
    }
    if (await _bindAccount(session.userId)) {
      // Binding wiped shadow+queue (first sign-in / account
      // switch): the pre-bind scan's queue rows are gone, so
      // re-queue before pushing or a failed push loses the
      // offline queue record (step 10.2 scan reduction).
      changes = await _scanAndQueue();
    }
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
    final generation = _generation;
    try {
      _repairQueued = false;
      var applied = await _pull(session, dataKey);
      if (generation != _generation) {
        // App locked mid-run: stop before pushing anything else.
        return _finish(SyncPhase.idle, changes.length);
      }
      // Step 10.2: one full scan per run is enough when the pull
      // applied nothing (the first scan is still current); the
      // old code scanned three times and hashed every row each
      // time, every minute, even when idle.
      final fresh = (applied > 0 || _repairQueued)
          ? await _scanAndQueue()
          : changes;
      final pushed = await _push(session, dataKey, fresh);
      if (pushed > 0) _lastPushAt = _clock();
      if (pushed > 0 && generation == _generation) {
        // Catch anything another device pushed while we did.
        applied += await _pull(session, dataKey);
      }
      final pending = fresh.length - pushed;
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
    int? unreadableCount,
    bool clearError = false,
  }) {
    syncStatus.value = syncStatus.value.copyWith(
      phase: phase,
      pendingCount: pendingCount,
      lastSyncAt: lastSyncAt,
      errorKind: errorKind,
      unreadableCount: unreadableCount,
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
  Future<bool> _bindAccount(String userId) async {
    final owner = await _getMeta('sync.ownerUserId');
    if (owner == userId) return false;
    await _db.transaction(() async {
      await _db.delete(_db.syncShadow).go();
      await _db.delete(_db.syncOutbox).go();
    });
    // Clear both sides: returning to a previously synced account
    // must full-pull, not resume from its stale watermark after
    // the shadow was wiped (phase-8 audit).
    for (final id in [owner, userId]) {
      if (id == null) continue;
      await (_db.delete(_db.appMeta)..where(
            (t) =>
                t.key.equals('sync.watermark.$id') |
                t.key.equals('sync.lastSyncAt.$id'),
          ))
          .go();
    }
    await _setMeta('sync.ownerUserId', userId);
    return true;
  }

  /// Content tables whose presence means this device holds a
  /// previous account's real data (seeded settings/categories
  /// alone never block an account switch).
  static const _contentTables = [
    'sms_senders',
    'bank_accounts',
    'bank_transactions',
    'balance_discrepancies',
    'notes',
    'note_checklist_items',
    'reminders',
    'obligations',
    'obligation_payments',
    'vault_items',
    'category_learnings',
    'link_rejections',
  ];

  Future<bool> _accountSwitchBlocked(String userId) async {
    final owner = await _getMeta('sync.ownerUserId');
    if (owner == null || owner == userId) return false;
    for (final table in _contentTables) {
      final rows = await _db
          .customSelect('SELECT 1 FROM "$table" LIMIT 1;')
          .get();
      if (rows.isNotEmpty) return true;
    }
    // Seeded categories/settings carry a fixed 2020 stamp; any
    // newer row is the previous account's own data.
    final seedStamp = DateTime.utc(2021).millisecondsSinceEpoch ~/ 1000;
    for (final table in ['tx_categories', 'app_settings']) {
      final rows = await _db
          .customSelect(
            'SELECT 1 FROM "$table" WHERE updated_at > ? LIMIT 1;',
            variables: [Variable<int>(seedStamp)],
          )
          .get();
      if (rows.isNotEmpty) return true;
    }
    return false;
  }

  /// Owner decision for a blocked account switch (step 8.6):
  /// [merge] uploads this device's existing data into the new
  /// account; otherwise the local syncable data is wiped first
  /// so the new account starts from its own server state. Other
  /// accounts' cached data keys are dropped either way.
  Future<void> resolveAccountSwitch({required bool merge}) async {
    final session = await _auth.restoreSession();
    if (session == null) return;
    if (!merge) {
      await _db.transaction(() async {
        for (final table in syncCollections) {
          await _db.customStatement('DELETE FROM "$table";');
        }
        // Pending parsed SMS belongs to the previous account too:
        // approving it later would sync it into the new account.
        await _db.customStatement('DELETE FROM sms_inbox_items;');
      });
    }
    await _keys.clearOtherCachedKeys(keepUserId: session.userId);
    await _bindAccount(session.userId);
    await syncNow(manual: true);
  }

  // ------------------------------------------------------------------
  // Change tracking

  Future<Map<String, List<String>>> _tableColumns() async {
    final cached = _columnsCache;
    if (cached != null) return cached;
    final columns = <String, List<String>>{};
    final types = <String, Map<String, String>>{};
    final notNull = <String, Set<String>>{};
    for (final table in syncCollections) {
      final info = await _db.customSelect('PRAGMA table_info("$table");').get();
      columns[table] = [for (final c in info) c.read<String>('name')];
      types[table] = {
        for (final c in info) c.read<String>('name'): c.read<String>('type'),
      };
      notNull[table] = {
        for (final c in info)
          if (c.read<int>('notnull') == 1) c.read<String>('name'),
      };
    }
    _typesCache = types;
    _notNullCache = notNull;
    return _columnsCache = columns;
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
        final map = _stripDerived(collection, <String, Object?>{
          for (final col in cols) col: _encodeCell(row.data[col]),
        });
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
    final queued = {
      for (final r in await _db.select(_db.syncOutbox).get())
        '${r.entityType}/${r.entityId}': r,
    };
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
          // First-detected deletion time, not reconnect time: a
          // delete made offline must not outrank a genuinely
          // later edit from another device (phase-8 audit).
          updatedAt: queued[entry.key]?.createdAt.toUtc() ?? _clock(),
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
    // Step 10.2: unchanged queue = no delete/reinsert write
    // transaction (an fsync every minute while idle before).
    if (existing.length == changes.length) {
      final byKey = {
        for (final r in existing) '${r.entityType}/${r.entityId}': r.payload,
      };
      var same = true;
      for (final change in changes) {
        if (byKey['${change.collection}/${change.id}'] != change.hash) {
          same = false;
          break;
        }
      }
      if (same) return;
    }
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
  /// Step 8.6: the owner id is part of the derivation, so the
  /// same local record in two accounts does not produce the same
  /// server row id (no cross-account correlation for the server).
  /// Safe to change at the gate: no real rows exist yet.
  static String serverId(String userId, String collection, String localId) {
    final digest = crypto.sha256
        .convert(utf8.encode('locket.sync-id.v2|$userId|$collection|$localId'))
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
      final sent = <_Change>[];
      // Step 8.6: clamp outgoing stamps/version to what the
      // server accepts, so a fast device clock or a restored
      // future-dated row cannot wedge the whole batch; skip a
      // single oversize record instead of failing every push.
      final stampCap = _clock().add(const Duration(hours: 1));
      for (final change in batch) {
        final sid = serverId(session.userId, change.collection, change.id);
        final version = change.version > 1000000000
            ? 1000000000
            : change.version;
        final stamp = change.updatedAt.isAfter(stampCap)
            ? stampCap
            : change.updatedAt;
        final ciphertext = await dataKey.encryptRecord(
          userId: session.userId,
          collection: change.collection,
          id: sid,
          version: version,
          plaintext: change.payload,
        );
        if (ciphertext.length > 4194304) {
          _setStatus(unreadableCount: syncStatus.value.unreadableCount + 1);
          continue;
        }
        sent.add(change);
        body.add({
          'user_id': session.userId,
          'collection': change.collection,
          'id': sid,
          'ciphertext': ciphertext,
          'client_updated_at': stamp.toUtc().toIso8601String(),
          'deleted_at': change.deleted ? stamp.toUtc().toIso8601String() : null,
          'version': version,
        });
      }
      if (body.isEmpty) continue;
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
        await _noteQueueFailure(sent);
        // 401/403 after registration passed means the device was
        // revoked (or the session died) mid-run: RLS refused.
        throw AuthException(
          response.statusCode == 401 || response.statusCode == 403
              ? AuthFailure.deviceRevoked
              : AuthFailure.unknown,
        );
      }
      await _db.transaction(() async {
        for (final change in sent) {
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
      pushed += sent.length;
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
    var unreadable = 0;
    // Step 8.6: offset paging over a fixed lower bound. The old
    // watermark-only paging refetched the same first page forever
    // when 500+ rows shared the 2-second overlap window (typical
    // on first sync). New rows land at the end (server stamp =
    // now), so offsets stay stable for the rows already seen;
    // anything updated mid-pull is caught by the next pull via
    // the overlap.
    var parsedWatermark = watermark == null
        ? null
        : DateTime.tryParse(watermark)?.toUtc();
    if (parsedWatermark != null &&
        parsedWatermark.isAfter(_clock().add(const Duration(days: 1)))) {
      // Malformed/future watermark must not wedge pull forever.
      parsedWatermark = null;
      watermark = null;
    }
    final since = parsedWatermark
        ?.subtract(const Duration(seconds: 2))
        .toUtc()
        .toIso8601String();
    final filter = since == null
        ? ''
        : '&server_updated_at=gt.${Uri.encodeComponent(since)}';
    var offset = 0;
    while (true) {
      final response = await _auth.rest(
        'GET',
        '/rest/v1/sync_records?select=collection,id,ciphertext,'
            'client_updated_at,deleted_at,version,server_updated_at'
            '&order=server_updated_at.asc,id.asc'
            '&limit=$_pullPageSize&offset=$offset$filter',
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
        if (raw is! Map) {
          unreadable++;
          continue;
        }
        // Step 8.6 quarantine: one corrupt/tampered/future-format
        // record is skipped and counted; it must never wedge
        // every later pull and push behind it.
        try {
          if (await _applyRemote(session, dataKey, raw)) applied++;
        } on _UnsupportedRecord {
          unreadable++;
          // Do not advance the watermark past this record.
          if (watermark != null) await _setMeta(watermarkKey, watermark);
          _runUnreadable += unreadable;
          _setStatus(unreadableCount: _runUnreadable);
          return applied;
        } catch (_) {
          unreadable++;
        }
        final stamp = raw['server_updated_at'];
        if (stamp is String &&
            (watermark == null || stamp.compareTo(watermark) > 0)) {
          watermark = stamp;
        }
      }
      offset += decoded.length;
      if (decoded.length < _pullPageSize) break;
    }
    if (watermark != null) await _setMeta(watermarkKey, watermark);
    _runUnreadable += unreadable;
    _setStatus(unreadableCount: _runUnreadable);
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
    if (version < 1 || version > 1000000000) return false;
    final payload = await dataKey.decryptRecord(
      userId: session.userId,
      collection: collection,
      id: id,
      version: version,
      envelope: ciphertext,
    );
    final payloadSchema = payload['schema'];
    if (payloadSchema is int && payloadSchema > _db.schemaVersion) {
      // Written by a newer app: quarantine without advancing the
      // watermark past it, so an upgrade re-pulls it instead of
      // the record being forgotten (phase-8 audit).
      throw const _UnsupportedRecord();
    }
    final rowMap = payload['row'];
    // Step 8.6: edit stamp and deletion come from inside the
    // encrypted payload, never from the plaintext columns a
    // server operator could flip. The column stamp is only a
    // fallback for tombstones. Stamps are clamped to a plausible
    // window so a future-dated record cannot poison
    // last-writer-wins forever.
    var remoteStamp = rowMap is Map
        ? _rowStamp(rowMap.cast<String, Object?>())
        : DateTime.tryParse(stampText)?.toUtc();
    if (remoteStamp == null) return false;
    final serverStamp = DateTime.tryParse('${record['server_updated_at']}')
        ?.toUtc();
    final cap = (serverStamp ?? _clock()).add(const Duration(days: 1));
    if (remoteStamp.isAfter(cap)) remoteStamp = cap;
    if (remoteStamp.isBefore(DateTime.utc(2020))) {
      remoteStamp = DateTime.utc(2020);
    }
    final stamp = remoteStamp;
    final remoteDeleted =
        payload['tombstone'] == true ||
        (rowMap is Map && rowMap['deleted_at'] != null);
    // The local id travels inside the encrypted payload (server
    // rows are keyed by derived uuid, see serverId).
    final localId = rowMap is Map ? rowMap['id'] : payload['id'];
    if (localId is! String || localId.isEmpty || localId.length > 512) {
      return false;
    }
    if (serverId(session.userId, collection, localId) != id) return false;
    final remoteHash = rowMap is Map
        ? _payloadHash(
            _stripDerived(collection, rowMap.cast<String, Object?>()),
          )
        : _payloadHash(payload);

    // Point query by composite PK; loading the whole shadow
    // table per pulled record made first sync O(n^2) (10.2).
    final shadowRow =
        await (_db.select(_db.syncShadow)..where(
              (t) =>
                  t.collection.equals(collection) & t.entityId.equals(localId),
            ))
            .getSingleOrNull();
    final shadow = shadowRow == null
        ? null
        : _Shadow(
            shadowRow.payloadHash,
            shadowRow.version,
            shadowRow.clientUpdatedAt.toUtc(),
            shadowRow.deleted,
          );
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
      remoteStamp: stamp,
      remoteVersion: version,
      remoteDeleted: remoteDeleted,
      remoteHash: remoteHash,
      localStamp: localStamp,
      localVersion: localVersion,
      localDeleted: localDeleted,
      localHash: localHash,
    );
    if (!remoteWins) {
      // Local state wins but the server holds a different
      // (older/rolled-back/overwritten) record: invalidate the
      // shadow hash so the next scan re-pushes local state at a
      // higher version. Without this the divergence is permanent
      // -- e.g. two devices push concurrently and the older push
      // lands last (phase-8 audit).
      if (shadow != null && shadow.hash != remoteHash) {
        _repairQueued = true;
        await _writeShadow(
          collection,
          localId,
          '',
          version > shadow.version ? version : shadow.version,
          shadow.updatedAt,
          // A winning local tombstone must re-push as a tombstone
          // change, which the scan only emits for non-deleted
          // shadows.
          local == null ? false : shadow.deleted,
        );
      }
      return false;
    }

    var appliedNow = false;
    await _db.transaction(() async {
      // Re-check inside the transaction: a local edit made while
      // pulling must not be overwritten by the older remote row.
      final current = await _localRow(collection, localId);
      final currentHash = current == null ? null : _payloadHash(current);
      if (currentHash != localHash) return;
      appliedNow = true;
      if (payload['tombstone'] == true || rowMap is! Map) {
        await _db.customStatement('DELETE FROM "$collection" WHERE id = ?;', [
          localId,
        ]);
      } else {
        // Store the clamped stamp, not a future-dated one, or
        // this device would keep losing to it locally (8.6).
        final row = rowMap.cast<String, Object?>();
        final capSeconds = stamp.millisecondsSinceEpoch ~/ 1000;
        for (final col in ['updated_at', 'deleted_at']) {
          final v = row[col];
          if (v is int && v > capSeconds) row[col] = capSeconds;
        }
        await _upsertRow(collection, row);
      }
      // Shadow hash of what was actually stored (known columns,
      // clamped stamps): unknown columns from a newer device
      // must not make this device re-push a downgraded row.
      final stored = await _localRow(collection, localId);
      await _writeShadow(
        collection,
        localId,
        stored == null ? remoteHash : _payloadHash(stored),
        version,
        stamp,
        remoteDeleted,
      );
      await (_db.delete(_db.syncOutbox)..where(
            (t) => t.entityType.equals(collection) & t.entityId.equals(localId),
          ))
          .go();
    });
    return appliedNow;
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
    return _stripDerived(collection, {
      for (final entry in rows.first.data.entries)
        entry.key: _encodeCell(entry.value),
    });
  }

  Future<void> _upsertRow(String collection, Map<String, Object?> row) async {
    await _tableColumns();
    final types = _typesCache![collection]!;
    final notNull = _notNullCache![collection]!;
    row = _stripDerived(collection, row);
    // Only columns this schema knows: a newer device may send
    // columns this build predates; they are ignored, not fatal.
    final columns = row.keys.where(types.containsKey).toList();
    if (!columns.contains('id') || columns.length < 2) {
      throw const FormatException('remote row shape');
    }
    // Step 8.6 payload validation: a validly encrypted but
    // malformed row (wrong types, nested maps, NULL in a NOT
    // NULL column) must be quarantined by the caller, never
    // written into SQLite where typed reads would crash later.
    for (final col in columns) {
      final value = row[col];
      if (value == null) {
        if (notNull.contains(col)) {
          throw const FormatException('remote row null');
        }
        continue;
      }
      final type = (types[col] ?? '').toUpperCase();
      final ok = switch (type) {
        'INTEGER' || 'INT' || 'BIGINT' => value is int || value is bool,
        'REAL' || 'DOUBLE' || 'FLOAT' => value is num,
        'BLOB' => value is Map && value['\$blob'] is String,
        _ => value is String || value is int,
      };
      if (!ok) throw const FormatException('remote row type');
      if (value is String && value.length > 1000000) {
        throw const FormatException('remote row size');
      }
    }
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
