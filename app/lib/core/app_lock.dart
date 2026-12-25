import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'biometric.dart';

/// PIN app lock with a wrapped random device key (R-019, D-012).
///
/// Design: the database passphrase is a random 32-byte device key,
/// never derived from the PIN itself. The PIN derives a key-encryption
/// key with Argon2id (memory-hard, so a stolen wrapped blob is costly
/// to brute-force despite the short PIN) and the device key is wrapped
/// with AES-256-GCM. Only the wrapped blob, salt and KDF parameters are
/// stored, inside platform secure storage (Android Keystore-backed
/// ciphers, Windows DPAPI), so an attacker needs both the secure
/// storage contents and the PIN. A wrong PIN fails AES-GCM
/// authentication; attempts and lockout deadline persist in the same
/// record so restarting the app does not reset the backoff.
/// Fingerprint (step 4.3, D-014) adds a second slot for the same
/// device key in biometric-bound secure storage; the PIN slot above
/// is unchanged, so PIN always remains a working fallback.
abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Production store: platform secure storage only. There is no
/// plaintext fallback; if the platform store is unavailable the lock
/// fails closed instead of silently storing the wrapped key in the
/// clear.
class PlatformSecureStore implements SecureKeyValueStore {
  PlatformSecureStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            // Step 8.6: never wipe on a Keystore error -- the
            // default resetOnError would erase the PIN record
            // and session, orphaning the encrypted database.
            aOptions: AndroidOptions(resetOnError: false),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// In-memory store for tests and screenshot harnesses only.
class MemorySecureStore implements SecureKeyValueStore {
  MemorySecureStore([Map<String, String>? seed])
    : values = seed ?? <String, String>{};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Argon2id parameters. Production follows the OWASP baseline
/// (19 MiB, 2 iterations, 1 lane); tests inject cheap parameters.
class PinKdfParams {
  const PinKdfParams({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
  });

  static const production = PinKdfParams(
    memoryKiB: 19456,
    iterations: 2,
    parallelism: 1,
  );

  static const test = PinKdfParams(
    memoryKiB: 256,
    iterations: 1,
    parallelism: 1,
  );

  final int memoryKiB;
  final int iterations;
  final int parallelism;

  Map<String, Object?> toJson() => {
    'memoryKiB': memoryKiB,
    'iterations': iterations,
    'parallelism': parallelism,
  };

  factory PinKdfParams.fromJson(Map<String, Object?> json) => PinKdfParams(
    memoryKiB: json['memoryKiB']! as int,
    iterations: json['iterations']! as int,
    parallelism: json['parallelism']! as int,
  );
}

sealed class AppLockState {
  const AppLockState();
}

/// No PIN has been set on this device yet: first-run setup.
class AppLockNotSetup extends AppLockState {
  const AppLockNotSetup();
}

/// A PIN exists; the app is locked until it is entered correctly.
class AppLockLocked extends AppLockState {
  const AppLockLocked({
    required this.pinLength,
    required this.failedAttempts,
    required this.lockedUntil,
  });

  final int pinLength;
  final int failedAttempts;
  final DateTime? lockedUntil;
}

class WrongPinException implements Exception {
  const WrongPinException(this.lockout);
  final Duration lockout;
  @override
  String toString() => 'WrongPinException(lockout: $lockout)';
}

class PinLockoutException implements Exception {
  const PinLockoutException(this.remaining);
  final Duration remaining;
  @override
  String toString() => 'PinLockoutException(remaining: $remaining)';
}

/// Auto-lock timing choices (R-019, step 4.3). Labels match the
/// existing Settings design values.
enum AutoLockOption {
  immediate(Duration.zero, 'فوری'),
  oneMinute(Duration(minutes: 1), '۱ دقیقه'),
  fiveMinutes(Duration(minutes: 5), '۵ دقیقه'),
  fifteenMinutes(Duration(minutes: 15), '۱۵ دقیقه');

  const AutoLockOption(this.duration, this.label);
  final Duration duration;
  final String label;

  static AutoLockOption fromLabel(String label) => values.firstWhere(
    (o) => o.label == label,
    orElse: () => AutoLockOption.fiveMinutes,
  );

  static AutoLockOption fromMinutes(int minutes) => values.firstWhere(
    (o) => o.duration.inMinutes == minutes,
    orElse: () => AutoLockOption.fiveMinutes,
  );
}

class AppLockService {
  AppLockService(
    this._store, {
    this._kdfParams = PinKdfParams.production,
    DateTime Function()? now,
    Random? random,
    this._biometricSlot,
    this._biometricProbe,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  factory AppLockService.platform() {
    final biometric = platformBiometric();
    return AppLockService(
      PlatformSecureStore(),
      biometricSlot: biometric.slot,
      biometricProbe: biometric.probe,
    );
  }

  static const _recordKey = 'locket.app_lock.v1';
  static const _biometricEnabledKey = 'locket.biometric.enabled';
  static const _biometricSlotKey = 'locket.biometric.device_key';
  static const _autoLockKey = 'locket.auto_lock.minutes';
  static const _deviceKeyBytes = 32;
  static const _saltBytes = 16;

  final SecureKeyValueStore _store;
  final SecureKeyValueStore? _biometricSlot;
  final BiometricProbe? _biometricProbe;
  final PinKdfParams _kdfParams;
  final DateTime Function() _now;
  final Random _random;

  /// Backoff after the n-th consecutive wrong PIN (1-based). The
  /// first typo costs one second; guessing quickly becomes useless.
  static Duration lockoutForAttempt(int failedAttempts) {
    const schedule = <Duration>[
      Duration(seconds: 1),
      Duration(seconds: 2),
      Duration(seconds: 5),
      Duration(seconds: 15),
      Duration(seconds: 30),
      Duration(seconds: 60),
      Duration(minutes: 5),
    ];
    if (failedAttempts <= 0) return Duration.zero;
    return schedule[min(failedAttempts, schedule.length) - 1];
  }

  static bool isValidPin(String pin) =>
      (pin.length == 4 || pin.length == 6) &&
      pin.codeUnits.every((c) => c >= 0x30 && c <= 0x39);

  Future<AppLockState> state() async {
    final record = await _readRecord();
    if (record == null) return const AppLockNotSetup();
    return AppLockLocked(
      pinLength: record.pinLength,
      failedAttempts: record.failedAttempts,
      lockedUntil: record.lockedUntil,
    );
  }

  /// Creates the device key, wraps it with [pin] and stores the
  /// record. Returns the database passphrase for the new device key.
  /// Refuses to overwrite an existing PIN: replacing it would orphan
  /// the encrypted database.
  Future<String> setupPin(String pin) async {
    if (!isValidPin(pin)) {
      // Never echo the PIN itself into an error/log (phase-4 audit).
      throw ArgumentError('PIN must be 4 or 6 digits.');
    }
    if (await _readRecord() != null) {
      throw StateError('A PIN is already set on this device.');
    }
    final deviceKey = _randomBytes(_deviceKeyBytes);
    final record = await _wrap(pin, deviceKey, failedAttempts: 0);
    await _writeRecord(record);
    return base64Encode(deviceKey);
  }

  /// Verifies [pin] by unwrapping the device key. On success the
  /// attempt counter resets and the database passphrase is returned.
  /// On failure the counter and lockout deadline persist before
  /// [WrongPinException] is thrown, so a restart keeps the delay.
  Future<String> unlock(String pin) async {
    final record = await _readRecord();
    if (record == null) {
      throw StateError('No PIN is set on this device.');
    }
    final now = _now();
    final until = record.lockedUntil;
    if (until != null && until.isAfter(now)) {
      throw PinLockoutException(until.difference(now));
    }
    try {
      final deviceKey = await _unwrap(pin, record);
      if (record.failedAttempts != 0 || record.lockedUntil != null) {
        await _writeRecord(
          record.copyWith(failedAttempts: 0, lockedUntil: null),
        );
      }
      return base64Encode(deviceKey);
    } on SecretBoxAuthenticationError {
      final attempts = record.failedAttempts + 1;
      final lockout = lockoutForAttempt(attempts);
      await _writeRecord(
        record.copyWith(
          failedAttempts: attempts,
          lockedUntil: _now().add(lockout),
        ),
      );
      throw WrongPinException(lockout);
    }
  }

  /// Whether this device can offer fingerprint unlock at all:
  /// an auth-bound slot plus enrolled strong biometrics.
  Future<BiometricAvailability> biometricAvailability() async {
    if (_biometricProbe == null) {
      return BiometricAvailability.unsupported;
    }
    // Windows wires a probe with no slot (step 9.3): report its
    // honest state; enableBiometric still refuses because the
    // availability is never `available` without a slot.
    if (_biometricSlot == null) {
      final reported = await _biometricProbe.availability();
      return reported == BiometricAvailability.available
          ? BiometricAvailability.unsupported
          : reported;
    }
    return _biometricProbe.availability();
  }

  Future<bool> biometricEnabled() async =>
      await _store.read(_biometricEnabledKey) == 'true';

  /// Enables fingerprint after PIN confirmation: the PIN unwraps the
  /// device key (respecting lockout) and a copy goes into the
  /// biometric-bound slot. Writing the slot prompts for the finger,
  /// so a broken enrollment fails here, not at next unlock.
  Future<void> enableBiometric(String pin) async {
    final availability = await biometricAvailability();
    if (availability != BiometricAvailability.available) {
      throw BiometricUnavailableException(availability);
    }
    final passphrase = await unlock(pin);
    await _biometricSlot!.write(_biometricSlotKey, passphrase);
    await _store.write(_biometricEnabledKey, 'true');
  }

  Future<void> disableBiometric() async {
    await _store.write(_biometricEnabledKey, 'false');
    try {
      await _biometricSlot?.delete(_biometricSlotKey);
    } catch (_) {
      // The flag is already off, so the slot is unreachable even if
      // the platform delete hiccups; PIN unlock is unaffected.
    }
  }

  /// Fingerprint unlock: reading the auth-bound slot shows the
  /// system prompt and releases the device key only on a match.
  /// Allowed during PIN lockout (a strong biometric is not a guess)
  /// and resets the PIN failure counter on success.
  Future<String> unlockWithBiometric() async {
    if (!await biometricEnabled()) {
      throw const BiometricUnavailableException(
        BiometricAvailability.unsupported,
      );
    }
    final availability = await biometricAvailability();
    if (availability != BiometricAvailability.available) {
      throw BiometricUnavailableException(availability);
    }
    final passphrase = await _biometricSlot!.read(_biometricSlotKey);
    if (passphrase == null || passphrase.isEmpty) {
      // Enrollment changed or slot invalidated: turn the feature off
      // honestly and fall back to PIN.
      await _store.write(_biometricEnabledKey, 'false');
      throw const BiometricFailedException();
    }
    final record = await _readRecord();
    if (record != null &&
        (record.failedAttempts != 0 || record.lockedUntil != null)) {
      await _writeRecord(record.copyWith(failedAttempts: 0, lockedUntil: null));
    }
    return passphrase;
  }

  Future<AutoLockOption> autoLockOption() async {
    final raw = await _store.read(_autoLockKey);
    final minutes = raw == null ? null : int.tryParse(raw);
    return minutes == null
        ? AutoLockOption.fiveMinutes
        : AutoLockOption.fromMinutes(minutes);
  }

  Future<void> setAutoLockOption(AutoLockOption option) =>
      _store.write(_autoLockKey, '${option.duration.inMinutes}');

  Future<_LockRecord> _wrap(
    String pin,
    List<int> deviceKey, {
    required int failedAttempts,
  }) async {
    final salt = _randomBytes(_saltBytes);
    final kek = await _deriveKek(pin, salt, _kdfParams);
    final box = await AesGcm.with256bits().encrypt(deviceKey, secretKey: kek);
    return _LockRecord(
      pinLength: pin.length,
      salt: salt,
      nonce: box.nonce,
      cipherText: box.cipherText,
      mac: box.mac.bytes,
      kdf: _kdfParams,
      failedAttempts: failedAttempts,
      lockedUntil: null,
    );
  }

  Future<List<int>> _unwrap(String pin, _LockRecord record) async {
    final kek = await _deriveKek(pin, record.salt, record.kdf);
    return AesGcm.with256bits().decrypt(
      SecretBox(record.cipherText, nonce: record.nonce, mac: Mac(record.mac)),
      secretKey: kek,
    );
  }

  Future<SecretKey> _deriveKek(
    String pin,
    List<int> salt,
    PinKdfParams params,
  ) {
    final argon = Argon2id(
      parallelism: params.parallelism,
      memory: params.memoryKiB,
      iterations: params.iterations,
      hashLength: 32,
    );
    return argon.deriveKey(secretKey: SecretKey(utf8.encode(pin)), nonce: salt);
  }

  List<int> _randomBytes(int count) =>
      List<int>.generate(count, (_) => _random.nextInt(256));

  Future<_LockRecord?> _readRecord() async {
    final raw = await _store.read(_recordKey);
    if (raw == null) return null;
    try {
      return _LockRecord.fromJson(
        (jsonDecode(raw) as Map).cast<String, Object?>(),
      );
    } on StateError {
      rethrow;
    } catch (_) {
      // Corrupted/tampered record: fail closed with one clear error
      // instead of leaking a parse crash (phase-4 audit).
      throw StateError('App lock record is corrupted.');
    }
  }

  Future<void> _writeRecord(_LockRecord record) =>
      _store.write(_recordKey, jsonEncode(record.toJson()));
}

class _LockRecord {
  const _LockRecord({
    required this.pinLength,
    required this.salt,
    required this.nonce,
    required this.cipherText,
    required this.mac,
    required this.kdf,
    required this.failedAttempts,
    required this.lockedUntil,
  });

  final int pinLength;
  final List<int> salt;
  final List<int> nonce;
  final List<int> cipherText;
  final List<int> mac;
  final PinKdfParams kdf;
  final int failedAttempts;
  final DateTime? lockedUntil;

  _LockRecord copyWith({
    required int failedAttempts,
    required DateTime? lockedUntil,
  }) => _LockRecord(
    pinLength: pinLength,
    salt: salt,
    nonce: nonce,
    cipherText: cipherText,
    mac: mac,
    kdf: kdf,
    failedAttempts: failedAttempts,
    lockedUntil: lockedUntil,
  );

  Map<String, Object?> toJson() => {
    'version': 1,
    'pinLength': pinLength,
    'salt': base64Encode(salt),
    'nonce': base64Encode(nonce),
    'cipherText': base64Encode(cipherText),
    'mac': base64Encode(mac),
    'kdf': kdf.toJson(),
    'failedAttempts': failedAttempts,
    'lockedUntil': lockedUntil?.toIso8601String(),
  };

  factory _LockRecord.fromJson(Map<String, Object?> json) {
    if (json['version'] != 1) {
      throw StateError('Unsupported app lock record version.');
    }
    List<int> bytes(String key) => base64Decode(json[key]! as String);
    final until = json['lockedUntil'] as String?;
    final record = _LockRecord(
      pinLength: json['pinLength']! as int,
      salt: bytes('salt'),
      nonce: bytes('nonce'),
      cipherText: bytes('cipherText'),
      mac: bytes('mac'),
      kdf: PinKdfParams.fromJson((json['kdf']! as Map).cast<String, Object?>()),
      failedAttempts: json['failedAttempts']! as int,
      lockedUntil: until == null ? null : DateTime.parse(until),
    );
    // Bounds mirror the backup header guard: a tampered record must
    // not make unlock allocate unbounded Argon2 memory or accept
    // truncated key material (phase-4 audit).
    final kdf = record.kdf;
    if ((record.pinLength != 4 && record.pinLength != 6) ||
        record.salt.length != 16 ||
        record.nonce.length != 12 ||
        record.cipherText.length != 32 ||
        record.mac.length != 16 ||
        record.failedAttempts < 0 ||
        kdf.memoryKiB < 256 ||
        kdf.memoryKiB > 262144 ||
        kdf.iterations < 1 ||
        kdf.iterations > 10 ||
        kdf.parallelism < 1 ||
        kdf.parallelism > 8) {
      throw StateError('App lock record is corrupted.');
    }
    return record;
  }
}
