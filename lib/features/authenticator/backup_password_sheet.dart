/// The backup/restore password sheet (R-091, C-S06), extracted
/// from AuthenticatorPage: for a backup it asks for a new password
/// twice and warns that the password is never stored and cannot be
/// recovered; for a restore it asks for the password of the picked
/// file. Behaviour is unchanged by the move; only the file moved.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/design_system.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/utils/format.dart';
import '../../core/widgets/edit_sheet.dart';
import 'authenticator_backup.dart';

/// The backup/restore password sheet (R-091): for a backup it asks
/// for a new password twice and warns that the password is never
/// stored and cannot be recovered; for a restore it asks for the
/// password of the picked file. Returns the entered password, or
/// null when the sheet was dismissed.
Future<String?> showBackupPasswordSheet({
  required BuildContext context,
  required String locale,
  required bool isRestore,
  String? fileName,
}) {
  final passwordController = TextEditingController();
  final repeatController = TextEditingController();
  final formKey = GlobalKey<FormState>();

  return showEditSheet<String>(
    context: context,
    builder: (sheetContext) {
      return EditBottomSheet(
        title: AppStrings.t(
          isRestore ? 'restoreTitle' : 'backupTitle',
          locale,
        ),
        // U-N04: nothing on this sheet is being edited, so the
        // default edit pencil would be the wrong metaphor. The
        // backup sheet shows the backup icon and the restore sheet
        // the restore icon, matching the Back up / Restore buttons
        // on the Authenticator page.
        titleIcon:
            isRestore ? Icons.restore_outlined : Icons.backup_outlined,
        formKey: formKey,
        locale: locale,
        onSave: () {
          Navigator.of(sheetContext).pop(passwordController.text);
        },
        fields: [
          if (!isRestore)
            // Bold treatment (R-093 §5): the unrecoverable-password
            // warning is a vivid banner, not grey body text — the
            // warning container with its dark on-container text
            // clears 4.5:1 in both themes.
            Container(
              padding: const EdgeInsets.all(LocketSpacing.lg),
              decoration: BoxDecoration(
                color: LocketTheme.colorsOf(context).warning.container,
                borderRadius:
                    BorderRadius.circular(LocketRadii.large),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    size: 20,
                    color: LocketTheme.colorsOf(
                      context,
                    ).warning.onContainer,
                  ),
                  const SizedBox(width: LocketSpacing.md),
                  Expanded(
                    child: Text(
                      AppStrings.t('backupPasswordWarning', locale),
                      style: LocketTypography.bodyMedium.copyWith(
                        color: LocketTheme.colorsOf(
                          context,
                        ).warning.onContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (isRestore && fileName != null)
            // The file name is an identifier: Latin characters,
            // laid out left-to-right, in both locales. Shown as a
            // accent chip so the file being opened is unmistakable.
            Container(
              padding: const EdgeInsets.all(LocketSpacing.lg),
              decoration: BoxDecoration(
                color: LocketTheme.colorsOf(context).primaryContainer,
                borderRadius:
                    BorderRadius.circular(LocketRadii.large),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 20,
                    color: LocketTheme.colorsOf(
                      context,
                    ).onPrimaryContainer,
                  ),
                  const SizedBox(width: LocketSpacing.md),
                  Expanded(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Text(
                        fileName,
                        style: LocketTypography.bodyMedium.copyWith(
                          color: LocketTheme.colorsOf(
                            context,
                          ).onPrimaryContainer,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          LocketTextField(
            controller: passwordController,
            label: AppStrings.t('backupPassword', locale),
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            textInputAction:
                isRestore ? TextInputAction.done : TextInputAction.next,
            validator: (value) {
              final text = value ?? '';
              if (text.isEmpty) {
                return AppStrings.t('requiredField', locale);
              }
              if (!isRestore &&
                  text.length <
                      AuthenticatorBackupService.minPasswordLength) {
                return AppStrings.t(
                  'backupPasswordTooShort',
                  locale,
                ).replaceFirst(
                  '{min}',
                  toLocalizedDigits(
                    AuthenticatorBackupService.minPasswordLength.toString(),
                    locale,
                  ),
                );
              }
              return null;
            },
          ),
          if (!isRestore)
            LocketTextField(
              controller: repeatController,
              label: AppStrings.t('backupPasswordRepeat', locale),
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              validator: (value) {
                final text = value ?? '';
                if (text.isEmpty) {
                  return AppStrings.t('requiredField', locale);
                }
                if (text != passwordController.text) {
                  return AppStrings.t(
                    'backupPasswordsDoNotMatch',
                    locale,
                  );
                }
                return null;
              },
            ),
        ],
      );
    },
  );
}
