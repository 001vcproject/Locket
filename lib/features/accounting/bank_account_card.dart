import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';import '../../core/utils/format.dart';
import '../daftarche/secret_vault.dart';
import '../sms/bank_detector.dart';
import 'cvv_store.dart';

/// A bank account stored locally. Accounts are created only through SMS
/// detection, never by hand (R-033). [balanceToman] is a cached copy of
/// the ledger sum for display only: it is never written directly and is
/// updated only by the ledger functions in ledger_store.dart (R-032).
/// [expiry] is the card expiry date in MM/YY form and lives with the
/// account details. The CVV2 is deliberately NOT a field here: it is a
/// secret and lives only in the secure vault through [CvvStore] (R-063),
/// never in this JSON.
class BankAccount {
  BankAccount({
    required this.bankName,
    required this.cardNumber,
    required this.accountNumber,
    required this.iban,
    required this.balanceToman,
    this.expiry = '',
    this.id = '',
    this.sender = '',
    this.accountClue = '',
    this.ledgerAccountId = '',
    this.createdAtMillis = 0,
    this.lastSmsDateMillis,
    this.updatedAtMillis = 0,
  });

  final String bankName;
  final String cardNumber;
  final String accountNumber;
  final String iban;
  final int balanceToman;

  /// Card expiry date as MM/YY, empty when not entered. Stored in
  /// Latin digits; displayed localized like every other number (R-064).
  final String expiry;
  final String id;
  final String sender;
  final String accountClue;
  final String ledgerAccountId;
  final int createdAtMillis;

  /// Last local modification of the account details, the ordering key
  /// for last-write-wins synchronization merges (R-026). The balance
  /// is not part of this: it is the ledger sum and only the ledger
  /// moves it, per account, never as an edited field.
  final int updatedAtMillis;

  /// The newest SMS date that has actually been applied to this
  /// account's ledger. Messages strictly older than this are skipped
  /// (a late-arriving historical message must never create a stale
  /// transaction or drag the bank-wins adjustment back to an old
  /// balance). Null when no SMS has been applied yet.
  final int? lastSmsDateMillis;

  factory BankAccount.fromJson(Map<String, dynamic> json) {
    return BankAccount(
      bankName: json['bankName'] as String? ?? '',
      cardNumber: json['cardNumber'] as String? ?? '',
      accountNumber: json['accountNumber'] as String? ?? '',
      iban: json['iban'] as String? ?? '',
      balanceToman: (json['balanceToman'] as num?)?.toInt() ?? 0,
      expiry: json['expiry'] as String? ?? '',
      id: json['id'] as String? ?? '',
      sender: json['sender'] as String? ?? '',
      accountClue: json['accountClue'] as String? ?? '',
      ledgerAccountId: json['ledgerAccountId'] as String? ?? '',
      createdAtMillis: (json['createdAtMillis'] as num?)?.toInt() ?? 0,
      lastSmsDateMillis: (json['lastSmsDateMillis'] as num?)?.toInt(),
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'bankName': bankName,
      'cardNumber': cardNumber,
      'accountNumber': accountNumber,
      'iban': iban,
      'balanceToman': balanceToman,
      'expiry': expiry,
      'id': id,
      'sender': sender,
      'accountClue': accountClue,
      'ledgerAccountId': ledgerAccountId,
      'createdAtMillis': createdAtMillis,
      'updatedAtMillis': updatedAtMillis,
      if (lastSmsDateMillis != null) 'lastSmsDateMillis': lastSmsDateMillis,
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
    String? expiry,
    String? id,
    String? sender,
    String? accountClue,
    String? ledgerAccountId,
    int? createdAtMillis,
    int? lastSmsDateMillis,
    int? updatedAtMillis,
  }) {
    return BankAccount(
      bankName: bankName ?? this.bankName,
      cardNumber: cardNumber ?? this.cardNumber,
      accountNumber: accountNumber ?? this.accountNumber,
      iban: iban ?? this.iban,
      balanceToman: balanceToman,
      expiry: expiry ?? this.expiry,
      id: id ?? this.id,
      sender: sender ?? this.sender,
      accountClue: accountClue ?? this.accountClue,
      ledgerAccountId: ledgerAccountId ?? this.ledgerAccountId,
      createdAtMillis: createdAtMillis ?? this.createdAtMillis,
      lastSmsDateMillis: lastSmsDateMillis ?? this.lastSmsDateMillis,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
    );
  }
}

/// Card UI for one bank account: bank identity on top, the balance as
/// the primary figure, then the card number, account number, CVV2,
/// expiry date and IBAN in full (R-063). There is no mask and no eye
/// icon: every shown value is tappable and copies the original Latin
/// value, never the Persian display, so a pasted number stays valid.
/// The gear icon opens an edit dialog for the card details; the bank
/// name is not editable there and the balance is never editable
/// (R-031, R-032).
class BankAccountCard extends StatefulWidget {
  const BankAccountCard({
    super.key,
    required this.account,
    required this.locale,
    required this.onChanged,
    this.onViewHistory,
    this.cvvStore,
  });

  final BankAccount account;
  final String locale;
  final ValueChanged<BankAccount> onChanged;
  final VoidCallback? onViewHistory;

  /// Secure storage for the CVV2. Injectable so tests use an
  /// in-memory vault; production uses flutter_secure_storage.
  final CvvStore? cvvStore;

  @override
  State<BankAccountCard> createState() => _BankAccountCardState();
}

class _BankAccountCardState extends State<BankAccountCard> {
  late final CvvStore _cvvStore = widget.cvvStore ?? CvvStore();
  String? _cvv2;
  bool _cvvLoaded = false;

  @override
  void initState() {
    super.initState();
    _loadCvv2();
  }

  @override
  void didUpdateWidget(BankAccountCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.account != widget.account) {
      _loadCvv2();
    }
  }

  Future<void> _loadCvv2() async {
    final cvv2 = await _cvvStore.read(widget.account.id);
    if (!mounted) {
      return;
    }
    setState(() {
      _cvv2 = cvv2;
      _cvvLoaded = true;
    });
  }

  Future<void> _copyValue(String latinText) async {
    await Clipboard.setData(ClipboardData(text: latinText));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(AppStrings.t('copied', widget.locale)),
      ),
    );
  }

  Widget _missingValue() {
    return Text(
      '··· ${AppStrings.t('notRegistered', widget.locale)}',
      style: LocketTypography.bodyMedium.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    );
  }

  /// A value row: a small icon, the label on one side, the value on
  /// the other, and a copy button. The whole row is tappable and
  /// copies the value. Numbers follow the card locale (R-060, R-064):
  /// Persian digits in Persian mode, Latin digits in English mode.
  /// [copyText] is always the original Latin value. Numbers are always
  /// laid out left to right, even in Persian, so digit groups never
  /// flip (R-052 section 3).
  Widget _valueRow(
    String label,
    String? displayValue,
    String copyText, {
    required IconData icon,
    bool loading = false,
  }) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    final valueWidget = loading
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : displayValue == null
            ? _missingValue()
            : Directionality(
                textDirection: TextDirection.ltr,
                child: Text(
                  displayValue,
                  style: LocketTypography.numberText,
                  textAlign: TextAlign.end,
                ),
              );
    final canCopy = !loading && displayValue != null;
    return InkWell(
      onTap: canCopy ? () => _copyValue(copyText) : null,
      borderRadius: BorderRadius.circular(LocketRadii.small),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: LocketSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: LocketSpacing.sm),
            Text(
              label,
              style: LocketTypography.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: LocketSpacing.md),
            // Expanded bounds the value to the remaining width, so long
            // numbers and long "not registered" placeholders can never
            // overflow the row; text wraps instead.
            Expanded(
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: valueWidget,
              ),
            ),
            if (canCopy)
              IconButton(
                icon: const Icon(Icons.copy_outlined, size: 18),
                tooltip: AppStrings.t('copy', locale),
                onPressed: () => _copyValue(copyText),
              ),
          ],
        ),
      ),
    );
  }

  /// A grouped-number row (card number, account number, IBAN): the
  /// value is grouped in fours for display and copied grouped in
  /// Latin digits, exactly as the English display shows it.
  Widget _numberRow(
    String label,
    String value, {
    required IconData icon,
    bool iban = false,
  }) {
    final locale = widget.locale;
    final display = value.isEmpty
        ? null
        : (iban ? groupIban(value, locale) : groupCardNumber(value, locale));
    final copyText = value.isEmpty
        ? ''
        : (iban ? groupIban(value) : groupCardNumber(value));
    return _valueRow(label, display, copyText, icon: icon);
  }

  Future<void> _openEditDialog() async {
    final updated = await showDialog<BankAccount>(
      context: context,
      builder: (_) => _BankAccountEditDialog(
        account: widget.account,
        locale: widget.locale,
        initialCvv2: _cvv2 ?? '',
        cvvStore: _cvvStore,
      ),
    );
    if (updated != null) {
      widget.onChanged(updated);
      // The CVV2 was saved to the vault by the dialog; reload it so
      // the card shows the new value immediately.
      await _loadCvv2();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final account = widget.account;
    final scheme = Theme.of(context).colorScheme;
    // The bank name follows the locale (R-060): "بانک تجارت" in
    // Persian mode, "Tejarat" in English mode. The stored name is
    // never changed; this is display only.
    final displayName = bankDisplayName(account.bankName, locale);
    final initial = displayName.isNotEmpty
        ? displayName.characters.first
        : '?';
    return LocketCard(
      module: LocketModule.accounting,
      child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Bank identity row with the edit action.
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: LocketTheme.colorsOf(context)
                        .module(LocketModule.accounting)
                        .container,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: LocketTypography.titleMedium.copyWith(
                      color: LocketTheme.colorsOf(context)
                          .module(LocketModule.accounting)
                          .accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: LocketSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      displayName.isEmpty
                          ? _missingValue()
                          : Text(
                              displayName,
                              style: LocketTypography.cardTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      if (account.sender.isNotEmpty)
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(
                            account.sender,
                            style: LocketTypography.caption.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.settings_outlined),
                  tooltip: AppStrings.t('edit', locale),
                  onPressed: _openEditDialog,
                ),
              ],
            ),
            const SizedBox(height: LocketSpacing.lg),
            // Balance: the primary figure of the card, read-only.
            // Tapping it copies the Latin grouped number (R-063).
            Text(
              AppStrings.t('balance', locale),
              style: LocketTypography.overlineLabel.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: LocketSpacing.xs),
            // FittedBox: a very large balance scales down instead of
            // overflowing the card.
            InkWell(
              // Copy the raw number, without thousand separators, so
              // it can be pasted into another app as a plain number.
              onTap: () =>
                  _copyValue('${account.balanceToman}'),
              borderRadius: BorderRadius.circular(LocketRadii.small),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  formatToman(account.balanceToman, locale),
                  style: LocketTypography.balanceLarge,
                  maxLines: 1,
                ),
              ),
            ),
            const SizedBox(height: LocketSpacing.md),
            const Divider(),
            const SizedBox(height: LocketSpacing.sm),
            _numberRow(
              AppStrings.t('cardNumber', locale),
              account.cardNumber,
              icon: Icons.credit_card,
            ),
            _numberRow(
              AppStrings.t('accountNumber', locale),
              account.accountNumber,
              icon: Icons.account_balance_wallet_outlined,
            ),
            _valueRow(
              AppStrings.t('cvv2', locale),
              _cvv2 == null || _cvv2!.isEmpty
                  ? null
                  : toLocalizedDigits(_cvv2!, locale),
              _cvv2 ?? '',
              icon: Icons.lock_outlined,
              loading: !_cvvLoaded,
            ),
            _valueRow(
              AppStrings.t('expiry', locale),
              account.expiry.isEmpty
                  ? null
                  : toLocalizedDigits(account.expiry, locale),
              account.expiry,
              icon: Icons.date_range_outlined,
            ),
            _numberRow(
              AppStrings.t('iban', locale),
              account.iban,
              icon: Icons.tag,
              iban: true,
            ),
            if (widget.onViewHistory != null) ...[
              const SizedBox(height: LocketSpacing.md),
              LocketSecondaryButton(
                label: AppStrings.t('viewHistory', locale),
                icon: Icons.history,
                expanded: true,
                onPressed: widget.onViewHistory,
              ),
            ],
          ],
        ),
    );
  }
}

/// The edit dialog for one bank account. It owns its text controllers
/// and disposes them when the dialog itself is disposed, so they are
/// never used after disposal while the dialog pops away. The balance
/// is deliberately not editable here: it is the ledger sum (R-032).
/// The bank name is shown but not editable (R-063). The CVV2 is
/// written to the secure vault on save, never to the JSON store.
class _BankAccountEditDialog extends StatefulWidget {
  const _BankAccountEditDialog({
    required this.account,
    required this.locale,
    required this.initialCvv2,
    required this.cvvStore,
  });

  final BankAccount account;
  final String locale;
  final String initialCvv2;
  final CvvStore cvvStore;

  @override
  State<_BankAccountEditDialog> createState() =>
      _BankAccountEditDialogState();
}

class _BankAccountEditDialogState extends State<_BankAccountEditDialog> {
  late final TextEditingController _bankNameController =
      TextEditingController(
        text: bankDisplayName(widget.account.bankName, widget.locale),
      );
  late final TextEditingController _cardController =
      TextEditingController(text: widget.account.cardNumber);
  late final TextEditingController _accountController =
      TextEditingController(text: widget.account.accountNumber);
  late final TextEditingController _ibanController =
      TextEditingController(text: widget.account.iban);
  late final TextEditingController _cvv2Controller =
      TextEditingController(text: widget.initialCvv2);
  late final TextEditingController _expiryController =
      TextEditingController(text: widget.account.expiry);
  String? _ibanError;
  String? _cvv2Error;
  String? _expiryError;
  String? _saveError;

  @override
  void dispose() {
    _bankNameController.dispose();
    _cardController.dispose();
    _accountController.dispose();
    _ibanController.dispose();
    _cvv2Controller.dispose();
    _expiryController.dispose();
    super.dispose();
  }

  /// Formats the expiry input as MM/YY while the owner types digits.
  /// Only the number keyboard is shown, so the slash is inserted here
  /// instead of typed.
  void _onExpiryChanged(String text) {
    final digits = toLatinDigits(text).replaceAll(RegExp(r'\D'), '');
    final trimmed = digits.length > 4 ? digits.substring(0, 4) : digits;
    final formatted = trimmed.length > 2
        ? '${trimmed.substring(0, 2)}/${trimmed.substring(2)}'
        : trimmed;
    if (formatted != _expiryController.text) {
      _expiryController.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
  }

  Future<void> _save() async {
    // Identifiers are stored in Latin digits only; Persian digits
    // typed in the fields normalize here (R-055, R-064).
    final iban = toLatinDigits(_ibanController.text.trim());
    final cvv2 = toLatinDigits(_cvv2Controller.text.trim());
    final expiry = toLatinDigits(_expiryController.text.trim());
    var hasError = false;
    setState(() {
      _ibanError = null;
      _cvv2Error = null;
      _expiryError = null;
      _saveError = null;
      if (iban.isNotEmpty && !isValidIban(iban)) {
        _ibanError = AppStrings.t('invalidIban', widget.locale);
        hasError = true;
      }
      if (cvv2.isNotEmpty && !RegExp(r'^\d{3,4}$').hasMatch(cvv2)) {
        _cvv2Error = AppStrings.t('invalidCvv2', widget.locale);
        hasError = true;
      }
      if (expiry.isNotEmpty && !isValidExpiry(expiry)) {
        _expiryError = AppStrings.t('invalidExpiry', widget.locale);
        hasError = true;
      }
    });
    if (hasError) {
      return;
    }
    // The CVV2 goes to the secure vault before the dialog closes, so
    // a vault failure keeps the dialog open instead of silently
    // losing the secret.
    try {
      await widget.cvvStore.write(widget.account.id, cvv2);
    } on SecretStorageException {
      if (!mounted) {
        return;
      }
      setState(() {
        _saveError = AppStrings.t('secretSaveFailed', widget.locale);
      });
      return;
    } on ArgumentError {
      if (!mounted) {
        return;
      }
      setState(() {
        _cvv2Error = AppStrings.t('invalidCvv2', widget.locale);
      });
      return;
    }
    if (!mounted) {
      return;
    }
    Navigator.of(context).pop(
      widget.account.copyWith(
        cardNumber: toLatinDigits(_cardController.text.trim()),
        accountNumber: toLatinDigits(_accountController.text.trim()),
        iban: iban,
        expiry: expiry,
      ),
    );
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
            // The bank name is shown for context but cannot be changed
            // here (R-063): the account came from SMS detection and
            // its bank is part of its identity.
            TextField(
              controller: _bankNameController,
              enabled: false,
              decoration: InputDecoration(
                labelText: AppStrings.t('bankName', locale),
              ),
            ),
            const SizedBox(height: LocketSpacing.md),
            TextField(
              controller: _cardController,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: AppStrings.t('cardNumber', locale),
              ),
            ),
            const SizedBox(height: LocketSpacing.md),
            TextField(
              controller: _accountController,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: AppStrings.t('accountNumber', locale),
              ),
            ),
            const SizedBox(height: LocketSpacing.md),
            TextField(
              controller: _ibanController,
              textDirection: TextDirection.ltr,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: AppStrings.t('iban', locale),
                errorText: _ibanError,
              ),
            ),
            const SizedBox(height: LocketSpacing.md),
            TextField(
              controller: _cvv2Controller,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              obscureText: true,
              decoration: InputDecoration(
                labelText: AppStrings.t('cvv2', locale),
                errorText: _cvv2Error,
              ),
            ),
            const SizedBox(height: LocketSpacing.md),
            TextField(
              controller: _expiryController,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              onChanged: _onExpiryChanged,
              decoration: InputDecoration(
                labelText: AppStrings.t('expiry', locale),
                hintText: 'MM/YY',
                errorText: _expiryError,
              ),
            ),
            if (_saveError != null) ...[
              const SizedBox(height: LocketSpacing.md),
              Text(
                _saveError!,
                style: LocketTypography.bodyMedium.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        LocketTextButton(
          label: AppStrings.t('cancel', locale),
          onPressed: () => Navigator.of(context).pop(),
        ),
        LocketPrimaryButton(
          label: AppStrings.t('save', locale),
          onPressed: _save,
        ),
      ],
    );
  }
}
