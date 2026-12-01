import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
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
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
    );
  }

  Widget _numberRow(String label, String value, {bool grouped = false}) {
    final display = value.isEmpty
        ? null
        : (_showNumbers
            ? (grouped ? groupCardNumber(value) : value)
            : maskNumber(value));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          if (display == null) _missingValue() else Text(display),
        ],
      ),
    );
  }

  Future<void> _openEditDialog() async {
    final locale = widget.locale;
    final account = widget.account;
    final bankNameController = TextEditingController(text: account.bankName);
    final cardController = TextEditingController(text: account.cardNumber);
    final accountController =
        TextEditingController(text: account.accountNumber);
    final ibanController = TextEditingController(text: account.iban);
    String? ibanError;
    final updated = await showDialog<BankAccount>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(AppStrings.t('edit', locale)),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: bankNameController,
                      decoration: InputDecoration(
                        labelText: AppStrings.t('bankAccounts', locale),
                      ),
                    ),
                    TextField(
                      controller: cardController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: AppStrings.t('cardNumber', locale),
                      ),
                    ),
                    TextField(
                      controller: accountController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: AppStrings.t('accountNumber', locale),
                      ),
                    ),
                    TextField(
                      controller: ibanController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: AppStrings.t('iban', locale),
                        errorText: ibanError,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: Text(AppStrings.t('cancel', locale)),
                ),
                FilledButton(
                  onPressed: () {
                    final iban = ibanController.text.trim();
                    if (iban.isNotEmpty && !isValidIban(iban)) {
                      setDialogState(() {
                        ibanError = AppStrings.t('invalidIban', locale);
                      });
                      return;
                    }
                    Navigator.of(dialogContext).pop(
                      account.copyWith(
                        bankName: bankNameController.text.trim(),
                        cardNumber: cardController.text.trim(),
                        accountNumber: accountController.text.trim(),
                        iban: iban,
                      ),
                    );
                  },
                  child: Text(AppStrings.t('save', locale)),
                ),
              ],
            );
          },
        );
      },
    );
    bankNameController.dispose();
    cardController.dispose();
    accountController.dispose();
    ibanController.dispose();
    if (updated != null) {
      widget.onChanged(updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final account = widget.account;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: account.bankName.isEmpty
                      ? _missingValue()
                      : Text(
                          account.bankName,
                          style: Theme.of(context).textTheme.titleLarge,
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
            const Divider(),
            _numberRow(
              AppStrings.t('cardNumber', locale),
              account.cardNumber,
              grouped: true,
            ),
            _numberRow(
              AppStrings.t('accountNumber', locale),
              account.accountNumber,
            ),
            _numberRow(AppStrings.t('iban', locale), account.iban),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  AppStrings.t('balance', locale),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  formatToman(account.balanceToman),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            if (widget.onViewHistory != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: widget.onViewHistory,
                  child: Text(AppStrings.t('viewHistory', locale)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
