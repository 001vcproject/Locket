/// Bottom sheets and dialogs of the Design System (R-075, D-052).
///
/// All add/edit forms open as a bottom sheet with the same shell: a
/// drag handle, a section-title heading, a close button, the form with
/// 12 px gaps, and a Cancel / Save row. Delete confirmations open as
/// a dialog with an error icon, the item name, and a destructive
/// Delete action. Sheets move with the keyboard and never exceed the
/// 560 px form width.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';
import 'buttons.dart';

/// The shell of an add/edit bottom sheet: drag handle, title, close
/// button, then the caller's form content. The caller owns validation
/// and saving; [onSave] is called only from the Save button.
class LocketBottomSheet extends StatelessWidget {
  const LocketBottomSheet({
    super.key,
    required this.title,
    required this.child,
    required this.saveLabel,
    required this.cancelLabel,
    required this.onSave,
    this.onCancel,
    this.isSaving = false,
  });

  final String title;
  final Widget child;
  final String saveLabel;
  final String cancelLabel;
  final VoidCallback onSave;
  final VoidCallback? onCancel;
  final bool isSaving;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          maxWidth: LocketLayout.maxFormWidth,
        ),
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              LocketSpacing.lg,
              LocketSpacing.sm,
              LocketSpacing.lg,
              LocketSpacing.xl,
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
                      color: colors.outlineVariant,
                      borderRadius: BorderRadius.circular(
                        LocketRadii.small,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: LocketSpacing.lg),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: LocketTypography.sectionTitle.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      tooltip: 'Close',
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: LocketSpacing.lg),
                child,
                const SizedBox(height: LocketSpacing.xl),
                Row(
                  children: [
                    Expanded(
                      child: LocketSecondaryButton(
                        label: cancelLabel,
                        onPressed: onCancel ??
                            () => Navigator.of(context).pop(),
                      ),
                    ),
                    const SizedBox(width: LocketSpacing.md),
                    Expanded(
                      child: isSaving
                          ? FilledButton(
                              onPressed: null,
                              child: SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: colors.onPrimary,
                                ),
                              ),
                            )
                          : LocketPrimaryButton(
                              label: saveLabel,
                              onPressed: onSave,
                            ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens a [LocketBottomSheet] as a scroll-controlled modal sheet.
/// Returns whatever the sheet pops with, or null when dismissed.
Future<T?> showLocketSheet<T>({
  required BuildContext context,
  required String title,
  required Widget child,
  required String saveLabel,
  required String cancelLabel,
  required VoidCallback onSave,
  VoidCallback? onCancel,
  bool isSaving = false,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: LocketTheme.colorsOf(context).surfaceContainerHigh,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(LocketRadii.extraLarge),
      ),
    ),
    builder: (context) => LocketBottomSheet(
      title: title,
      saveLabel: saveLabel,
      cancelLabel: cancelLabel,
      onSave: onSave,
      onCancel: onCancel,
      isSaving: isSaving,
      child: child,
    ),
  );
}

/// Opens the delete-confirmation dialog. Returns true when the caller
/// should delete, false or null otherwise. The item name is shown so
/// the owner always knows what is about to be deleted.
Future<bool?> showLocketDeleteConfirm({
  required BuildContext context,
  required String title,
  required String body,
  required String itemName,
  required String deleteLabel,
  required String cancelLabel,
}) {
  final colors = LocketTheme.colorsOf(context);
  return showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: Icon(
        Icons.delete_outline,
        size: 28,
        color: colors.error.color,
      ),
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            itemName,
            style: LocketTypography.titleMedium.copyWith(
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: LocketSpacing.sm),
          Text(body),
        ],
      ),
      actions: [
        LocketTextButton(
          label: cancelLabel,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        LocketDangerButton(
          label: deleteLabel,
          icon: Icons.delete_outline,
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
    ),
  );
}
