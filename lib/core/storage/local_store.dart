import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small JSON store on top of SharedPreferences for local lists and strings.
/// Every read/write is guarded so a missing platform implementation can
/// never crash the app; failures fall back to empty defaults.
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
  Future<void> remove(String key);
  Future<List<String>> loadStringList(String key);

  /// See [saveList]; same success contract for string lists.
  Future<bool> saveStringList(String key, List<String> value);
}

class JsonStore implements LedgerBackend {
  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> loadList(String key) async {
    try {
      final prefs = await _prefs();
      final raw = prefs?.getString(key);
      if (raw == null || raw.isEmpty) {
        return [];
      }
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<bool> saveList(String key, List<Map<String, dynamic>> value) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) {
        return false;
      }
      return await prefs.setString(key, jsonEncode(value)) == true;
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
      return prefs?.getStringList(key) ?? [];
    } catch (_) {
      return [];
    }
  }

  @override
  Future<bool> saveStringList(String key, List<String> value) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) {
        return false;
      }
      return await prefs.setStringList(key, value) == true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> loadString(String key) async {
    try {
      final prefs = await _prefs();
      return prefs?.getString(key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<bool> saveString(String key, String value) async {
    try {
      final prefs = await _prefs();
      if (prefs == null) {
        return false;
      }
      return await prefs.setString(key, value) == true;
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
