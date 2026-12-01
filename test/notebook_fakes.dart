import 'package:locket/features/daftarche/secret_vault.dart';

/// In-memory fake of [SecretVault] for tests. No platform channels.
/// Can be told to fail the next writes, so migration and save aborts
/// can be tested (R-054).
class InMemorySecretVault implements SecretVault {
  final Map<String, String> values = {};

  /// When true, every write throws [SecretStorageException], as if
  /// secure storage were unavailable.
  bool failWrites = false;

  int writeCount = 0;

  @override
  Future<void> write(String key, String value) async {
    writeCount++;
    if (failWrites) {
      throw SecretStorageException('write', key);
    }
    values[key] = value;
  }

  @override
  Future<String?> read(String key) async {
    return values[key];
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<Map<String, String>> readAll() async {
    return Map<String, String>.of(values);
  }
}
