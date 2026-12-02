/// Empty states of the Design System (R-072).
///
/// A consistent empty/error state for every screen: an icon in a
/// tonal circle, one short title, one short explanation, and the next
/// actions as buttons. The [tone] picks the icon container colour;
/// the meaning is always carried by the title and message text too,
/// never by colour alone. A module tone tints the circle with the
/// module accent instead of the primary.
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';
import 'buttons.dart';

enum LocketEmptyStateTone { neutral, primary, error, module }

class LocketEmptyState extends StatelessWidget {
  const LocketEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.tone = LocketEmptyStateTone.primary,
    this.module,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final LocketEmptyStateTone tone;
  final LocketModule? module;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final Color containerColor;
    final Color iconColor;
    switch (tone) {
      case LocketEmptyStateTone.neutral:
        containerColor = colors.surfaceContainerHigh;
        iconColor = colors.onSurfaceVariant;
      case LocketEmptyStateTone.primary:
        containerColor = colors.primaryContainer;
        iconColor = colors.onPrimaryContainer;
      case LocketEmptyStateTone.error:
        containerColor = colors.errorContainer;
        iconColor = colors.onErrorContainer;
      case LocketEmptyStateTone.module:
        final moduleColors =
            colors.module(module ?? LocketModule.dashboard);
        containerColor = moduleColors.container;
        iconColor = moduleColors.accent;
    }
    return Padding(
      padding: const EdgeInsets.all(LocketSpacing.xxl),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: containerColor,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 40, color: iconColor),
          ),
          const SizedBox(height: LocketSpacing.lg),
          Text(
            title,
            style: LocketTypography.sectionTitle.copyWith(
              color: colors.onSurface,
            ),
            textAlign: TextAlign.center,
          ),
          if (message != null) ...[
            const SizedBox(height: LocketSpacing.sm),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                message!,
                style: LocketTypography.bodyMedium.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: LocketSpacing.xl),
            LocketPrimaryButton(
              label: actionLabel!,
              onPressed: onAction,
            ),
          ],
          if (secondaryActionLabel != null &&
              onSecondaryAction != null) ...[
            const SizedBox(height: LocketSpacing.sm),
            LocketTextButton(
              label: secondaryActionLabel!,
              onPressed: onSecondaryAction,
            ),
          ],
        ],
      ),
    );
  }
}
