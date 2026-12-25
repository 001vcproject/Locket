import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

import '../../core/app_lock.dart' show PinKdfParams;

/// Device-side sync encryption (step 8.3, R-040, decision D-020).
///
/// One random 32-byte data key per account encrypts every synced
/// record (all three modules) with AES-256-GCM before it leaves the
/// device, so Supabase only ever holds ciphertext (D-018). The data
/// key itself is stored on the server only in wrapped form, in
/// `key_wraps`: one copy wrapped by a key derived from the account
/// password with Argon2id, one copy wrapped by the one-time
/// recovery key shown at setup. Daily use needs no extra prompt
/// (owner rule: low friction): after sign-in the unwrapped data key
/// is cached inside the PIN-protected local database, so the PIN /
/// fingerprint unlock is the only daily gate.
///
/// The local database key (D-013) stays separate: the PIN never
/// derives the sync key and the account password never opens the
/// local database. Nothing here logs or echoes secrets.
enum SyncCryptoFailure {
  /// Wrong account password or recovery key for the stored wrap.
  wrongSecret,

  /// Envelope/wrap is malformed or was tampered with.
  corrupted,

  /// Envelope/wrap was written by a newer format version.
  unsupported,

  /// Recovery key text is malformed or its checksum does not match.
  invalidRecoveryKey,
}

class SyncCryptoException implements Exception {
  const SyncCryptoException(this.failure);
  final SyncCryptoFailure failure;
  @override
  String toString() => 'SyncCryptoException($failure)';
}

/// Collections allowed to sync; mirrors the server allow-list
/// (D-018). Phone-only tables (sms_inbox_items, sync_outbox,
/// app_meta) deliberately have no collection, so raw SMS and the
/// locally cached data key can never be uploaded (R-047).
const syncCollections = <String>{
  'app_settings',
  'sms_senders',
  'bank_accounts',
  'bank_transactions',
  'tx_categories',
  'category_learnings',
  'balance_discrepancies',
  'notes',
  'note_checklist_items',
  'reminders',
  'obligations',
  'obligation_payments',
  'link_rejections',
  'vault_items',
};

/// Argon2id parameters for the account-password wrap. Same strength
/// as the backup passphrase (D-015): the wrapped key sits on the
/// server and can be attacked offline, while derivation happens
/// only at sign-in / password change, never in daily PIN unlock.
const syncPasswordKdfProduction = PinKdfParams(
  memoryKiB: 65536,
  iterations: 3,
  parallelism: 1,
);

// Bounds accepted from a stored wrap, so a crafted server row
// cannot make the app allocate unbounded memory (DoS guard, same
// idea as the backup header bounds in D-015).
const _maxKdfMemoryKiB = 262144;
const _maxKdfIterations = 10;
const _maxKdfParallelism = 4;

List<int> _randomBytes(Random random, int count) =>
    List<int>.generate(count, (_) => random.nextInt(256));

/// One-time recovery key: 128 bits of entropy plus a checksum byte,
/// shown once at setup in grouped Crockford base32 (unambiguous
/// alphabet; O/I/L typed by hand are folded to 0/1). The checksum
/// catches typos before any unwrap attempt.
class RecoveryKey {
  RecoveryKey._(this.entropy);

  factory RecoveryKey.generate([Random? random]) =>
      RecoveryKey._(_randomBytes(random ?? Random.secure(), 16));

  final List<int> entropy;

  static const _alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  Future<String> formatted() async {
    final check = await _checksum(entropy);
    final encoded = _encodeBase32([...entropy, check]);
    final groups = <String>[];
    for (var i = 0; i < encoded.length; i += 4) {
      groups.add(encoded.substring(i, min(i + 4, encoded.length)));
    }
    return groups.join('-');
  }

  static Future<RecoveryKey> parse(String text) async {
    if (text.length > 256) {
      throw const SyncCryptoException(SyncCryptoFailure.invalidRecoveryKey);
    }
    final cleaned = text
        .toUpperCase()
        .replaceAll(RegExp(r'[\s\-]'), '')
        .replaceAll('O', '0')
        .replaceAll('I', '1')
        .replaceAll('L', '1');
    final bytes = _decodeBase32(cleaned);
    if (bytes == null || bytes.length != 17) {
      throw const SyncCryptoException(SyncCryptoFailure.invalidRecoveryKey);
    }
    final entropy = bytes.sublist(0, 16);
    if (bytes[16] != await _checksum(entropy)) {
      throw const SyncCryptoException(SyncCryptoFailure.invalidRecoveryKey);
    }
    return RecoveryKey._(entropy);
  }

  static Future<int> _checksum(List<int> entropy) async {
    final hash = await Sha256().hash([
      ...utf8.encode('locket.recovery-key.v1'),
      ...entropy,
    ]);
    return hash.bytes.first;
  }

  static String _encodeBase32(List<int> bytes) {
    final out = StringBuffer();
    var buffer = 0;
    var bits = 0;
    for (final byte in bytes) {
      buffer = (buffer << 8) | byte;
      bits += 8;
      while (bits >= 5) {
        bits -= 5;
        out.write(_alphabet[(buffer >> bits) & 31]);
      }
    }
    if (bits > 0) {
      out.write(_alphabet[(buffer << (5 - bits)) & 31]);
    }
    return out.toString();
  }

  static List<int>? _decodeBase32(String text) {
    final out = <int>[];
    var buffer = 0;
    var bits = 0;
    for (final char in text.split('')) {
      final value = _alphabet.indexOf(char);
      if (value < 0) return null;
      buffer = (buffer << 5) | value;
      bits += 5;
      if (bits >= 8) {
        bits -= 8;
        out.add((buffer >> bits) & 255);
      }
    }
    // Leftover bits are padding and must be zero.
    if (bits > 0 && (buffer & ((1 << bits) - 1)) != 0) return null;
    return out;
  }
}

/// The per-account data key. Encrypts/decrypts sync record
/// payloads; the envelope is a JSON string stored in
/// `sync_records.ciphertext`.
class SyncDataKey {
  SyncDataKey(this.bytes) {
    if (bytes.length != 32) {
      throw ArgumentError.value(bytes.length, 'bytes', 'must be 32');
    }
  }

  factory SyncDataKey.generate([Random? random]) =>
      SyncDataKey(_randomBytes(random ?? Random.secure(), 32));

  final List<int> bytes;

  static List<int> _aad(
    String userId,
    String collection,
    String id,
    int version,
  ) => utf8.encode('locket.sync-record.v1|$userId|$collection|$id|$version');

  /// Encrypt one record payload. [plaintext] is the local row as a
  /// JSON map; the AAD binds the ciphertext to owner, collection,
  /// record id and version, so a server-side row swap or replay
  /// into another slot fails authentication.
  Future<String> encryptRecord({
    required String userId,
    required String collection,
    required String id,
    required int version,
    required Map<String, Object?> plaintext,
  }) async {
    if (!syncCollections.contains(collection)) {
      throw ArgumentError.value(collection, 'collection', 'not syncable');
    }
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(plaintext)),
      secretKey: SecretKey(bytes),
      aad: _aad(userId, collection, id, version),
    );
    return _encodeEnvelope(box);
  }

  /// Encrypt a device label (step 8.5). Same envelope as records,
  /// AAD binds owner + device row, so labels cannot be swapped
  /// between devices server-side. The server only ever sees the
  /// platform (android/windows/other) in plaintext.
  Future<String> encryptDeviceLabel({
    required String userId,
    required String deviceId,
    required String label,
  }) async {
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode({'label': label})),
      secretKey: SecretKey(bytes),
      aad: utf8.encode('locket.device-label.v1|$userId|$deviceId'),
    );
    return _encodeEnvelope(box);
  }

  Future<String> decryptDeviceLabel({
    required String userId,
    required String deviceId,
    required String envelope,
  }) async {
    final box = _decodeEnvelope(envelope);
    try {
      final clear = await AesGcm.with256bits().decrypt(
        box,
        secretKey: SecretKey(bytes),
        aad: utf8.encode('locket.device-label.v1|$userId|$deviceId'),
      );
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is Map && decoded['label'] is String) {
        return decoded['label'] as String;
      }
    } on SecretBoxAuthenticationError {
      // Fall through to corrupted.
    } on FormatException {
      // Fall through to corrupted.
    }
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }

  Future<Map<String, Object?>> decryptRecord({
    required String userId,
    required String collection,
    required String id,
    required int version,
    required String envelope,
  }) async {
    final box = _decodeEnvelope(envelope);
    final List<int> clear;
    try {
      clear = await AesGcm.with256bits().decrypt(
        box,
        secretKey: SecretKey(bytes),
        aad: _aad(userId, collection, id, version),
      );
    } on SecretBoxAuthenticationError {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    try {
      final decoded = jsonDecode(utf8.decode(clear));
      if (decoded is Map) return decoded.cast<String, Object?>();
    } on FormatException {
      // Fall through to corrupted.
    }
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
}

String _encodeEnvelope(SecretBox box) => jsonEncode({
  'v': 1,
  'n': base64Encode(box.nonce),
  'm': base64Encode(box.mac.bytes),
  'c': base64Encode(box.cipherText),
});

SecretBox _decodeEnvelope(String envelope) {
  // Step 8.6 size cap: server ciphertext is capped at 4 MiB; an
  // envelope beyond that is never legitimate, don't decode it.
  if (envelope.length > 4500000) {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  Object? decoded;
  try {
    decoded = jsonDecode(envelope);
  } on FormatException {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  if (decoded is! Map) {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  final version = decoded['v'];
  if (version is int && version > 1) {
    throw const SyncCryptoException(SyncCryptoFailure.unsupported);
  }
  final nonce = decoded['n'];
  final mac = decoded['m'];
  final cipherText = decoded['c'];
  if (version != 1 ||
      nonce is! String ||
      mac is! String ||
      cipherText is! String) {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  try {
    final nonceBytes = base64Decode(nonce);
    final macBytes = base64Decode(mac);
    final cipherBytes = base64Decode(cipherText);
    if (nonceBytes.length != 12 || macBytes.length != 16) {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    return SecretBox(cipherBytes, nonce: nonceBytes, mac: Mac(macBytes));
  } on FormatException {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
}

/// One `key_wraps` row: the data key wrapped by the account
/// password or by the recovery key. Salt and KDF parameters are
/// not secret; the wrapped key is useless without the secret.
class KeyWrapRecord {
  const KeyWrapRecord({
    required this.kind,
    required this.salt,
    required this.kdfParams,
    required this.wrappedKey,
  });

  /// 'password' or 'recovery'.
  final String kind;
  final String salt;
  final Map<String, Object?> kdfParams;
  final String wrappedKey;

  Map<String, Object?> toRow(String userId) => {
    'user_id': userId,
    'kind': kind,
    'salt': salt,
    'kdf_params': kdfParams,
    'wrapped_key': wrappedKey,
  };

  /// Argon2id parameters of a password wrap, or null for the
  /// recovery wrap / malformed params. Used by step 8.6 to detect
  /// a wrap minted with weaker-than-production parameters so it
  /// can be re-wrapped on unlock (KDF downgrade must not stick).
  PinKdfParams? get passwordKdfParams {
    if (kind != 'password') return null;
    try {
      return _paramsFromWrap(kdfParams);
    } on SyncCryptoException {
      return null;
    }
  }

  static KeyWrapRecord? fromRow(Object? raw) {
    if (raw is! Map) return null;
    final kind = raw['kind'];
    final salt = raw['salt'];
    final params = raw['kdf_params'];
    final wrapped = raw['wrapped_key'];
    if (kind is! String ||
        (kind != 'password' && kind != 'recovery') ||
        salt is! String ||
        salt.length > 512 ||
        params is! Map ||
        wrapped is! String ||
        wrapped.length > 8192) {
      return null;
    }
    return KeyWrapRecord(
      kind: kind,
      salt: salt,
      kdfParams: params.cast<String, Object?>(),
      wrappedKey: wrapped,
    );
  }
}

List<int> _wrapAad(String userId, String kind) =>
    utf8.encode('locket.key-wrap.v1|$userId|$kind');

Future<SecretKey> _passwordKek(
  String password,
  List<int> salt,
  PinKdfParams params,
) {
  if (params.memoryKiB < 8 ||
      params.memoryKiB > _maxKdfMemoryKiB ||
      params.iterations < 1 ||
      params.iterations > _maxKdfIterations ||
      params.parallelism < 1 ||
      params.parallelism > _maxKdfParallelism) {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  return Argon2id(
    memory: params.memoryKiB,
    iterations: params.iterations,
    parallelism: params.parallelism,
    hashLength: 32,
  ).deriveKeyFromPassword(password: password, nonce: salt);
}

PinKdfParams _paramsFromWrap(Map<String, Object?> params) {
  if (params['kdf'] != 'argon2id') {
    throw const SyncCryptoException(SyncCryptoFailure.unsupported);
  }
  final memory = params['memoryKiB'];
  final iterations = params['iterations'];
  final parallelism = params['parallelism'];
  if (memory is! int || iterations is! int || parallelism is! int) {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  return PinKdfParams(
    memoryKiB: memory,
    iterations: iterations,
    parallelism: parallelism,
  );
}

List<int> _saltBytes(KeyWrapRecord record) {
  try {
    final salt = base64Decode(record.salt);
    if (salt.length < 16 || salt.length > 64) {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    return salt;
  } on FormatException {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
}

Future<KeyWrapRecord> _wrap(
  String userId,
  String kind,
  SyncDataKey dataKey,
  SecretKey kek,
  List<int> salt,
  Map<String, Object?> kdfParams,
) async {
  final box = await AesGcm.with256bits().encrypt(
    dataKey.bytes,
    secretKey: kek,
    aad: _wrapAad(userId, kind),
  );
  return KeyWrapRecord(
    kind: kind,
    salt: base64Encode(salt),
    kdfParams: kdfParams,
    wrappedKey: _encodeEnvelope(box),
  );
}

Future<SyncDataKey> _unwrap(
  String userId,
  KeyWrapRecord record,
  SecretKey kek,
) async {
  final box = _decodeEnvelope(record.wrappedKey);
  try {
    final clear = await AesGcm.with256bits().decrypt(
      box,
      secretKey: kek,
      aad: _wrapAad(userId, record.kind),
    );
    if (clear.length != 32) {
      throw const SyncCryptoException(SyncCryptoFailure.corrupted);
    }
    return SyncDataKey(clear);
  } on SecretBoxAuthenticationError {
    throw const SyncCryptoException(SyncCryptoFailure.wrongSecret);
  }
}

Future<KeyWrapRecord> wrapDataKeyWithPassword({
  required String userId,
  required SyncDataKey dataKey,
  required String password,
  PinKdfParams kdfParams = syncPasswordKdfProduction,
  Random? random,
}) async {
  final salt = _randomBytes(random ?? Random.secure(), 16);
  final kek = await _passwordKek(password, salt, kdfParams);
  return _wrap(userId, 'password', dataKey, kek, salt, {
    'kdf': 'argon2id',
    ...kdfParams.toJson(),
  });
}

Future<SyncDataKey> unwrapDataKeyWithPassword({
  required String userId,
  required KeyWrapRecord record,
  required String password,
}) async {
  if (record.kind != 'password') {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  final kek = await _passwordKek(
    password,
    _saltBytes(record),
    _paramsFromWrap(record.kdfParams),
  );
  return _unwrap(userId, record, kek);
}

Future<SecretKey> _recoveryKek(RecoveryKey key, List<int> salt) =>
    Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: SecretKey(key.entropy),
      nonce: salt,
      info: utf8.encode('locket.recovery-kek.v1'),
    );

Future<KeyWrapRecord> wrapDataKeyWithRecoveryKey({
  required String userId,
  required SyncDataKey dataKey,
  required RecoveryKey recoveryKey,
  Random? random,
}) async {
  final salt = _randomBytes(random ?? Random.secure(), 16);
  final kek = await _recoveryKek(recoveryKey, salt);
  return _wrap(userId, 'recovery', dataKey, kek, salt, {'kdf': 'hkdf-sha256'});
}

Future<SyncDataKey> unwrapDataKeyWithRecoveryKey({
  required String userId,
  required KeyWrapRecord record,
  required RecoveryKey recoveryKey,
}) async {
  if (record.kind != 'recovery') {
    throw const SyncCryptoException(SyncCryptoFailure.corrupted);
  }
  if (record.kdfParams['kdf'] != 'hkdf-sha256') {
    throw const SyncCryptoException(SyncCryptoFailure.unsupported);
  }
  final kek = await _recoveryKek(recoveryKey, _saltBytes(record));
  return _unwrap(userId, record, kek);
}
