import 'package:material_ui/material_ui.dart';
import '../design_system/design_system.dart';

import '../l10n/app_strings.dart';

/// A Material 3 bottom sheet for add/edit forms, shared by Daftarche and
/// Other Assets. Its actions are the Design System buttons, so every
/// form saves with the same accent primary action. It has a drag handle, a title with a close button,
/// labelled fields and Cancel/Save actions. The Save button validates
/// the form first and only then calls [onSave]; [onSave] pops the sheet
/// with the new value. On wide screens the sheet is capped at a readable
/// form width instead of stretching across the window (R-052).
class EditBottomSheet extends StatelessWidget {
  const EditBottomSheet({
    super.key,
    required this.title,
    required this.formKey,
    required this.fields,
    required this.onSave,
    required this.locale,
    this.titleIcon = Icons.edit_outlined,
  });

  final String title;
  final GlobalKey<FormState> formKey;
  final List<Widget> fields;
  final VoidCallback onSave;
  final String locale;

  /// Icon in the title tile. The pencil is right for the add/edit
  /// forms this sheet was built for, so it stays the default and
  /// existing callers are unchanged. Sheets that do not edit
  /// anything pass their own icon instead (U-N04: the Authenticator
  /// backup sheet passes the backup icon, the restore sheet the
  /// restore icon, so neither carries a misleading pencil).
  final IconData titleIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = LocketTheme.colorsOf(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LocketSpacing.xxl,
            LocketSpacing.md,
            LocketSpacing.xxl,
            LocketSpacing.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.primaryText,
                    borderRadius: BorderRadius.circular(LocketRadii.full),
                  ),
                ),
              ),
              const SizedBox(height: LocketSpacing.md),
              Row(
                children: [
                  // BOLD (R-093): the sheet's job as an accent tile, so
                  // every add/edit form opens with the same bold mark.
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius:
                          BorderRadius.circular(LocketRadii.medium),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      titleIcon,
                      size: 22,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: LocketSpacing.md),
                  Expanded(
                    child: Text(
                      title,
                      style: LocketTypography.sectionTitle.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: AppStrings.t('cancel', locale),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: LocketSpacing.md),
              Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < fields.length; i++) ...[
                      if (i > 0) const SizedBox(height: LocketSpacing.md),
                      fields[i],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: LocketSpacing.xxl),
              Row(
                children: [
                  Expanded(
                    child: LocketSecondaryButton(
                      label: AppStrings.t('cancel', locale),
                      onPressed: () => Navigator.of(context).pop(),
                      expanded: true,
                      rounded: true,
                    ),
                  ),
                  const SizedBox(width: LocketSpacing.md),
                  Expanded(
                    child: LocketPrimaryButton(
                      label: AppStrings.t('save', locale),
                      expanded: true,
                      rounded: true,
                      onPressed: () {
                        if (formKey.currentState?.validate() ?? false) {
                          onSave();
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows [sheet] as a scroll-controlled modal bottom sheet that moves
/// with the keyboard. On desktop widths the sheet is centred at a
/// readable maximum width.
Future<T?> showEditSheet<T>({
  required BuildContext context,
  required Widget Function(BuildContext context) builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(
      maxWidth: LocketLayout.maxFormWidth,
    ),
    builder: builder,
  );
}
