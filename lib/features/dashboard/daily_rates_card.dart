import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../rates/daily_rates.dart';
import '../rates/price_provider.dart';

/// Daily market rates card for the Dashboard (R-065), modeled on the
/// owner's screenshot: a card with the title, the last-update time,
/// and one row per rate — label on one side, price on the other.
///
/// The card is a plain Design System [LocketCard] in the theme
/// surface colour (R-071), exactly like the other Dashboard cards:
/// it has no own inverted colour. It used to be a charcoal/cream
/// primary-colour card (R-067); the owner asked for it to match its
/// siblings instead. The bold restyle (R-093) keeps that surface and
/// adds the bold treatment inside it: a cobalt icon tile and heavy
/// 20 px rate numerals.
///
/// Behaviour: the card fetches once when it first appears (once per
/// app open: the Dashboard stays mounted while the app runs) and
/// again whenever the Dashboard's refresh signal fires (R-124). It
/// has no own refresh button: the Dashboard keeps one refresh per
/// page, so the card is a pure display fed by the shared rates load.
/// Every fetched (and cached) set is published to the shared
/// [RatesNotifier] (R-132), so the Dashboard total and the asset
/// values recompute at the same moment — the reactive revaluation
/// has exactly one trigger, the rates load. A failed fetch keeps
/// the last cached rates on screen with a "could not update" note;
/// with no cached rates at all it shows an empty state with a retry
/// button. A fetch failure can never crash the card or block the
/// Dashboard: every error is caught and shown as a state, never
/// thrown. While the first load is running, the rows are skeleton
/// bars (R-125), not a bare spinner.
///
/// Numbers follow the locale (R-064): Persian digits in Persian
/// mode, Latin digits in English mode, through the central
/// formatter. Crypto rows show the Toman value as the primary
/// figure with the USD price secondary (R-132: everything in Toman,
/// USD only as the source reference); the three coin variants only
/// show rows when the source gave them a price.
class DailyRatesCard extends StatefulWidget {
  const DailyRatesCard({
    super.key,
    required this.locale,
    this.service,
    this.refreshSignal,
  });

  final String locale;

  /// Injectable so tests use a fake fetcher; production fetches TGJU.
  final DailyRatesService? service;

  /// The Dashboard's refresh signal (R-124): the card refetches
  /// whenever this notifier's value changes. Null in tests that
  /// drive the card directly.
  final ValueNotifier<int>? refreshSignal;

  @override
  State<DailyRatesCard> createState() => _DailyRatesCardState();
}

class _DailyRatesCardState extends State<DailyRatesCard> {
  late final DailyRatesService _service =
      widget.service ?? DailyRatesService();
  DailyRates? _rates;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    widget.refreshSignal?.addListener(_onRefreshSignal);
    _loadCachedThenFetch();
  }

  @override
  void dispose() {
    widget.refreshSignal?.removeListener(_onRefreshSignal);
    super.dispose();
  }

  void _onRefreshSignal() {
    _refresh();
  }

  Future<void> _loadCachedThenFetch() async {
    final cached = await _service.loadCached();
    if (!mounted) {
      return;
    }
    setState(() {
      _rates = cached;
    });
    // Seed the shared notifier from the cache (R-132): the asset
    // values price themselves before the first fetch finishes. The
    // seed does not push a previous set — there is nothing before it.
    if (cached != null) {
      RatesNotifier.ensureSeeded().then((_) {
        RatesNotifier.latest.value ??= cached;
      });
    }
    await _fetchOnce();
  }

  /// Manual refresh: ignored while a fetch is already running, so a
  /// tap can never start a second parallel fetch.
  Future<void> _refresh() async {
    if (_loading) {
      return;
    }
    await _fetchOnce();
  }

  Future<void> _fetchOnce() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final rates = await _service.fetch();
      await _service.saveCached(rates);
      // One trigger for the whole app's revaluation (R-132): the
      // shared notifier publishes the fresh set, and every listener
      // (Dashboard total, asset values) recomputes at once.
      RatesNotifier.update(rates);
      if (!mounted) {
        return;
      }
      setState(() {
        _rates = rates;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        // Keep the cached rates on screen; only the note changes.
        _failed = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  String _timeOfDay(int millis) {
    final time = DateTime.fromMillisecondsSinceEpoch(millis).toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return toLocalizedDigits(
      '${two(time.hour)}:${two(time.minute)}',
      widget.locale,
    );
  }

  /// One rate row: label on one side, heavy numeral on the other.
  /// The value scales down instead of overflowing a narrow card
  /// (a long Toman figure at 20 px is wider than the row allows).
  Widget _rateRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LocketSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: LocketTypography.bodyMedium,
            ),
          ),
          const SizedBox(width: LocketSpacing.md),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Text(
                  value,
                  style: LocketTypography.balanceSmall,
                  textAlign: TextAlign.end,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A crypto rate row (R-132): the Toman value is the primary
  /// figure (unit price x dollar rate, the number every valuation
  /// uses), the raw USD price secondary after it — the source
  /// reference, never the leading number.
  Widget _cryptoRateRow(String label, double usdPrice, int dollarToman, String locale) {
    final toman = dollarToman > 0 ? (usdPrice * dollarToman).round() : null;
    final valueText = toman == null
        ? '–'
        : formatToman(toman, locale);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: LocketSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: LocketTypography.bodyMedium,
            ),
          ),
          const SizedBox(width: LocketSpacing.md),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerEnd,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      valueText,
                      style: LocketTypography.balanceSmall,
                      textAlign: TextAlign.end,
                    ),
                    const SizedBox(width: LocketSpacing.xs),
                    Text(
                      '\$${formatDecimal(usdPrice, locale)}',
                      style: LocketTypography.caption.copyWith(
                        color: LocketTheme.colorsOf(context).onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final rates = _rates;
    return LocketCard(
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius:
                        BorderRadius.circular(LocketRadii.medium),
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.trending_up_outlined,
                    size: 22,
                    color: scheme.primaryText,
                  ),
                ),
                const SizedBox(width: LocketSpacing.md),
                Expanded(
                  child: Text(
                    AppStrings.t('dailyRates', locale),
                    style: LocketTypography.cardTitle,
                  ),
                ),
                if (rates != null)
                  Text(
                    AppStrings.t('ratesUpdatedAt', locale).replaceFirst(
                      '{time}',
                      _timeOfDay(rates.fetchedAtMillis),
                    ),
                    style: LocketTypography.caption.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                // R-124: no own refresh button — the Dashboard keeps
                // one refresh per page. A small spinner while a
                // refresh is running (cached rates still on screen);
                // the first load shows skeleton rows instead.
                if (_loading && rates != null) ...[
                  const SizedBox(width: LocketSpacing.sm),
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
              ],
            ),
            if (_failed && rates != null) ...[
              const SizedBox(height: LocketSpacing.xs),
              Row(
                children: [
                  Icon(
                    Icons.warning_amber_outlined,
                    size: 16,
                    color: LocketTheme.colorsOf(context).warning.color,
                  ),
                  const SizedBox(width: LocketSpacing.xs),
                  Expanded(
                    child: Text(
                      AppStrings.t('ratesUpdateFailed', locale),
                      style: LocketTypography.caption.copyWith(
                        color: scheme.warning.color,
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: LocketSpacing.sm),
            if (rates != null) ...[
              _rateRow(
                AppStrings.t('goldPerGram', locale),
                formatToman(rates.goldPerGramToman, locale),
              ),
              _rateRow(
                AppStrings.t('usDollar', locale),
                formatToman(rates.dollarToman, locale),
              ),
              _rateRow(
                AppStrings.t('emamiCoin', locale),
                formatToman(rates.emamiCoinToman, locale),
              ),
              // The three Azadi coin variants (R-132): rows only
              // when the source gave them a price — a missing rate
              // is never shown as a zero.
              if (rates.baharCoinToman > 0)
                _rateRow(
                  AppStrings.t('coinBahar', locale),
                  formatToman(rates.baharCoinToman, locale),
                ),
              if (rates.halfCoinToman > 0)
                _rateRow(
                  AppStrings.t('coinHalf', locale),
                  formatToman(rates.halfCoinToman, locale),
                ),
              if (rates.quarterCoinToman > 0)
                _rateRow(
                  AppStrings.t('coinQuarter', locale),
                  formatToman(rates.quarterCoinToman, locale),
                ),
              // Crypto in Toman (R-132), the USD price secondary —
              // everything on the card reads as Toman first.
              _cryptoRateRow(
                AppStrings.t('bitcoin', locale),
                rates.bitcoinUsd,
                rates.dollarToman,
                locale,
              ),
              _cryptoRateRow(
                AppStrings.t('solana', locale),
                rates.solanaUsd,
                rates.dollarToman,
                locale,
              ),
            ] else if (_loading) ...[
              // R-125: skeleton rows while the first load runs, one
              // per rate row, so the card already has its shape.
              for (var i = 0; i < 5; i++) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: LocketSpacing.sm,
                  ),
                  child: Row(
                    children: [
                      const LocketSkeleton(width: 120, height: 16),
                      const Spacer(),
                      const LocketSkeleton(width: 96, height: 20),
                    ],
                  ),
                ),
              ],
            ] else ...[
              // U-N06: no icon here. The card header already carries
              // the trend icon in its tile, so a second one in the
              // empty state showed the same icon twice.
              Text(
                AppStrings.t('ratesEmpty', locale),
                style: LocketTypography.bodyMedium,
              ),
              const SizedBox(height: LocketSpacing.sm),
              Text(
                AppStrings.t('ratesUnavailable', locale),
                style: LocketTypography.caption.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: LocketSpacing.md),
              LocketPrimaryButton(
                label: AppStrings.t('tryAgain', locale),
                onPressed: _loading ? null : _refresh,
              ),
            ],
          ],
      ),
    );
  }
}
