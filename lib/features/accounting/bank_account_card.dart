import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/app_typography.dart';
import '../../core/utils/format.dart';

/// A bank account stored locally. Accounts are created only through SMS
/// detection, never by hand (R-033). [balanceToman] is a cached copy of
/// the ledger sum for display only: it is never written directly and is
/// updated only by the ledger functions in ledger_store.dart (R-032).
class BankAccount {
  BankAccount({
    required this.bankName,
    required this.cardNumber,
    required this.accountNumber,
    required this.iban,
    required this.balanceToman,
    this.id = '',
    this.sender = '',
    this.accountClue = '',
    this.ledgerAccountId = '',
    this.createdAtMillis = 0,
  });

  final String bankName;
  final String cardNumber;
  final String accountNumber;
  final String iban;
  final int balanceToman;
  final String id;
  final String sender;
  final String accountClue;
  final String ledgerAccountId;
  final int createdAtMillis;

  factory BankAccount.fromJson(Map<String, dynamic> json) {
    return BankAccount(
      bankName: json['bankName'] as String? ?? '',
      cardNumber: json['cardNumber'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      iban: json['iban'] as String? ?? '',
      balanceToman: (json['balanceToman'] as num?)?.toInt() ?? 0,
      id: json['id'] as String? ?? '',
      sender: json['sender'] as String? ?? '',
      accountClue: json['accountClue'] as String? ?? '',
      ledgerAccountId: json['ledgerAccountId'] as String? ?? '',
      createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bankName': bankName,
      'cardNumber': cardNumber,
      'accountNumber': accountNumber,
      'iban': iban,
      'balanceToman': balanceToman,
      'id': id,
      'sender': sender,
      'accountClue': accountClue,
      'ledgerAccountId': ledgerAccountId,
      'createdAtMillis': createdAtMillis,
    };
  }

  /// Copies the account with new details. There is deliberately no
  /// balanceToman parameter: the balance is the ledger sum and can only
  /// change through the ledger functions, never through an edit.
  BankAccount copyWith({
    String? bankName,
    String? cardNumber,
    String? accountNumber,
    String? iban,
    String? id,
    String? sender,
    String? accountClue,
    String? ledgerAccountId,
    int? createdAtMillis,
  }) {
    return BankAccount(
      bankName: bankName ?? this.bankName,
      cardNumber: cardNumber ?? this.cardNumber,
      accountNumber: accountNumber ?? this.accountNumber,
      iban: iban ?? this.iban,
      balanceToman: balanceToman,
      id: id ?? this.id,
      sender: sender ?? this.sender,
      accountClue: accountClue ?? this.accountClue,
      ledgerAccountId: ledgerAccountId ?? this.ledgerAccountId,
      createdAtMillis: createdAtMillis ?? this.createdAtMillis,
    );
  }
}

/// Card UI for one bank account: bank name as title, grouped card and
/// account numbers, balance in full Toman with Persian digits. Numbers are
/// masked by default and revealed with the eye icon. The gear icon opens
/// an edit dialog for details such as IBAN. There is no button to change
/// the balance.
class BankAccountCard extends StatefulWidget {
  const BankAccountCard({
    super.key,
    required this.account,
    required this.locale,
    required this.onChanged,
    this.onViewHistory,
  });

  final BankAccount account;
  final String locale;
  final ValueChanged<BankAccount> onChanged;
  final VoidCallback? onViewHistory;

  @override
  State<BankAccountCard> createState() => _BankAccountCardState();
}

class _BankAccountCardState extends State<BankAccountCard> {
  bool _showNumbers = false;

  Widget _missingValue() {
    return Text(
      '··· ${AppStrings.t('notRegistered', widget.locale)}',
      style: AppTypography.bodyMedium.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  /// A number row: label on one side, value on the other. Numbers are
  /// always laid out left to right, even in Persian, so digit groups
  /// never flip.
  Widget _numberRow(String label, String value, {bool iban = false}) {
    final display = value.isEmpty
        ? null
        : (_showNumbers
            ? (iban ? groupIban(value) : groupCardNumber(value))
            : (iban ? maskIban(value) : maskNumber(value)));
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: AppTypography.bodyMedium.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          if (display == null)
            _missingValue()
          else
            Flexible(
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  display,
                  style: AppTypography.numberText,
                  textAlign: TextAlign.end,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openEditDialog() async {
    final updated = await showDialog<BankAccount>(
      context: context,
      builder: (_) => _BankAccountEditDialog(
        account: widget.account,
        locale: widget.locale,
      ),
    );
    if (updated != null) {
      widget.onChanged(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final account = widget.account;
    final scheme = Theme.of(context).colorScheme;
    final initial = account.bankName.isNotEmpty
        ? account.bankName.characters.first
        : '?';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: scheme.primaryContainer,
                  child: Text(
                    initial,
                    style: AppTypography.titleLarge.copyWith(
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      account.bankName.isEmpty
                          ? _missingValue()
                          : Text(
                              account.bankName,
                              style: AppTypography.titleLarge,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      if (account.sender.isNotEmpty)
                        Text(
                          account.sender,
                          style: AppTypography.caption.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(
                    _showNumbers ? Icons.visibility_off : Icons.visibility,
                  ),
                  tooltip: _showNumbers
                      ? AppStrings.t('hideNumbers', locale)
                      : AppStrings.t('showNumbers', locale),
                  onPressed: () {
                    setState(() {
                      _showNumbers = !_showNumbers;
                    });
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.settings),
                  tooltip: AppStrings.t('edit', locale),
                  onPressed: _openEditDialog,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              AppStrings.t('balance', locale),
              style: AppTypography.overlineLabel.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              formatToman(account.balanceToman),
              style: AppTypography.balanceMedium,
            ),
            const SizedBox(height: AppSpacing.md),
            const Divider(),
            const SizedBox(height: AppSpacing.sm),
            _numberRow(
              AppStrings.t('cardNumber', locale),
              account.cardNumber,
            ),
            _numberRow(
              AppStrings.t('accountNumber', locale),
              account.accountNumber,
            ),
            _numberRow(
              AppStrings.t('iban', locale),
              account.iban,
              iban: true,
            ),
            if (widget.onViewHistory != null) ...[
              const SizedBox(height: AppSpacing.md),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.tonalIcon(
                  onPressed: widget.onViewHistory,
                  icon: const Icon(Icons.history),
                  label: Text(AppStrings.t('viewHistory', locale)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The edit dialog for one bank account. It owns its text controllers
/// and disposes them when the dialog itself is disposed, so they are
/// never used after disposal while the dialog pops away. The balance
/// is deliberately not editable here: it is the ledger sum (R-032).
class _BankAccountEditDialog extends StatefulWidget {
  const _BankAccountEditDialog({
    required this.account,
    required this.locale,
  });

  final BankAccount account;
  final String locale;

  @override
  State<_BankAccountEditDialog> createState() =>
      _BankAccountEditDialogState();
}

class _BankAccountEditDialogState extends State<_BankAccountEditDialog> {
  late final TextEditingController _bankNameController =
      TextEditingController(text: widget.account.bankName);
  late final TextEditingController _cardController =
      TextEditingController(text: widget.account.cardNumber);
  late final TextEditingController _accountController =
      TextEditingController(text: widget.account.accountNumber);
  late final TextEditingController _ibanController =
      TextEditingController(text: widget.account.iban);
  String? _ibanError;

  @override
  void dispose() {
    _bankNameController.dispose();
    _cardController.dispose();
    _accountController.dispose();
    _ibanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    return AlertDialog(
      title: Text(AppStrings.t('edit', locale)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _bankNameController,
              decoration: InputDecoration(
                labelText: AppStrings.t('bankAccounts', locale),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _cardController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppStrings.t('cardNumber', locale),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _accountController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppStrings.t('accountNumber', locale),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _ibanController,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: AppStrings.t('iban', locale),
                errorText: _ibanError,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(AppStrings.t('cancel', locale)),
        ),
        FilledButton(
          onPressed: () {
            final iban = _ibanController.text.trim();
            if (iban.isNotEmpty && !isValidIban(iban)) {
              setState(() {
                _ibanError = AppStrings.t('invalidIban', locale);
              });
              return;
            }
            Navigator.of(context).pop(
              widget.account.copyWith(
                bankName: _bankNameController.text.trim(),
                cardNumber: _cardController.text.trim(),
                accountNumber: _accountController.text.trim(),
                iban: iban,
              ),
            );
          },
          child: Text(AppStrings.t('save', locale)),
        ),
      ],
    );
  }
}
