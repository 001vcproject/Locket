import '../daftarche/secret_vault.dart';

/// Secure storage for bank card CVV2 values (R-063).
///
/// A CVV2 is a secret: it lives only in the secret vault
/// ([SecretVault], flutter_secure_storage in production), never in the
/// plain JSON store that holds the rest of the account details, never
/// in a sync payload, and never in a log. The vault key is the
/// account id, which is a storage address, not a secret. The expiry
/// date is not a secret and lives with the account details in JSON.
class CvvStore {
  CvvStore({SecretVault? vault}) : _vault = vault ?? SecureSecretVault();

  final SecretVault _vault;

  /// Vault key prefix. The suffix is the bank account id.
  static const String keyPrefix = 'locket_cvv_';

  String keyFor(String accountId) => '$keyPrefix$accountId';

  /// Reads the stored CVV2 of an account, or null when none is stored
  /// or the vault could not be read.
  Future<String?> read(String accountId) {
    return _vault.read(keyFor(accountId));
  }

  /// Stores a CVV2 after writing it and reading it back for
  /// verification. An empty value deletes the stored CVV2. Throws
  /// [ArgumentError] for a value that is not 3 or 4 digits, and
  /// [SecretStorageException] when secure storage fails.
  Future<void> write(String accountId, String cvv) async {
    final key = keyFor(accountId);
    if (cvv.isEmpty) {
      await _vault.delete(key);
      return;
    }
    if (!RegExp(r'^\d{3,4}$').hasMatch(cvv)) {
      throw ArgumentError('CVV2 must be 3 or 4 digits');
    }
    await _vault.write(key, cvv);
    final readBack = await _vault.read(key);
    if (readBack != cvv) {
      throw SecretStorageException('write', key);
    }
  }

  /// Deletes the stored CVV2 of an account, if any.
  Future<void> delete(String accountId) {
    return _vault.delete(keyFor(accountId));
  }
}
