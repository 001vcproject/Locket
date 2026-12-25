import 'dart:convert';
import 'dart:math';

import '../../core/app_lock.dart' show PinKdfParams;
import '../../core/db/database.dart';
import 'auth_service.dart';
import 'device_service.dart';
import 'sync_crypto.dart';

/// Sync data-key lifecycle (step 8.3, R-040, D-020).
///
/// Setup (first sign-in): a random data key is generated, wrapped
/// by the account password and by a one-time recovery key, and
/// both wraps are uploaded to `key_wraps`. The recovery key is
/// returned exactly once for the setup screen and never stored.
/// Second device: sign-in downloads the password wrap and the
/// account password unwraps it — no extra daily prompt afterwards,
/// because the unwrapped key is cached in `app_meta` inside the
/// PIN-protected local database (never synced: app_meta has no
/// sync collection, D-018). Forgotten account password: after the
/// email reset and sign-in, the password wrap no longer opens, so
/// the recovery key unwraps the data key and a fresh password wrap
/// is uploaded. Changing the password re-wraps under the new one.
enum SyncKeyStatus {
  /// Data key cached locally; sync (8.4) can encrypt/decrypt.
  ready,

  /// No wraps on the server yet: first sign-in setup is needed.
  needsSetup,

  /// Wraps exist but no local key (new device, or password was
  /// reset): account password or recovery key must unlock it.
  locked,

  /// Could not ask the server (offline); local state unchanged.
  unknownOffline,
}

class SyncKeySetupResult {
  const SyncKeySetupResult({required this.dataKey, this.recoveryKeyText});

  final SyncDataKey dataKey;

  /// Non-null only when this call created the key: show once,
  /// never store. Null when an existing key was unlocked instead.
  final String? recoveryKeyText;
}

class SyncKeyService {
  SyncKeyService({
    required this._auth,
    this._database,
    this._kdfParams = syncPasswordKdfProduction,
    Random? random,
    DeviceService? devices,
  }) : _random = random ?? Random.secure(),
       _devicesOverride = devices;

  final AuthService _auth;

  /// Encrypted local DB holding the cached data key. Null in
  /// sample/test surfaces without a database: setup/unlock still
  /// work, the key just is not cached across restarts.
  final LocketDatabase? _database;
  final PinKdfParams _kdfParams;
  final Random _random;
  final DeviceService? _devicesOverride;
  late final DeviceService _devices =
      _devicesOverride ?? DeviceService(auth: _auth, database: _database);

  static String _cacheKey(String userId) => 'sync.dataKey.v1.$userId';

  Future<SyncDataKey?> cachedKey(String userId) async {
    final db = _database;
    if (db == null) return null;
    final row = await (db.select(
      db.appMeta,
    )..where((t) => t.key.equals(_cacheKey(userId)))).getSingleOrNull();
    if (row == null) return null;
    try {
      final bytes = base64Decode(row.value);
      return bytes.length == 32 ? SyncDataKey(bytes) : null;
    } on FormatException {
      return null;
    }
  }

  Future<void> _storeCachedKey(String userId, SyncDataKey key) async {
    final db = _database;
    if (db == null) return;
    await db
        .into(db.appMeta)
        .insertOnConflictUpdate(
          AppMetaCompanion.insert(
            key: _cacheKey(userId),
            value: base64Encode(key.bytes),
            updatedAt: DateTime.now().toUtc(),
          ),
        );
  }

  /// Drop the locally cached key (sign-out). Server wraps stay, so
  /// signing in again with the account password restores it.
  Future<void> clearCachedKey(String userId) async {
    final db = _database;
    if (db == null) return;
    await (db.delete(
      db.appMeta,
    )..where((t) => t.key.equals(_cacheKey(userId)))).go();
  }

  /// Key wraps are behind the active-device RLS policy (8.5), so
  /// register this device before asking. Revocation propagates;
  /// other failures are left for the wrap fetch to surface.
  Future<void> _ensureDevice(AuthSession session) async {
    try {
      await _devices.ensureRegistered(
        session,
        dataKey: await cachedKey(session.userId),
      );
    } on AuthException catch (e) {
      if (e.failure == AuthFailure.deviceRevoked) rethrow;
    }
  }

  Future<Map<String, KeyWrapRecord>> _fetchWraps(AuthSession session) async {
    await _ensureDevice(session);
    final response = await _auth.rest(
      'GET',
      '/rest/v1/key_wraps?select=kind,salt,kdf_params,wrapped_key',
      session,
    );
    if (response.statusCode != 200) {
      throw const AuthException(AuthFailure.unknown);
    }
    final decoded = jsonDecode(response.body);
    final wraps = <String, KeyWrapRecord>{};
    if (decoded is List) {
      for (final row in decoded) {
        final record = KeyWrapRecord.fromRow(row);
        if (record != null) wraps[record.kind] = record;
      }
    }
    return wraps;
  }

  Future<void> _uploadWrap(AuthSession session, KeyWrapRecord record) async {
    final response = await _auth.rest(
      'POST',
      '/rest/v1/key_wraps?on_conflict=user_id,kind',
      session,
      body: record.toRow(session.userId),
      extraHeaders: const {
        'Prefer': 'resolution=merge-duplicates,return=minimal',
      },
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const AuthException(AuthFailure.unknown);
    }
  }

  Future<SyncKeyStatus> status(AuthSession session) async {
    if (await cachedKey(session.userId) != null) return SyncKeyStatus.ready;
    try {
      final wraps = await _fetchWraps(session);
      return wraps.isEmpty ? SyncKeyStatus.needsSetup : SyncKeyStatus.locked;
    } on AuthException catch (e) {
      if (e.failure == AuthFailure.offline ||
          e.failure == AuthFailure.notConfigured) {
        return SyncKeyStatus.unknownOffline;
      }
      rethrow;
    }
  }

  /// First-sign-in setup, or unlock when wraps already exist.
  /// [password] is the account password the user just signed in
  /// with; it is used to wrap/unwrap and then dropped.
  Future<SyncKeySetupResult> setupOrUnlock(
    AuthSession session,
    String password,
  ) async {
    final wraps = await _fetchWraps(session);
    final existing = wraps['password'];
    if (existing != null) {
      final key = await unwrapDataKeyWithPassword(
        userId: session.userId,
        record: existing,
        password: password,
      );
      await _storeCachedKey(session.userId, key);
      return SyncKeySetupResult(dataKey: key);
    }
    final dataKey = SyncDataKey.generate(_random);
    final recoveryKey = RecoveryKey.generate(_random);
    final passwordWrap = await wrapDataKeyWithPassword(
      userId: session.userId,
      dataKey: dataKey,
      password: password,
      kdfParams: _kdfParams,
      random: _random,
    );
    final recoveryWrap = await wrapDataKeyWithRecoveryKey(
      userId: session.userId,
      dataKey: dataKey,
      recoveryKey: recoveryKey,
      random: _random,
    );
    await _uploadWrap(session, passwordWrap);
    await _uploadWrap(session, recoveryWrap);
    // Two devices racing first setup: last upsert wins on the
    // server. If our password wrap was overwritten, adopt the
    // winning key (same account password unwraps it) instead of
    // caching an orphan key whose records nobody could read.
    final after = await _fetchWraps(session);
    final winner = after['password'];
    if (winner != null && winner.wrappedKey != passwordWrap.wrappedKey) {
      final key = await unwrapDataKeyWithPassword(
        userId: session.userId,
        record: winner,
        password: password,
      );
      await _storeCachedKey(session.userId, key);
      return SyncKeySetupResult(dataKey: key);
    }
    await _storeCachedKey(session.userId, dataKey);
    return SyncKeySetupResult(
      dataKey: dataKey,
      recoveryKeyText: await recoveryKey.formatted(),
    );
  }

  /// Unlock on a new device with the account password.
  Future<SyncDataKey> unlockWithPassword(
    AuthSession session,
    String password,
  ) async {
    final wraps = await _fetchWraps(session);
    final record = wraps['password'];
    if (record == null) {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    final key = await unwrapDataKeyWithPassword(
      userId: session.userId,
      record: record,
      password: password,
    );
    await _storeCachedKey(session.userId, key);
    return key;
  }

  /// Forgotten-password path: the recovery key unwraps the data
  /// key, then a fresh password wrap for the (new) account
  /// password replaces the stale one.
  Future<SyncDataKey> unlockWithRecoveryKey(
    AuthSession session,
    String recoveryKeyText,
    String accountPassword,
  ) async {
    final recoveryKey = await RecoveryKey.parse(recoveryKeyText);
    final wraps = await _fetchWraps(session);
    final record = wraps['recovery'];
    if (record == null) {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    final key = await unwrapDataKeyWithRecoveryKey(
      userId: session.userId,
      record: record,
      recoveryKey: recoveryKey,
    );
    await _uploadWrap(
      session,
      await wrapDataKeyWithPassword(
        userId: session.userId,
        dataKey: key,
        password: accountPassword,
        kdfParams: _kdfParams,
        random: _random,
      ),
    );
    await _storeCachedKey(session.userId, key);
    return key;
  }

  /// Change the account password and re-wrap the data key under
  /// it. The current password must first unwrap the stored wrap,
  /// so a hijacked session alone cannot rotate the wrap. If the
  /// wrap upload fails after the password changed, the locally
  /// cached key keeps this device working and retrying the change
  /// (or the recovery key) repairs the server wrap.
  Future<void> changePassword(
    AuthSession session,
    String currentPassword,
    String newPassword,
  ) async {
    final wraps = await _fetchWraps(session);
    final record = wraps['password'];
    if (record == null) {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    final key = await unwrapDataKeyWithPassword(
      userId: session.userId,
      record: record,
      password: currentPassword,
    );
    await _auth.updatePassword(session, newPassword);
    await _uploadWrap(
      session,
      await wrapDataKeyWithPassword(
        userId: session.userId,
        dataKey: key,
        password: newPassword,
        kdfParams: _kdfParams,
        random: _random,
      ),
    );
    await _storeCachedKey(session.userId, key);
  }
}
