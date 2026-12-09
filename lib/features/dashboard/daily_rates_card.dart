import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../rates/daily_rates.dart';
import '../rates/price_provider.dart';

/// Daily market rates card for the Dashboard (R-065), modeled on the
/// owner's screenshot: a card with the title, the last-update time,
/// and one row per rate — label on one side, price on the other.
/// R-145 restyled the rows: they used to be a horizontal scrolling
/// strip of chips (R-131); now they stack vertically, one row per
/// rate with a hairline between neighbours, after the owner's
/// sample from another project. The same request put a soft Ocean
/// Blue gradient on the card itself (cardSurface fading into
/// surfaceContainer, top-left to bottom-right, both themes) — the
/// gradient effect of the sample, not its dark-green colour.
///
/// The card is a plain Design System [LocketCard] in the theme
/// surface colour (R-071), exactly like the other Dashboard cards:
/// it has no own inverted colour. It used to be a charcoal/cream
/// primary-colour card (R-067); the owner asked for it to match its
/// siblings instead. The bold restyle (R-093) keeps that surface and
/// adds the bold treatment inside it: an accent icon tile and heavy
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

  /// One rate row (R-145): the label on the start side, the heavy
  /// Toman value on the end side — the rates stack vertically, one
  /// row per rate, instead of the old horizontal chip strip. The
  /// row carries the same information the chip did (R-131): the %
  /// change with a green/red arrow below the label, and the USD
  /// price secondary below the Toman value for crypto (R-132).
  /// Everything in Toman; the % is the change against the previous
  /// fetch through [RateQuotes.changePct] — hidden when there is no
  /// previous set (never a made-up 0%). The value scales down
  /// instead of overflowing a narrow row.
  Widget _rateRow({
    required String label,
    required int toman,
    String? rateKey,
    double? usdPrice,
  }) {
    final scheme = LocketTheme.colorsOf(context);
    final changePct = rateKey == null
        ? null
        : RateQuotes.changePct(
            _rates,
            RatesNotifier.previous.value,
            rateKey,
          );
    final up = (changePct ?? 0) >= 0;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: LocketSpacing.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: LocketTypography.labelMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                // The change line: arrow + one decimal, in the
                // direction's colour. A missing previous set renders
                // no change line at all — never a fake 0%.
                if (changePct != null) ...[
                  const SizedBox(height: LocketSpacing.xs),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        up
                            ? Icons.arrow_drop_up
                            : Icons.arrow_drop_down,
                        size: 18,
                        color: up
                            ? scheme.success.color
                            : scheme.error.color,
                      ),
                      Text(
                        '${changePct.abs().toStringAsFixed(1)}%',
                        style: LocketTypography.labelLarge.copyWith(
                          color: up
                              ? scheme.success.color
                              : scheme.error.color,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: LocketSpacing.md),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Directionality(
                textDirection: TextDirection.ltr,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    formatToman(toman, widget.locale),
                    style: LocketTypography.balanceSmall,
                  ),
                ),
              ),
              // Crypto carries its USD price secondary (R-132):
              // the row reads as Toman first, the source reference
              // below.
              if (usdPrice != null) ...[
                const SizedBox(height: LocketSpacing.hairline),
                Text(
                  '\$${formatDecimal(usdPrice, widget.locale)}',
                  style: LocketTypography.labelSmall.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// The rate rows in display order: gold, dollar, Emami coin,
  /// the three Azadi variants only when the source priced them
  /// (R-132), then Bitcoin and Solana in Toman with the USD price
  /// secondary (R-132).
  List<Widget> _rateRows(DailyRates rates) {
    final locale = widget.locale;
    final rows = <Widget>[
      _rateRow(
        label: AppStrings.t('goldPerGram', locale),
        toman: rates.goldPerGramToman,
        rateKey: 'gold',
      ),
      _rateRow(
        label: AppStrings.t('usDollar', locale),
        toman: rates.dollarToman,
        rateKey: 'dollar',
      ),
      _rateRow(
        label: AppStrings.t('emamiCoin', locale),
        toman: rates.emamiCoinToman,
        rateKey: 'emami',
      ),
    ];
    if (rates.baharCoinToman > 0) {
      rows.add(
        _rateRow(
          label: AppStrings.t('coinBahar', locale),
          toman: rates.baharCoinToman,
          rateKey: 'bahar',
        ),
      );
    }
    if (rates.halfCoinToman > 0) {
      rows.add(
        _rateRow(
          label: AppStrings.t('coinHalf', locale),
          toman: rates.halfCoinToman,
          rateKey: 'half',
        ),
      );
    }
    if (rates.quarterCoinToman > 0) {
      rows.add(
        _rateRow(
          label: AppStrings.t('coinQuarter', locale),
          toman: rates.quarterCoinToman,
          rateKey: 'quarter',
        ),
      );
    }
    rows.add(
      _rateRow(
        label: AppStrings.t('bitcoin', locale),
        toman: rates.dollarToman > 0
            ? (rates.bitcoinUsd * rates.dollarToman).round()
            : 0,
        rateKey: 'btc',
        usdPrice: rates.bitcoinUsd,
      ),
    );
    rows.add(
      _rateRow(
        label: AppStrings.t('solana', locale),
        toman: rates.dollarToman > 0
            ? (rates.solanaUsd * rates.dollarToman).round()
            : 0,
        rateKey: 'sol',
        usdPrice: rates.solanaUsd,
      ),
    );
    return rows;
  }

  /// The card surface (R-145): the same rounded card with the same
  /// lift as [LocketCard] (elevation 2, the same shadow tint and
  /// radius, the same padding), but with a soft Ocean Blue gradient
  /// instead of the flat fill — cardSurface fading into
  /// surfaceContainer, top-left to bottom-right, in both themes.
  /// The gradient uses only Ocean Blue surface tokens; no palette
  /// value changes. This is the one exception to the flat-card rule
  /// (D-159): the owner asked for the gradient effect of his sample
  /// card. Built on the same Material + Ink pattern as the design
  /// system's gradient surface, so the shape clips the gradient.
  Widget _gradientSurface({required Widget child}) {
    final scheme = LocketTheme.colorsOf(context);
    return Material(
      color: Colors.transparent,
      elevation: 2,
      shadowColor: scheme.shadowTint.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadii.large),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [scheme.cardSurface, scheme.surfaceContainer],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(LocketSpacing.cardPadding),
          child: child,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    final rates = _rates;
    // The rows are built once per build, then laid out with a
    // hairline between neighbours (R-145).
    final rows = rates == null ? null : _rateRows(rates);
    return _gradientSurface(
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
              // R-145: the rates as vertical rows, one per rate,
              // label on one side and the Toman value on the other,
              // separated by hairlines — the same information the
              // horizontal chips carried (R-131: % change with a
              // green/red arrow; R-132: crypto USD price secondary),
              // stacked under each other instead of scrolling.
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < rows!.length; i++) ...[
                    if (i > 0)
                      Container(
                        height: 1,
                        color: scheme.borderSubtle,
                      ),
                    rows[i],
                  ],
                ],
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
