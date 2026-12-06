import 'package:material_ui/material_ui.dart';

import '../../core/l10n/app_strings.dart';
import '../../core/design_system/design_system.dart';
import '../../core/utils/balance_visibility.dart';
import '../../core/utils/clipboard.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import '../daftarche/secret_vault.dart';
import '../sms/bank_detector.dart';
import 'accounting_models.dart';

export 'accounting_models.dart';
import 'cvv_store.dart';

/// Card UI for one bank account, modelled on the owner's Tejarat Bank
/// app sample (R-085) in the Electric Cobalt direction (R-093). The
/// face is one solid cobalt flood ([LocketGradientCard]),
/// the same for every bank — banks are told apart by name and logo,
/// never by colour — with white text throughout: the bank name and
/// initial-letter avatar, the card number large and grouped, the
/// account number below it, and the balance (display only) with the
/// last-update date/time and a white-outlined refresh pill. The
/// balance has an eye icon (R-122): it hides the amount everywhere
/// (dashboard, cards, assets) with the same local-only persisted
/// setting. The card number itself is still unmasked in this phase
/// (R-063); masking with tap-to-reveal is the Phase 2 card redesign
/// (D-143). The card number and account number are tappable and copy
/// the original Latin value, never the Persian display, so a pasted
/// number stays valid; the balance cannot be copied. CVV2, expiry
/// date and IBAN are NOT on the face: they live only in the details
/// view behind the gear, each with a copy button. The account-type
/// line from the sample is omitted: no account-type field exists in
/// the data (see D-084). The gear opens the details view; the bank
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
    this.onRefresh,
    this.isRefreshing = false,
  });

  final BankAccount account;
  final String locale;
  final ValueChanged<BankAccount> onChanged;
  final VoidCallback? onViewHistory;

  /// Secure storage for the CVV2. Injectable so tests use an
  /// in-memory vault; production uses flutter_secure_storage.
  final CvvStore? cvvStore;

  /// Re-scans the SMS inbox and reloads the accounts (the page-level
  /// refresh). On Windows, where there is no SMS, it reloads the
  /// accounts from storage instead. Null leaves the refresh pill
  /// disabled; it is never a dead button that pretends to work.
  final VoidCallback? onRefresh;

  /// True while a refresh triggered from this card (or the page) is
  /// running: the pill shows a spinner and cannot be pressed again.
  final bool isRefreshing;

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
    await ClipboardHelper.copyAndClear(latinText);
    if (!mounted) {
      return;
    }
    showLocketSnackBar(context, AppStrings.t('copied', widget.locale));
  }

  Widget _missingValue() {
    // On the solid cobalt face every text is white, including the
    // placeholder (R-093): white on solid cobalt is
    // 6.06:1 in light mode and 4.69:1 in dark mode.
    return Text(
      '··· ${AppStrings.t('notRegistered', widget.locale)}',
      style: LocketTypography.bodyMedium.copyWith(
        color: LocketTheme.colorsOf(context).onPrimary,
      ),
    );
  }

  /// A number on the card face (card number or account number):
  /// grouped in fours, laid out left to right even in Persian so
  /// digit groups never flip, tappable to copy the original Latin
  /// value, with a copy button next to it. An empty value shows the
  /// "not registered" placeholder instead (R-029) with no copy
  /// button. Numbers follow the card locale (R-060, R-064): Persian
  /// digits in Persian mode, Latin digits in English mode.
  Widget _copyableNumber(String value, TextStyle style) {
    final locale = widget.locale;
    final display = value.isEmpty ? null : groupCardNumber(value, locale);
    final copyText = value.isEmpty ? '' : groupCardNumber(value);
    // White copy icon: the numbers sit on the solid cobalt face.
    final onCobalt = LocketTheme.colorsOf(context).onPrimary;
    return Row(
      children: [
        Expanded(
          child: display == null
              ? _missingValue()
              : InkWell(
                  onTap: () => _copyValue(copyText),
                  borderRadius:
                      BorderRadius.circular(LocketRadii.small),
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Text(
                      display,
                      style: style,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
        ),
        if (display != null)
          IconButton(
            icon: Icon(Icons.copy_outlined, size: 18, color: onCobalt),
            tooltip: AppStrings.t('copy', locale),
            onPressed: () => _copyValue(copyText),
          ),
      ],
    );
  }

  /// The last-update date/time of the balance: the newest SMS that
  /// was actually applied to this account, falling back to the last
  /// account modification when no SMS has been applied yet. Null
  /// when neither exists — the face then shows no time at all, never
  /// a made-up one.
  String? _lastUpdateText() {
    final millis = widget.account.lastSmsDateMillis ??
        (widget.account.updatedAtMillis > 0
            ? widget.account.updatedAtMillis
            : null);
    if (millis == null) {
      return null;
    }
    return formatDateTimeMillis(millis, widget.locale);
  }

  Future<void> _openDetailsDialog() async {
    final updated = await showEditSheet<BankAccount>(
      context: context,
      builder: (_) => _BankAccountDetailsDialog(
        account: widget.account,
        locale: widget.locale,
        initialCvv2: _cvv2 ?? '',
        cvvLoaded: _cvvLoaded,
        cvvStore: _cvvStore,
      ),
    );
    if (updated != null) {
      widget.onChanged(updated);
      // The CVV2 was saved to the vault by the dialog; reload it so
      // the details view shows the new value next time it opens.
      await _loadCvv2();
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final account = widget.account;
    final colors = LocketTheme.colorsOf(context);
    // The bank name follows the locale (R-060): "بانک تجارت" in
    // Persian mode, "Tejarat" in English mode. The stored name is
    // never changed; this is display only.
    final displayName = bankDisplayName(account.bankName, locale);
    final initial = bankAvatarInitial(displayName);
    final lastUpdate = _lastUpdateText();
    // Every text on the solid cobalt face is white ([onPrimary]):
    // white on solid cobalt is 6.06:1 light, 4.69:1 dark.
    // The avatar tile is a solid white circle with a cobalt initial,
    // so the letter clears 4.5:1 on the tile in both themes.
    final onCobalt = colors.onPrimary;
    return LocketGradientCard(
      // R-095: the content is centred vertically, so when the pager
      // stretches this card to the tallest card's height the empty
      // space splits above and below instead of pooling as a bare
      // cobalt band under the View history button.
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Bank identity row with the details action.
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: onCobalt,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: LocketTypography.titleMedium.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: LocketSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // R-107: the bank name is the only identity line
                    // on the card face — the sender number is not
                    // shown here. It still lives on the Detected
                    // senders screen, the only place the owner can
                    // see or ignore a monitored sender.
                    displayName.isEmpty
                        ? _missingValue()
                        : Text(
                            displayName,
                            style: LocketTypography.cardTitle.copyWith(
                              color: onCobalt,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.settings_outlined, color: onCobalt),
                tooltip: AppStrings.t('accountDetails', locale),
                onPressed: _openDetailsDialog,
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.lg),
          // Card number, large and grouped, tap-to-copy as Latin.
          _copyableNumber(
            account.cardNumber,
            LocketTypography.headlineSmall.copyWith(color: onCobalt),
          ),
          const SizedBox(height: LocketSpacing.xs),
          // Account number below it, tap-to-copy as Latin.
          _copyableNumber(
            account.accountNumber,
            LocketTypography.numberText.copyWith(color: onCobalt),
          ),
          const SizedBox(height: LocketSpacing.md),
          Divider(color: onCobalt.withValues(alpha: 0.35)),
          const SizedBox(height: LocketSpacing.sm),
          // Balance (display only, never copyable) with its
          // last-update time, and the outlined refresh pill. The
          // label row is full-width: the value + pill row below is
          // only 110 px wide at 360 px, and the 'Balance' label
          // (86 px) plus the eye (48 px) needs 134 px — inside the
          // narrow column it overflowed by 24 px.
          Row(
            children: [
              Text(
                AppStrings.t('balance', locale),
                style: LocketTypography.overlineLabel.copyWith(
                  color: onCobalt,
                ),
              ),
              // R-122: the same hide toggle as the Dashboard hero —
              // one setting, local-only, persisted, hides every
              // amount at once.
              ValueListenableBuilder<bool>(
                valueListenable: BalanceVisibility.hidden,
                builder: (context, hidden, child) {
                  return IconButton(
                    icon: Icon(
                      hidden
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 18,
                      color: onCobalt,
                    ),
                    tooltip: AppStrings.t(
                      hidden ? 'showBalances' : 'hideBalances',
                      locale,
                    ),
                    onPressed: () {
                      BalanceVisibility.setHidden(!hidden);
                    },
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: LocketSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // FittedBox: a very large balance scales down
                    // instead of overflowing the card. Plain text,
                    // not tappable: the balance is display only
                    // (R-085) and has no copy icon or tap action.
                    // R-122: hidden balances render as three dots in
                    // the same style, so the card keeps its shape.
                    ValueListenableBuilder<bool>(
                      valueListenable: BalanceVisibility.hidden,
                      builder: (context, hidden, child) {
                        return FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Text(
                            hidden
                                ? BalanceVisibility.maskedText
                                : formatToman(account.balanceToman, locale),
                            style: LocketTypography.balanceLarge.copyWith(
                              color: onCobalt,
                            ),
                            maxLines: 1,
                          ),
                        );
                      },
                    ),
                    if (lastUpdate != null) ...[
                      const SizedBox(height: LocketSpacing.xs),
                      Text(
                        lastUpdate,
                        style: LocketTypography.caption.copyWith(
                          color: onCobalt,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: LocketSpacing.md),
              LocketSecondaryButton(
                label: AppStrings.t('refreshBalance', locale),
                icon: Icons.refresh,
                rounded: true,
                loading: widget.isRefreshing,
                foregroundColor: onCobalt,
                borderColor: onCobalt,
                onPressed: widget.onRefresh,
              ),
            ],
          ),
          if (widget.onViewHistory != null) ...[
            const SizedBox(height: LocketSpacing.md),
            LocketSecondaryButton(
              label: AppStrings.t('viewHistory', locale),
              icon: Icons.history,
              expanded: true,
              foregroundColor: onCobalt,
              borderColor: onCobalt,
              onPressed: widget.onViewHistory,
            ),
          ],
        ],
      ),
    );
  }
}

/// The details view for one bank account, opened from the gear icon.
/// It first shows CVV2, expiry date and IBAN as read-only rows, each
/// with a copy button (copied as Latin digits, R-063/R-064), and
/// below them the edit form from R-063: card number, account number,
/// IBAN, CVV2 and expiry are editable, the bank name is shown but
/// not editable, and the balance is deliberately not editable here:
/// it is the ledger sum (R-032). The CVV2 is written to the secure
/// vault on save, never to the JSON store. It owns its text
/// controllers and disposes them when the dialog itself is disposed,
/// so they are never used after disposal while the dialog pops away.
class _BankAccountDetailsDialog extends StatefulWidget {
  const _BankAccountDetailsDialog({
    required this.account,
    required this.locale,
    required this.initialCvv2,
    required this.cvvLoaded,
    required this.cvvStore,
  });

  final BankAccount account;
  final String locale;
  final String initialCvv2;

  /// True once the CVV2 vault read has finished. While false the
  /// CVV2 row shows a spinner instead of the "not registered"
  /// placeholder, so a slow vault never looks like a missing value.
  final bool cvvLoaded;
  final CvvStore cvvStore;

  @override
  State<_BankAccountDetailsDialog> createState() =>
      _BankAccountDetailsDialogState();
}

class _BankAccountDetailsDialogState
    extends State<_BankAccountDetailsDialog> {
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
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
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

  Future<void> _copyValue(String latinText) async {
    await ClipboardHelper.copyAndClear(latinText);
    if (!mounted) {
      return;
    }
    showLocketSnackBar(context, AppStrings.t('copied', widget.locale));
  }

  Widget _missingValue() {
    return Text(
      '··· ${AppStrings.t('notRegistered', widget.locale)}',
      style: LocketTypography.bodyMedium.copyWith(
        color: LocketTheme.colorsOf(context).onSurfaceVariant,
      ),
    );
  }

  /// A read-only row in the details view: a small icon, the label on
  /// one side, the value on the other, and a copy button. The whole
  /// row is tappable and copies the value. Numbers follow the locale
  /// (R-060, R-064): Persian digits in Persian mode, Latin digits in
  /// English mode. [copyText] is always the original Latin value.
  /// Numbers are always laid out left to right, even in Persian, so
  /// digit groups never flip (R-052 section 3).
  Widget _detailRow(
    String label,
    String? displayValue,
    String copyText, {
    required IconData icon,
    bool loading = false,
  }) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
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
              // Bold (R-093): the hidden-value rows carry the cobalt
              // accent icon; the label stays neutral variant text.
              // primaryText clears 4.5:1 on the sheet surface in
              // both themes.
              color: scheme.primaryText,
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

  /// A grouped-number row (IBAN): the value is grouped in fours for
  /// display and copied grouped in Latin digits, exactly as the
  /// English display shows it.
  Widget _ibanRow(String label, String value) {
    final locale = widget.locale;
    final display = value.isEmpty ? null : groupIban(value, locale);
    final copyText = value.isEmpty ? '' : groupIban(value);
    return _detailRow(label, display, copyText, icon: Icons.tag);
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
    // typed in the fields normalize here (R-055, R-064). Field
    // validation already ran through the sheet's form; this guard
    // only keeps a direct call safe.
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }
    final iban = toLatinDigits(_ibanController.text.trim());
    final cvv2 = toLatinDigits(_cvv2Controller.text.trim());
    final expiry = toLatinDigits(_expiryController.text.trim());
    setState(() {
      _saveError = null;
    });
    // The CVV2 goes to the secure vault before the sheet closes, so
    // a vault failure keeps the sheet open instead of silently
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
        _saveError = AppStrings.t('invalidCvv2', widget.locale);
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
    // U-S15: the details view is the shared EditBottomSheet, not a raw
    // AlertDialog, so it matches every other form in the app. The
    // hidden values (CVV2, expiry, IBAN) are read-only rows at the
    // top, each with a copy button; the edit fields follow below.
    // There is no eye icon anywhere (R-085): the CVV2 is shown in
    // full in its row above, so the field needs no reveal toggle.
    return EditBottomSheet(
      title: AppStrings.t('accountDetails', locale),
      formKey: _formKey,
      locale: locale,
      onSave: _save,
      fields: [
        _detailRow(
          AppStrings.t('cvv2', locale),
          widget.initialCvv2.isEmpty
              ? null
              : toLocalizedDigits(widget.initialCvv2, locale),
          widget.initialCvv2,
          icon: Icons.lock_outlined,
          loading: !widget.cvvLoaded,
        ),
        _detailRow(
          AppStrings.t('expiry', locale),
          widget.account.expiry.isEmpty
              ? null
              : toLocalizedDigits(widget.account.expiry, locale),
          widget.account.expiry,
          icon: Icons.date_range_outlined,
        ),
        _ibanRow(
          AppStrings.t('iban', locale),
          widget.account.iban,
        ),
        const Divider(),
        // The bank name is shown for context but cannot be changed
        // here (R-063): the account came from SMS detection and
        // its bank is part of its identity.
        LocketTextField(
          controller: _bankNameController,
          enabled: false,
          label: AppStrings.t('bankName', locale),
        ),
        LocketTextField(
          controller: _cardController,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          label: AppStrings.t('cardNumber', locale),
        ),
        LocketTextField(
          controller: _accountController,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          label: AppStrings.t('accountNumber', locale),
        ),
        LocketTextField(
          controller: _ibanController,
          textDirection: TextDirection.ltr,
          textCapitalization: TextCapitalization.characters,
          label: AppStrings.t('iban', locale),
          validator: (value) {
            final iban = toLatinDigits((value ?? '').trim());
            if (iban.isNotEmpty && !isValidIban(iban)) {
              return AppStrings.t('invalidIban', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          controller: _cvv2Controller,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          label: AppStrings.t('cvv2', locale),
          validator: (value) {
            final cvv2 = toLatinDigits((value ?? '').trim());
            if (cvv2.isNotEmpty && !RegExp(r'^\d{3,4}$').hasMatch(cvv2)) {
              return AppStrings.t('invalidCvv2', locale);
            }
            return null;
          },
        ),
        LocketTextField(
          controller: _expiryController,
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          onChanged: _onExpiryChanged,
          label: AppStrings.t('expiry', locale),
          hint: 'MM/YY',
          validator: (value) {
            final expiry = toLatinDigits((value ?? '').trim());
            if (expiry.isNotEmpty && !isValidExpiry(expiry)) {
              return AppStrings.t('invalidExpiry', locale);
            }
            return null;
          },
        ),
        if (_saveError != null)
          Text(
            _saveError!,
            style: LocketTypography.bodyMedium.copyWith(
              color: LocketTheme.colorsOf(context).error.color,
            ),
          ),
      ],
    );
  }
}
