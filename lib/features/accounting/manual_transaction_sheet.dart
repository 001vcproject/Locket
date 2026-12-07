import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../sms/bank_detector.dart';
import 'accounting_models.dart';
import 'ledger_store.dart';

/// Manual transaction entry (R-089): a Design System bottom sheet
/// where the owner records money that moved without a bank SMS —
///
/// for example cash handed over, or a transfer the bank never
/// messaged about. The amount is typed as a positive number and the
/// direction (money in / money out) decides the sign; the account is
/// picked from the owner's bank accounts, and the reason is optional
/// free text (R-088). Amounts accept Persian and Latin digits and are
/// stored as Latin digits (R-064).
///
/// The sheet saves through [LedgerStore.addManualTransaction] and pops
/// with the updated account, so the caller only has to reload its
/// list. No SMS banner is shown: the banner is the SMS path's (R-088)
/// and a manual entry is not an SMS.
class ManualTransactionSheet extends StatefulWidget {
  const ManualTransactionSheet({
    super.key,
    required this.accounts,
    required this.initialAccount,
    required this.locale,
    this.ledgerStore,
  });

  final List<BankAccount> accounts;
  final BankAccount? initialAccount;
  final String locale;

  /// Injectable for tests; defaults to the real store.
  final LedgerStore? ledgerStore;

  @override
  State<ManualTransactionSheet> createState() =>
      _ManualTransactionSheetState();
}

class _ManualTransactionSheetState extends State<ManualTransactionSheet> {
  final _formKey = GlobalKey<FormState>();

  /// Money out is the default: a manual entry most often records
  /// spending the bank never messaged about.
  bool _moneyIn = false;

  /// R-118: true when the entry only moved money between the owner's
  /// own accounts.
  bool _isOwnTransfer = false;
  BankAccount? _account;
  late final TextEditingController _amountController =
      TextEditingController();
  late final TextEditingController _reasonController =
      TextEditingController();

  @override
  void initState() {
    super.initState();
    _account = widget.initialAccount ?? widget.accounts.firstOrNull;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  String _accountLabel(BankAccount account) {
    final name = bankDisplayName(account.bankName, widget.locale);
    if (account.cardNumber.isEmpty) {
      return name;
    }
    return '$name · ${maskNumber(account.cardNumber, widget.locale)}';
  }

  Future<void> _save() async {
    final amount = parseLocalizedInt(_amountController.text.trim()) ?? 0;
    final signed = _moneyIn ? amount : -amount;
    // R-088: the reason is stored exactly as typed (trimmed, never
    // localized) — the same rule the SMS reason flow uses.
    final reason = _reasonController.text.trim();
    final account = _account;
    if (account == null) {
      return;
    }
    try {
      final updated =
          await (widget.ledgerStore ?? LedgerStore()).addManualTransaction(
        account: account,
        amountToman: signed,
        reason: reason,
        isOwnTransfer: _isOwnTransfer,
      );
      if (mounted) {
        Navigator.of(context).pop(updated);
      }
    } catch (_) {
      // The entry was not saved; keep the sheet open so the owner
      // can try again instead of losing what was typed.
      if (mounted) {
        showLocketSnackBar(
          context,
          AppStrings.t('saveFailed', widget.locale),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    // Bold (R-093): the account field carries the accent icon; the
    // direction switcher above already takes the accent fill from
    // the theme when selected.
    final scheme = LocketTheme.colorsOf(context);
    return EditBottomSheet(
      title: AppStrings.t('manualTransaction', locale),
      formKey: _formKey,
      locale: locale,
      onSave: _save,
      fields: [
        SegmentedButton<bool>(
          segments: [
            ButtonSegment(
              value: true,
              icon: const Icon(Icons.arrow_downward),
              label: Text(AppStrings.t('moneyIn', locale)),
            ),
            ButtonSegment(
              value: false,
              icon: const Icon(Icons.arrow_upward),
              label: Text(AppStrings.t('moneyOut', locale)),
            ),
          ],
          selected: {_moneyIn},
          showSelectedIcon: false,
          onSelectionChanged: (selection) {
            setState(() {
              _moneyIn = selection.first;
            });
          },
        ),
        // R-118: the own-transfer toggle. Marking the entry as an
        // own-account transfer excludes it from the report's in/out
        // totals — the money never left the owner's pocket.
        CheckboxListTile(
          value: _isOwnTransfer,
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: Text(
            AppStrings.t('ownTransfer', locale),
            style: LocketTypography.bodyMedium,
          ),
          onChanged: (value) {
            setState(() {
              _isOwnTransfer = value ?? false;
            });
          },
        ),
        DropdownButtonFormField<BankAccount>(
          initialValue: _account,
          // Expanded: the button takes the field width and the long
          // bank + masked-card label ellipsizes instead of pushing
          // the row past the sheet edge.
          isExpanded: true,
          decoration: InputDecoration(
            labelText: AppStrings.t('account', locale),
            prefixIcon: Icon(
              Icons.account_balance,
              size: 20,
              color: scheme.primaryText,
            ),
          ),
          items: widget.accounts.map((account) {
            return DropdownMenuItem(
              value: account,
              child: Text(
                _accountLabel(account),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            );
          }).toList(),
          onChanged: (value) {
            if (value != null) {
              setState(() {
                _account = value;
              });
            }
          },
          validator: (value) {
            if (value == null) {
              return AppStrings.t('selectAccount', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          key: const ValueKey('manualAmountField'),
          controller: _amountController,
          keyboardType: const TextInputType.numberWithOptions(),
          textInputAction: TextInputAction.next,
          label:
              '${AppStrings.t('amount', locale)} (${AppStrings.t('toman', locale)})',
          validator: (value) {
            final amount = parseLocalizedInt(value?.trim() ?? '');
            if (amount == null) {
              return AppStrings.t('invalidAmount', locale);
            }
            if (amount == 0) {
              return AppStrings.t('amountMustNotBeZero', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          key: const ValueKey('manualReasonField'),
          controller: _reasonController,
          textInputAction: TextInputAction.done,
          label: AppStrings.t('reason', locale),
          hint: AppStrings.t('reasonHint', locale),
        ),
      ],
    );
  }
}
