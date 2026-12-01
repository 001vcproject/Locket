import 'package:locket/core/storage/local_store.dart';

/// In-memory fake of [LedgerBackend] for ledger tests. No
/// SharedPreferences, no platform channels.
class MemoryBackend implements LedgerBackend {
  final Map<String, List<Map<String, dynamic>>> lists = {};
  final Map<String, String> strings = {};
  final Map<String, List<String>> stringLists = {};

  @override
  Future<List<Map<String, dynamic>>> loadList(String key) async {
    return List<Map<String, dynamic>>.of(lists[key] ?? []);
  }

  @override
  Future<void> saveList(String key, List<Map<String, dynamic>> value) async {
    lists[key] = List<Map<String, dynamic>>.of(value);
  }

  @override
  Future<String?> loadString(String key) async {
    return strings[key];
  }

  @override
  Future<void> saveString(String key, String value) async {
    strings[key] = value;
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
  Future<void> saveStringList(String key, List<String> value) async {
    stringLists[key] = List<String>.of(value);
  }
}
