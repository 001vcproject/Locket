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
/// The banner is styled as a WARNING, not a calm info notice
/// (UI/UX audit 2026-12-07 H-1, D-157): it sits on the amber warning
/// container with the brown warning text and the warning border — the
/// same family the authenticator backup sheet uses — so it cannot be
/// mistaken for the routine reason banner below it. The risky action
/// is demoted: "Accept" writes the stated balance into the ledger, so
/// it is an outlined secondary button (equal weight with "Ignore",
/// also outlined), never the filled primary. When the stated balance
/// differs from the previous one by an order of magnitude, the
/// Dashboard asks for a confirmation before accepting (the R-104
/// guard).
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
    // H-1 (D-157): warning tokens — amber container, brown text, the
    // warning border — instead of the pale info-blue primary
    // container, so the banner cannot read as a routine notice.
    return Container(
      decoration: BoxDecoration(
        color: colors.warning.container,
        borderRadius: BorderRadius.circular(LocketRadii.large),
        border: Border.all(
          color: colors.warningBorder,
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
                        color: colors.warning.onContainer,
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
                        color: colors.warning.onContainer,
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
          // overflowing. H-1 (D-157): "Accept" is the RISKY action —
          // it writes the stated balance into the ledger — so it is
          // demoted from the filled primary to an outlined secondary,
          // and "Ignore" carries the same outlined weight. Neither
          // action outshouts the other; the banner itself is the
          // attention grabber now.
          Wrap(
            alignment: WrapAlignment.end,
            spacing: LocketSpacing.sm,
            children: [
              LocketSecondaryButton(
                label: AppStrings.t('accept', locale),
                onPressed: onAccept,
                foregroundColor: colors.warning.onContainer,
                borderColor: colors.warning.color,
              ),
              LocketSecondaryButton(
                label: AppStrings.t('ignore', locale),
                onPressed: onIgnore,
                foregroundColor: colors.warning.onContainer,
                borderColor: colors.warningBorder,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
