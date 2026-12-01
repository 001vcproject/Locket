import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';

class DaftarcheEntry {
  DaftarcheEntry({
    required this.service,
    required this.username,
    required this.password,
    required this.token,
    required this.notes,
  });

  final String service;
  final String username;
  final String password;
  final String token;
  final String notes;

  factory DaftarcheEntry.fromJson(Map<String, dynamic> json) {
    return DaftarcheEntry(
      service: json['service'] as String? ?? '',
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      token: json['token'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'service': service,
      'username': username,
      'password': password,
      'token': token,
      'notes': notes,
    };
  }

  DaftarcheEntry copyWith({
    String? service,
    String? username,
    String? password,
    String? token,
    String? notes,
  }) {
    return DaftarcheEntry(
      service: service ?? this.service,
      username: username ?? this.username,
      password: password ?? this.password,
      token: token ?? this.token,
      notes: notes ?? this.notes,
    );
  }
}

/// Local CRUD for Daftarche entries (service, email/username, password,
/// token, notes), stored as JSON in SharedPreferences under key
/// 'daftarche_entries'. Passwords are masked by default with an eye
/// toggle, and a search field filters by service or username.
class DaftarchePage extends StatefulWidget {
  const DaftarchePage({super.key, required this.locale});

  final String locale;

  @override
  State<DaftarchePage> createState() => _DaftarchePageState();
}

class _DaftarchePageState extends State<DaftarchePage> {
  static const String _storeKey = 'daftarche_entries';

  final JsonStore _store = JsonStore();
  final TextEditingController _searchController = TextEditingController();
  List<DaftarcheEntry> _entries = [];
  String _query = '';
  final Set<int> _revealed = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final list = await _store.loadList(_storeKey);
    if (mounted) {
      setState(() {
        _entries = list.map(DaftarcheEntry.fromJson).toList();
      });
    }
  }

  Future<void> _save() async {
    await _store.saveList(
      _storeKey,
      _entries.map((e) => e.toJson()).toList(),
    );
  }

  List<DaftarcheEntry> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return _entries;
    }
    return _entries.where((entry) {
      return entry.service.toLowerCase().contains(query) ||
          entry.username.toLowerCase().contains(query);
    }).toList();
  }

  Future<void> _openEditDialog({DaftarcheEntry? existing, int? index}) async {
    final locale = widget.locale;
    final serviceController = TextEditingController(text: existing?.service ?? '');
    final usernameController =
        TextEditingController(text: existing?.username ?? '');
    final passwordController =
        TextEditingController(text: existing?.password ?? '');
    final tokenController = TextEditingController(text: existing?.token ?? '');
    final notesController = TextEditingController(text: existing?.notes ?? '');
    final updated = await showDialog<DaftarcheEntry>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(
            existing == null
                ? AppStrings.t('add', locale)
                : AppStrings.t('edit', locale),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: serviceController,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('service', locale),
                  ),
                ),
                TextField(
                  controller: usernameController,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('username', locale),
                  ),
                ),
                TextField(
                  controller: passwordController,
                  obscureText: true,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('password', locale),
                  ),
                ),
                TextField(
                  controller: tokenController,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('token', locale),
                  ),
                ),
                TextField(
                  controller: notesController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: AppStrings.t('notes', locale),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(AppStrings.t('cancel', locale)),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(
                  DaftarcheEntry(
                    service: serviceController.text.trim(),
                    username: usernameController.text.trim(),
                    password: passwordController.text,
                    token: tokenController.text.trim(),
                    notes: notesController.text.trim(),
                  ),
                );
              },
              child: Text(AppStrings.t('save', locale)),
            ),
          ],
        );
      },
    );
    serviceController.dispose();
    usernameController.dispose();
    passwordController.dispose();
    tokenController.dispose();
    notesController.dispose();
    if (updated != null) {
      setState(() {
        if (index == null) {
          _entries.add(updated);
        } else {
          _entries[index] = updated;
        }
      });
      _save();
    }
  }

  Future<void> _confirmDelete(int index) async {
    final locale = widget.locale;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(AppStrings.t('delete', locale)),
          content: Text(_entries[index].service),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(AppStrings.t('cancel', locale)),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(AppStrings.t('delete', locale)),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      setState(() {
        _entries.removeAt(index);
        _revealed.remove(index);
      });
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final filtered = _filtered;
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                labelText: AppStrings.t('search', locale),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: (value) {
                setState(() {
                  _query = value;
                });
              },
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(child: Text(AppStrings.t('noEntries', locale)))
                : ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, filteredIndex) {
                      final entry = filtered[filteredIndex];
                      final index = _entries.indexOf(entry);
                      final revealed = _revealed.contains(index);
                      return Card(
                        margin: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 6,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      entry.service,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.edit),
                                    tooltip: AppStrings.t('edit', locale),
                                    onPressed: () => _openEditDialog(
                                      existing: entry,
                                      index: index,
                                    ),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.delete),
                                    tooltip: AppStrings.t('delete', locale),
                                    onPressed: () => _confirmDelete(index),
                                  ),
                                ],
                              ),
                              if (entry.username.isNotEmpty)
                                Text(entry.username),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      revealed
                                          ? entry.password
                                          : '•' * entry.password.length,
                                    ),
                                  ),
                                  IconButton(
                                    icon: Icon(
                                      revealed
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                    ),
                                    tooltip: revealed
                                        ? AppStrings.t('hidePassword', locale)
                                        : AppStrings.t('showPassword', locale),
                                    onPressed: () {
                                      setState(() {
                                        if (revealed) {
                                          _revealed.remove(index);
                                        } else {
                                          _revealed.add(index);
                                        }
                                      });
                                    },
                                  ),
                                ],
                              ),
                              if (entry.token.isNotEmpty)
                                Text(
                                  '${AppStrings.t('token', locale)}: ${entry.token}',
                                ),
                              if (entry.notes.isNotEmpty) Text(entry.notes),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditDialog(),
        tooltip: AppStrings.t('add', locale),
        child: const Icon(Icons.add),
      ),
    );
  }
}
