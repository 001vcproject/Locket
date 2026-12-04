import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart';

import 'authenticator_models.dart';
import 'totp.dart';

/// Encrypted Authenticator backup (R-091, D-089).
///
/// The pure, testable half of the backup flow: turning the owner's
/// accounts (including their TOTP secrets) into an encrypted file,
/// and turning such a file back into accounts. It never touches the
/// disk, the share sheet, or the store — the page calls
/// [shareFile] for handing the file to the owner and the
/// [AuthenticatorStore] for importing, so this service is unit
/// testable without platform plugins.
///
/// Format: the backup file is UTF-8 JSON with exactly these keys:
/// `version`, `salt_b64`, `iv_b64`, `ciphertext_b64` (all base64).
/// The ciphertext is AES-256-GCM over a JSON document holding the
/// full accounts including secrets. The key is PBKDF2-HMAC-SHA256
/// (100000 iterations, random 16-byte salt, 32 bytes), built from
/// the `crypto` package's HMAC — the package offers no PBKDF2 of its
/// own. A wrong password fails the GCM authentication tag, so
/// decryption throws and nothing is imported.
class AuthenticatorBackupService {
  const AuthenticatorBackupService();

  /// Backup file format version. Files with another version are
  /// refused on import.
  static const int backupVersion = 1;

  /// Minimum backup password length (D-089). Enforced by
  /// [validateNewPassword]; the password itself is never stored.
  static const int minPasswordLength = 8;

  /// PBKDF2 iterations (D-089): 100000, the same cost as the PIN
  /// hash (D-056), so one password guess costs the same here.
  static const int pbkdf2Iterations = 100000;

  /// PBKDF2 salt length in bytes (D-089): 16, random per backup.
  static const int saltLength = 16;

  /// Derived key length in bytes: 32, for AES-256.
  static const int keyLength = 32;

  /// GCM nonce length in bytes: 12, random per backup.
  static const int ivLength = 12;

  /// File name for a backup made now, for example
  /// `locket-authenticator-backup-20261204.json`. The date is the
  /// local date, digits only, so the name is safe on both platforms.
  static String backupFileName([DateTime? now]) {
    final date = now ?? DateTime.now();
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return 'locket-authenticator-backup-$y$m$d.json';
  }

  /// Validates a new backup password (entered twice). Returns null
  /// when the password is acceptable, otherwise the failure reason;
  /// the caller maps it to a localized message.
  static PasswordValidation validateNewPassword(
    String password,
    String repeat,
  ) {
    if (password.isEmpty || repeat.isEmpty) {
      return PasswordValidation.empty;
    }
    if (password.length < minPasswordLength) {
      return PasswordValidation.tooShort;
    }
    if (password != repeat) {
      return PasswordValidation.mismatch;
    }
    return PasswordValidation.ok;
  }

  /// Encrypts [accounts] under [password] and returns the backup
  /// file bytes (UTF-8 JSON envelope). The plaintext JSON — the
  /// accounts including their secrets — exists only in memory and
  /// is never written anywhere by this method.
  List<int> encryptBackup({
    required List<AuthenticatorBackupAccount> accounts,
    required String password,
  }) {
    final plain = jsonEncode({
      'version': backupVersion,
      'accounts': accounts.map((a) => a.toJson()).toList(),
    });
    final salt = _randomBytes(saltLength);
    final key = _deriveKey(password: password, salt: salt);
    final iv = IV.fromSecureRandom(ivLength);
    final encrypter = Encrypter(
      AES(Key(Uint8List.fromList(key)), mode: AESMode.gcm),
    );
    final encrypted = encrypter.encryptBytes(utf8.encode(plain), iv: iv);
    final envelope = {
      'version': backupVersion,
      'salt_b64': base64Encode(salt),
      'iv_b64': base64Encode(iv.bytes),
      'ciphertext_b64': base64Encode(encrypted.bytes),
    };
    return utf8.encode(jsonEncode(envelope));
  }

  /// Decrypts backup file [bytes] with [password] and returns the
  /// accounts it holds. All-or-nothing: a wrong password, a damaged
  /// file, an unknown version, or one invalid entry throws
  /// [AuthenticatorBackupException] and returns nothing, so the
  /// caller can never import a half-decrypted backup.
  List<AuthenticatorBackupAccount> decryptBackup({
    required List<int> bytes,
    required String password,
  }) {
    try {
      final envelope = jsonDecode(utf8.decode(bytes));
      if (envelope is! Map<String, dynamic>) {
        throw const AuthenticatorBackupException();
      }
      if (envelope['version'] != backupVersion) {
        throw const AuthenticatorBackupException();
      }
      final salt = base64Decode(envelope['salt_b64'] as String);
      final ivBytes = base64Decode(envelope['iv_b64'] as String);
      final cipherBytes =
          base64Decode(envelope['ciphertext_b64'] as String);
      if (salt.length != saltLength || ivBytes.length != ivLength) {
        throw const AuthenticatorBackupException();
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
      if (plain is! Map<String, dynamic>) {
        throw const AuthenticatorBackupException();
      }
      if (plain['version'] != backupVersion) {
        throw const AuthenticatorBackupException();
      }
      final rawAccounts = plain['accounts'];
      if (rawAccounts is! List) {
        throw const AuthenticatorBackupException();
      }
      return rawAccounts
          .map(
            (entry) => AuthenticatorBackupAccount.fromJson(
              entry as Map<String, dynamic>,
            ),
          )
          .toList();
    } on AuthenticatorBackupException {
      rethrow;
    } catch (_) {
      // Every failure — bad base64, bad JSON, a failed GCM tag, an
      // invalid secret — is the same outcome for the owner: this
      // file cannot be opened with this password.
      throw const AuthenticatorBackupException();
    }
  }

  /// PBKDF2-HMAC-SHA256, built from the `crypto` package (it offers
  /// no PBKDF2 of its own). Standard construction: block index as a
  /// big-endian 32-bit word, U1 over salt || block, then XOR the
  /// iterated HMACs.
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

/// Why a new backup password was rejected, so the UI can show the
/// matching localized message.
enum PasswordValidation {
  /// Acceptable.
  ok,

  /// Empty password or empty repeat.
  empty,

  /// Shorter than [AuthenticatorBackupService.minPasswordLength].
  tooShort,

  /// The two entries differ.
  mismatch,
}

/// One Authenticator account with its secret, as carried inside a
/// backup file. This is the only place an account and its secret
/// travel together in one JSON object; the pair exists only in
/// memory and inside the encrypted backup bytes, never on disk in
/// plaintext.
class AuthenticatorBackupAccount {
  const AuthenticatorBackupAccount({
    required this.account,
    required this.secret,
  });

  final AuthenticatorAccount account;

  /// The TOTP secret as entered by the owner (base32 text).
  final String secret;

  Map<String, dynamic> toJson() {
    return {
      'account': account.toJson(),
      'secret': secret,
    };
  }

  /// Parses one backup entry. Throws [AuthenticatorBackupException]
  /// (via the caller's catch-all) for a missing id, a missing or
  /// empty secret, or a secret that is not valid base32 — a damaged
  /// entry must fail the whole import, never import half an account.
  /// The TOTP settings are validated the same way by
  /// [AuthenticatorAccount.fromJson]: an unknown algorithm, digits
  /// other than 6 or 8, or a period outside 1..86400 refuses the
  /// whole import (S-M01).
  factory AuthenticatorBackupAccount.fromJson(Map<String, dynamic> json) {
    final accountJson = json['account'];
    if (accountJson is! Map<String, dynamic>) {
      throw const AuthenticatorBackupException();
    }
    final account = AuthenticatorAccount.fromJson(accountJson);
    if (account.id.isEmpty) {
      throw const AuthenticatorBackupException();
    }
    final secret = json['secret'];
    if (secret is! String || secret.isEmpty) {
      throw const AuthenticatorBackupException();
    }
    // Validates the secret now, while the import can still be
    // refused as a whole.
    decodeBase32(secret);
    return AuthenticatorBackupAccount(account: account, secret: secret);
  }
}

/// Thrown when a backup file cannot be opened: wrong password,
/// damaged file, unknown version, or an invalid entry. Deliberately
/// carries no detail — the owner sees one message for all of these,
/// and no detail (or plaintext) is ever logged.
class AuthenticatorBackupException implements Exception {
  const AuthenticatorBackupException();

  @override
  String toString() => 'AuthenticatorBackupException: backup unreadable';
}
