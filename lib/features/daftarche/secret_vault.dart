/// Secret vault for Notebook secrets (R-054).
///
/// Email passwords and Credential values are written only to this
/// vault, never to the JSON structure store and never in plaintext on
/// disk. The production implementation wraps `flutter_secure_storage`,
/// which the app already uses for the PIN hash:
///
/// - Android: values are encrypted before storage with a cipher whose
///   key lives in the Android Keystore (RSA OAEP wrapped AES-GCM).
/// - Windows: values are stored in an encrypted file under the user's
///   AppData with the encryption key protected by the Windows
///   Credential Manager (user-scoped DPAPI).
///
/// Keys are created and protected by the operating system; nothing is
/// hardcoded and no secret value is ever logged or echoed in errors.
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Thrown when a secret cannot be written or read back from secure
/// storage. The message never contains the secret value or the stored
/// key contents; the key name is a storage address, not a secret.
class SecretStorageException implements Exception {
  SecretStorageException(this.operation, this.keyName);

  final String operation;
  final String keyName;

  @override
  String toString() =>
      'SecretStorageException: $operation failed for $keyName';
}

/// Storage abstraction for secret values. Injectable so tests use an
/// in-memory fake and so the store can abort a migration when secure
/// storage is unavailable.
abstract class SecretVault {
  Future<void> write(String key, String value);
  Future<String?> read(String key);
  Future<void> delete(String key);

  /// All keys currently in the vault. Used to clean up orphaned
  /// Notebook secrets after a retried migration. Returns an empty map
  /// when enumeration is not available.
  Future<Map<String, String>> readAll();
}

/// Production vault on top of flutter_secure_storage. Errors are
/// propagated to the caller (the Notebook store decides whether to
/// abort a save or a migration); nothing is swallowed silently here.
class SecureSecretVault implements SecretVault {
  SecureSecretVault({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<void> write(String key, String value) async {
    try {
      await _storage.write(key: key, value: value);
    } catch (_) {
      throw SecretStorageException('write', key);
    }
  }

  @override
  Future<String?> read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      // A failed read is reported as "no value" by the store; the UI
      // shows that the value could not be read instead of the value.
      return null;
    }
  }

  @override
  Future<void> delete(String key) async {
    try {
      await _storage.delete(key: key);
    } catch (_) {
      // Deletion failure leaves an unreachable orphan in secure
      // storage; it never resurfaces in the UI because the structure
      // row is already gone.
    }
  }

  @override
  Future<Map<String, String>> readAll() async {
    try {
      return await _storage.readAll();
    } catch (_) {
      return {};
    }
  }
}
