import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../core/app_lock.dart';
import '../../core/db/database.dart';
import 'auth_service.dart';
import 'sync_crypto.dart';

/// Multi-device management (step 8.5, R-019, R-020; D-022).
///
/// Every sign-in registers one `devices` row bound to the GoTrue
/// session id inside the access token. Server row-level security
/// requires an active device row for the caller's session before
/// `sync_records` / `key_wraps` can be read or written (and before
/// realtime events are delivered), so revoking a device here stops
/// its sync on the server, not just in this app. A revoked row can
/// never be un-revoked, edited or deleted by a client, and the
/// same session cannot register twice; signing in again with the
/// account password (new session, new row) is the way back in.
///
/// The human label is encrypted with the sync data key like any
/// other user content; the server sees only the coarse platform.
/// The per-device PIN/fingerprint lock stays local (R-019) and is
/// untouched by revocation: local data remains on the device, it
/// just stops syncing and the cached sync key is dropped.
class DeviceInfo {
  const DeviceInfo({
    required this.id,
    required this.platform,
    required this.createdAt,
    required this.lastSeenAt,
    this.sessionId,
    this.label,
    this.revokedAt,
    this.isCurrent = false,
  });

  final String id;

  /// 'android' | 'windows' | 'other' (server allow-list).
  final String platform;
  final DateTime createdAt;
  final DateTime lastSeenAt;
  final String? sessionId;

  /// Decrypted label, or null when no data key is available on
  /// this device yet or the label was never set.
  final String? label;
  final DateTime? revokedAt;
  final bool isCurrent;

  bool get isRevoked => revokedAt != null;

  /// Persian fallback name when the encrypted label is unknown.
  String get displayName =>
      label ??
      switch (platform) {
        'android' => 'گوشی اندروید',
        'windows' => 'رایانه ویندوز',
        _ => 'دستگاه دیگر',
      };
}

class DeviceService {
  DeviceService({
    required this._auth,
    this._database,
    SecureKeyValueStore? store,
    String? platformOverride,
    DateTime Function()? clock,
    Random? random,
  }) : _store = store ?? PlatformSecureStore(),
       _platform = platformOverride ?? _detectPlatform(),
       _clock = clock ?? (() => DateTime.now().toUtc()),
       _random = random ?? Random.secure();

  final AuthService _auth;

  /// Encrypted local DB, used only to throttle last-seen touches.
  final LocketDatabase? _database;
  final SecureKeyValueStore _store;
  final String _platform;
  final DateTime Function() _clock;
  final Random _random;

  static const _rowKey = 'locket.device.row.v1';

  static String _detectPlatform() {
    if (Platform.isAndroid) return 'android';
    if (Platform.isWindows) return 'windows';
    return 'other';
  }

  String get platform => _platform;

  String _newUuid() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int start, int end) => bytes
        .sublist(start, end)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-'
        '${hex(10, 16)}';
  }

  /// The device row id registered for [sessionId] on this
  /// install, generating and remembering one per session. A new
  /// sign-in is a new session and therefore a new row; the old
  /// row stays as history the owner can revoke.
  Future<String> _rowIdFor(String sessionId) async {
    final raw = await _store.read(_rowKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map &&
            decoded['sessionId'] == sessionId &&
            decoded['id'] is String) {
          return decoded['id'] as String;
        }
      } on FormatException {
        // Regenerate below.
      }
    }
    final id = _newUuid();
    await _store.write(_rowKey, jsonEncode({'sessionId': sessionId, 'id': id}));
    return id;
  }

  Future<String> _defaultLabelCiphertext(
    AuthSession session,
    String deviceId,
    SyncDataKey dataKey,
  ) => dataKey.encryptDeviceLabel(
    userId: session.userId,
    deviceId: deviceId,
    label: switch (_platform) {
      'android' => 'گوشی اندروید',
      'windows' => 'رایانه ویندوز',
      _ => 'دستگاه دیگر',
    },
  );

  /// Register (or refresh) this device for the current session.
  /// Throws [AuthFailure.deviceRevoked] when this session's row
  /// was revoked from another device; callers must then stop
  /// syncing and sign out locally. Sessions without a session_id
  /// claim cannot be bound and are skipped (the server policy
  /// still blocks their sync data access). An owner-renamed label
  /// is never overwritten: the default label is only filled in
  /// when the row has none yet.
  Future<void> ensureRegistered(
    AuthSession session, {
    SyncDataKey? dataKey,
  }) async {
    final sessionId = session.sessionId;
    if (sessionId == null) return;
    final existing = await _fetchOwn(session, sessionId);
    if (existing != null) {
      if (existing.isRevoked) {
        throw const AuthException(AuthFailure.deviceRevoked);
      }
      if (existing.label == null && dataKey != null) {
        // Label was never set (registered before the data key was
        // unlocked) or is unreadable: fill the default once. A
        // readable owner label decrypts above and is kept.
        final raw = await _fetchOwnLabelCiphertext(session, sessionId);
        if (raw == null) {
          await rename(session, existing, _defaultLabel(), dataKey);
        }
      }
      await touchLastSeen(session);
      return;
    }
    final deviceId = await _rowIdFor(sessionId);
    final response = await _auth.rest(
      'POST',
      '/rest/v1/devices',
      session,
      body: {
        'user_id': session.userId,
        'id': deviceId,
        'platform': _platform,
        'session_id': sessionId,
        'last_seen_at': _clock().toIso8601String(),
        if (dataKey != null)
          'label_ciphertext': await _defaultLabelCiphertext(
            session,
            deviceId,
            dataKey,
          ),
      },
      extraHeaders: const {'Prefer': 'return=minimal'},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) return;
    // Lost a race with another registration of this session, or
    // the row exists but is revoked (frozen server-side).
    final current = await _fetchOwn(session, sessionId);
    if (current != null && current.isRevoked) {
      throw const AuthException(AuthFailure.deviceRevoked);
    }
    if (current != null) return;
    throw const AuthException(AuthFailure.unknown);
  }

  String _defaultLabel() => switch (_platform) {
    'android' => 'گوشی اندروید',
    'windows' => 'رایانه ویندوز',
    _ => 'دستگاه دیگر',
  };

  Future<String?> _fetchOwnLabelCiphertext(
    AuthSession session,
    String sessionId,
  ) async {
    final response = await _auth.rest(
      'GET',
      '/rest/v1/devices?select=label_ciphertext'
          '&session_id=eq.${Uri.encodeComponent(sessionId)}',
      session,
    );
    if (response.statusCode != 200) return null;
    final decoded = jsonDecode(response.body);
    if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      final value = (decoded.first as Map)['label_ciphertext'];
      return value is String ? value : null;
    }
    return null;
  }

  Future<DeviceInfo?> _fetchOwn(AuthSession session, String sessionId) async {
    final response = await _auth.rest(
      'GET',
      '/rest/v1/devices?select=id,platform,session_id,label_ciphertext,'
          'created_at,last_seen_at,revoked_at'
          '&session_id=eq.${Uri.encodeComponent(sessionId)}',
      session,
    );
    // Step 8.6: a failed read is not "no device row" -- treating
    // it as missing could re-register over a revoked row or
    // misreport revocation as a generic error forever.
    if (response.statusCode != 200) {
      throw AuthException(
        response.statusCode == 401 || response.statusCode == 403
            ? AuthFailure.deviceRevoked
            : AuthFailure.unknown,
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is List && decoded.isNotEmpty && decoded.first is Map) {
      return _fromRow(session, decoded.first as Map, null);
    }
    return null;
  }

  /// All devices on the account, most recently seen first.
  /// Labels are decrypted when [dataKey] is available.
  Future<List<DeviceInfo>> list(
    AuthSession session, {
    SyncDataKey? dataKey,
  }) async {
    final response = await _auth.rest(
      'GET',
      '/rest/v1/devices?select=id,platform,session_id,label_ciphertext,'
          'created_at,last_seen_at,revoked_at'
          '&order=last_seen_at.desc',
      session,
    );
    if (response.statusCode != 200) {
      throw const AuthException(AuthFailure.unknown);
    }
    final decoded = jsonDecode(response.body);
    final devices = <DeviceInfo>[];
    if (decoded is List) {
      for (final row in decoded) {
        if (row is Map) {
          devices.add(await _fromRow(session, row, dataKey));
        }
      }
    }
    return devices;
  }

  Future<DeviceInfo> _fromRow(
    AuthSession session,
    Map<dynamic, dynamic> row,
    SyncDataKey? dataKey,
  ) async {
    final id = '${row['id']}';
    String? label;
    final ciphertext = row['label_ciphertext'];
    if (dataKey != null && ciphertext is String) {
      try {
        label = await dataKey.decryptDeviceLabel(
          userId: session.userId,
          deviceId: id,
          envelope: ciphertext,
        );
        if (label.length > 200) label = null;
      } on SyncCryptoException {
        label = null; // Renamed under another key era: show platform.
      }
    }
    DateTime stamp(Object? value) =>
        DateTime.tryParse('$value')?.toUtc() ?? DateTime.utc(2020);
    return DeviceInfo(
      id: id,
      platform: '${row['platform']}',
      sessionId: row['session_id'] is String
          ? row['session_id'] as String
          : null,
      label: label,
      createdAt: stamp(row['created_at']),
      lastSeenAt: stamp(row['last_seen_at']),
      revokedAt: row['revoked_at'] == null ? null : stamp(row['revoked_at']),
      isCurrent:
          session.sessionId != null && row['session_id'] == session.sessionId,
    );
  }

  /// PATCH that must actually change a row (step 8.6): PostgREST
  /// answers 204 for an RLS/id-mismatch update of zero rows, so
  /// return=minimal could report a revocation that never landed.
  Future<void> _patchVerified(
    AuthSession session,
    String path,
    Map<String, Object?> body,
  ) async {
    final response = await _auth.rest(
      'PATCH',
      path,
      session,
      body: body,
      extraHeaders: const {'Prefer': 'return=representation'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const AuthException(AuthFailure.unknown);
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List || decoded.isEmpty) {
      throw const AuthException(AuthFailure.unknown);
    }
  }

  /// Rename a device. The label is encrypted before upload, so
  /// renaming needs the sync data key unlocked on this device.
  Future<void> rename(
    AuthSession session,
    DeviceInfo device,
    String label,
    SyncDataKey dataKey,
  ) async {
    final trimmed = label.trim();
    if (trimmed.isEmpty || trimmed.length > 60) {
      // Never embed the label itself in an exception (8.6).
      throw ArgumentError('label must be 1-60 chars');
    }
    await _patchVerified(
      session,
      '/rest/v1/devices?id=eq.${Uri.encodeComponent(device.id)}',
      {
        'label_ciphertext': await dataKey.encryptDeviceLabel(
          userId: session.userId,
          deviceId: device.id,
          label: trimmed,
        ),
      },
    );
  }

  /// Revoke another device: its session immediately loses sync
  /// data access server-side. The current device cannot revoke
  /// itself here (use sign-out, or sign-out-everywhere); that
  /// guard prevents locking this device out by a stray tap.
  Future<void> revoke(AuthSession session, DeviceInfo device) async {
    if (device.isCurrent) {
      throw ArgumentError('current device cannot revoke itself');
    }
    if (device.isRevoked) return;
    await _patchVerified(
      session,
      '/rest/v1/devices?id=eq.${Uri.encodeComponent(device.id)}'
      '&revoked_at=is.null',
      {'revoked_at': _clock().toIso8601String()},
    );
  }

  /// Sign out everywhere: revoke every device row first (RLS
  /// then blocks sync at once, even for access tokens that have
  /// not expired yet), then revoke all refresh tokens with a
  /// global logout. This device is signed out too. Throws on
  /// failure so the UI can ask the owner to retry online.
  Future<void> signOutEverywhere(AuthSession session) async {
    final response = await _auth.rest(
      'PATCH',
      '/rest/v1/devices?revoked_at=is.null',
      session,
      body: {'revoked_at': _clock().toIso8601String()},
      extraHeaders: const {'Prefer': 'return=representation'},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw const AuthException(AuthFailure.unknown);
    }
    // Verify nothing active remains (an empty representation is
    // only acceptable when every row was already revoked).
    final check = await _auth.rest(
      'GET',
      '/rest/v1/devices?select=id&revoked_at=is.null',
      session,
    );
    final remaining = check.statusCode == 200 ? jsonDecode(check.body) : null;
    if (remaining is! List || remaining.isNotEmpty) {
      throw const AuthException(AuthFailure.unknown);
    }
    await _auth.signOutEverywhere(session);
  }

  /// Refresh last_seen_at at most hourly (called after a
  /// successful sync). Best-effort: failures never fail sync.
  Future<void> touchLastSeen(AuthSession session) async {
    final sessionId = session.sessionId;
    if (sessionId == null) return;
    try {
      final db = _database;
      final key = 'device.lastSeenTouch.${session.userId}';
      if (db != null) {
        final row = await (db.select(
          db.appMeta,
        )..where((t) => t.key.equals(key))).getSingleOrNull();
        final last = row == null ? null : DateTime.tryParse(row.value);
        if (last != null && _clock().difference(last).inHours < 1) return;
      }
      final deviceId = await _rowIdFor(sessionId);
      final response = await _auth.rest(
        'PATCH',
        '/rest/v1/devices?id=eq.${Uri.encodeComponent(deviceId)}'
            '&revoked_at=is.null',
        session,
        body: {'last_seen_at': _clock().toIso8601String()},
        extraHeaders: const {'Prefer': 'return=minimal'},
      );
      if (response.statusCode >= 200 &&
          response.statusCode < 300 &&
          db != null) {
        await db
            .into(db.appMeta)
            .insertOnConflictUpdate(
              AppMetaCompanion.insert(
                key: key,
                value: _clock().toIso8601String(),
                updatedAt: _clock(),
              ),
            );
      }
    } catch (_) {
      // Last-seen is cosmetic; never break sync for it.
    }
  }
}
