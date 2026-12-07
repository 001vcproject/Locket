/// Snackbars and banners of the Design System (R-075, D-052).
///
/// Notices come in two shapes with the same severity language:
/// [LocketBanner] is an inline card on the page; [showLocketSnackBar]
/// is a short floating message after an action (for example "Copied").
/// Severities are info, success, warning and error (the token file's
/// status containers); each has its own icon and container tone, and
/// the meaning is always carried by the message text too, never by
/// colour alone.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';
import 'buttons.dart';

/// The severity of a banner or snackbar. The icon and the container
/// tone follow the severity; the text always states the meaning.
enum LocketSeverity { info, success, warning, error }

class LocketBanner extends StatelessWidget {
  const LocketBanner({
    super.key,
    required this.message,
    this.severity = LocketSeverity.info,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final LocketSeverity severity;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final Color containerColor;
    final Color contentColor;
    final IconData icon;
    switch (severity) {
      case LocketSeverity.info:
        // The token file has a dedicated info status (`--info`,
        // R-139): pale cyan container, cyan ink.
        containerColor = colors.info.container;
        contentColor = colors.info.onContainer;
        icon = Icons.info_outline;
      case LocketSeverity.success:
        containerColor = colors.success.container;
        contentColor = colors.success.onContainer;
        icon = Icons.check_circle_outline;
      case LocketSeverity.warning:
        containerColor = colors.warning.container;
        contentColor = colors.warning.onContainer;
        icon = Icons.warning_amber_outlined;
      case LocketSeverity.error:
        containerColor = colors.error.container;
        contentColor = colors.error.onContainer;
        icon = Icons.error_outline;
    }
    return Container(
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(LocketRadii.medium),
      ),
      padding: const EdgeInsets.all(LocketSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: contentColor),
          const SizedBox(width: LocketSpacing.sm),
          Expanded(
            child: Text(
              message,
              style: LocketTypography.bodyMedium.copyWith(
                color: contentColor,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(width: LocketSpacing.sm),
            LocketTextButton(
              label: actionLabel!,
              onPressed: onAction,
              foregroundColor: contentColor,
            ),
          ],
        ],
      ),
    );
  }
}

/// Shows a short floating snackbar after an action. The snackbar uses
/// the inverse surface (dark on light, light on dark) like the rest of
/// the app, so it reads the same in both themes.
void showLocketSnackBar(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 3),
  String? actionLabel,
  VoidCallback? onAction,
}) {
  final colors = LocketTheme.colorsOf(context);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        message,
        style: LocketTypography.bodyMedium.copyWith(
          color: colors.onInverseSurface,
        ),
      ),
      backgroundColor: colors.inverseSurface,
      behavior: SnackBarBehavior.floating,
      duration: duration,
      action: actionLabel == null || onAction == null
          ? null
          : SnackBarAction(
              label: actionLabel,
              textColor: colors.onInverseSurface,
              onPressed: onAction,
            ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadii.medium),
      ),
    ),
  );
}
