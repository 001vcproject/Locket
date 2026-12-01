import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// A Material 3 bottom sheet for add/edit forms, shared by Daftarche and
/// Other Assets. It has a drag handle, a title with a close button,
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
  });

  final String title;
  final GlobalKey<FormState> formKey;
  final List<Widget> fields;
  final VoidCallback onSave;
  final String locale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xxl,
            AppSpacing.md,
            AppSpacing.xxl,
            AppSpacing.xxl,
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
                    color: scheme.outlineVariant,
                    borderRadius: BorderRadius.circular(AppRadii.full),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: AppTypography.sectionTitle.copyWith(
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
              const SizedBox(height: AppSpacing.md),
              Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var i = 0; i < fields.length; i++) ...[
                      if (i > 0) const SizedBox(height: AppSpacing.md),
                      fields[i],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.xxl),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(AppStrings.t('cancel', locale)),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: FilledButton(
                      onPressed: () {
                        if (formKey.currentState?.validate() ?? false) {
                          onSave();
                        }
                      },
                      child: Text(AppStrings.t('save', locale)),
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
      maxWidth: AppLayout.maxFormWidth,
    ),
    builder: builder,
  );
}

/// A small delete confirmation dialog: title, item name, and a note
/// that the action cannot be undone. The destructive button uses the
/// error colour and an icon, so the consequence is clear without
/// relying on colour alone. Returns true when confirmed. A caller can
/// override the title and body text, for example to explain that a
/// whole profile and its credentials will be deleted.
Future<bool> showDeleteConfirm({
  required BuildContext context,
  required String locale,
  required String itemName,
  String? customTitle,
  String? customBody,
}) async {
  final scheme = Theme.of(context).colorScheme;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        icon: Icon(
          Icons.delete_outline,
          color: scheme.error,
          size: 28,
        ),
        title: Text(
          customTitle ?? AppStrings.t('deleteConfirmTitle', locale),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              itemName,
              style: AppTypography.titleMedium.copyWith(
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              customBody ?? AppStrings.t('deleteConfirmBody', locale),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(AppStrings.t('cancel', locale)),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: scheme.error,
              foregroundColor: scheme.onError,
            ),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text(AppStrings.t('delete', locale)),
          ),
        ],
      );
    },
  );
  return confirmed == true;
}
