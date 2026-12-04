import 'dart:convert';

import 'package:locket/core/storage/local_store.dart';

/// In-memory fake of [LedgerBackend] for ledger tests. No
/// SharedPreferences, no platform channels.
///
/// Save methods report real success so ledger reliability logic (an SMS
/// must never be marked processed after a failed storage write) is
/// testable. Tests can inject failures per storage key through
/// [failingKeys] or fail every save with [failAllSaves].
///
/// The fake mirrors the production store: a list and its JSON string
/// are the same value under one key, so a list saved with [saveList]
/// is readable with [loadString] and a JSON string saved with
/// [saveString] is readable with [loadList]. Tests may still poke
/// [lists] and [strings] directly; the accessors keep both views in
/// sync, so a direct assignment is visible through the other view
/// too.
class MemoryBackend implements LedgerBackend {
  final Map<String, List<Map<String, dynamic>>> lists = {};
  final Map<String, String> strings = {};
  final Map<String, List<String>> stringLists = {};

  /// Storage keys whose saves must fail (simulating a broken
  /// platform storage). Cleared per test as needed.
  final Set<String> failingKeys = {};

  /// When true, every save fails regardless of key.
  bool failAllSaves = false;

  bool _shouldFail(String key) => failAllSaves || failingKeys.contains(key);

  List<Map<String, dynamic>>? _decodeList(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return null;
      }
      return decoded
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<Map<String, dynamic>>> loadList(String key) async {
    final stored = lists[key];
    if (stored != null) {
      return List<Map<String, dynamic>>.of(stored);
    }
    final raw = strings[key];
    if (raw != null) {
      final decoded = _decodeList(raw);
      if (decoded == null) {
        throw CorruptStoreException(key);
      }
      return decoded;
    }
    return [];
  }

  @override
  Future<bool> saveList(String key, List<Map<String, dynamic>> value) async {
    if (_shouldFail(key)) {
      return false;
    }
    lists[key] = List<Map<String, dynamic>>.of(value);
    strings[key] = jsonEncode(value);
    return true;
  }

  @override
  Future<String?> loadString(String key) async {
    final stored = strings[key];
    if (stored != null) {
      return stored;
    }
    final list = lists[key];
    if (list != null) {
      return jsonEncode(list);
    }
    return null;
  }

  /// Strict read (R4-S1): the in-memory fake never loses a key, so
  /// the strict read is the same as the lenient one here. Tests that
  /// need an unreadable mirror override this (see
  /// audit_r077_round4_test.dart).
  @override
  Future<String?> loadStringStrict(String key) => loadString(key);

  @override
  Future<bool> saveString(String key, String value) async {
    if (_shouldFail(key)) {
      return false;
    }
    strings[key] = value;
    final decoded = _decodeList(value);
    if (decoded != null) {
      lists[key] = decoded;
    } else {
      lists.remove(key);
    }
    return true;
  }

  @override
  Future<void> remove(String key) async {
    strings.remove(key);
    lists.remove(key);
    stringLists.remove(key);
  }

  @override
  Future<List<String>> loadStringList(String key) async {
    return List<String>.of(stringLists[key] ?? []);
  }

  /// Strict read: the in-memory fake never loses an entry, so the
  /// strict read is the same as the lenient one here. Tests that
  /// need an unreadable string list override this.
  @override
  Future<List<String>> loadStringListStrict(String key) =>
      loadStringList(key);

  @override
  Future<bool> saveStringList(String key, List<String> value) async {
    if (_shouldFail(key)) {
      return false;
    }
    stringLists[key] = List<String>.of(value);
    return true;
  }
}
