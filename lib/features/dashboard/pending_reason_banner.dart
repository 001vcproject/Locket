import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../accounting/ledger_store.dart';
import '../sms/bank_detector.dart';

/// Banner message for one newly detected SMS transaction (R-088):
/// how much left or entered which account. The amount is the
/// absolute value with the active locale's digits (R-064); the
/// direction comes from the sign, never from colour alone.
String smsTransactionBannerMessage(
  LedgerDocument doc,
  String accountName,
  String locale,
) {
  final amount = formatToman(doc.amountToman.abs(), locale);
  final name = bankDisplayName(accountName, locale);
  final template = doc.amountToman < 0
      ? AppStrings.t('smsTransactionLeft', locale)
      : AppStrings.t('smsTransactionEntered', locale);
  return template
      .replaceAll('{amount}', amount)
      .replaceAll('{account}', name);
}

/// Notification banner for a newly detected SMS transaction
/// (R-088, D-086). It sits at the top of the Dashboard and offers
/// two actions: add a reason for the transaction, or record it with
/// no reason. Either action handles the transaction, so its banner
/// never reappears. The banner itself never edits the ledger — the
/// callbacks do that — so it stays usable in tests without storage.
///
/// Bold restyle (R-093): the accent icon tile and the filled
/// "Add reason" action make the banner a visible moment instead of
/// a quiet note, while the surface stays the pale primary
/// container so it never competes with the deep hero below it.
class TransactionReasonBanner extends StatelessWidget {
  const TransactionReasonBanner({
    super.key,
    required this.document,
    required this.accountName,
    required this.locale,
    required this.onAddReason,
    required this.onNoReason,
  });

  final LedgerDocument document;
  final String accountName;
  final String locale;
  final VoidCallback onAddReason;
  final VoidCallback onNoReason;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(LocketRadii.large),
        border: Border.all(
          color: colors.borderSubtle,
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
                  // D-156: the banner icon sits on the accent
                  // container with an accent icon — the tile
                  // language the rest of the app uses.
                  color: colors.primaryContainer,
                  borderRadius:
                      BorderRadius.circular(LocketRadii.medium),
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.sms_outlined,
                  size: 22,
                  color: colors.primaryText,
                ),
              ),
              const SizedBox(width: LocketSpacing.md),
              Expanded(
                child: Text(
                  smsTransactionBannerMessage(
                    document,
                    accountName,
                    locale,
                  ),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.sm),
          // Wrap, not Row: the two Persian labels together are
          // wider than a 320 px banner, so they stack instead of
          // overflowing. "Add reason" is the primary action — the
          // filled primary button — and "No reason" stays quiet.
          Wrap(
            alignment: WrapAlignment.end,
            spacing: LocketSpacing.sm,
            children: [
              LocketTextButton(
                label: AppStrings.t('noReason', locale),
                onPressed: onNoReason,
                foregroundColor: colors.onPrimaryContainer,
              ),
              LocketPrimaryButton(
                label: AppStrings.t('addReason', locale),
                onPressed: onAddReason,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet for the reason of one transaction (R-088, R-118).
/// The reason is free text in Persian or English, up to 200
/// characters; it is saved exactly as typed. The owner's most-used
/// reasons appear as chips (the top five from the ledger), plus an
/// "Own transfer" chip: tapping it marks the transaction as money
/// that moved between the owner's own accounts, so the report
/// excludes it from the in/out totals (R-118). Pops with the typed
/// text and the own-transfer choice when the owner saves, or null
/// when the sheet is dismissed — the caller saves via
/// [LedgerStore.setDocumentReason] and removes the document from
/// the pending list, so dismissing the sheet leaves the banner in
/// place.
class ReasonSheetResult {
  const ReasonSheetResult({required this.reason, required this.isOwnTransfer});

  final String reason;
  final bool isOwnTransfer;
}

Future<ReasonSheetResult?> showTransactionReasonSheet({
  required BuildContext context,
  required String locale,
  String initialReason = '',
  List<String> topReasons = const [],
  bool initialOwnTransfer = false,
}) async {
  final controller = TextEditingController(text: initialReason);
  final formKey = GlobalKey<FormState>();
  final result = await showEditSheet<ReasonSheetResult>(
    context: context,
    builder: (sheetContext) => EditBottomSheet(
      title: AppStrings.t('transactionReason', locale),
      formKey: formKey,
      locale: locale,
      fields: [
        // R-118 chips: the five most-used reasons, then the Own
        // transfer chip. A reason chip fills the field (still
        // editable afterwards); the Own-transfer chip saves the
        // sheet at once with the flag set, keeping whatever reason
        // text is already typed.
        Wrap(
          spacing: LocketSpacing.sm,
          runSpacing: LocketSpacing.sm,
          children: [
            for (final reason in topReasons)
              ActionChip(
                label: Text(reason),
                onPressed: () {
                  controller.value = TextEditingValue(
                    text: reason,
                    selection: TextSelection.collapsed(
                      offset: reason.length,
                    ),
                  );
                },
              ),
            ActionChip(
              avatar: Icon(
                Icons.swap_horiz,
                size: 16,
                color: LocketTheme.colorsOf(sheetContext).primaryText,
              ),
              label: Text(AppStrings.t('ownTransfer', locale)),
              onPressed: () {
                Navigator.of(sheetContext).pop(
                  ReasonSheetResult(
                    reason: controller.text,
                    isOwnTransfer: true,
                  ),
                );
              },
            ),
          ],
        ),
        LocketTextField(
          controller: controller,
          label: AppStrings.t('reason', locale),
          hint: AppStrings.t('reasonHint', locale),
          maxLength: 200,
          maxLines: 2,
          autofocus: topReasons.isEmpty,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (formKey.currentState?.validate() ?? false) {
              Navigator.of(sheetContext).pop(
                ReasonSheetResult(
                  reason: controller.text,
                  isOwnTransfer: initialOwnTransfer,
                ),
              );
            }
          },
        ),
      ],
      onSave: () => Navigator.of(sheetContext).pop(
        ReasonSheetResult(
          reason: controller.text,
          isOwnTransfer: initialOwnTransfer,
        ),
      ),
    ),
  );
  // The controller is deliberately not disposed here: the sheet's
  // pop animation is still playing when this future completes, and
  // the text field is still listening. The original R-088 sheet had
  // the same shape; the controller is garbage-collected with the
  // closed route.
  return result;
}
