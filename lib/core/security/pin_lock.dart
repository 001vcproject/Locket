import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';


/// Thrown when the secure storage holding the PIN cannot be read or
/// written. Callers must treat this as "PIN state unknown" and stay
/// locked: never as "no PIN set" (D-027). A storage failure must never
/// open the app unlocked.
class PinStorageException implements Exception {
  PinStorageException(this.message);

  final String message;

  @override
  String toString() => 'PinStorageException: $message';
}

/// Stores a salted, iterated hash of a 4-6 digit PIN in secure storage,
/// plus the fingerprint-unlock preference. Fingerprint unlock itself is
/// only a faster alternative to the PIN on Android (D-029); disabling
/// it or failing the sensor always falls back to the PIN keypad.
///
/// Hash format (v3): the literal `v3`, then the base64url salt, the
/// iteration count and the base64url derived key, joined by `$`.
/// The derived key is an iterated HMAC-SHA-256 over the PIN. A bare unsalted SHA-256 of a 4-6 digit PIN is
/// instantly crackable if extracted, so new PINs are stored only in
/// the v3 format. A stored v2 hash (10,000 iterations) or bare hash
/// (v1, from before that change) is still accepted exactly once and
/// then re-stored in the v3 format, so existing users are never
/// locked out by the upgrade (docs/audits/AUDIT_R077.md S-S1/S-S2, D-056).
///
/// Iteration count: 100,000. OWASP's current PBKDF2 guidance is
/// 600,000 for HMAC-SHA-256, but that costs ~3 s per unlock in this
/// app's Dart HMAC (measured 2026-12-03: 600k = 2,950 ms, 200k =
/// 959 ms, 100k = 517 ms in the test VM; release AOT is faster but
/// not 6x faster), which would make every unlock feel broken. 100k
/// is 10x the old 10k and keeps unlock well under 1 s; the real
/// protection for a short PIN is the hardware Keystore holding the
/// hash plus the 5-attempt lockout, not the iteration count alone.
///
/// Failed attempts are counted in secure storage too: after
/// [maxAttemptsBeforeLockout] consecutive wrong PINs the lock screen
/// refuses further attempts for a growing delay (30s, doubling up to
/// 5 minutes). A correct PIN resets the counter.
class PinLock {
  PinLock({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _pinKey = 'locket_pin_hash';
  static const String _biometricKey = 'locket_biometric_enabled';
  static const String _attemptsKey = 'locket_pin_attempts';
  static const String _lockoutUntilKey = 'locket_pin_lockout_until';

  /// Wrong PINs in a row before the lockout starts.
  static const int maxAttemptsBeforeLockout = 5;

  /// First lockout length; each further failure doubles it.
  static const int _firstLockoutSeconds = 30;

  /// Longest lockout, however many failures pile up.
  static const int maxLockoutSeconds = 300;

  static const int _hashIterations = 100000;
  static const int _saltBytes = 16;

  /// Most iterations a stored hash may claim (C-N03): the count is
  /// parsed from the stored value itself, so a crafted value with a
  /// huge count would otherwise spin verification in a CPU loop.
  /// One million is 10x the production count and far above any real
  /// stored hash.
  static const int _maxStoredIterations = 1000000;

  final FlutterSecureStorage _storage;

  List<int> _derive(String pin, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, salt);
    var derived = hmac.convert(utf8.encode(pin)).bytes;
    for (var i = 1; i < iterations; i++) {
      derived = hmac.convert(derived).bytes;
    }
    return derived;
  }

  String _hash(String pin) {
    final salt = List<int>.generate(
      _saltBytes,
      (_) => math.Random.secure().nextInt(256),
    );
    final derived = _derive(pin, salt, _hashIterations);
    return 'v3\$${base64Url.encode(salt)}\$$_hashIterations\$${base64Url.encode(derived)}';
  }

  bool _isV2Format(String stored) => stored.startsWith('v2\$');

  bool _isCurrentFormat(String stored) => stored.startsWith('v3\$');

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Checks [pin] against [stored] without ever revealing which
  /// format or step failed. Returns false for any malformed value.
  bool _matchesStored(String pin, String stored) {
    if (_isV2Format(stored) || _isCurrentFormat(stored)) {
      try {
        final parts = stored.split('\$');
        if (parts.length != 4) {
          return false;
        }
        final salt = base64Url.decode(parts[1]);
        final iterations = int.tryParse(parts[2]);
        if (iterations == null ||
            iterations < 1 ||
            iterations > _maxStoredIterations) {
          return false;
        }
        final expected = base64Url.decode(parts[3]);
        final derived = _derive(pin, salt, iterations);
        return _constantTimeEquals(derived, expected);
      } catch (_) {
        return false;
      }
    }
    // Legacy format: a bare hex SHA-256. Accepted once so existing
    // users are not locked out; verifyPin re-stores it as v3. The
    // comparison goes through the same constant-time helper as v2/v3
    // (C-N03) instead of `==`.
    if (RegExp(r'^[0-9a-f]{64}$').hasMatch(stored)) {
      final expected = sha256.convert(utf8.encode(pin)).toString();
      return _constantTimeEquals(
        utf8.encode(stored),
        utf8.encode(expected),
      );
    }
    return false;
  }

  /// How long the current lockout still lasts, or zero when attempts
  /// are allowed. A storage read failure returns zero: the PIN
  /// verification itself fails closed anyway when storage is broken.
  Future<Duration> lockoutRemaining() async {
    try {
      final raw = await _storage.read(key: _lockoutUntilKey);
      final until = int.tryParse(raw ?? '');
      if (until == null) {
        return Duration.zero;
      }
      final remaining =
          until - DateTime.now().millisecondsSinceEpoch;
      return remaining > 0
          ? Duration(milliseconds: remaining)
          : Duration.zero;
    } catch (_) {
      return Duration.zero;
    }
  }

  Future<int> _failedAttempts() async {
    try {
      final raw = await _storage.read(key: _attemptsKey);
      return int.tryParse(raw ?? '') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Duration _lockoutDelayFor(int failures) {
    var seconds = _firstLockoutSeconds;
    for (var i = maxAttemptsBeforeLockout; i < failures; i++) {
      seconds *= 2;
    }
    return Duration(seconds: math.min(seconds, maxLockoutSeconds));
  }

  Future<void> _recordFailedAttempt() async {
    try {
      final failures = await _failedAttempts() + 1;
      await _storage.write(
        key: _attemptsKey,
        value: failures.toString(),
      );
      if (failures >= maxAttemptsBeforeLockout) {
        final until = DateTime.now()
            .add(_lockoutDelayFor(failures))
            .millisecondsSinceEpoch;
        await _storage.write(
          key: _lockoutUntilKey,
          value: until.toString(),
        );
      }
    } catch (_) {
      // Best effort: a broken storage already fails every
      // verification closed, so a lost counter changes nothing.
    }
  }

  Future<void> _resetAttempts() async {
    try {
      await _storage.delete(key: _attemptsKey);
      await _storage.delete(key: _lockoutUntilKey);
    } catch (_) {
      // Best effort only.
    }
  }

  bool _isValidPin(String pin) {
    return RegExp(r'^\d{4,6}$').hasMatch(pin);
  }

  /// Whether a PIN is set. Throws [PinStorageException] when secure
  /// storage cannot answer (error or timeout): the caller must treat
  /// that as "PIN state unknown, stay locked", never as "no PIN".
  Future<bool> hasPin() async {
    try {
      final value = await _storage.read(key: _pinKey).timeout(
            const Duration(seconds: 5),
            onTimeout: () => throw PinStorageException(
              'secure storage timed out while checking the PIN',
            ),
          );
      return value != null;
    } on PinStorageException {
      rethrow;
    } catch (_) {
      throw PinStorageException('secure storage could not be read');
    }
  }

  Future<void> setPin(String pin) async {
    if (!_isValidPin(pin)) {
      throw ArgumentError('PIN must be 4 to 6 digits.');
    }
    await _storage.write(key: _pinKey, value: _hash(pin));
    await _resetAttempts();
  }

  /// Verifies [pin]. Returns false on a wrong PIN, on a lockout, and
  /// on any storage failure: verification never unlocks on an error.
  /// A correct PIN resets the failed-attempt counter; a legacy v1
  /// bare hash or v2 hash that verifies is re-stored in the v3 format.
  Future<bool> verifyPin(String pin) async {
    if (await lockoutRemaining() > Duration.zero) {
      return false;
    }
    try {
      final stored = await _storage.read(key: _pinKey);
      if (stored == null) {
        return false;
      }
      final ok = _matchesStored(pin, stored);
      if (ok) {
        // A legacy v1 bare hash or a v2 hash that verified is
        // re-stored in the current v3 format (S-S2).
        if (!_isCurrentFormat(stored)) {
          try {
            await _storage.write(key: _pinKey, value: _hash(pin));
          } catch (_) {
            // Best effort: the PIN already verified, so a failed
            // upgrade must not lock the user out.
          }
        }
        await _resetAttempts();
        return true;
      }
      await _recordFailedAttempt();
      return false;
    } catch (_) {
      return false;
    }
  }

  // There is deliberately no PIN-removal API (S-N8): the old
  // clearPin() had no caller and no UI, and a removal action would
  // have to require the current PIN first. A PIN can only be changed,
  // never removed without knowing it.
  /// Whether fingerprint unlock is enabled by the user. Defaults to
  /// false; the switch is only offered when the device reports a usable
  /// fingerprint authenticator (see BiometricService).
  Future<bool> isBiometricEnabled() async {
    try {
      final value = await _storage.read(key: _biometricKey).timeout(
            const Duration(seconds: 5),
            onTimeout: () => null,
          );
      return value == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    try {
      if (enabled) {
        await _storage.write(key: _biometricKey, value: '1');
      } else {
        await _storage.delete(key: _biometricKey);
      }
    } catch (_) {
      // Best effort: the preference failing to persist keeps the
      // safe default (disabled).
    }
  }
}

/// Fingerprint unlock (R-024, D-029): on Android, when the device has
/// enrolled fingerprints and the user enabled the setting, the system
/// BiometricPrompt unlocks the app; the prompt is shown once when the
/// lock screen appears and can be retried with a dedicated button. PIN
/// unlock stays the reliable fallback on every platform and is never
/// bypassed: a cancelled or failed fingerprint attempt leaves the PIN
/// keypad as the only other path. Windows reports no fingerprint
/// capability, so the UI never offers it there.

/// Full-screen PIN entry shown before the app shell when a PIN is set.
/// A numeric keypad, PIN dots, and a clear error state for a wrong PIN.
/// The PIN is submitted when it reaches 6 digits, or with the Unlock
/// button for a 4 or 5 digit PIN.
///
