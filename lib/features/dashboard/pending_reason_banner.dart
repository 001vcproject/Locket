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
        borderRadius: BorderRadius.circular(LocketRadii.medium),
      ),
      padding: const EdgeInsets.all(LocketSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.sms_outlined,
                size: 20,
                color: colors.onPrimaryContainer,
              ),
              const SizedBox(width: LocketSpacing.sm),
              Expanded(
                child: Text(
                  smsTransactionBannerMessage(
                    document,
                    accountName,
                    locale,
                  ),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.sm),
          // Wrap, not Row: the two Persian labels together are
          // wider than a 320 px banner, so they stack instead of
          // overflowing.
          Wrap(
            alignment: WrapAlignment.end,
            spacing: LocketSpacing.sm,
            children: [
              LocketTextButton(
                label: AppStrings.t('noReason', locale),
                onPressed: onNoReason,
                foregroundColor: colors.onPrimaryContainer,
              ),
              LocketTextButton(
                label: AppStrings.t('addReason', locale),
                onPressed: onAddReason,
                foregroundColor: colors.onPrimaryContainer,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet for the reason of one transaction (R-088). The
/// reason is free text in Persian or English, up to 200 characters;
/// it is saved exactly as typed. Pops with the typed text when the
/// owner saves, or null when the sheet is dismissed — the caller
/// saves via [LedgerStore.setDocumentReason] and removes the
/// document from the pending list, so dismissing the sheet leaves
/// the banner in place.
Future<String?> showTransactionReasonSheet({
  required BuildContext context,
  required String locale,
  String initialReason = '',
}) {
  final controller = TextEditingController(text: initialReason);
  final formKey = GlobalKey<FormState>();
  return showEditSheet<String>(
    context: context,
    builder: (sheetContext) => EditBottomSheet(
      title: AppStrings.t('transactionReason', locale),
      formKey: formKey,
      locale: locale,
      fields: [
        LocketTextField(
          controller: controller,
          label: AppStrings.t('reason', locale),
          hint: AppStrings.t('reasonHint', locale),
          maxLength: 200,
          maxLines: 2,
          autofocus: true,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) {
            if (formKey.currentState?.validate() ?? false) {
              Navigator.of(sheetContext).pop(controller.text);
            }
          },
        ),
      ],
      onSave: () => Navigator.of(sheetContext).pop(controller.text),
    ),
  );
}
