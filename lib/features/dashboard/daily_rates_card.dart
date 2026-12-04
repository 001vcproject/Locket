import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../rates/daily_rates.dart';

/// Daily market rates card for the Dashboard (R-065), modeled on the
/// owner's screenshot: a card with the title, a refresh button, the
/// last-update time, and one row per rate — label on one side, price
/// on the other.
///
/// The card is a plain Design System [LocketCard] in the theme
/// surface colour (R-071), exactly like the other Dashboard cards:
/// it has no own inverted colour. It used to be a charcoal/cream
/// primary-colour card (R-067); the owner asked for it to match its
/// siblings instead. The bold restyle (R-093) keeps that surface and
/// adds the bold treatment inside it: a cobalt icon tile, heavy
/// 20 px rate numerals, and a cobalt filled refresh action.
///
/// Behaviour: the card fetches once when it first appears (once per
/// app open: the Dashboard stays mounted while the app runs) and again
/// on every refresh tap, never on a timer. A failed fetch keeps the
/// last cached rates on screen with a "could not update" note; with
/// no cached rates at all it shows an empty state with a retry button.
/// A fetch failure can never crash the card or block the Dashboard:
/// every error is caught and shown as a state, never thrown.
///
/// Numbers follow the locale (R-064): Persian digits in Persian mode,
/// Latin digits in English mode, through the central formatter. The
/// crypto rows show TGJU's US-dollar price with a dollar sign, never
/// a converted Toman value.
class DailyRatesCard extends StatefulWidget {
  const DailyRatesCard({
    super.key,
    required this.locale,
    this.service,
  });

  final String locale;

  /// Injectable so tests use a fake fetcher; production fetches TGJU.
  final DailyRatesService? service;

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
    _loadCachedThenFetch();
  }

  Future<void> _loadCachedThenFetch() async {
    final cached = await _service.loadCached();
    if (!mounted) {
      return;
    }
    setState(() {
      _rates = cached;
    });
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
                const SizedBox(width: LocketSpacing.sm),
                if (_loading)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  // Bold (R-093): the refresh is a cobalt filled
                  // action, not a quiet icon — white on cobalt is
                  // 6.06:1 light, 4.69:1 dark.
                  IconButton.filled(
                    icon: const Icon(Icons.refresh),
                    tooltip: AppStrings.t('refresh', locale),
                    onPressed: _refresh,
                    style: IconButton.styleFrom(
                      backgroundColor: scheme.primary,
                      foregroundColor: scheme.onPrimary,
                    ),
                  ),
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
              _rateRow(
                AppStrings.t('bitcoin', locale),
                '\$${formatDecimal(rates.bitcoinUsd, locale)}',
              ),
              _rateRow(
                AppStrings.t('solana', locale),
                '\$${formatDecimal(rates.solanaUsd, locale)}',
              ),
            ] else if (_loading) ...[
              const SizedBox(
                height: 24,
                width: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ] else ...[
              // U-N4: the empty state has an icon, like every other
              // empty state in the app.
              Icon(
                Icons.trending_up_outlined,
                size: 32,
                color: scheme.primaryText,
              ),
              const SizedBox(height: LocketSpacing.sm),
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
