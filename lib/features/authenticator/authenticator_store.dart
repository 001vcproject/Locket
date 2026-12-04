import '../../core/storage/local_store.dart';
import '../daftarche/secret_vault.dart';
import 'authenticator_backup.dart';
import 'authenticator_models.dart';
import 'totp.dart';

/// Storage for the Authenticator section (R-059).
///
/// Two layers, exactly like the Notebook (D-027):
///
/// 1. The JSON structure store ([LedgerBackend], SharedPreferences in
///    production) holds only non-secret data: issuer, account name,
///    algorithm, digits and period. A secret value never appears here.
/// 2. The secret vault ([SecretVault], flutter_secure_storage in
///    production) holds every TOTP secret. Secrets are encrypted at
///    rest by the platform (Android Keystore, Windows Credential
///    Manager/DPAPI) and are read only when a code must be generated.
///
/// Authenticator accounts are synchronized since R-070 (D-044):
/// the sync repository reads the authenticator structure key and the
/// account secrets from the vault, and replicates both through the
/// same offline-first engine as the rest of the owner's data, so an
/// account added on the phone appears on Windows after sync. The
/// secrets stay in the vault on each device too — sync is an
/// additional path, not a replacement — and they are never logged.
class AuthenticatorStore {
  AuthenticatorStore({LedgerBackend? backend, SecretVault? vault})
      : _backend = backend ?? JsonStore(),
        _vault = vault ?? SecureSecretVault();

  final LedgerBackend _backend;
  final SecretVault _vault;

  /// Structure key (non-secret JSON in SharedPreferences).
  static const String accountsKey = 'authenticator_accounts_v1';

  /// Secret vault key prefix. The suffix is the account id, which is
  /// a storage address, not a secret.
  static const String accountSecretPrefix = 'locket_authenticator_';

  String accountSecretKey(String accountId) =>
      '$accountSecretPrefix$accountId';

  Future<List<AuthenticatorAccount>> loadAccounts() async {
    final list = await _backend.loadList(accountsKey);
    final accounts = list.map(AuthenticatorAccount.fromJson).toList();
    // An account with an empty id is corruption, not an empty row:
    // the id is the sync row id and the vault address of its secret
    // (R3-C01, same fail-closed rule as ledger documents, C-S05).
    if (accounts.any((a) => a.id.isEmpty)) {
      throw CorruptStoreException(accountsKey);
    }
    return accounts;
  }

  /// Reads the stored secret of an account, or null when none is
  /// stored or the vault could not be read.
  Future<String?> readSecret(String accountId) async {
    return _vault.read(accountSecretKey(accountId));
  }

  /// Adds an account. The secret is written to the vault and read
  /// back for verification before the structure is saved; when the
  /// structure save fails, the just-written secret is deleted again
  /// so a retry starts clean. Throws [AuthenticatorStructureException]
  /// when the structure could not be saved, and [TotpException] for
  /// an invalid secret, digits other than 6 or 8, or a period outside
  /// 1..86400.
  Future<AuthenticatorAccount> addAccount({
    required String issuer,
    required String accountName,
    required String secretText,
    TotpAlgorithm algorithm = TotpAlgorithm.sha1,
    int digits = 6,
    int period = 30,
  }) async {
    // Validate the secret before anything is written.
    decodeBase32(secretText);
    _validateTotpSettings(digits, period);
    final accounts = await loadAccounts();
    final now = DateTime.now().millisecondsSinceEpoch;
    final account = AuthenticatorAccount(
      id: newAuthenticatorId(),
      issuer: issuer.trim(),
      accountName: accountName.trim(),
      algorithm: algorithm,
      digits: digits,
      period: period,
      updatedAtMillis: now,
      // The secret is set now: record its own change time so the
      // sync can order secret edits apart from metadata edits
      // (R-070).
      secretUpdatedAtMillis: now,
    );
    final key = accountSecretKey(account.id);
    await _writeSecret(account.id, secretText.trim());
    try {
      await _saveAccounts([...accounts, account]);
    } catch (_) {
      // The structure never landed: drop the orphaned secret so a
      // retry starts clean, then report the failure.
      try {
        await _vault.delete(key);
      } catch (_) {
        // Best effort; the orphan is unreachable without an account.
      }
      rethrow;
    }
    return account;
  }

  /// Adds an account from a parsed otpauth:// URI (scanned QR code).
  Future<AuthenticatorAccount> addFromOtpauth(OtpauthAccount parsed) {
    return addAccount(
      issuer: parsed.issuer,
      accountName: parsed.accountName,
      secretText: parsed.secretText,
      algorithm: parsed.config.algorithm,
      digits: parsed.config.digits,
      period: parsed.config.period,
    );
  }

  /// Updates an account's metadata. [secretText] semantics: null
  /// keeps the stored secret, a non-empty string replaces it (the
  /// secret is validated before anything is written).
  Future<void> updateAccount({
    required String id,
    String? issuer,
    String? accountName,
    TotpAlgorithm? algorithm,
    int? digits,
    int? period,
    String? secretText,
  }) async {
    if (secretText != null && secretText.trim().isNotEmpty) {
      decodeBase32(secretText);
    }
    final accounts = await loadAccounts();
    final index = accounts.indexWhere((a) => a.id == id);
    if (index < 0) {
      return;
    }
    // The merged settings must still be valid TOTP settings: a bad
    // digits or period value must fail here, not land in the store
    // and crash the Authenticator tab later.
    _validateTotpSettings(
      digits ?? accounts[index].digits,
      period ?? accounts[index].period,
    );
    var updated = accounts[index];
    if (issuer != null) {
      updated = updated.copyWith(issuer: issuer.trim());
    }
    if (accountName != null) {
      updated = updated.copyWith(accountName: accountName.trim());
    }
    if (algorithm != null) {
      updated = updated.copyWith(algorithm: algorithm);
    }
    if (digits != null) {
      updated = updated.copyWith(digits: digits);
    }
    if (period != null) {
      updated = updated.copyWith(period: period);
    }
    if (secretText != null && secretText.trim().isNotEmpty) {
      await _writeSecret(id, secretText.trim());
      // The secret changed now: record its own change time, apart
      // from the metadata edit time (R-070).
      updated = updated.copyWith(
        secretUpdatedAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
    }
    updated = updated.copyWith(
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    final next = [...accounts]..[index] = updated;
    await _saveAccounts(next);
  }

  /// Deletes an account and its stored secret.
  Future<void> deleteAccount(String id) async {
    final accounts =
        (await loadAccounts()).where((a) => a.id != id).toList();
    await _saveAccounts(accounts);
    await _vault.delete(accountSecretKey(id));
  }

  /// Loads every account together with its secret, for the encrypted
  /// backup (R-091). Every stored account holds a secret, so one
  /// that cannot be read is a failed backup, not an account to skip:
  /// throwing [SecretStorageException] here makes the backup fail
  /// loudly instead of handing the owner a file that looks complete
  /// but is silently missing accounts (S-S08). The page reports the
  /// failure instead of sharing a partial backup.
  Future<List<AuthenticatorBackupAccount>> exportAccounts() async {
    final accounts = await loadAccounts();
    final out = <AuthenticatorBackupAccount>[];
    for (final account in accounts) {
      final secret = await readSecret(account.id);
      if (secret == null || secret.isEmpty) {
        throw SecretStorageException(
          'read',
          accountSecretKey(account.id),
        );
      }
      out.add(AuthenticatorBackupAccount(account: account, secret: secret));
    }
    return out;
  }

  /// Imports backup entries, merging by account id (R-091, D-089):
  /// entries whose id already exists on this device are skipped,
  /// new ones are added with their backup id kept, so importing the
  /// same backup twice is a no-op. Returns how many were added and
  /// how many were skipped.
  ///
  /// All-or-nothing on validation: every new secret is validated
  /// before anything is written, so one bad entry imports nothing.
  /// The TOTP settings are validated the same way: a backup entry
  /// with digits other than 6 or 8 or a period outside 1..86400 is
  /// refused instead of landing in the store. When the structure save
  /// then fails, the just-written secrets are deleted again, exactly
  /// like [addAccount].
  Future<({int added, int skipped})> importAccounts(
    List<AuthenticatorBackupAccount> entries,
  ) async {
    final accounts = await loadAccounts();
    final existingIds = accounts.map((a) => a.id).toSet();
    final fresh =
        entries.where((e) => !existingIds.contains(e.account.id)).toList();
    final skipped = entries.length - fresh.length;
    for (final entry in fresh) {
      // Validates before any write, so a bad entry aborts the
      // whole import instead of a partial one.
      decodeBase32(entry.secret);
      _validateTotpSettings(entry.account.digits, entry.account.period);
    }
    final writtenKeys = <String>[];
    try {
      for (final entry in fresh) {
        await _writeSecret(entry.account.id, entry.secret);
        writtenKeys.add(accountSecretKey(entry.account.id));
      }
      await _saveAccounts([
        ...accounts,
        ...fresh.map((e) => e.account),
      ]);
    } catch (_) {
      for (final key in writtenKeys) {
        try {
          await _vault.delete(key);
        } catch (_) {
          // Best effort; the orphan is unreachable without an
          // account.
        }
      }
      rethrow;
    }
    return (added: fresh.length, skipped: skipped);
  }

  /// Fails closed ([TotpException]) for TOTP settings no real
  /// authenticator would accept: digits other than 6 or 8, or a
  /// period outside 1..86400. Applied at every write boundary
  /// (add, update, backup import) so a bad value can never land in
  /// the store and crash code generation later.
  static void _validateTotpSettings(int digits, int period) {
    if (!isValidTotpDigits(digits)) {
      throw TotpException('Unsupported TOTP digits: $digits');
    }
    if (!isValidTotpPeriod(period)) {
      throw TotpException('Invalid TOTP period: $period');
    }
  }

  Future<void> _writeSecret(String id, String value) async {    final key = accountSecretKey(id);
    await _vault.write(key, value);
    final readBack = await _vault.read(key);
    if (readBack != value) {
      throw SecretStorageException('verify write', key);
    }
  }

  Future<void> _saveAccounts(List<AuthenticatorAccount> accounts) async {
    final saved = await _backend.saveList(
      accountsKey,
      accounts.map((a) => a.toJson()).toList(),
    );
    if (!saved) {
      throw AuthenticatorStructureException(
        'authenticator accounts could not be saved',
      );
    }
  }
}

/// Thrown when an authenticator structure write did not reach
/// storage. The caller must report the failure instead of acting as
/// if the account was saved.
class AuthenticatorStructureException implements Exception {
  AuthenticatorStructureException(this.message);

  final String message;

  @override
  String toString() => 'AuthenticatorStructureException: $message';
}
