import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

import 'app_lock.dart';

/// Fingerprint unlock support (R-019, step 4.3, D-014).
///
/// The biometric slot holds a second copy of the device-key
/// passphrase inside biometric-bound secure storage: on Android the
/// wrapping key lives in the Keystore with user authentication
/// required per operation and strong biometrics only, so reading the
/// slot is itself the fingerprint prompt and the key cannot be
/// released without it. That is cryptographically stronger than a
/// local_auth boolean gate in front of a readable slot, and avoids
/// showing two prompts in a row. local_auth is used to detect
/// hardware and enrollment honestly before offering the button.
///
/// Windows has no auth-bound slot in flutter_secure_storage (its
/// DPAPI store is readable by any process running as the user),
/// and local_auth on Windows is only the UserConsentVerifier
/// boolean prompt -- it cannot bind key release to the consent.
/// So Windows Hello stays honestly unavailable there (PIN only,
/// step 9.3, D-024) instead of faking a gate in front of a
/// readable key. A genuine Hello unlock would need a WinRT
/// KeyCredential-backed wrap in the runner; deferred.
enum BiometricAvailability {
  available,
  noHardware,
  notEnrolled,
  unsupported,
  windowsHelloUnsupported,
}

abstract interface class BiometricProbe {
  Future<BiometricAvailability> availability();
}

class LocalAuthBiometricProbe implements BiometricProbe {
  LocalAuthBiometricProbe([LocalAuthentication? auth])
    : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<BiometricAvailability> availability() async {
    try {
      if (!await _auth.isDeviceSupported()) {
        return BiometricAvailability.unsupported;
      }
      if (!await _auth.canCheckBiometrics) {
        return BiometricAvailability.noHardware;
      }
      final enrolled = await _auth.getAvailableBiometrics();
      final usable = enrolled.any(
        (t) =>
            t == BiometricType.fingerprint ||
            t == BiometricType.strong ||
            t == BiometricType.weak,
      );
      return usable
          ? BiometricAvailability.available
          : BiometricAvailability.notEnrolled;
    } catch (_) {
      return BiometricAvailability.unsupported;
    }
  }
}

class BiometricUnavailableException implements Exception {
  const BiometricUnavailableException(this.availability);
  final BiometricAvailability availability;
  @override
  String toString() => 'BiometricUnavailableException($availability)';
}

class BiometricCancelledException implements Exception {
  const BiometricCancelledException();
  @override
  String toString() => 'BiometricCancelledException';
}

class BiometricFailedException implements Exception {
  const BiometricFailedException();
  @override
  String toString() => 'BiometricFailedException';
}

/// Android biometric-bound slot. Separate storage namespace so its
/// Keystore alias never collides with the PIN record's storage.
/// resetOnError stays false: a changed fingerprint enrollment must
/// fail closed to PIN, never wipe storage.
class PlatformBiometricSlotStore implements SecureKeyValueStore {
  PlatformBiometricSlotStore()
    : _storage = const FlutterSecureStorage(
        aOptions: AndroidOptions.biometric(
          enforceBiometrics: true,
          requireBiometricsPerOperation: true,
          biometricType: AndroidBiometricType.strongBiometricOnly,
          resetOnError: false,
          storageNamespace: 'locket_biometric',
          biometricPromptTitle: 'ورود به لاکت',
          biometricPromptSubtitle: 'اثر انگشت را روی حسگر بگذارید',
          biometricPromptNegativeButton: 'استفاده از رمز',
        ),
      );

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _guard(() => _storage.read(key: key));

  @override
  Future<void> write(String key, String value) =>
      _guard(() => _storage.write(key: key, value: value));

  @override
  Future<void> delete(String key) => _guard(() => _storage.delete(key: key));

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PlatformException catch (e) {
      final text = '${e.code} ${e.message ?? ''}'.toLowerCase();
      if (text.contains('cancel') || text.contains('user_canceled')) {
        throw const BiometricCancelledException();
      }
      throw const BiometricFailedException();
    }
  }
}

/// Windows probe: reports the honest Windows Hello state so
/// Settings can name it instead of a generic "unavailable".
class WindowsHelloProbe implements BiometricProbe {
  const WindowsHelloProbe();
  @override
  Future<BiometricAvailability> availability() async =>
      BiometricAvailability.windowsHelloUnsupported;
}

/// Production wiring: biometric slot only where an auth-bound store
/// exists (Android). On Windows only the honest-state probe is
/// wired (no slot, so nothing can be enabled); everywhere else
/// the feature is unavailable.
({SecureKeyValueStore? slot, BiometricProbe? probe}) platformBiometric() {
  if (defaultTargetPlatform == TargetPlatform.android) {
    return (
      slot: PlatformBiometricSlotStore(),
      probe: LocalAuthBiometricProbe(),
    );
  }
  if (defaultTargetPlatform == TargetPlatform.windows) {
    return (slot: null, probe: const WindowsHelloProbe());
  }
  return (slot: null, probe: null);
}
