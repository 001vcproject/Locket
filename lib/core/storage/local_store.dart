import 'dart:convert';
import 'dart:io' show Platform;

import 'package:encrypt/encrypt.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when a stored JSON list cannot be parsed or parses to the
/// wrong shape. Callers must treat this as corruption, never as an
/// empty list: a corrupt ledger read as empty plus one write would
/// permanently overwrite the real data (docs/audits/AUDIT_R077.md C-01).
/// Backend interface for JSON list/string storage. JsonStore is the real
/// implementation on top of SharedPreferences; tests inject an in-memory
/// fake instead, so ledger logic never depends on platform storage.
abstract class LedgerBackend {
  Future<List<Map<String, dynamic>>> loadList(String key);

  /// Persists a list and reports whether the write really reached the
  /// platform storage. Callers that must not lose data (the SMS
  /// processing ledger) rely on the return value: a false result means
  /// the write failed, so the caller can retry or refuse to mark work
  /// as done. Previously the save methods were best-effort void calls,
  /// which silently dropped data while callers believed it was stored.
  Future<bool> saveList(String key, List<Map<String, dynamic>> value);
  Future<String?> loadString(String key);
  Future<bool> saveString(String key, String value);

  /// Like [loadString], but a stored value that cannot be read back
  /// throws instead of reading as missing. The sync mirror uses this:
  /// a missing mirror means "never synced", while an unreadable one
  /// must fail the run instead of resurrecting deleted rows (R4-S1).
  /// The default implementation delegates to [loadString]; stores
  /// that can tell the two apart override it.
  Future<String?> loadStringStrict(String key) => loadString(key);
  Future<void> remove(String key);
  Future<List<String>> loadStringList(String key);

  /// Like [loadStringList], but a stored entry that cannot be read
  /// back throws [CorruptStoreException] instead of being silently
  /// dropped. The sync sender paths use this: a shortened sender
  /// list re-saved by sync would persist the loss (C-S08), so a
  /// vault failure there must fail the run instead. The default
  /// implementation delegates to [loadStringList]; stores that can
  /// tell the two apart override it.
  Future<List<String>> loadStringListStrict(String key) =>
      loadStringList(key);

  /// See [saveList]; same success contract for string lists.
  Future<bool> saveStringList(String key, List<String> value);
}

/// Thrown when a stored JSON list cannot be parsed or parses to the
/// wrong shape. Callers must treat this as corruption, never as an
/// empty list: a corrupt ledger read as empty plus one write would
/// permanently overwrite the real data (docs/audits/AUDIT_R077.md C-01).
class CorruptStoreException implements Exception {
  CorruptStoreException(this.key);

  final String key;

  @override
  String toString() => 'CorruptStoreException: stored list $key is unreadable';
}

class JsonStore implements LedgerBackend {
  /// On Windows the stored JSON is AES-256-GCM encrypted (S-S7); on
  /// Android it stays plaintext in the app-private sandbox, which
  /// other apps cannot read (and Auto Backup is off, D-057). The
  /// [encryptValues] override exists so tests can exercise the
  /// encrypted path on any host; production never passes it.
  JsonStore({
    bool? encryptValues,
    FlutterSecureStorage? secureStorage,
  })  : _encryptValues = encryptValues ?? Platform.isWindows,
        _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final bool _encryptValues;
  final FlutterSecureStorage _secureStorage;

  /// The encryption key's own storage key, in the platform vault
  /// (Android Keystore / Windows Credential Manager via DPAPI).
  static const _encKeyStorageKey = 'locket_local_enc_key';

  /// Prefix marking an encrypted value. Values without it are legacy
  /// plaintext: they still load, and the next save encrypts them.
  static const _encPrefix = 'enc1:';

  /// The cached encrypter for this store instance; the key is read
  /// from the vault once and then held in memory.
  Encrypter? _cachedEncrypter;

  Future<Encrypter> _encrypter() async {
    final cached = _cachedEncrypter;
    if (cached != null) {
      return cached;
    }
    var keyBase64 = await _secureStorage.read(key: _encKeyStorageKey);
    if (keyBase64 == null) {
      keyBase64 = Key.fromSecureRandom(32).base64;
      await _secureStorage.write(key: _encKeyStorageKey, value: keyBase64);
    }
    final encrypter =
        Encrypter(AES(Key.fromBase64(keyBase64), mode: AESMode.gcm));
    _cachedEncrypter = encrypter;
    return encrypter;
  }

  /// Returns the encrypter, or null if the vault cannot be reached
  /// in time. The wait is bounded: a save must never hang on the
  /// vault — a stalled platform call (no plugin answers the channel,
  /// as in a test host) would otherwise leave a fire-and-forget save
  /// unfinished while the caller already moved on, and a load would
  /// hang the page. Two seconds is generous for a local vault read;
  /// a slower vault is broken, and saving plaintext (the pre-S-S7
  /// state) beats losing the write.
  Future<Encrypter?> _encrypterOrNull() async {
    final cached = _cachedEncrypter;
    if (cached != null) {
      return cached;
    }
    try {
      return await _encrypter().timeout(const Duration(seconds: 2));
    } catch (_) {
      return null;
    }
  }

  Future<String> _maybeEncrypt(String plain) async {
    if (!_encryptValues) {
      return plain;
    }
    final encrypter = await _encrypterOrNull();
    if (encrypter == null) {
      // The vault is unavailable (a test host without the plugin, or
      // a locked Credential Manager): save the value as plaintext
      // rather than losing the write entirely. Plaintext on disk is
      // the pre-S-S7 state, not data loss; the next save with a
      // working vault encrypts it.
      return plain;
    }
    final iv = IV.fromSecureRandom(12);
    final encrypted = encrypter.encrypt(plain, iv: iv);
    return _encPrefix + base64Encode(iv.bytes + encrypted.bytes);
  }

  /// Decrypts a stored value. Plaintext (no prefix) passes through
  /// for the lazy migration; a prefixed value that does not decrypt
  /// is corruption, never plaintext.
  Future<String> _maybeDecrypt(String stored) async {
    if (!_encryptValues || !stored.startsWith(_encPrefix)) {
      return stored;
    }
    // Reads of an encrypted value with a dead vault fail closed
    // (there is no key to decrypt with) — never as garbage.
    final encrypter = await _encrypterOrNull();
    if (encrypter == null) {
      throw const FormatException('vault unavailable');
    }
    final bytes = base64Decode(stored.substring(_encPrefix.length));
    if (bytes.length <= 12) {
      throw const FormatException('encrypted value too short');
    }
    return encrypter.decrypt(
      Encrypted(bytes.sublist(12)),
      iv: IV(bytes.sublist(0, 12)),
    );
  }

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> loadList(String key) async {
    final prefs = await _prefs();
    final raw = prefs?.getString(key);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    // A stored value that cannot be parsed, or parses to the wrong
    // shape, is corruption — not an empty list. Throwing here keeps
    // every caller from overwriting real data with an empty list
    // (C-01); the sync path already throws the same way (D-035).
    // A prefixed value that fails to decrypt is corruption too.
    late final String text;
    try {
      text = await _maybeDecrypt(raw);
    } catch (_) {
      throw CorruptStoreException(key);
    }
    try {
      final decoded = jsonDecode(text);
      if (decoded is List) {
        // A non-map element is corruption, not a skippable entry:
        // silently dropping it would let a later save persist the
        // shortened list, and a damaged document would collapse onto
        // an empty id (C-S05).
        final out = <Map<String, dynamic>>[];
        for (final element in decoded) {
          if (element is! Map) {
            throw CorruptStoreException(key);
          }
          out.add(Map<String, dynamic>.from(element));
        }
        return out;
      }
    } catch (e) {
      if (e is CorruptStoreException) {
        rethrow;
      }
      throw CorruptStoreException(key);
    }
    throw CorruptStoreException(key);
  }

  @override
  Future<bool> saveList(String key, List<Map<String, dynamic>> value) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) {
        return false;
      }
      final stored = await _maybeEncrypt(jsonEncode(value));
      return await prefs.setString(key, stored) == true;
    } catch (_) {
      // The in-memory list stays usable, but the write failed; callers
      // that must not lose data check the return value.
      return false;
    }
  }

  @override
  Future<List<String>> loadStringList(String key) async {
    try {
      final prefs = await _prefs();
      final stored = prefs?.getStringList(key) ?? [];
      if (!_encryptValues) {
        return stored;
      }
      // A value that does not decrypt is dropped, never returned as
      // garbage; the rest of the list still loads. Callers that must
      // not persist a shortened list (sync) use
      // [loadStringListStrict] instead, which throws here.
      final out = <String>[];
      for (final item in stored) {
        try {
          out.add(await _maybeDecrypt(item));
        } catch (_) {
          // Skip the unreadable entry.
        }
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  /// Strict read (C-S08): unlike [loadStringList], a stored entry
  /// that does not decrypt throws [CorruptStoreException] instead of
  /// being silently dropped, so the sync sender paths fail the run
  /// instead of re-saving a shortened list and persisting the loss.
  @override
  Future<List<String>> loadStringListStrict(String key) async {
    final prefs = await _prefs();
    final stored = prefs?.getStringList(key) ?? [];
    if (!_encryptValues) {
      return stored;
    }
    final out = <String>[];
    for (final item in stored) {
      try {
        out.add(await _maybeDecrypt(item));
      } catch (_) {
        throw CorruptStoreException(key);
      }
    }
    return out;
  }

  @override
  Future<bool> saveStringList(String key, List<String> value) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) {
        return false;
      }
      final stored = <String>[];
      for (final item in value) {
        stored.add(await _maybeEncrypt(item));
      }
      return await prefs.setStringList(key, stored) == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> loadString(String key) async {
    try {
      final prefs = await _prefs();
      final raw = prefs?.getString(key);
      if (raw == null) {
        return null;
      }
      return await _maybeDecrypt(raw);
    } catch (_) {
      // An undecryptable value reads as missing, never as garbage.
      return null;
    }
  }

  /// Strict read (R4-S1): unlike [loadString], an undecryptable
  /// stored value throws [CorruptStoreException] instead of reading
  /// as missing, so the sync mirror can tell "never synced" apart
  /// from "stored but unreadable" — the second must fail the sync
  /// run instead of resurrecting deleted rows.
  @override
  Future<String?> loadStringStrict(String key) async {
    final prefs = await _prefs();
    final raw = prefs?.getString(key);
    if (raw == null) {
      return null;
    }
    try {
      return await _maybeDecrypt(raw);
    } catch (_) {
      throw CorruptStoreException(key);
    }
  }

  @override
  Future<bool> saveString(String key, String value) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) {
        return false;
      }
      final stored = await _maybeEncrypt(value);
      return await prefs.setString(key, stored) == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> remove(String key) async {
    try {
      final prefs = await _prefs();
      await prefs?.remove(key);
    } catch (_) {
      // Best effort only.
    }
  }
}
