import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../accounting/ledger_store.dart';
import '../sms/bank_detector.dart';

/// Banner message for one held balance check (R-116): what the bank
/// stated, against what the balance was before. Both amounts use the
/// active locale's digits (R-064).
String balanceCheckBannerMessage(
  PendingBalanceCheck check,
  String accountName,
  String locale,
) {
  final stated = formatToman(check.statedBalanceToman, locale);
  final previous = formatToman(check.previousBalanceToman, locale);
  final name = bankDisplayName(accountName, locale);
  return AppStrings.t('balanceLooksWrongBody', locale)
      .replaceAll('{account}', name)
      .replaceAll('{stated}', stated)
      .replaceAll('{previous}', previous);
}

/// Notification banner for a bank-stated balance that looks wrong
/// (R-116, D-137). It sits at the top of the Dashboard, ahead of the
/// reason banner: a wrong balance affects every number on the page,
/// so it is decided first. It offers two actions: accept the stated
/// balance (writes the adjustment the SMS would have written) or
/// ignore it (drops the stated balance). Either action handles the
/// check, so its banner never reappears. The banner itself never
/// edits the ledger — the callbacks do that — so it stays usable in
/// tests without storage.
///
/// The banner is a warning, not an error: the amber icon tile says
/// "look at this" without shouting, while the surface stays the pale
/// primary container like the reason banner, so the two banners read
/// as one family.
class BalanceCheckBanner extends StatelessWidget {
  const BalanceCheckBanner({
    super.key,
    required this.check,
    required this.accountName,
    required this.locale,
    required this.onAccept,
    required this.onIgnore,
  });

  final PendingBalanceCheck check;
  final String accountName;
  final String locale;
  final VoidCallback onAccept;
  final VoidCallback onIgnore;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(LocketRadii.large),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      padding: const EdgeInsets.all(LocketSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.warning.color,
                  borderRadius:
                      BorderRadius.circular(LocketRadii.medium),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.warning_amber_outlined,
                  size: 22,
                  color: colors.onPrimary,
                ),
              ),
              const SizedBox(width: LocketSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      AppStrings.t('balanceLooksWrong', locale),
                      style: LocketTypography.bodyMedium.copyWith(
                        color: colors.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: LocketSpacing.xs),
                    Text(
                      balanceCheckBannerMessage(
                        check,
                        accountName,
                        locale,
                      ),
                      style: LocketTypography.bodyMedium.copyWith(
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.sm),
          // Wrap, not Row: the two Persian labels together are
          // wider than a 320 px banner, so they stack instead of
          // overflowing. "Accept" is the primary action — the
          // filled cobalt button — and "Ignore" stays quiet.
          Wrap(
            alignment: WrapAlignment.end,
            spacing: LocketSpacing.sm,
            children: [
              LocketTextButton(
                label: AppStrings.t('ignore', locale),
                onPressed: onIgnore,
                foregroundColor: colors.onPrimaryContainer,
              ),
              LocketPrimaryButton(
                label: AppStrings.t('accept', locale),
                onPressed: onAccept,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
