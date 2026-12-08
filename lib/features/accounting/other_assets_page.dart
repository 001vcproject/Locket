import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/session_notice.dart';
import '../../core/sync/sync_controller.dart';
import '../../core/sync/sync_reload_watcher.dart';
import '../../core/utils/balance_visibility.dart';
import '../../core/utils/clipboard.dart';
import '../../core/utils/format.dart';
import '../rates/daily_rates.dart';
import '../rates/price_provider.dart';
import 'accounting_models.dart';

export 'accounting_models.dart';
import '../../core/utils/ids.dart';
import '../../core/widgets/edit_sheet.dart';
import 'asset_valuation.dart';

/// Asset kinds. 'coin' joins in Phase 2 (R-132); the four legacy
/// kinds keep their strings so stored rows and sync payloads stay
/// readable across versions.
const List<String> assetKinds = [
  'cash',
  'dollar',
  'gold',
  'coin',
  'cryptocurrency',
];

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
    case 'coin':
      return Icons.paid;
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
    case 'coin':
      return locale == 'fa' ? 'سکه' : 'coin';
    case 'cryptocurrency':
    default:
      return locale == 'fa' ? 'واحد' : 'unit';
  }
}

/// The measuring unit stored on an asset of [kind] (R-132).
String unitForKind(String kind) {
  switch (kind) {
    case 'cash':
      return 'toman';
    case 'dollar':
      return 'fiat';
    case 'gold':
      return 'gram';
    case 'coin':
      return 'coin';
    case 'cryptocurrency':
      return 'crypto';
    default:
      return '';
  }
}

/// The rateKey stored on an asset of [kind] with [symbol]
/// (R-112: the link is a chosen field, stored on the row).
String rateKeyFor(String kind, String symbol) {
  switch (kind) {
    case 'cash':
      return '';
    case 'dollar':
      return 'dollar';
    case 'gold':
      return 'gold';
    case 'coin':
      return symbol;
    case 'cryptocurrency':
      return cryptoRateKeyForSymbol(symbol);
    default:
      return '';
  }
}

/// Local CRUD for other assets (cash, fiat currency, gold, coins,
/// crypto), stored as JSON in SharedPreferences under key
/// 'other_assets'. Add and edit use a Material 3 bottom sheet with
/// validation, and a search field filters the list by name or kind.
///
/// Every asset with a known rate also shows its current value in
/// Toman (R-112/R-132): the values recompute reactively whenever the
/// rates refresh (the shared [RatesNotifier]), a missing rate shows
/// "–" with a one-time symbol hint, and stale cached rates carry a
/// badge with the cached timestamp. The Toman value is computed at
/// display time only — it is never stored and never synchronized.
/// The old per-kind unit totals are replaced by Toman category
/// totals: kinds are never summed across units, each is converted
/// to Toman first.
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

  /// The latest rates, shared with the Dashboard (R-132). The page
  /// listens and recomputes every Toman value whenever the rates
  /// refresh — no manual refresh anywhere.
  DailyRates? get _rates => RatesNotifier.latest.value;

  void _onRatesChanged() {
    if (mounted) {
      setState(() {});
    }
  }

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
    RatesNotifier.latest.addListener(_onRatesChanged);
    // Seed the shared rates from the device cache once per app run,
    // so the values price themselves even before the first fetch.
    unawaited(RatesNotifier.ensureSeeded());
    _load();
  }

  @override
  void dispose() {
    _syncWatcher.stop();
    RatesNotifier.latest.removeListener(_onRatesChanged);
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
        SessionNotice.showOnce(
          context,
          'syncErrorLocalRead',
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

  /// The quantity line under the Toman value: "Quantity: 2.5 gram".
  /// Cash has no quantity line (its value is the amount).
  String? _quantityLine(OtherAsset asset) {
    if (asset.unit == 'toman') {
      return null;
    }
    return AppStrings.t('assetQuantityLine', widget.locale)
        .replaceFirst('{qty}', formatDecimal(asset.amount, widget.locale))
        .replaceFirst('{unit}', assetUnitLabel(asset.kind, widget.locale));
  }

  /// The Toman value of one asset, masked with the balance-hide eye
  /// like every other amount (R-122). A missing rate shows "–" plus
  /// the one-time symbol hint; a stale cache adds the stale badge
  /// with the cached timestamp (R-112/R-132).
  Widget _valueBlock(OtherAsset asset) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final rates = _rates;
    final valuation = assetValuation(asset, rates);
    final pl = assetProfitLoss(asset, rates);
    final plPct = assetProfitLossPct(asset, rates);
    final quantity = _quantityLine(asset);
    return ValueListenableBuilder<bool>(
      valueListenable: BalanceVisibility.hidden,
      builder: (context, hidden, child) {
        final valueText = hidden
            ? BalanceVisibility.maskedText
            : (valuation.valueToman == null
                  ? '–'
                  : formatToman(valuation.valueToman!, locale));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                valueText,
                style: LocketTypography.balanceMedium,
                maxLines: 1,
              ),
            ),
            if (quantity != null) ...[
              const SizedBox(height: LocketSpacing.hairline),
              Text(
                hidden ? BalanceVisibility.maskedText : quantity,
                style: LocketTypography.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (!hidden && valuation.hasRate && valuation.isStale) ...[
              const SizedBox(height: LocketSpacing.xs),
              Row(
                children: [
                  Icon(
                    Icons.history_outlined,
                    size: 14,
                    color: scheme.warning.color,
                  ),
                  const SizedBox(width: LocketSpacing.xs),
                  Expanded(
                    child: Text(
                      AppStrings.t('staleSince', locale).replaceFirst(
                        '{time}',
                        formatDateTimeMillis(
                          rates?.fetchedAtMillis ?? 0,
                          locale,
                        ),
                      ),
                      style: LocketTypography.caption.copyWith(
                        color: scheme.warning.color,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            // M-5 (D-157): the hint is for EVERY unvalued asset, not
            // only crypto — a bare "–" read as zero or as missing
            // data on USD and gold rows too. The copy button below is
            // disabled on the same condition: with no value there is
            // nothing meaningful to copy.
            if (!hidden && !valuation.hasRate) ...[
              const SizedBox(height: LocketSpacing.xs),
              Text(
                '${AppStrings.t('noRate', locale)} '
                '${AppStrings.t('noRateHint', locale)}',
                style: LocketTypography.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (!hidden && pl != null) ...[
              const SizedBox(height: LocketSpacing.hairline),
              Text(
                '${AppStrings.t('profitLoss', locale)}: '
                '${pl >= 0 ? '+' : ''}${formatNumber(pl, locale)} '
                '${plPct != null ? '(${plPct >= 0 ? '+' : ''}${formatDecimal(plPct, locale)}%)' : ''}',
                style: LocketTypography.caption.copyWith(
                  color: pl >= 0 ? scheme.success.color : scheme.error.color,
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Copies the raw amount. Returns true when a copy happened (the
  /// button then shows the check). R-142: no snackbar.
  Future<bool> _copyAmount(OtherAsset asset) async {
    // S-S29/U-S29: copy the raw Latin number, not the formatted
    // localized string, so it pastes as a plain number; S-S3: the
    // clipboard clears itself after a minute.
    await ClipboardHelper.copyAndClear('${asset.amount}');
    return true;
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
    await _store.saveList(_storeKey, merged.map((a) => a.toJson()).toList());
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
    await _store.saveList(_storeKey, merged.map((a) => a.toJson()).toList());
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
    await _store.saveList(_storeKey, merged.map((a) => a.toJson()).toList());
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
                    // Bold (R-093): the kind tile is the accent
                    // container with an accent icon, so the list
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
                      const SizedBox(height: LocketSpacing.hairline),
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
                  // The Toman value is the row's hero numeral; the
                  // quantity line sits under it. FittedBox, like the
                  // totals card above it: the longest value scales
                  // down instead of truncating (U-S01).
                  child: _valueBlock(asset),
                ),
                const SizedBox(width: LocketSpacing.sm),
                // U-S01: no repeated unit label here — the amount
                // already carries its unit, and the extra label stole
                // the width the value needed at 320 px.
                // M-5 (D-157): the copy action is disabled while the
                // asset has no value — the button copied the quantity
                // even on unvalued rows, which read as a working
                // action with nothing meaningful behind it.
                Builder(
                  builder: (context) {
                    final valued =
                        assetValuation(asset, _rates).valueToman != null;
                    return LocketCopyButton(
                      tooltip: AppStrings.t('copyAmount', locale),
                      enabled: valued,
                      onCopy: () => _copyAmount(asset),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Per-category totals, all in Toman (R-132): every category is
  /// converted at the current rates first, so nothing is ever summed
  /// across units, plus the grand total. Hidden with the same eye as
  /// every other amount (R-122).
  Widget _totalsCard(Map<String, int> totals) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final rates = _rates;
    final stale = ratesAreStale(rates, DateTime.now().millisecondsSinceEpoch);
    const categoryKeys = <String, String>{
      'cash': 'categoryCash',
      'gold': 'categoryGold',
      'coins': 'categoryCoins',
      'currency': 'categoryCurrency',
      'crypto': 'categoryCrypto',
    };
    final grandTotal = totals.values.fold<int>(0, (sum, value) => sum + value);
    return Padding(
      padding: const EdgeInsets.only(bottom: LocketSpacing.cardGap),
      child: LocketCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LocketSectionHeader(title: AppStrings.t('totalAssets', locale)),
            const SizedBox(height: LocketSpacing.md),
            for (final entry in categoryKeys.entries)
              if ((totals[entry.key] ?? 0) > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: LocketSpacing.xs,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        assetKindIcon(
                          entry.key == 'currency'
                              ? 'dollar'
                              : (entry.key == 'coins' ? 'coin' : entry.key),
                        ),
                        size: 20,
                        // Bold (R-093): the totals rows carry the
                        // accent icon, matching the asset rows.
                        color: scheme.primaryText,
                      ),
                      const SizedBox(width: LocketSpacing.sm),
                      Expanded(
                        child: Text(
                          AppStrings.t(entry.value, locale),
                          style: LocketTypography.bodyMedium,
                        ),
                      ),
                      // Flexible + FittedBox, like the asset rows: a
                      // long total scales down instead of overflowing.
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: ValueListenableBuilder<bool>(
                            valueListenable: BalanceVisibility.hidden,
                            builder: (context, hidden, child) {
                              return Text(
                                hidden
                                    ? BalanceVisibility.maskedText
                                    : formatToman(totals[entry.key]!, locale),
                                style: LocketTypography.balanceSmall,
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            if (totals.values.any((value) => value > 0)) ...[
              const Divider(),
              const SizedBox(height: LocketSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      AppStrings.t('grandTotal', locale),
                      style: LocketTypography.cardTitle,
                    ),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerEnd,
                      child: ValueListenableBuilder<bool>(
                        valueListenable: BalanceVisibility.hidden,
                        builder: (context, hidden, child) {
                          return Text(
                            hidden
                                ? BalanceVisibility.maskedText
                                : formatToman(grandTotal, locale),
                            style: LocketTypography.balanceMedium,
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: LocketSpacing.xs),
              Text(
                AppStrings.t('totalValueScope', locale),
                style: LocketTypography.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (stale) ...[
              const SizedBox(height: LocketSpacing.xs),
              Row(
                children: [
                  Icon(
                    Icons.history_outlined,
                    size: 14,
                    color: scheme.warning.color,
                  ),
                  const SizedBox(width: LocketSpacing.xs),
                  Expanded(
                    child: Text(
                      AppStrings.t('staleRates', locale),
                      style: LocketTypography.caption.copyWith(
                        color: scheme.warning.color,
                      ),
                    ),
                  ),
                ],
              ),
            ],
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
    final totals = assetCategoryTotalsToman(_assets, _rates);
    // The totals card shows the full list; hide it while searching so
    // the numbers above the results never disagree with the list.
    final showTotals = _assets.isNotEmpty && !searching;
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
            // One add action only (owner request 2026-12-07): the
            // "Add asset" button beside the search field. The empty
            // state no longer offers it a second time, and the
            // floating button is gone.
            child: Row(
              children: [
                Expanded(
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
                const SizedBox(width: LocketSpacing.sm),
                LocketPrimaryButton(
                  label: AppStrings.t('addAsset', locale),
                  icon: Icons.add,
                  onPressed: () => _openEditSheet(),
                ),
              ],
            ),
          ),
          Expanded(
            // The empty state scrolls instead of overflowing when
            // the keyboard is open: the header button makes the top
            // taller, so the remaining space can be shorter than
            // the empty state. The min-height box keeps it centred
            // when it fits and scrollable when it does not.
            child: filtered.isEmpty
                ? LayoutBuilder(
                    builder: (context, constraints) {
                      return SingleChildScrollView(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: constraints.maxHeight,
                          ),
                          child: Center(
                            child: searching
                                ? LocketEmptyState(
                                    icon: Icons.search_off,
                                    title: AppStrings.t('noResults', locale),
                                    actionLabel: AppStrings.t(
                                      'clearSearch',
                                      locale,
                                    ),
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
                                    message: AppStrings.t(
                                      'assetsEmptyHint',
                                      locale,
                                    ),
                                  ),
                          ),
                        ),
                      );
                    },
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
                          LocketSpacing.pagePadding,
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

  /// The chosen symbol for kinds that need one: the coin variant
  /// ('emami'/'bahar'/'half'/'quarter') or the crypto symbol
  /// ('BTC'/'SOL'). The rateKey derives from it via [rateKeyFor]
  /// (R-112: the rate link is a stored field, never name-guessed).
  late String _symbol = widget.existing?.symbol ?? '';

  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _amountController = TextEditingController(
    text: widget.existing == null
        ? ''
        : toLocalizedDigits(widget.existing!.amount.toString(), widget.locale),
  );
  late final TextEditingController _purchaseController = TextEditingController(
    text: widget.existing?.purchasePriceToman == null
        ? ''
        : toLocalizedDigits(
            widget.existing!.purchasePriceToman!.toString(),
            widget.locale,
          ),
  );

  @override
  void initState() {
    super.initState();
    // The live Toman preview (R-132) updates as the amount changes.
    _amountController.addListener(_onPreviewChanged);
    _kind = widget.existing?.kind ?? 'cash';
    _symbol = _defaultSymbolForKind(_kind, widget.existing);
  }

  void _onPreviewChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  /// Picks a sensible symbol when the kind changes: fiat is always
  /// USD; a legacy crypto row keeps its inferred symbol; everything
  /// else starts empty and the owner picks.
  String _defaultSymbolForKind(String kind, OtherAsset? existing) {
    if (kind == 'dollar') {
      return 'USD';
    }
    if (existing != null && existing.kind == kind) {
      return existing.symbol;
    }
    return '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    _purchaseController.dispose();
    super.dispose();
  }

  /// The live preview value in Toman, recomputed from the current
  /// form state and the shared cached rates (marked stale exactly
  /// like the list rows when the cache is old).
  int? _previewValue() {
    final amount = parseLocalizedNumber(_amountController.text.trim());
    if (amount == null) {
      return null;
    }
    final draft = OtherAsset(
      kind: _kind,
      name: _nameController.text.trim(),
      amount: amount,
      unit: unitForKind(_kind),
      rateKey: rateKeyFor(_kind, _symbol),
    );
    return assetValuation(draft, RatesNotifier.latest.value).valueToman;
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final existing = widget.existing;
    final scheme = LocketTheme.colorsOf(context);
    final needsSymbol = _kind == 'coin' || _kind == 'cryptocurrency';
    final preview = _previewValue();
    return EditBottomSheet(
      title: AppStrings.t(existing == null ? 'newAsset' : 'editAsset', locale),
      formKey: _formKey,
      locale: locale,
      onSave: () {
        final amount = parseLocalizedNumber(_amountController.text.trim()) ?? 0;
        final purchase = parseLocalizedNumber(_purchaseController.text.trim());
        Navigator.of(context).pop(
          OtherAsset(
            kind: _kind,
            name: _nameController.text.trim(),
            amount: amount,
            unit: unitForKind(_kind),
            rateKey: rateKeyFor(_kind, _symbol),
            symbol: _kind == 'dollar' ? 'USD' : (needsSymbol ? _symbol : ''),
            purchasePriceToman: purchase == null
                ? existing?.purchasePriceToman
                : purchase.round(),
            purchaseAtMillis: existing?.purchaseAtMillis,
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
                _symbol = _defaultSymbolForKind(value, widget.existing);
              });
            }
          },
        ),
        // The symbol picker: which coin, which crypto. Fiat is always
        // USD and the other kinds have no symbol, so the picker shows
        // only where it matters (R-132).
        if (needsSymbol)
          DropdownButtonFormField<String>(
            initialValue: _symbol,
            decoration: InputDecoration(
              labelText: AppStrings.t('symbol', locale),
              prefixIcon: Icon(
                assetKindIcon(_kind),
                size: 20,
                color: scheme.primaryText,
              ),
            ),
            items:
                (_kind == 'coin'
                        ? const ['emami', 'bahar', 'half', 'quarter']
                        : const ['BTC', 'SOL'])
                    .map((key) {
                      return DropdownMenuItem(
                        value: key,
                        child: Text(_symbolLabel(key, locale)),
                      );
                    })
                    .toList(),
            onChanged: (value) {
              if (value != null) {
                setState(() {
                  _symbol = value;
                });
              }
            },
            validator: (value) {
              if (_kind == 'cryptocurrency' &&
                  (value == null || value.isEmpty)) {
                return AppStrings.t('chooseSymbol', locale);
              }
              return null;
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
          textInputAction: TextInputAction.next,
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
        LocketTextField(
          controller: _purchaseController,
          keyboardType: const TextInputType.numberWithOptions(),
          textInputAction: TextInputAction.done,
          label: AppStrings.t('purchasePrice', locale),
          validator: (value) {
            final text = value?.trim() ?? '';
            if (text.isEmpty) {
              return null;
            }
            final price = parseLocalizedNumber(text);
            if (price == null || price < 0) {
              return AppStrings.t('invalidAmount', locale);
            }
            return null;
          },
        ),
        // The live Toman preview (R-132): recomputes on every amount
        // or symbol change from the cached rates, with the stale mark
        // when the cache is old. Not a form field: read-only.
        ValueListenableBuilder<bool>(
          valueListenable: BalanceVisibility.hidden,
          builder: (context, hidden, child) {
            final text = hidden
                ? BalanceVisibility.maskedText
                : (preview == null ? '–' : formatToman(preview, locale));
            return Row(
              children: [
                Icon(
                  Icons.calculate_outlined,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(width: LocketSpacing.sm),
                Text(
                  '${AppStrings.t('currentValue', locale)}: ',
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: Text(text, style: LocketTypography.balanceSmall),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  /// Label for one symbol option in the picker.
  String _symbolLabel(String key, String locale) {
    switch (key) {
      case 'emami':
      case 'bahar':
      case 'half':
      case 'quarter':
        // R-142: the map keys are capitalized ('coinEmami'), so the
        // symbol's first letter is capitalized here — the plain
        // 'coin$key' lookup missed and the raw key leaked into the
        // picker.
        return AppStrings.t(
          'coin${key[0].toUpperCase()}${key.substring(1)}',
          locale,
        );
      default:
        return key;
    }
  }
}
