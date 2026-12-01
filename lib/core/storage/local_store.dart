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
  Future<void> saveList(String key, List<Map<String, dynamic>> value);
  Future<String?> loadString(String key);
  Future<void> saveString(String key, String value);
  Future<void> remove(String key);
  Future<List<String>> loadStringList(String key);
  Future<void> saveStringList(String key, List<String> value);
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
  Future<void> saveList(String key, List<Map<String, dynamic>> value) async {
    try {
      final prefs = await _prefs();
      await prefs?.setString(key, jsonEncode(value));
    } catch (_) {
      // Local persistence is best effort; the in-memory list stays usable.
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
  Future<void> saveStringList(String key, List<String> value) async {
    try {
      final prefs = await _prefs();
      await prefs?.setStringList(key, value);
    } catch (_) {
      // Best effort only.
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
  Future<void> saveString(String key, String value) async {
    try {
      final prefs = await _prefs();
      await prefs?.setString(key, value);
    } catch (_) {
      // Best effort only.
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
