import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small JSON store on top of SharedPreferences for local lists and strings.
/// Every read/write is guarded so a missing platform implementation can
/// never crash the app; failures fall back to empty defaults.
class JsonStore {
  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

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

  Future<void> saveList(String key, List<Map<String, dynamic>> value) async {
    try {
      final prefs = await _prefs();
      await prefs?.setString(key, jsonEncode(value));
    } catch (_) {
      // Local persistence is best effort; the in-memory list stays usable.
    }
  }

  Future<String?> loadString(String key) async {
    try {
      final prefs = await _prefs();
      return prefs?.getString(key);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveString(String key, String value) async {
    try {
      final prefs = await _prefs();
      await prefs?.setString(key, value);
    } catch (_) {
      // Best effort only.
    }
  }
}
