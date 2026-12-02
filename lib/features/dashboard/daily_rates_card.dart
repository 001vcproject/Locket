import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';
import '../rates/daily_rates.dart';

/// Daily market rates card for the Dashboard (R-065), modeled on the
/// owner's screenshot: a card with the title, a refresh button, the
/// last-update time, and one row per rate — label on one side, price
/// on the other.
///
/// The card uses the theme primary colour (R-067): charcoal with cream
/// text in light mode, cream with charcoal text in dark mode. It is
/// never green: the owner's two brand colours are the only palette.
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

  /// Card colours come from the theme (R-067): primary for the card
  /// background, onPrimary for everything on it, so the card flips
  /// with the theme instead of staying one fixed colour.
  Color get _cardColor => Theme.of(context).colorScheme.primary;
  Color get _onCard => Theme.of(context).colorScheme.onPrimary;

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

  Widget _rateRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AppTypography.bodyMedium.copyWith(color: _onCard),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              value,
              style: AppTypography.numberText.copyWith(
                color: _onCard,
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.end,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final rates = _rates;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(AppRadii.extraLarge),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  AppStrings.t('dailyRates', locale),
                  style: AppTypography.titleMedium.copyWith(
                    color: _onCard,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (rates != null)
                Text(
                  AppStrings.t('ratesUpdatedAt', locale).replaceFirst(
                    '{time}',
                    _timeOfDay(rates.fetchedAtMillis),
                  ),
                  style: AppTypography.caption.copyWith(
                    color: _onCard.withValues(alpha: 0.85),
                  ),
                ),
              const SizedBox(width: AppSpacing.sm),
              if (_loading)
                SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _onCard,
                  ),
                )
              else
                IconButton(
                  icon: Icon(Icons.refresh, color: _onCard),
                  tooltip: AppStrings.t('refresh', locale),
                  onPressed: _refresh,
                ),
            ],
          ),
          if (_failed && rates != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Icon(
                  Icons.warning_amber_outlined,
                  size: 16,
                  color: _onCard,
                ),
                const SizedBox(width: AppSpacing.xs),
                Text(
                  AppStrings.t('ratesUpdateFailed', locale),
                  style: AppTypography.caption.copyWith(
                    color: _onCard.withValues(alpha: 0.85),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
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
            SizedBox(
              height: 24,
              width: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: _onCard,
              ),
            ),
          ] else ...[
            Text(
              AppStrings.t('ratesEmpty', locale),
              style: AppTypography.bodyMedium.copyWith(color: _onCard),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              AppStrings.t('ratesUnavailable', locale),
              style: AppTypography.caption.copyWith(
                color: _onCard.withValues(alpha: 0.85),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _onCard,
                foregroundColor: _cardColor,
              ),
              onPressed: _loading ? null : _refresh,
              child: Text(AppStrings.t('tryAgain', locale)),
            ),
          ],
        ],
      ),
    );
  }
}
