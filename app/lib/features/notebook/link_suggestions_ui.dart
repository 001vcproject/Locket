/// Link-suggestion card and manual pickers (step 6.4, R-035).
///
/// Shared by the notifications center, Home attention (via the
/// center), the obligation detail and the transaction detail:
/// every surface shows the same pair and the same two owner
/// choices, confirm or reject. Nothing links from here without
/// the confirm tap.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/db/database.dart';
import '../../core/money.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../ui/components.dart';
import '../accounting/accounts.dart' show transactionTitle;
import '../accounting/transactions.dart' show jalaliDayLabel;
import 'obligations.dart';
import 'transaction_linking.dart';

/// Persian explanation of what confirming would record.
String linkEffectText(LinkSuggestion suggestion) {
  final hidden = hideAmountsSetting.value;
  String toman(int rial) =>
      hidden ? '•••••• تومان' : '${formatToman(rial)} تومان';
  final obligation = suggestion.obligation;
  if (obligation == null) {
    return 'با تأیید، این یادآوری انجام‌شده می‌شود.';
  }
  final payment = suggestion.paymentRial;
  if (payment >= obligation.remainingRial) {
    return 'با تأیید، «${obligation.obligation.title}» تسویه می‌شود.';
  }
  final rest = obligation.remainingRial - payment;
  return 'با تأیید، ${toman(payment)} پرداخت ثبت می‌شود و '
      '${toman(rest)} مانده باز می‌ماند.';
}

/// One suggested pair with confirm/reject. [onConfirm] and
/// [onReject] do the write and reload their surface.
class LinkSuggestionCard extends StatelessWidget {
  const LinkSuggestionCard({
    super.key,
    required this.suggestion,
    required this.onConfirm,
    required this.onReject,
  });

  final LinkSuggestion suggestion;
  final VoidCallback onConfirm;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final hidden = hideAmountsSetting.value;
    final s = suggestion;
    return LocketCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const LocketIconChip(
                icon: Icons.link_outlined,
                color: LocketColors.warning,
              ),
              const SizedBox(width: LocketSpace.x3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'این تراکنش، ${s.targetKindLabel} «${s.targetTitle}» است؟',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${transactionTitle(s.tx)}، ${s.bankName}، '
                      '${jalaliDayLabel(s.txAt)}',
                      style: const TextStyle(
                        color: LocketColors.textSecondary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              TomanText(
                s.isCredit ? s.tx.amountRial : -s.tx.amountRial,
                hidden: hidden,
                showPlus: s.isCredit,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: LocketSpace.x2),
          Text(
            s.isExact
                ? 'مبلغ دقیقاً به اندازه ${s.targetKindLabel} است. '
                      '${linkEffectText(s)}'
                : 'مبلغ نزدیک است'
                      '${hidden ? '' : ' (اختلاف ${formatToman(s.diffRial)} تومان)'}. '
                      '${linkEffectText(s)}',
            style: const TextStyle(
              color: LocketColors.textSecondary,
              fontSize: 12.5,
            ),
          ),
          const SizedBox(height: LocketSpace.x3),
          Row(
            children: [
              Expanded(
                child: LocketButton(label: 'تأیید پیوند', onPressed: onConfirm),
              ),
              const SizedBox(width: LocketSpace.x3),
              Expanded(
                child: LocketButton(
                  label: 'رد کردن',
                  kind: LocketButtonKind.secondary,
                  onPressed: onReject,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Manual picker from an obligation: recent unlinked
/// transactions in the settling direction. Returns the chosen
/// transaction id, or null. The caller confirms the effect in a
/// dialog before linking (different amounts allowed, PRD 5).
Future<String?> showObligationTxPicker(
  BuildContext context, {
  required LocketDatabase database,
  required ObligationEntry entry,
}) async {
  final candidates = await TransactionLinkingService(database)
      .transactionsForObligation(entry);
  if (!context.mounted) return null;
  return showLocketSheet<String>(
    context,
    child: _PickerSheet(
      title: 'پیوند با تراکنش بانکی',
      emptyMessage:
          'تراکنش بانکی پیوندنخورده‌ای در جهت درست پیدا نشد. '
          'تراکنش‌ها از پیامک بانک‌های تأییدشده می‌آیند.',
      children: [
        for (final candidate in candidates)
          ListTile(
            leading: LocketIconChip(
              icon: candidate.isCredit
                  ? Icons.arrow_downward
                  : Icons.arrow_upward,
              color: candidate.isCredit
                  ? LocketColors.positive
                  : LocketColors.accent,
            ),
            title: Text(
              transactionTitle(candidate.tx),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              '${candidate.bankName}، ${jalaliDayLabel(candidate.txAt)}'
              '${candidate.isExact ? '، مبلغ دقیق' : ''}',
            ),
            trailing: TomanText(
              candidate.isCredit
                  ? candidate.tx.amountRial
                  : -candidate.tx.amountRial,
              hidden: hideAmountsSetting.value,
              showPlus: candidate.isCredit,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            onTap: () => Navigator.of(context).pop(candidate.tx.id),
          ),
      ],
    ),
  );
}

/// Manual picker from a transaction: open obligations in the
/// settling direction plus amount-bearing reminders. Returns
/// the chosen target, or null.
Future<(LinkTargetKind, String)?> showTxTargetPicker(
  BuildContext context, {
  required LocketDatabase database,
  required BankTransaction tx,
}) async {
  final targets = await TransactionLinkingService(database)
      .targetsForTransaction(tx);
  if (!context.mounted) return null;
  return showLocketSheet<(LinkTargetKind, String)>(
    context,
    child: _PickerSheet(
      title: 'پیوند دستی به دفترچه',
      emptyMessage:
          'مورد بازی در دفترچه برای این جهت تراکنش نیست. '
          'اول بدهی، قسط، چک یا یادآوری قبض بسازید.',
      children: [
        for (final entry in targets.obligations)
          ListTile(
            leading: const LocketIconChip(icon: Icons.receipt_long_outlined),
            title: Text(
              entry.obligation.title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              hideAmountsSetting.value
                  ? entry.subtitleWithoutAmount
                  : entry.subtitle,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.of(context)
                    .pop((LinkTargetKind.obligation, entry.obligation.id)),
          ),
        for (final entry in targets.reminders)
          ListTile(
            leading: const LocketIconChip(icon: Icons.alarm_outlined),
            title: Text(
              entry.reminder.title,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(
              hideAmountsSetting.value
                  ? entry.subtitleWithoutAmount
                  : entry.subtitle,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () =>
                Navigator.of(context)
                    .pop((LinkTargetKind.reminder, entry.reminder.id)),
          ),
      ],
    ),
  );
}

class _PickerSheet extends StatelessWidget {
  const _PickerSheet({
    required this.title,
    required this.emptyMessage,
    required this.children,
  });

  final String title;
  final String emptyMessage;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: LocketSpace.x2),
          const Text(
            'پیوند فقط با تأیید شما ثبت می‌شود و هر وقت خواستید '
            'می‌توانید برش دارید.',
            style: TextStyle(color: LocketColors.textSecondary),
          ),
          const SizedBox(height: LocketSpace.x3),
          if (children.isEmpty)
            LocketEmptyState(
              icon: Icons.link_off_outlined,
              message: emptyMessage,
            )
          else
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: children,
              ),
            ),
        ],
      ),
    );
  }
}

/// Confirm dialog for a manual link, spelling out the effect on
/// the remaining amount before anything is written.
Future<bool> confirmManualLink(
  BuildContext context, {
  required String targetTitle,
  required int paymentRial,
  required int remainingRial,
}) async {
  final hidden = hideAmountsSetting.value;
  String toman(int rial) =>
      hidden ? '•••••• تومان' : '${formatToman(rial)} تومان';
  final rest = remainingRial - paymentRial;
  final effect = rest <= 0
      ? '«$targetTitle» تسویه می‌شود.'
      : '${toman(paymentRial)} پرداخت ثبت می‌شود و '
            '${toman(rest)} مانده باز می‌ماند.';
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('پیوند این تراکنش؟'),
      content: Text(effect),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('انصراف'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('تأیید پیوند'),
        ),
      ],
    ),
  );
  return ok == true;
}
