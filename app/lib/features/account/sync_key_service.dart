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

  /// Drop every cached data key except [keepUserId]'s (step 8.6:
  /// keys of previously signed-in accounts must not linger on a
  /// shared device, and a backup restore must not re-plant one).
  Future<void> clearOtherCachedKeys({String? keepUserId}) async {
    final db = _database;
    if (db == null) return;
    final rows = await db
        .customSelect(
          "SELECT key FROM app_meta WHERE key LIKE 'sync.dataKey.%';",
        )
        .get();
    for (final row in rows) {
      final key = row.read<String>('key');
      if (keepUserId != null && key == _cacheKey(keepUserId)) {
        continue;
      }
      await (db.delete(db.appMeta)..where((t) => t.key.equals(key))).go();
    }
  }

  /// Key wraps are behind the active-device RLS policy (8.5), so
  /// register this device before asking. Revocation propagates;
  /// other failures are left for the wrap fetch to surface.
  Future<void> _ensureDevice(AuthSession session) async {
    // Step 8.6: never swallow registration failures here. If the
    // device row is missing, RLS makes key_wraps read as empty,
    // which setup would misread as "no key yet" and overwrite the
    // real wraps with a fresh key, orphaning every record.
    await _devices.ensureRegistered(
      session,
      dataKey: await cachedKey(session.userId),
    );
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
    // Step 8.6: a malformed wraps response is an error, never
    // "no wraps": treating corruption as needsSetup would let
    // setup mint a new data key over the real one.
    final Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    if (decoded is! List) {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    final wraps = <String, KeyWrapRecord>{};
    for (final row in decoded) {
      final record = KeyWrapRecord.fromRow(row);
      if (record == null || wraps.containsKey(record.kind)) {
        throw const SyncCryptoException(SyncCryptoFailure.corrupted);
      }
      wraps[record.kind] = record;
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

  /// Insert-only upload of both wraps in one request (step 8.6):
  /// atomic, so a crash or a racing second device can never leave
  /// a password wrap from one key and a recovery wrap from
  /// another. Returns false when wraps already exist (409).
  Future<bool> _insertWraps(
    AuthSession session,
    List<KeyWrapRecord> records,
  ) async {
    final response = await _auth.rest(
      'POST',
      '/rest/v1/key_wraps',
      session,
      body: [for (final r in records) r.toRow(session.userId)],
      extraHeaders: const {'Prefer': 'return=minimal'},
    );
    if (response.statusCode == 409) return false;
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const AuthException(AuthFailure.unknown);
    }
    return true;
  }

  /// True when the account already has synced records. Setup must
  /// refuse to mint a fresh key over existing ciphertext whose
  /// wraps are missing -- that data would be orphaned silently.
  Future<bool> _hasSyncRecords(AuthSession session) async {
    final response = await _auth.rest(
      'GET',
      '/rest/v1/sync_records?select=id&limit=1',
      session,
    );
    if (response.statusCode != 200) {
      throw const AuthException(AuthFailure.unknown);
    }
    final decoded = jsonDecode(response.body);
    return decoded is List && decoded.isNotEmpty;
  }

  /// Mint a fresh recovery wrap for an existing data key and
  /// return the recovery key text to show exactly once. Used
  /// when the password wrap exists but the recovery wrap is
  /// missing (interrupted legacy setup).
  Future<String?> _repairRecoveryWrap(
    AuthSession session,
    SyncDataKey dataKey,
  ) async {
    final recoveryKey = RecoveryKey.generate(_random);
    // Insert-only: if another device repaired first, its key is
    // the live one and this one must never be shown as valid
    // (phase-8 audit). Empty text = nothing to show.
    final inserted = await _insertWraps(session, [
      await wrapDataKeyWithRecoveryKey(
        userId: session.userId,
        dataKey: dataKey,
        recoveryKey: recoveryKey,
        random: _random,
      ),
    ]);
    return inserted ? recoveryKey.formatted() : null;
  }

  Future<void> _verifyAccountPassword(
    AuthSession session,
    String password,
  ) async {
    if (!await _auth.verifyPassword(session.email, password)) {
      throw const AuthException(AuthFailure.invalidCredentials);
    }
  }

  /// Re-wrap under production KDF parameters when the stored
  /// password wrap was minted weaker (step 8.6 downgrade guard).
  Future<void> _upgradeWrapIfWeak(
    AuthSession session,
    KeyWrapRecord record,
    SyncDataKey dataKey,
    String password,
  ) async {
    final params = record.passwordKdfParams;
    if (params == null) return;
    final weak =
        params.memoryKiB < _kdfParams.memoryKiB ||
        params.iterations < _kdfParams.iterations;
    if (!weak) return;
    await _uploadWrap(
      session,
      await wrapDataKeyWithPassword(
        userId: session.userId,
        dataKey: dataKey,
        password: password,
        kdfParams: _kdfParams,
        random: _random,
      ),
    );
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
  /// [password] must be the real account password: step 8.6
  /// verifies it against the server before wrapping, so a typo
  /// can never mint a wrap the account password cannot open.
  Future<SyncKeySetupResult> setupOrUnlock(
    AuthSession session,
    String password,
  ) async {
    await _verifyAccountPassword(session, password);
    final wraps = await _fetchWraps(session);
    final existing = wraps['password'];
    if (existing != null) {
      final key = await unwrapDataKeyWithPassword(
        userId: session.userId,
        record: existing,
        password: password,
      );
      await _upgradeWrapIfWeak(session, existing, key, password);
      // Interrupted legacy setup may have left no recovery wrap:
      // repair it now and show the new recovery key once, instead
      // of silently having no recovery path forever.
      final recoveryText = wraps.containsKey('recovery')
          ? null
          : await _repairRecoveryWrap(session, key);
      await _storeCachedKey(session.userId, key);
      return SyncKeySetupResult(dataKey: key, recoveryKeyText: recoveryText);
    }
    if (wraps.isNotEmpty || await _hasSyncRecords(session)) {
      // Ciphertext or a lone recovery wrap exists but no password
      // wrap: minting a fresh key would orphan that data. The
      // recovery-key flow is the way back.
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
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
    final inserted = await _insertWraps(session, [passwordWrap, recoveryWrap]);
    if (!inserted) {
      // A second device won first setup: adopt its key (the same
      // verified account password unwraps it) instead of caching
      // an orphan. Its recovery key was shown on that device; if
      // its recovery wrap is somehow missing, repair + show here.
      final after = await _fetchWraps(session);
      final winner = after['password'];
      if (winner == null) {
        throw const SyncCryptoException(SyncCryptoFailure.corrupted);
      }
      final key = await unwrapDataKeyWithPassword(
        userId: session.userId,
        record: winner,
        password: password,
      );
      final recoveryText = after.containsKey('recovery')
          ? null
          : await _repairRecoveryWrap(session, key);
      await _storeCachedKey(session.userId, key);
      return SyncKeySetupResult(dataKey: key, recoveryKeyText: recoveryText);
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
    final SyncDataKey key;
    try {
      key = await unwrapDataKeyWithPassword(
        userId: session.userId,
        record: record,
        password: password,
      );
    } on SyncCryptoException catch (e) {
      // Stale wrap (password changed but the re-wrap never
      // landed): if this password really is the account password
      // and this device still holds the cached key, repair the
      // wrap from the cache instead of dead-ending the owner.
      final cached = await cachedKey(session.userId);
      if (e.failure != SyncCryptoFailure.wrongSecret || cached == null) {
        rethrow;
      }
      await _verifyAccountPassword(session, password);
      await _uploadWrap(
        session,
        await wrapDataKeyWithPassword(
          userId: session.userId,
          dataKey: cached,
          password: password,
          kdfParams: _kdfParams,
          random: _random,
        ),
      );
      return cached;
    }
    await _upgradeWrapIfWeak(session, record, key, password);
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
    // Step 8.6: never replace the password wrap under an
    // unverified password -- a typo would silently lock every
    // other device out of the data key.
    await _verifyAccountPassword(session, accountPassword);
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
  /// wrap upload fails after the password changed, the wrap is
  /// stale: unlockWithPassword repairs it from the locally
  /// cached key once the new password proves itself, and the
  /// recovery key always works.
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
    late final SyncDataKey key;
    try {
      key = await unwrapDataKeyWithPassword(
        userId: session.userId,
        record: record,
        password: currentPassword,
      );
    } on SyncCryptoException catch (e) {
      final cached = await cachedKey(session.userId);
      if (e.failure != SyncCryptoFailure.wrongSecret || cached == null) {
        rethrow;
      }
      await _verifyAccountPassword(session, currentPassword);
      key = cached;
    }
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
