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

/// Bottom sheets: all production forms use [EditBottomSheet] via
/// [showEditSheet] (core/widgets/edit_sheet.dart). The Design System
/// used to ship its own sheet shell here (LocketBottomSheet /
/// showLocketSheet); it had zero production callers and a second,
/// diverging sheet behaviour, so it was removed (docs/audits/AUDIT_R077.md C-S03).
/// The delete-confirmation dialog below is the Design System dialog
/// every delete flow uses.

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
