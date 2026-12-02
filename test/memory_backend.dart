import 'package:locket/core/storage/local_store.dart';

/// In-memory fake of [LedgerBackend] for ledger tests. No
/// SharedPreferences, no platform channels.
///
/// Save methods report real success so ledger reliability logic (an SMS
/// must never be marked processed after a failed storage write) is
/// testable. Tests can inject failures per storage key through
/// [failingKeys] or fail every save with [failAllSaves].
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

  @override
  Future<List<Map<String, dynamic>>> loadList(String key) async {
    return List<Map<String, dynamic>>.of(lists[key] ?? []);
  }

  @override
  Future<bool> saveList(String key, List<Map<String, dynamic>> value) async {
    if (_shouldFail(key)) {
      return false;
    }
    lists[key] = List<Map<String, dynamic>>.of(value);
    return true;
  }

  @override
  Future<String?> loadString(String key) async {
    return strings[key];
  }

  @override
  Future<bool> saveString(String key, String value) async {
    if (_shouldFail(key)) {
      return false;
    }
    strings[key] = value;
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

  @override
  Future<bool> saveStringList(String key, List<String> value) async {
    if (_shouldFail(key)) {
      return false;
    }
    stringLists[key] = List<String>.of(value);
    return true;
  }
}
