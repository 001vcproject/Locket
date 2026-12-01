import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/utils/format.dart';

/// Asset kinds supported in v0.1.0.
const List<String> assetKinds = ['cash', 'dollar', 'gold', 'cryptocurrency'];

String assetKindLabel(String kind, String locale) {
  return AppStrings.t(kind, locale);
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
/// stored as JSON in SharedPreferences under key 'other_assets'.
class OtherAssetsPage extends StatefulWidget {
  const OtherAssetsPage({super.key, required this.locale});

  final String locale;

  @override
  State<OtherAssetsPage> createState() => _OtherAssetsPageState();
}

class _OtherAssetsPageState extends State<OtherAssetsPage> {
  static const String _storeKey = 'other_assets';

  final JsonStore _store = JsonStore();
  List<OtherAsset> _assets = [];

  @override
  void initState() {
    super.initState();
    _load();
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

  String _formatAmount(OtherAsset asset) {
    if (asset.kind == 'cash') {
      return formatToman(asset.amount.round());
    }
    final text = asset.amount.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');
    return '${toPersianDigits(text)} ${assetUnitLabel(asset.kind, widget.locale)}';
  }

  Future<void> _openEditDialog({OtherAsset? existing, int? index}) async {
    final locale = widget.locale;
    var kind = existing?.kind ?? 'cash';
    final nameController = TextEditingController(text: existing?.name ?? '');
    final amountController = TextEditingController(
      text: existing == null ? '' : existing.amount.toString(),
    );
    final updated = await showDialog<OtherAsset>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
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
                    DropdownButtonFormField<String>(
                      initialValue: kind,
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
                          setDialogState(() {
                            kind = value;
                          });
                        }
                      },
                    ),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: AppStrings.t('name', locale),
                      ),
                    ),
                    TextField(
                      controller: amountController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText:
                            '${AppStrings.t('amount', locale)} (${assetUnitLabel(kind, locale)})',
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
                    final amount =
                        double.tryParse(amountController.text.trim()) ?? 0;
                    Navigator.of(dialogContext).pop(
                      OtherAsset(
                        kind: kind,
                        name: nameController.text.trim(),
                        amount: amount,
                      ),
                    );
                  },
                  child: Text(AppStrings.t('save', locale)),
                ),
              ],
            );
          },
        );
      },
    );
    nameController.dispose();
    amountController.dispose();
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
    final locale = widget.locale;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(AppStrings.t('delete', locale)),
          content: Text(_assets[index].name),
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
        _assets.removeAt(index);
      });
      _save();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final totals = <String, double>{};
    for (final asset in _assets) {
      totals[asset.kind] = (totals[asset.kind] ?? 0) + asset.amount;
    }
    return Scaffold(
      body: _assets.isEmpty
          ? Center(
              child: Text(AppStrings.t('noAssets', locale)),
            )
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    '${AppStrings.t('totalAssets', locale)}: ${toPersianDigits(_assets.length.toString())}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final kind in assetKinds)
                  if (totals.containsKey(kind))
                    ListTile(
                      title: Text(assetKindLabel(kind, locale)),
                      trailing: Text(_formatAmount(
                        OtherAsset(kind: kind, name: '', amount: totals[kind]!),
                      )),
                    ),
                const Divider(),
                for (var i = 0; i < _assets.length; i++)
                  ListTile(
                    title: Text(
                      _assets[i].name.isEmpty
                          ? assetKindLabel(_assets[i].kind, locale)
                          : _assets[i].name,
                    ),
                    subtitle: Text(assetKindLabel(_assets[i].kind, locale)),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_formatAmount(_assets[i])),
                        IconButton(
                          icon: const Icon(Icons.edit),
                          tooltip: AppStrings.t('edit', locale),
                          onPressed: () => _openEditDialog(
                            existing: _assets[i],
                            index: i,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete),
                          tooltip: AppStrings.t('delete', locale),
                          onPressed: () => _confirmDelete(i),
                        ),
                      ],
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
