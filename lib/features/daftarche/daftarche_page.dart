import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/edit_sheet.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/page_header.dart';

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

/// Local CRUD for Notebook entries (service, email/username, password,
/// token, notes), stored as JSON in SharedPreferences under key
/// 'daftarche_entries'. The visible labels are exactly "Notebook" in
/// English and "دفترچه" in Persian (R-051); internal identifiers and the
/// storage key stay unchanged.
///
/// Passwords and tokens are masked by default and revealed only on the
/// explicit eye action, one value at a time. Masking is a display
/// behaviour, not encryption: stored data is untouched by this UI.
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
  final Set<String> _revealed = {};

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
        _revealed.removeWhere(
          (key) => key.startsWith('$index:'),
        );
      });
      _save();
    }
  }

  bool _isRevealed(int index, String field) =>
      _revealed.contains('$index:$field');

  void _toggleReveal(int index, String field) {
    setState(() {
      final key = '$index:$field';
      if (_revealed.contains(key)) {
        _revealed.remove(key);
      } else {
        _revealed.add(key);
      }
    });
  }

  /// A labelled secret/value row: the label sits above the value, the
  /// value is always laid out LTR so emails and tokens never reverse,
  /// and sensitive values are masked until the explicit reveal action.
  /// A masked row is announced as a hidden value, never as its
  /// content (R-052 section G).
  Widget _valueRow({
    required String label,
    required String value,
    required String copyTooltip,
    required String field,
    required int entryIndex,
    bool secret = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final revealed = _isRevealed(entryIndex, field);
    final isHidden = secret && !revealed;
    final bulletCount = value.length > 10 ? 10 : value.length;
    final display = value.isEmpty
        ? ''
        : isHidden
            ? '•' * bulletCount
            : value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.caption.copyWith(
            color: scheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            Expanded(
              child: isHidden
                  ? Semantics(
                      label: AppStrings.t('maskedValue', widget.locale),
                      excludeSemantics: true,
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Text(
                          display,
                          style: AppTypography.numberText.copyWith(
                            color: scheme.onSurface,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                  : Directionality(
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
            if (secret)
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  revealed
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                ),
                tooltip: revealed
                    ? AppStrings.t('hidePassword', widget.locale)
                    : AppStrings.t('showPassword', widget.locale),
                onPressed: () => _toggleReveal(entryIndex, field),
              ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.copy_outlined, size: 20),
              tooltip: copyTooltip,
              onPressed: () => _copy(value, copyTooltip),
            ),
          ],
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppLayout.maxContentWidth,
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.pagePadding,
                  AppSpacing.pagePadding,
                  AppSpacing.pagePadding,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PageHeader(
                      title: AppStrings.t('daftarche', locale),
                      subtitle: AppStrings.t('notebookSubtitle', locale),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: AppStrings.t('searchEntries', locale),
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: searching
                            ? IconButton(
                                icon: const Icon(Icons.clear),
                                tooltip:
                                    AppStrings.t('clearSearch', locale),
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
                  ],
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
                                icon: Icons.menu_book_outlined,
                                title: AppStrings.t('noEntries', locale),
                                actionLabel:
                                    AppStrings.t('addEntry', locale),
                                onAction: () => _openEditSheet(),
                              ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.pagePadding,
                          AppSpacing.sm,
                          AppSpacing.pagePadding,
                          AppSpacing.pagePadding + AppSpacing.xxxl,
                        ),
                        itemCount: filtered.length,
                        itemBuilder: (context, filteredIndex) {
                          final entry = filtered[filteredIndex];
                          final index = _entries.indexOf(entry);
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
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    // Service identity + edit/delete.
                                    Row(
                                      children: [
                                        Container(
                                          width: 40,
                                          height: 40,
                                          decoration: BoxDecoration(
                                            color:
                                                scheme.tertiaryContainer,
                                            shape: BoxShape.circle,
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            initial,
                                            style: AppTypography
                                                .titleMedium
                                                .copyWith(
                                              color: scheme
                                                  .onTertiaryContainer,
                                              fontWeight:
                                                  FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(
                                          width: AppSpacing.md,
                                        ),
                                        Expanded(
                                          child: Text(
                                            entry.service,
                                            style:
                                                AppTypography.cardTitle,
                                            maxLines: 1,
                                            overflow:
                                                TextOverflow.ellipsis,
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 20,
                                          ),
                                          tooltip:
                                              AppStrings.t('edit', locale),
                                          onPressed: () =>
                                              _openEditSheet(
                                            existing: entry,
                                            index: index,
                                          ),
                                        ),
                                        IconButton(
                                          icon: Icon(
                                            Icons.delete_outlined,
                                            size: 20,
                                            color: scheme.error,
                                          ),
                                          tooltip: AppStrings.t(
                                            'delete',
                                            locale,
                                          ),
                                          onPressed: () =>
                                              _confirmDelete(index),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    if (entry.username.isNotEmpty)
                                      _valueRow(
                                        label:
                                            AppStrings.t('username', locale),
                                        value: entry.username,
                                        copyTooltip: AppStrings.t(
                                          'copyUsername',
                                          locale,
                                        ),
                                        field: 'username',
                                        entryIndex: index,
                                      ),
                                    _valueRow(
                                      label:
                                          AppStrings.t('password', locale),
                                      value: entry.password,
                                      copyTooltip: AppStrings.t(
                                        'copyPassword',
                                        locale,
                                      ),
                                      field: 'password',
                                      entryIndex: index,
                                      secret: true,
                                    ),
                                    if (entry.token.isNotEmpty) ...[
                                      const SizedBox(height: AppSpacing.sm),
                                      _valueRow(
                                        label:
                                            AppStrings.t('token', locale),
                                        value: entry.token,
                                        copyTooltip: AppStrings.t(
                                          'copyToken',
                                          locale,
                                        ),
                                        field: 'token',
                                        entryIndex: index,
                                        secret: true,
                                      ),
                                    ],
                                    if (entry.notes.isNotEmpty) ...[
                                      const SizedBox(height: AppSpacing.sm),
                                      Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.all(
                                          AppSpacing.md,
                                        ),
                                        decoration: BoxDecoration(
                                          color: scheme
                                              .surfaceContainerHighest,
                                          borderRadius:
                                              BorderRadius.circular(
                                            AppRadii.medium,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              AppStrings.t(
                                                'notes',
                                                locale,
                                              ),
                                              style: AppTypography.caption
                                                  .copyWith(
                                                color: scheme
                                                    .onSurfaceVariant,
                                                fontWeight:
                                                    FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(
                                              height: AppSpacing.xs,
                                            ),
                                            Text(
                                              entry.notes,
                                              style: AppTypography
                                                  .bodySmall,
                                            ),
                                          ],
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
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openEditSheet(),
        tooltip: AppStrings.t('addEntry', locale),
        icon: const Icon(Icons.add),
        label: Text(AppStrings.t('add', locale)),
      ),
    );
  }
}

/// The add/edit bottom sheet for one Notebook entry. It owns its text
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
  bool _obscureToken = true;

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
            prefixIcon: const Icon(Icons.language, size: 20),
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
            prefixIcon: const Icon(Icons.alternate_email, size: 20),
          ),
        ),
        TextFormField(
          controller: _passwordController,
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('password', locale),
            prefixIcon: const Icon(Icons.key_outlined, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _obscurePassword
                    ? Icons.visibility
                    : Icons.visibility_off,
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
          obscureText: _obscureToken,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('token', locale),
            prefixIcon: const Icon(Icons.token_outlined, size: 20),
            suffixIcon: IconButton(
              icon: Icon(
                _obscureToken
                    ? Icons.visibility
                    : Icons.visibility_off,
              ),
              tooltip: _obscureToken
                  ? AppStrings.t('showPassword', locale)
                  : AppStrings.t('hidePassword', locale),
              onPressed: () {
                setState(() {
                  _obscureToken = !_obscureToken;
                });
              },
            ),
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
