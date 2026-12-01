import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/edit_sheet.dart';
import '../../core/widgets/empty_state.dart';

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
/// toggle, values can be copied, and a search field filters by service
/// or username. Add and edit use a Material 3 bottom sheet.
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

  void _copy(String value, String copyLabel) {
    if (value.isEmpty) {
      return;
    }
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${AppStrings.t('copied', widget.locale)}: $copyLabel',
        ),
      ),
    );
  }

  Future<void> _openEditSheet({DaftarcheEntry? existing, int? index}) async {
    final updated = await showEditSheet<DaftarcheEntry>(
      context: context,
      builder: (_) => _DaftarcheEditSheet(
        existing: existing,
        locale: widget.locale,
      ),
    );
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
    final confirmed = await showDeleteConfirm(
      context: context,
      locale: widget.locale,
      itemName: _entries[index].service,
    );
    if (confirmed) {
      setState(() {
        _entries.removeAt(index);
        _revealed.remove(index);
      });
      _save();
    }
  }

  Widget _valueRow({
    required String value,
    required String copyTooltip,
    bool masked = false,
    bool revealToggle = false,
    required int entryIndex,
    required bool revealed,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final display = masked && !revealed ? '•' * value.length : value;
    return Row(
      children: [
        Expanded(
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              display.isEmpty
                  ? '··· ${AppStrings.t('notRegistered', widget.locale)}'
                  : display,
              style: AppTypography.bodyMedium.copyWith(
                color: display.isEmpty
                    ? scheme.onSurfaceVariant
                    : scheme.onSurface,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ),
        if (revealToggle)
          IconButton(
            icon: Icon(
              revealed ? Icons.visibility_off : Icons.visibility,
            ),
            tooltip: revealed
                ? AppStrings.t('hidePassword', widget.locale)
                : AppStrings.t('showPassword', widget.locale),
            onPressed: () {
              setState(() {
                if (revealed) {
                  _revealed.remove(entryIndex);
                } else {
                  _revealed.add(entryIndex);
                }
              });
            },
          ),
        IconButton(
          icon: const Icon(Icons.copy),
          tooltip: copyTooltip,
          onPressed: () => _copy(value, copyTooltip),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    final filtered = _filtered;
    final searching = _query.trim().isNotEmpty;
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.pagePadding,
              AppSpacing.pagePadding,
              AppSpacing.pagePadding,
              AppSpacing.sm,
            ),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: AppStrings.t('searchEntries', locale),
                prefixIcon: const Icon(Icons.search),
                suffixIcon: searching
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        tooltip: AppStrings.t('clearSearch', locale),
                        onPressed: () {
                          _searchController.clear();
                          setState(() {
                            _query = '';
                          });
                        },
                      )
                    : null,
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
                ? Center(
                    child: searching
                        ? EmptyState(
                            icon: Icons.search_off,
                            title: AppStrings.t('noResults', locale),
                            actionLabel:
                                AppStrings.t('clearSearch', locale),
                            onAction: () {
                              _searchController.clear();
                              setState(() {
                                _query = '';
                              });
                            },
                          )
                        : EmptyState(
                            icon: Icons.book,
                            title: AppStrings.t('noEntries', locale),
                            actionLabel: AppStrings.t('addEntry', locale),
                            onAction: () => _openEditSheet(),
                          ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.pagePadding,
                      AppSpacing.sm,
                      AppSpacing.pagePadding,
                      AppSpacing.pagePadding,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (context, filteredIndex) {
                      final entry = filtered[filteredIndex];
                      final index = _entries.indexOf(entry);
                      final revealed = _revealed.contains(index);
                      final initial = entry.service.isNotEmpty
                          ? entry.service.characters.first
                          : '?';
                      return Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.cardGap,
                        ),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(
                              AppSpacing.cardPadding,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 20,
                                      backgroundColor:
                                          scheme.secondaryContainer,
                                      child: Text(
                                        initial,
                                        style:
                                            AppTypography.titleMedium.copyWith(
                                          color:
                                              scheme.onSecondaryContainer,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.md),
                                    Expanded(
                                      child: Text(
                                        entry.service,
                                        style: AppTypography.titleMedium,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.edit),
                                      tooltip:
                                          AppStrings.t('edit', locale),
                                      onPressed: () => _openEditSheet(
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
                                if (entry.username.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  _valueRow(
                                    value: entry.username,
                                    copyTooltip: AppStrings.t(
                                      'copyUsername',
                                      locale,
                                    ),
                                    entryIndex: index,
                                    revealed: revealed,
                                  ),
                                ],
                                const SizedBox(height: AppSpacing.xs),
                                _valueRow(
                                  value: entry.password,
                                  copyTooltip: AppStrings.t(
                                    'copyPassword',
                                    locale,
                                  ),
                                  masked: true,
                                  revealToggle: true,
                                  entryIndex: index,
                                  revealed: revealed,
                                ),
                                if (entry.token.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Row(
                                    children: [
                                      Text(
                                        '${AppStrings.t('token', locale)}: ',
                                        style:
                                            AppTypography.bodyMedium.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                      Expanded(
                                        child: _valueRow(
                                          value: entry.token,
                                          copyTooltip: AppStrings.t(
                                            'copyToken',
                                            locale,
                                          ),
                                          entryIndex: index,
                                          revealed: revealed,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                                if (entry.notes.isNotEmpty) ...[
                                  const SizedBox(height: AppSpacing.sm),
                                  Text(
                                    entry.notes,
                                    style: AppTypography.bodySmall.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _openEditSheet(),
        tooltip: AppStrings.t('addEntry', locale),
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// The add/edit bottom sheet for one Daftarche entry. It owns its text
/// controllers and disposes them when the sheet itself is disposed, so
/// they are never used after disposal while the sheet pops away.
class _DaftarcheEditSheet extends StatefulWidget {
  const _DaftarcheEditSheet({required this.existing, required this.locale});

  final DaftarcheEntry? existing;
  final String locale;

  @override
  State<_DaftarcheEditSheet> createState() => _DaftarcheEditSheetState();
}

class _DaftarcheEditSheetState extends State<_DaftarcheEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _serviceController =
      TextEditingController(text: widget.existing?.service ?? '');
  late final TextEditingController _usernameController =
      TextEditingController(text: widget.existing?.username ?? '');
  late final TextEditingController _passwordController =
      TextEditingController(text: widget.existing?.password ?? '');
  late final TextEditingController _tokenController =
      TextEditingController(text: widget.existing?.token ?? '');
  late final TextEditingController _notesController =
      TextEditingController(text: widget.existing?.notes ?? '');
  bool _obscurePassword = true;

  @override
  void dispose() {
    _serviceController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _tokenController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final existing = widget.existing;
    return EditBottomSheet(
      title: AppStrings.t(
        existing == null ? 'newEntry' : 'editEntry',
        locale,
      ),
      formKey: _formKey,
      locale: locale,
      onSave: () {
        Navigator.of(context).pop(
          DaftarcheEntry(
            service: _serviceController.text.trim(),
            username: _usernameController.text.trim(),
            password: _passwordController.text,
            token: _tokenController.text.trim(),
            notes: _notesController.text.trim(),
          ),
        );
      },
      fields: [
        TextFormField(
          controller: _serviceController,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('service', locale),
          ),
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return AppStrings.t('requiredField', locale);
            }
            return null;
          },
        ),
        TextFormField(
          controller: _usernameController,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('username', locale),
          ),
        ),
        TextFormField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('password', locale),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword ? Icons.visibility : Icons.visibility_off,
              ),
              tooltip: _obscurePassword
                  ? AppStrings.t('showPassword', locale)
                  : AppStrings.t('hidePassword', locale),
              onPressed: () {
                setState(() {
                  _obscurePassword = !_obscurePassword;
                });
              },
            ),
          ),
        ),
        TextFormField(
          controller: _tokenController,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('token', locale),
          ),
        ),
        TextFormField(
          controller: _notesController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: AppStrings.t('notes', locale),
          ),
        ),
      ],
    );
  }
}
