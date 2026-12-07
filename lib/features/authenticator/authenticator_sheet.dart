/// The add/edit Authenticator account sheet (C-S06), extracted
/// from AuthenticatorPage: issuer, account name, secret, algorithm,
/// digits and period. Also the sheet's result type
/// ([AuthenticatorSheetResult], C-N06). Behaviour is unchanged by
/// the move; only the file moved.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import 'authenticator_models.dart';
import 'totp.dart';

/// The result of the add/edit account sheet.
class AuthenticatorSheetResult {
  const AuthenticatorSheetResult({
    required this.issuer,
    required this.accountName,
    required this.secretText,
    required this.algorithm,
    required this.digits,
    required this.period,
  });

  final String issuer;
  final String accountName;

  /// The typed secret; empty when the user left it untouched while
  /// editing (the saved secret is kept then).
  final String secretText;
  final TotpAlgorithm algorithm;
  final int digits;
  final int period;
}

/// The add/edit account sheet: issuer, account name, secret,
/// algorithm, digits and period. On Android it also offers the QR
/// scanner, which fills the fields from the scanned otpauth:// URI.
/// Returns the entered values, or null when the sheet was dismissed.
Future<AuthenticatorSheetResult?> showAuthenticatorSheet({
  required BuildContext context,
  required String locale,
  AuthenticatorAccount? existing,
  Future<OtpauthAccount?> Function()? onScan,
}) {
  final issuerController = TextEditingController(text: existing?.issuer ?? '');
  final accountController = TextEditingController(
    text: existing?.accountName ?? '',
  );
  final secretController = TextEditingController();
  final periodController = TextEditingController(
    text: (existing?.period ?? 30).toString(),
  );
  final formKey = GlobalKey<FormState>();
  var algorithm = existing?.algorithm ?? TotpAlgorithm.sha1;
  var digits = existing?.digits ?? 6;
  var scannedNotice = false;

  return showEditSheet<AuthenticatorSheetResult>(
    context: context,
    builder: (sheetContext) {
      return StatefulBuilder(
        builder: (context, setSheetState) {
          Future<void> scan() async {
            final scanFn = onScan;
            if (scanFn == null) {
              return;
            }
            final scanned = await scanFn();
            if (scanned == null) {
              return;
            }
            setSheetState(() {
              issuerController.text = scanned.issuer;
              accountController.text = scanned.accountName;
              secretController.text = scanned.secretText;
              algorithm = scanned.config.algorithm;
              digits = scanned.config.digits;
              periodController.text = scanned.config.period.toString();
              scannedNotice = true;
            });
          }

          return EditBottomSheet(
            title: AppStrings.t(
              existing == null ? 'addAccount' : 'editAccount',
              locale,
            ),
            formKey: formKey,
            locale: locale,
            onSave: () {
              Navigator.of(sheetContext).pop(
                AuthenticatorSheetResult(
                  issuer: issuerController.text,
                  accountName: accountController.text,
                  secretText: secretController.text,
                  algorithm: algorithm,
                  digits: digits,
                  period: parseLocalizedInt(periodController.text) ?? 30,
                ),
              );
            },
            fields: [
              if (onScan != null)
                // Bold treatment (R-093 §5): the QR-scan sheet is a
                // loud moment — the scan action is the one filled
                // accent button in the form.
                LocketPrimaryButton(
                  label: AppStrings.t('scanQrCode', locale),
                  icon: Icons.qr_code_scanner,
                  expanded: true,
                  onPressed: scan,
                ),
              if (scannedNotice)
                Container(
                  padding: const EdgeInsets.all(LocketSpacing.lg),
                  decoration: BoxDecoration(
                    color: LocketTheme.colorsOf(context).success.container,
                    borderRadius:
                        BorderRadius.circular(LocketRadii.large),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_circle_outline,
                        size: 20,
                        color: LocketTheme.colorsOf(
                          context,
                        ).success.onContainer,
                      ),
                      const SizedBox(width: LocketSpacing.md),
                      Expanded(
                        child: Text(
                          AppStrings.t('scannedQrFilled', locale),
                          style: LocketTypography.bodyMedium.copyWith(
                            color: LocketTheme.colorsOf(
                              context,
                            ).success.onContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              LocketTextField(
                controller: issuerController,
                label: AppStrings.t('issuer', locale),
                textInputAction: TextInputAction.next,
              ),
              LocketTextField(
                controller: accountController,
                label: AppStrings.t('account', locale),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return AppStrings.t('requiredField', locale);
                  }
                  return null;
                },
              ),
              LocketTextField(
                controller: secretController,
                label: AppStrings.t('secret', locale),
                hint: existing == null
                    ? null
                    : AppStrings.t('keepSecretHint', locale),
                textInputAction: TextInputAction.next,
                validator: (value) {
                  final text = value ?? '';
                  if (existing == null && text.trim().isEmpty) {
                    return AppStrings.t('requiredField', locale);
                  }
                  if (text.trim().isNotEmpty) {
                    try {
                      decodeBase32(text);
                    } on TotpException {
                      return AppStrings.t('invalidSecret', locale);
                    }
                  }
                  return null;
                },
              ),
              DropdownButtonFormField<TotpAlgorithm>(
                initialValue: algorithm,
                decoration: InputDecoration(
                  labelText: AppStrings.t('algorithm', locale),
                ),
                icon: Icon(
                  Icons.keyboard_arrow_down,
                  color: LocketTheme.colorsOf(context).primaryText,
                ),
                borderRadius:
                    BorderRadius.circular(LocketRadii.large),
                items: TotpAlgorithm.values
                    .map(
                      (a) => DropdownMenuItem<TotpAlgorithm>(
                        value: a,
                        child: Text(a.displayName),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setSheetState(() {
                      algorithm = value;
                    });
                  }
                },
              ),
              DropdownButtonFormField<int>(
                initialValue: digits,
                decoration: InputDecoration(
                  labelText: AppStrings.t('digits', locale),
                ),
                icon: Icon(
                  Icons.keyboard_arrow_down,
                  color: LocketTheme.colorsOf(context).primaryText,
                ),
                borderRadius:
                    BorderRadius.circular(LocketRadii.large),
                // The digit counts are numbers, so they follow the
                // locale digits (R-064); the stored value stays the
                // Latin int 6 or 8.
                items: [6, 8]
                    .map(
                      (d) => DropdownMenuItem<int>(
                        value: d,
                        child: Text(toLocalizedDigits(d.toString(), locale)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setSheetState(() {
                      digits = value;
                    });
                  }
                },
              ),
              LocketTextField(
                controller: periodController,
                label: AppStrings.t('period', locale),
                keyboardType: TextInputType.number,
                validator: (value) {
                  final parsed = parseLocalizedInt(value ?? '');
                  if (parsed == null || parsed <= 0) {
                    return AppStrings.t('invalidPeriod', locale);
                  }
                  return null;
                },
              ),
            ],
          );
        },
      );
    },
  );
}
