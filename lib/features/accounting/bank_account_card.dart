import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';

/// A bank account stored locally. The list starts empty in v0.1.0;
/// accounts are only created through SMS detection, which is not in v0.1.0.
class BankAccount {
  BankAccount({
    required this.bankName,
    required this.cardNumber,
    required this.accountNumber,
    required this.iban,
    required this.balanceToman,
  });

  final String bankName;
  final String cardNumber;
  final String accountNumber;
  final String iban;
  final int balanceToman;

  factory BankAccount.fromJson(Map<String, dynamic> json) {
    return BankAccount(
      bankName: json['bankName'] as String? ?? '',
      cardNumber: json['cardNumber'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      iban: json['iban'] as String? ?? '',
      balanceToman: (json['balanceToman'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bankName': bankName,
      'cardNumber': cardNumber,
      'accountNumber': accountNumber,
      'iban': iban,
      'balanceToman': balanceToman,
    };
  }

  BankAccount copyWith({
    String? bankName,
    String? cardNumber,
    String? accountNumber,
    String? iban,
    int? balanceToman,
  }) {
    return BankAccount(
      bankName: bankName ?? this.bankName,
      cardNumber: cardNumber ?? this.cardNumber,
      accountNumber: accountNumber ?? this.accountNumber,
      iban: iban ?? this.iban,
      balanceToman: balanceToman ?? this.balanceToman,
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
  });

  final BankAccount account;
  final String locale;
  final ValueChanged<BankAccount> onChanged;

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
          ],
        ),
      ),
    );
  }
}
