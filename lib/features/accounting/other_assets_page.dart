import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/design_system/design_system.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_reload_watcher.dart';
import '../../core/utils/balance_visibility.dart';
import '../../core/utils/clipboard.dart';
import '../../core/utils/format.dart';
import 'accounting_models.dart';

export 'accounting_models.dart';
import '../../core/utils/ids.dart';
import '../../core/widgets/edit_sheet.dart';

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

/// Local CRUD for other assets (cash, dollar, gold, cryptocurrency),
/// stored as JSON in SharedPreferences under key 'other_assets'. Add
/// and edit use a Material 3 bottom sheet with validation, and a search
/// field filters the list by name or kind.
///
/// The per-category totals each carry their own unit: the page never
/// adds Toman, dollars, grams and crypto units together (R-052
/// section F). A true zero amount is shown as a real zero, never as a
/// missing value.
class OtherAssetsPage extends StatefulWidget {
  const OtherAssetsPage({super.key, required this.locale, this.syncController});

  final String locale;

  /// Present when the build has a sync configuration (R-102): the
  /// page re-reads its list whenever synchronization applies changes,
  /// instead of keeping the initState snapshot while the IndexedStack
  /// keeps it mounted.
  final SyncController? syncController;

  @override
  State<OtherAssetsPage> createState() => _OtherAssetsPageState();
}

class _OtherAssetsPageState extends State<OtherAssetsPage> {
  static const String _storeKey = 'other_assets';

  final JsonStore _store = JsonStore();
  final TextEditingController _searchController = TextEditingController();
  List<OtherAsset> _assets = [];
  String _query = '';

  /// Re-reads the list when synchronization applies data (R-102).
  late final SyncReloadWatcher _syncWatcher = SyncReloadWatcher(
    widget.syncController,
    _onSyncDataChanged,
  );

  void _onSyncDataChanged() {
    _load();
  }

  @override
  void initState() {
    super.initState();
    _syncWatcher.start();
    _load();
  }

  @override
  void dispose() {
    _syncWatcher.stop();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await _store.loadList(_storeKey);
      final assets = list.map(OtherAsset.fromJson).toList();
      // Rows saved before synchronization carry no id (R-026); they
      // get one backfilled here, on first load, instead of being
      // rejected: rejecting them would leave the page empty, and the
      // next save would then persist only the visible rows and lose
      // the legacy ones. A stored empty id is therefore healed, never
      // accepted as '' (R3-C01).
      final needsHeal = assets.any((a) => a.id.isEmpty);
      final healed = needsHeal
          ? assets
              .map((a) => a.id.isEmpty ? a.copyWith(id: newLocalId()) : a)
              .toList()
          : assets;
      if (mounted) {
        setState(() {
          _assets = healed;
        });
      }
      if (needsHeal) {
        // Persist the healed ids in one merged save (R-102): the save
        // re-reads the stored list and only replaces the id-less legacy
        // rows with their healed copies — every row a sync applied
        // meanwhile carries a real id and is kept as-is.
        await _saveHealed(healed);
      }
    } catch (_) {
      // C-01: corrupt stored data throws; never show an empty list
      // as if the owner had no assets.
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('syncErrorLocalRead', widget.locale),
        );
      }
    }
  }

  List<OtherAsset> get _filtered {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) {
      return _assets;
    }
    return _assets.where((asset) {
      return asset.name.toLowerCase().contains(query) ||
          assetKindLabel(
            asset.kind,
            widget.locale,
          ).toLowerCase().contains(query);
    }).toList();
  }

  String _formatAmount(OtherAsset asset) {
    if (asset.kind == 'cash') {
      return formatToman(asset.amount.round(), widget.locale);
    }
    return '${formatDecimal(asset.amount, widget.locale)} '
        '${assetUnitLabel(asset.kind, widget.locale)}';
  }

  /// An amount that hides behind ••• while balances are hidden
  /// (R-122), in the same style as the shown amount. The asset rows
  /// and the totals card share it, so the two never disagree.
  Widget _amountText(OtherAsset asset, TextStyle style) {
    return ValueListenableBuilder<bool>(
      valueListenable: BalanceVisibility.hidden,
      builder: (context, hidden, child) {
        return Text(
          hidden ? BalanceVisibility.maskedText : _formatAmount(asset),
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }

  void _copyAmount(OtherAsset asset) {
    // S-S29/U-S29: copy the raw Latin number, not the formatted
    // localized string, so it pastes as a plain number; S-S3: the
    // clipboard clears itself after a minute.
    unawaited(ClipboardHelper.copyAndClear('${asset.amount}'));
    showLocketSnackBar(
      context,
      '${AppStrings.t('copied', widget.locale)}: '
      '${AppStrings.t('copyAmount', widget.locale)}',
    );
  }

  Future<void> _openEditSheet({OtherAsset? existing, int? index}) async {
    final updated = await showEditSheet<OtherAsset>(
      context: context,
      builder: (_) =>
          _OtherAssetEditSheet(existing: existing, locale: widget.locale),
    );
    if (updated != null) {
      // Stamp only the modified row: a save must not mark untouched
      // rows as changed, or every edit would push (and re-push on the
      // other device) the whole list (R-026).
      final now = DateTime.now().millisecondsSinceEpoch;
      final stamped = index == null
          ? updated.copyWith(id: newLocalId(), updatedAtMillis: now)
          : updated.copyWith(updatedAtMillis: now);
      // Immediate visual feedback; the intent save below then
      // reconciles the page with the stored truth.
      setState(() {
        if (index == null) {
          _assets.add(stamped);
        } else {
          _assets[index] = stamped;
        }
      });
      await _upsertAsset(stamped);
    }
  }

  /// Persists the id-healed legacy rows (R-102 stale-list guard): the
  /// stored list is re-read fresh, the id-less rows are replaced by
  /// their healed copies (they cannot be addressed by sync and are
  /// never a synced row's data — a synced row always carries an id),
  /// and the healed copies are upserted by id. Everything else in the
  /// stored list — including rows synchronization applied after this
  /// page loaded — is written back untouched.
  Future<void> _saveHealed(List<OtherAsset> healed) async {
    final stored = await _store.loadList(_storeKey);
    final merged = stored
        .where((row) => (row['id'] as String? ?? '').isNotEmpty)
        .map(OtherAsset.fromJson)
        .toList();
    for (final asset in healed) {
      final index = merged.indexWhere((a) => a.id == asset.id);
      if (index < 0) {
        merged.add(asset);
      } else {
        merged[index] = asset;
      }
    }
    await _store.saveList(
      _storeKey,
      merged.map((a) => a.toJson()).toList(),
    );
    if (mounted) {
      setState(() {
        _assets = merged;
      });
    }
  }

  /// Persists ONE asset edit (R-102 stale-list guard): the row is
  /// upserted by id into a FRESHLY READ stored list, never by writing
  /// the page's whole in-memory copy back. A row that synchronization
  /// applied while this page was showing its startup snapshot (the
  /// exact T3 Windows case — the dollar asset pulled at 02:48) then
  /// survives every later page save, so the next sync cannot tombstone
  /// it. The page's list is refreshed from the merged stored truth.
  /// [at] restores the row's position (undo): a re-added row goes back
  /// where it was instead of the end of the list.
  Future<void> _upsertAsset(OtherAsset asset, {int? at}) async {
    final stored = await _store.loadList(_storeKey);
    final merged = stored.map(OtherAsset.fromJson).toList();
    final index = merged.indexWhere((a) => a.id == asset.id);
    if (index < 0) {
      if (at != null) {
        merged.insert(at.clamp(0, merged.length), asset);
      } else {
        merged.add(asset);
      }
    } else {
      merged[index] = asset;
    }
    await _store.saveList(
      _storeKey,
      merged.map((a) => a.toJson()).toList(),
    );
    if (mounted) {
      setState(() {
        _assets = merged;
      });
    }
  }

  /// Persists ONE asset deletion (R-102 stale-list guard): the id is
  /// removed from a freshly read stored list, so rows this page never
  /// saw (arrived by sync) are kept.
  Future<void> _removeAsset(String id) async {
    final stored = await _store.loadList(_storeKey);
    final merged = stored.map(OtherAsset.fromJson).toList();
    merged.removeWhere((a) => a.id == id);
    await _store.saveList(
      _storeKey,
      merged.map((a) => a.toJson()).toList(),
    );
    if (mounted) {
      setState(() {
        _assets = merged;
      });
    }
  }

  Future<void> _confirmDelete(int index) async {
    final asset = _assets[index];
    final confirmed = await showLocketDeleteConfirm(
      context: context,
      title: AppStrings.t('deleteConfirmTitle', widget.locale),
      body: AppStrings.t('deleteConfirmBody', widget.locale),
      itemName: asset.name.isEmpty
          ? assetKindLabel(asset.kind, widget.locale)
          : asset.name,
      deleteLabel: AppStrings.t('delete', widget.locale),
      cancelLabel: AppStrings.t('cancel', widget.locale),
    );
    if (confirmed == true) {
      // U-N1: the deleted asset can be put back from the snackbar
      // instead of being gone for good after one tap.
      final removed = _assets[index];
      setState(() {
        _assets.removeAt(index);
      });
      await _removeAsset(removed.id);
      if (!mounted) {
        return;
      }
      showLocketSnackBar(
        context,
        AppStrings.t('assetDeleted', widget.locale),
        duration: const Duration(seconds: 5),
        actionLabel: AppStrings.t('undo', widget.locale),
        onAction: () {
          // Undo puts the asset back where it was, not at the end.
          setState(() {
            _assets.insert(index.clamp(0, _assets.length), removed);
          });
          _upsertAsset(removed, at: index);
        },
      );
    }
  }

  /// One asset row: tonal icon tile, name over kind, amount with unit.
  Widget _assetRow(OtherAsset asset, int realIndex) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    // U-M6: two lines instead of one squeezed row. At 320 px the old
    // single row scaled the amount down to ~0.3x through FittedBox;
    // now the amount gets the full width on its own line.
    return Padding(
      padding: const EdgeInsets.only(bottom: LocketSpacing.cardGap),
      child: LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    // Bold (R-093): the kind tile is the cobalt
                    // container with a cobalt icon, so the list
                    // reads by colour as well as by name.
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(LocketRadii.medium),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    assetKindIcon(asset.kind),
                    size: 22,
                    color: scheme.primaryText,
                  ),
                ),
                const SizedBox(width: LocketSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        asset.name.isEmpty
                            ? assetKindLabel(asset.kind, locale)
                            : asset.name,
                        style: LocketTypography.cardTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        assetKindLabel(asset.kind, locale),
                        style: LocketTypography.caption.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: AppStrings.t('moreActions', locale),
                  onSelected: (value) {
                    if (value == 'edit') {
                      _openEditSheet(existing: asset, index: realIndex);
                    } else if (value == 'delete') {
                      _confirmDelete(realIndex);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          const Icon(Icons.edit_outlined, size: 18),
                          const SizedBox(width: LocketSpacing.sm),
                          Text(
                            AppStrings.t('edit', locale),
                            style: LocketTypography.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: scheme.error.color,
                          ),
                          const SizedBox(width: LocketSpacing.sm),
                          Text(
                            AppStrings.t('delete', locale),
                            style: LocketTypography.bodyMedium.copyWith(
                              color: scheme.error.color,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.sm),
            Row(
              children: [
                Expanded(
                  // Bold (R-093): the amount is the row's hero
                  // numeral — 24 px heavy — on its own line.
                  // FittedBox, like the totals card above it: the
                  // longest cash amount ("35,000,000 Toman") is
                  // wider than a 320 px row, so it scales down
                  // instead of truncating — the amount is the one
                  // number that must never be cut (U-S01).
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: _amountText(asset, LocketTypography.balanceMedium),
                  ),
                ),
                const SizedBox(width: LocketSpacing.sm),
                // U-S01: no repeated unit label here — the amount
                // already carries its unit ("35,000,000 Toman",
                // "850 USD"), and the extra label stole the width
                // the amount needed at 320 px.
                IconButton(
                  icon: const Icon(Icons.copy_outlined),
                  tooltip: AppStrings.t('copyAmount', locale),
                  onPressed: () => _copyAmount(asset),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Per-category totals, each in its own unit.
  Widget _totalsCard(Map<String, double> totals) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: LocketSpacing.cardGap),
      child: LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocketSectionHeader(title: AppStrings.t('totalAssets', locale)),
            const SizedBox(height: LocketSpacing.md),
            for (final kind in assetKinds)
              if (totals.containsKey(kind))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: LocketSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        assetKindIcon(kind),
                        size: 20,
                        // Bold (R-093): the totals rows carry the
                        // cobalt icon, matching the asset rows.
                        color: scheme.primaryText,
                      ),
                      const SizedBox(width: LocketSpacing.sm),
                      Expanded(
                        child: Text(
                          assetKindLabel(kind, locale),
                          style: LocketTypography.bodyMedium,
                        ),
                      ),
                      // Flexible + FittedBox, like the asset rows: a
                      // long total scales down instead of overflowing.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          // Bold (R-093): totals are heavy 20 px
                          // numerals, one step above the old
                          // 16 px number text.
                          child: _amountText(
                            OtherAsset(
                              kind: kind,
                              name: '',
                              amount: totals[kind]!,
                            ),
                            LocketTypography.balanceSmall,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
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
              LocketSpacing.pagePadding,
              LocketSpacing.sm,
              LocketSpacing.pagePadding,
              LocketSpacing.sm,
            ),
            child: LocketSearchField(
              controller: _searchController,
              hint: AppStrings.t('searchAssets', locale),
              onChanged: (value) {
                setState(() {
                  _query = value;
                });
              },
              onClear: searching
                  ? () {
                      _searchController.clear();
                      setState(() {
                        _query = '';
                      });
                    }
                  : null,
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: searching
                        ? LocketEmptyState(
                            icon: Icons.search_off,
                            title: AppStrings.t('noResults', locale),
                            actionLabel: AppStrings.t('clearSearch', locale),
                            onAction: () {
                              _searchController.clear();
                              setState(() {
                                _query = '';
                              });
                            },
                          )
                        : LocketEmptyState(
                            icon: Icons.pie_chart,
                            title: AppStrings.t('noAssets', locale),
                            actionLabel: AppStrings.t('addAsset', locale),
                            onAction: () => _openEditSheet(),
                          ),
                  )
                : Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: LocketLayout.maxContentWidth,
                      ),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(
                          LocketSpacing.pagePadding,
                          LocketSpacing.sm,
                          LocketSpacing.pagePadding,
                          LocketSpacing.fabClearance,
                        ),
                        itemCount: filtered.length + (showTotals ? 1 : 0),
                        itemBuilder: (context, listIndex) {
                          if (listIndex == 0 && showTotals) {
                            return _totalsCard(totals);
                          }
                          final index = showTotals ? listIndex - 1 : listIndex;
                          final asset = filtered[index];
                          final realIndex = _assets.indexOf(asset);
                          return _assetRow(asset, realIndex);
                        },
                      ),
                    ),
                  ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'otherAssetsAdd',
        onPressed: () => _openEditSheet(),
        tooltip: AppStrings.t('addAsset', locale),
        icon: const Icon(Icons.add),
        label: Text(AppStrings.t('add', locale)),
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
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _amountController = TextEditingController(
    text: widget.existing == null
        ? ''
        : toLocalizedDigits(widget.existing!.amount.toString(), widget.locale),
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
    final scheme = LocketTheme.colorsOf(context);
    return EditBottomSheet(
      title: AppStrings.t(existing == null ? 'newAsset' : 'editAsset', locale),
      formKey: _formKey,
      locale: locale,
      onSave: () {
        final amount = parseLocalizedNumber(_amountController.text.trim()) ?? 0;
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
            prefixIcon: Icon(
              assetKindIcon(_kind),
              size: 20,
              color: scheme.primaryText,
            ),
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
        LocketTextField(
          controller: _nameController,
          textInputAction: TextInputAction.next,
          label: AppStrings.t('name', locale),
        ),
        LocketTextField(
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          label:
              '${AppStrings.t('amount', locale)} (${assetUnitLabel(_kind, locale)})',
          validator: (value) {
            final amount = parseLocalizedNumber(value?.trim() ?? '');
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
