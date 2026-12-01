import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../../core/widgets/empty_state.dart';

/// Asset kinds supported in v0.1.0.
const List<String> assetKinds = ['cash', 'dollar', 'gold', 'cryptocurrency'];

String assetKindLabel(String kind, String locale) {
  return AppStrings.t(kind, locale);
}

IconData assetKindIcon(String kind) {
  switch (kind) {
    case 'cash':
      return Icons.payments;
    case 'dollar':
      return Icons.attach_money;
    case 'gold':
      return Icons.diamond;
    case 'cryptocurrency':
    default:
      return Icons.currency_bitcoin;
  }
}

String assetUnitLabel(String kind, String locale) {
  switch (kind) {
    case 'cash':
      return AppStrings.t('toman', locale);
    case 'dollar':
      return 'USD';
    case 'gold':
      return locale == 'fa' ? 'گرم' : 'gram';
    case 'cryptocurrency':
    default:
      return locale == 'fa' ? 'واحد' : 'unit';
  }
}

class OtherAsset {
  OtherAsset({
    required this.kind,
    required this.name,
    required this.amount,
  });

  final String kind;
  final String name;
  final double amount;

  factory OtherAsset.fromJson(Map<String, dynamic> json) {
    return OtherAsset(
      kind: json['kind'] as String? ?? 'cash',
      name: json['name'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {'kind': kind, 'name': name, 'amount': amount};
  }

  OtherAsset copyWith({String? kind, String? name, double? amount}) {
    return OtherAsset(
      kind: kind ?? this.kind,
      name: name ?? this.name,
      amount: amount ?? this.amount,
    );
  }
}

/// Local CRUD for other assets (cash, dollar, gold, cryptocurrency),
/// stored as JSON in SharedPreferences under key 'other_assets'. Add
/// and edit use a Material 3 bottom sheet with validation, and a search
/// field filters the list by name or kind.
class OtherAssetsPage extends StatefulWidget {
  const OtherAssetsPage({super.key, required this.locale});

  final String locale;

  @override
  State<OtherAssetsPage> createState() => _OtherAssetsPageState();
}

class _OtherAssetsPageState extends State<OtherAssetsPage> {
  static const String _storeKey = 'other_assets';

  final JsonStore _store = JsonStore();
  final TextEditingController _searchController = TextEditingController();
  List<OtherAsset> _assets = [];
  String _query = '';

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
        _assets = list.map(OtherAsset.fromJson).toList();
      });
    }
  }

  Future<void> _save() async {
    await _store.saveList(
      _storeKey,
      _assets.map((a) => a.toJson()).toList(),
    );
  }

  List<OtherAsset> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return _assets;
    }
    return _assets.where((asset) {
      return asset.name.toLowerCase().contains(query) ||
          assetKindLabel(asset.kind, widget.locale)
              .toLowerCase()
              .contains(query);
    }).toList();
  }

  String _formatAmount(OtherAsset asset) {
    if (asset.kind == 'cash') {
      return formatToman(asset.amount.round());
    }
    final text = asset.amount.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    final digits =
        widget.locale == 'fa' ? toPersianDigits(text) : text;
    return '$digits ${assetUnitLabel(asset.kind, widget.locale)}';
  }

  void _copyAmount(OtherAsset asset) {
    Clipboard.setData(ClipboardData(text: _formatAmount(asset)));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${AppStrings.t('copied', widget.locale)}: '
          '${AppStrings.t('copyAmount', widget.locale)}',
        ),
      ),
    );
  }

  Future<void> _openEditSheet({OtherAsset? existing, int? index}) async {
    final updated = await showEditSheet<OtherAsset>(
      context: context,
      builder: (_) => _OtherAssetEditSheet(
        existing: existing,
        locale: widget.locale,
      ),
    );
    if (updated != null) {
      setState(() {
        if (index == null) {
          _assets.add(updated);
        } else {
          _assets[index] = updated;
        }
      });
      _save();
    }
  }

  Future<void> _confirmDelete(int index) async {
    final asset = _assets[index];
    final confirmed = await showDeleteConfirm(
      context: context,
      locale: widget.locale,
      itemName: asset.name.isEmpty
          ? assetKindLabel(asset.kind, widget.locale)
          : asset.name,
    );
    if (confirmed) {
      setState(() {
        _assets.removeAt(index);
      });
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    final filtered = _filtered;
    final searching = _query.trim().isNotEmpty;
    final totals = <String, double>{};
    for (final asset in _assets) {
      totals[asset.kind] = (totals[asset.kind] ?? 0) + asset.amount;
    }
    // The totals card shows the full list; hide it while searching so
    // the numbers above the results never disagree with the list.
    final showTotals = totals.isNotEmpty && !searching;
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
                hintText: AppStrings.t('searchAssets', locale),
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
                            icon: Icons.pie_chart,
                            title: AppStrings.t('noAssets', locale),
                            actionLabel: AppStrings.t('addAsset', locale),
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
                    itemCount: filtered.length + (showTotals ? 1 : 0),
                    itemBuilder: (context, listIndex) {
                      if (listIndex == 0 && showTotals) {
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
                                  Text(
                                    AppStrings.t('totalAssets', locale),
                                    style: AppTypography.sectionTitle,
                                  ),
                                  const SizedBox(height: AppSpacing.md),
                                  for (final kind in assetKinds)
                                    if (totals.containsKey(kind))
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: AppSpacing.xs,
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              assetKindIcon(kind),
                                              size: 20,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                            const SizedBox(
                                              width: AppSpacing.sm,
                                            ),
                                            Expanded(
                                              child: Text(
                                                assetKindLabel(kind, locale),
                                                style: AppTypography.bodyMedium,
                                              ),
                                            ),
                                            Text(
                                              _formatAmount(
                                                OtherAsset(
                                                  kind: kind,
                                                  name: '',
                                                  amount: totals[kind]!,
                                                ),
                                              ),
                                              style: AppTypography.numberText,
                                            ),
                                          ],
                                        ),
                                      ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }
                      final index =
                          showTotals ? listIndex - 1 : listIndex;
                      final asset = filtered[index];
                      final realIndex = _assets.indexOf(asset);
                      return Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppSpacing.cardGap,
                        ),
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(
                              AppSpacing.cardPadding,
                            ),
                            child: Row(
                              children: [
                                CircleAvatar(
                                  radius: 20,
                                  backgroundColor: scheme.primaryContainer,
                                  child: Icon(
                                    assetKindIcon(asset.kind),
                                    color: scheme.onPrimaryContainer,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        asset.name.isEmpty
                                            ? assetKindLabel(
                                                asset.kind,
                                                locale,
                                              )
                                            : asset.name,
                                        style: AppTypography.titleMedium,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      Text(
                                        assetKindLabel(asset.kind, locale),
                                        style:
                                            AppTypography.caption.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  _formatAmount(asset),
                                  style: AppTypography.numberText,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.copy),
                                  tooltip: AppStrings.t('copyAmount', locale),
                                  onPressed: () => _copyAmount(asset),
                                ),
                                PopupMenuButton<String>(
                                  tooltip: AppStrings.t('edit', locale),
                                  onSelected: (value) {
                                    if (value == 'edit') {
                                      _openEditSheet(
                                        existing: asset,
                                        index: realIndex,
                                      );
                                    } else if (value == 'delete') {
                                      _confirmDelete(realIndex);
                                    }
                                  },
                                  itemBuilder: (context) => [
                                    PopupMenuItem(
                                      value: 'edit',
                                      child: Text(
                                        AppStrings.t('edit', locale),
                                      ),
                                    ),
                                    PopupMenuItem(
                                      value: 'delete',
                                      child: Text(
                                        AppStrings.t('delete', locale),
                                      ),
                                    ),
                                  ],
                                ),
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
        tooltip: AppStrings.t('addAsset', locale),
        child: const Icon(Icons.add),
      ),
    );
  }
}

/// The add/edit bottom sheet for one other asset. It owns its text
/// controllers and disposes them when the sheet itself is disposed, so
/// they are never used after disposal while the sheet pops away.
class _OtherAssetEditSheet extends StatefulWidget {
  const _OtherAssetEditSheet({required this.existing, required this.locale});

  final OtherAsset? existing;
  final String locale;

  @override
  State<_OtherAssetEditSheet> createState() => _OtherAssetEditSheetState();
}

class _OtherAssetEditSheetState extends State<_OtherAssetEditSheet> {
  final _formKey = GlobalKey<FormState>();
  late String _kind = widget.existing?.kind ?? 'cash';
  late final TextEditingController _nameController =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _amountController =
      TextEditingController(
        text: widget.existing == null
            ? ''
            : widget.existing!.amount.toString(),
      );

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final existing = widget.existing;
    return EditBottomSheet(
      title: AppStrings.t(
        existing == null ? 'newAsset' : 'editAsset',
        locale,
      ),
      formKey: _formKey,
      locale: locale,
      onSave: () {
        final amount = double.tryParse(_amountController.text.trim()) ?? 0;
        Navigator.of(context).pop(
          OtherAsset(
            kind: _kind,
            name: _nameController.text.trim(),
            amount: amount,
          ),
        );
      },
      fields: [
        DropdownButtonFormField<String>(
          initialValue: _kind,
          decoration: InputDecoration(
            labelText: AppStrings.t('kind', locale),
          ),
          items: assetKinds.map((k) {
            return DropdownMenuItem(
              value: k,
              child: Text(assetKindLabel(k, locale)),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() {
                _kind = value;
              });
            }
          },
        ),
        TextFormField(
          controller: _nameController,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: AppStrings.t('name', locale),
          ),
        ),
        TextFormField(
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText:
                '${AppStrings.t('amount', locale)} (${assetUnitLabel(_kind, locale)})',
          ),
          validator: (value) {
            final amount = double.tryParse(value?.trim() ?? '');
            if (amount == null || amount < 0) {
              return AppStrings.t('invalidAmount', locale);
            }
            return null;
          },
        ),
      ],
    );
  }
}
