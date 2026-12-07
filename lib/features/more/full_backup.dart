/// The encrypted full backup (R-119, Phase 4).
///
/// The standard export (data_export.dart) deliberately carries no
/// secret values, so "wipe and re-import" could not restore the
/// owner's Notebook passwords, Authenticator codes or card CVV2s.
/// This file adds the missing half: ONE password-encrypted file
/// that holds everything the export holds PLUS the secret values,
/// so export -> wipe -> restore reproduces the original exactly.
///
/// Crypto: the same scheme as the R-091 Authenticator backup
/// (D-089/D-152) — PBKDF2-HMAC-SHA256 (100000 iterations, random
/// 16-byte salt, 32-byte key) and AES-256-GCM (random 12-byte
/// nonce). A wrong password fails the GCM authentication tag, so
/// decryption throws before any plaintext exists and nothing is
/// restored. The file never holds plaintext secrets: every secret
/// value travels only inside the ciphertext, and the payload is
/// built in memory only.
///
/// Restore is all-or-nothing at the secret layer: every secret is
/// written to the vault and read back for verification BEFORE any
/// structure row is written (the Notebook migration's pendingSecrets
/// pattern), so a failing vault cannot leave a half-restored device.
/// Structure rows then merge by id through the standard
/// [DataImporter], so restore never deletes rows the file does not
/// mention.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';

import '../../core/storage/local_store.dart';
import '../accounting/cvv_store.dart';
import '../accounting/ledger_store.dart';
import '../authenticator/authenticator_store.dart';
import '../daftarche/notebook_store.dart';
import '../daftarche/secret_vault.dart';
import 'data_export.dart';

/// The file format marker and version.
const String kFullBackupFormat = 'locket-full-backup';
const int kFullBackupVersion = 1;

/// Thrown when a full-backup file cannot be opened: wrong password,
/// damaged file, unknown version, or an unreadable payload. Carries
/// no detail — the owner sees one message, nothing was restored.
class FullBackupException implements Exception {
  const FullBackupException();

  @override
  String toString() => 'FullBackupException: backup unreadable';
}

/// One secret value to restore, keyed exactly as the owning store
/// keys it (the key is a storage address, not a secret).
class FullBackupSecret {
  const FullBackupSecret({required this.key, required this.value});

  final String key;
  final String value;
}

/// The decrypted payload: the standard export document (v2 shape,
/// dues included) plus the secret values.
class FullBackupPayload {
  const FullBackupPayload({
    required this.document,
    required this.authenticatorSecrets,
    required this.notebookSecrets,
    required this.cvv2ByAccountId,
  });

  /// The standard export document (format locket-export, v2).
  final Map<String, dynamic> document;

  /// Authenticator TOTP secrets, one per account id.
  final Map<String, String> authenticatorSecrets;

  /// Notebook vault entries (profile passwords and credential
  /// values), keyed by their vault key.
  final List<FullBackupSecret> notebookSecrets;

  /// Card CVV2 values by account id (the owner's own encrypted
  /// file; R-119 restore-equals-original needs them).
  final Map<String, String> cvv2ByAccountId;

  /// How many secret values the restore will write (preview row).
  int get secretsCount =>
      authenticatorSecrets.length +
      notebookSecrets.length +
      cvv2ByAccountId.values.where((v) => v.isNotEmpty).length;
}

/// Builds the payload from the owner's stores, including the secret
/// values read from the vault. Throws when any store read fails:
/// a partial backup that looks complete is worse than no backup.
class FullBackupBuilder {
  FullBackupBuilder({LedgerBackend? backend, SecretVault? vault})
      : _backend = backend ?? JsonStore(),
        _vault = vault ?? SecureSecretVault(),
        _exporter = DataExporter(backend: backend),
        _notebookStore = NotebookStore(backend: backend),
        _authenticatorStore = AuthenticatorStore(backend: backend);

  final LedgerBackend _backend;
  final SecretVault _vault;
  final DataExporter _exporter;
  final NotebookStore _notebookStore;
  final AuthenticatorStore _authenticatorStore;

  /// Builds the plaintext payload. The secrets exist only in memory;
  /// the caller passes them straight into
  /// [FullBackupService.encryptPayload].
  Future<FullBackupPayload> build() async {
    final document = jsonDecode(
      utf8.decode(await _exporter.build()),
    );
    if (document is! Map<String, dynamic>) {
      throw const FullBackupException();
    }
    // Notebook secrets: profile passwords and credential values.
    final notebookSecrets = <FullBackupSecret>[];
    for (final profile in await _notebookStore.loadProfiles()) {
      final value = await _vault
          .read(_notebookStore.profileSecretKey(profile.id));
      if (value != null && value.isNotEmpty) {
        notebookSecrets.add(FullBackupSecret(
          key: _notebookStore.profileSecretKey(profile.id),
          value: value,
        ));
      }
    }
    for (final credential in await _notebookStore.loadCredentials()) {
      final value = await _vault
          .read(_notebookStore.credentialSecretKey(credential.id));
      if (value != null && value.isNotEmpty) {
        notebookSecrets.add(FullBackupSecret(
          key: _notebookStore.credentialSecretKey(credential.id),
          value: value,
        ));
      }
    }
    // Authenticator secrets, one per account.
    final authenticatorSecrets = <String, String>{};
    for (final account in await _authenticatorStore.loadAccounts()) {
      final secret = await _authenticatorStore.readSecret(account.id);
      if (secret != null && secret.isNotEmpty) {
        authenticatorSecrets[account.id] = secret;
      }
    }
    // Card CVV2s (R-063 vault entries, one per account).
    final cvvStore = CvvStore(vault: _vault);
    final cvv2 = <String, String>{};
    for (final account
        in await LedgerStore(backend: _backend).loadAccounts()) {
      final value = await cvvStore.read(account.id);
      if (value != null && value.isNotEmpty) {
        cvv2[account.id] = value;
      }
    }
    return FullBackupPayload(
      document: document,
      authenticatorSecrets: authenticatorSecrets,
      notebookSecrets: notebookSecrets,
      cvv2ByAccountId: cvv2,
    );
  }
}

/// The pure, testable half: encrypt a payload under a password and
/// decrypt such a file back. No disk, no share sheet, no store —
/// unit testable without a device (the D-089 pattern).
class FullBackupService {
  const FullBackupService();

  /// Minimum password length — the same bar the R-091 backup sets.
  static const int minPasswordLength = 8;

  /// PBKDF2 iterations: 100000, the same cost as the PIN hash and
  /// the R-091 backup.
  static const int pbkdf2Iterations = 100000;
  static const int saltLength = 16;
  static const int keyLength = 32;
  static const int ivLength = 12;

  /// File name for a backup made now, for example
  /// `locket-full-backup-20261207.json`. Latin digits only: a file
  /// name never localizes (R-064).
  static String backupFileName([DateTime? now]) {
    final date = now ?? DateTime.now();
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return 'locket-full-backup-$y$m$d.json';
  }

  /// Validates a new backup password the same way R-091 does:
  /// non-empty, at least [minPasswordLength], entries matching.
  static String? validateNewPassword(String password, String repeat) {
    if (password.isEmpty || repeat.isEmpty) {
      return 'empty';
    }
    if (password.length < minPasswordLength) {
      return 'short';
    }
    if (password != repeat) {
      return 'mismatch';
    }
    return null;
  }

  /// Encrypts [payload] under [password] and returns the file bytes.
  /// The plaintext exists only in memory; nothing here touches disk.
  List<int> encryptPayload({
    required FullBackupPayload payload,
    required String password,
  }) {
    final plain = jsonEncode({
      'format': kFullBackupFormat,
      'version': kFullBackupVersion,
      'data': payload.document,
      'authenticatorSecrets': [
        for (final entry in payload.authenticatorSecrets.entries)
          {'id': entry.key, 'secret': entry.value},
      ],
      'notebookSecrets': [
        for (final s in payload.notebookSecrets)
          {'key': s.key, 'value': s.value},
      ],
      'cvv2': payload.cvv2ByAccountId,
    });
    final salt = _randomBytes(saltLength);
    final key = _deriveKey(password: password, salt: salt);
    final iv = IV.fromSecureRandom(ivLength);
    final encrypter = Encrypter(
      AES(Key(Uint8List.fromList(key)), mode: AESMode.gcm),
    );
    final encrypted = encrypter.encryptBytes(utf8.encode(plain), iv: iv);
    final envelope = {
      'format': kFullBackupFormat,
      'version': kFullBackupVersion,
      'salt_b64': base64Encode(salt),
      'iv_b64': base64Encode(iv.bytes),
      'ciphertext_b64': base64Encode(encrypted.bytes),
    };
    return utf8.encode(jsonEncode(envelope));
  }

  /// Decrypts full-backup file [bytes] with [password]. A wrong
  /// password fails the GCM tag and throws before any plaintext is
  /// produced; every structural problem throws the same way, so the
  /// caller can never restore from a half-opened file.
  FullBackupPayload decryptPayload({
    required List<int> bytes,
    required String password,
  }) {
    try {
      final envelope = jsonDecode(utf8.decode(bytes));
      if (envelope is! Map<String, dynamic> ||
          envelope['format'] != kFullBackupFormat ||
          envelope['version'] != kFullBackupVersion) {
        throw const FullBackupException();
      }
      final salt = base64Decode(envelope['salt_b64'] as String);
      final ivBytes = base64Decode(envelope['iv_b64'] as String);
      final cipherBytes =
          base64Decode(envelope['ciphertext_b64'] as String);
      if (salt.length != saltLength || ivBytes.length != ivLength) {
        throw const FullBackupException();
      }
      final key = _deriveKey(password: password, salt: salt);
      final encrypter = Encrypter(
        AES(Key(Uint8List.fromList(key)), mode: AESMode.gcm),
      );
      // A wrong password fails the GCM authentication tag here and
      // throws, before any plaintext is produced.
      final plainBytes = encrypter.decryptBytes(
        Encrypted(Uint8List.fromList(cipherBytes)),
        iv: IV(Uint8List.fromList(ivBytes)),
      );
      final plain = jsonDecode(utf8.decode(plainBytes));
      if (plain is! Map<String, dynamic> ||
          plain['format'] != kFullBackupFormat ||
          plain['version'] != kFullBackupVersion) {
        throw const FullBackupException();
      }
      final data = plain['data'];
      if (data is! Map<String, dynamic>) {
        throw const FullBackupException();
      }
      final authSecrets = <String, String>{};
      final rawAuth = plain['authenticatorSecrets'];
      if (rawAuth is List) {
        for (final entry in rawAuth) {
          if (entry is! Map<String, dynamic>) {
            throw const FullBackupException();
          }
          final id = entry['id'];
          final secret = entry['secret'];
          if (id is! String || id.isEmpty || secret is! String) {
            throw const FullBackupException();
          }
          authSecrets[id] = secret;
        }
      }
      final notebookSecrets = <FullBackupSecret>[];
      final rawNotebook = plain['notebookSecrets'];
      if (rawNotebook is List) {
        for (final entry in rawNotebook) {
          if (entry is! Map<String, dynamic>) {
            throw const FullBackupException();
          }
          final key = entry['key'];
          final value = entry['value'];
          if (key is! String ||
              key.isEmpty ||
              value is! String ||
              value.isEmpty) {
            throw const FullBackupException();
          }
          notebookSecrets.add(
            FullBackupSecret(key: key, value: value),
          );
        }
      }
      final cvv2 = <String, String>{};
      final rawCvv = plain['cvv2'];
      if (rawCvv is Map) {
        rawCvv.forEach((key, value) {
          if (key is! String || value is! String) {
            throw const FullBackupException();
          }
          cvv2[key] = value;
        });
      }
      return FullBackupPayload(
        document: data,
        authenticatorSecrets: authSecrets,
        notebookSecrets: notebookSecrets,
        cvv2ByAccountId: cvv2,
      );
    } on FullBackupException {
      rethrow;
    } catch (_) {
      // Every failure — bad base64, bad JSON, a failed GCM tag — is
      // the same outcome: this file cannot be opened with this
      // password.
      throw const FullBackupException();
    }
  }

  /// Restores a decrypted payload to the stores (R-119): the secret
  /// values go to the vault FIRST, each verified by read-back, and a
  /// failure aborts before any structure row changes (all-or-
  /// nothing at the secret layer). Then the structure merges by id
  /// through the standard [DataImporter] — nothing is deleted.
  /// Returns the number of secret values written.
  Future<int> applyRestore({
    required FullBackupPayload payload,
    LedgerBackend? backend,
    SecretVault? vault,
  }) async {
    final resolvedBackend = backend ?? JsonStore();
    final resolvedVault = vault ?? SecureSecretVault();
    // 1. Secrets first, each verified by read-back (the migration
    //    pattern): a failing vault must not leave a half-restored
    //    device. CVV2 entries go through CvvStore, which verifies
    //    its own write and validates the shape.
    var written = 0;
    for (final secret in payload.notebookSecrets) {
      await resolvedVault.write(secret.key, secret.value);
      final readBack = await resolvedVault.read(secret.key);
      if (readBack != secret.value) {
        throw const FullBackupException();
      }
      written++;
    }
    String authKeyOf(String id) =>
        '${AuthenticatorStore.accountSecretPrefix}$id';
    for (final entry in payload.authenticatorSecrets.entries) {
      final key = authKeyOf(entry.key);
      await resolvedVault.write(key, entry.value);
      final readBack = await resolvedVault.read(key);
      if (readBack != entry.value) {
        throw const FullBackupException();
      }
      written++;
    }
    final cvvStore = CvvStore(vault: resolvedVault);
    for (final entry in payload.cvv2ByAccountId.entries) {
      if (entry.value.isEmpty) {
        continue;
      }
      await cvvStore.write(entry.key, entry.value);
      written++;
    }
    // 2. Structure rows merge by id through the standard importer:
    //    existing ids replaced, new ids added, nothing deleted.
    final documentBytes = utf8.encode(jsonEncode(payload.document));
    final importer = DataImporter(backend: resolvedBackend);
    final preview = importer.parse(documentBytes);
    await importer.apply(preview);
    return written;
  }

  /// PBKDF2-HMAC-SHA256, the same construction the R-091 backup
  /// uses (the `crypto` package offers no PBKDF2 of its own):
  /// block index as a big-endian 32-bit word, U1 over salt || block,
  /// then XOR the iterated HMACs. One derivation is ~100ms; the
  /// caller runs it off the frame it is on.
  static List<int> _deriveKey({
    required String password,
    required List<int> salt,
  }) {
    final hmac = Hmac(sha256, utf8.encode(password));
    const hashLength = 32;
    final blocks = (keyLength + hashLength - 1) ~/ hashLength;
    final out = BytesBuilder();
    for (var block = 1; block <= blocks; block++) {
      final indexBytes = Uint8List(4)
        ..buffer.asByteData().setUint32(0, block);
      var u = hmac.convert([...salt, ...indexBytes]).bytes;
      final t = Uint8List.fromList(u);
      for (var i = 1; i < pbkdf2Iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < t.length; j++) {
          t[j] ^= u[j];
        }
      }
      out.add(t);
    }
    return out.toBytes().sublist(0, keyLength);
  }

  static List<int> _randomBytes(int length) {
    final random = Random.secure();
    return List<int>.generate(length, (_) => random.nextInt(256));
  }
}
