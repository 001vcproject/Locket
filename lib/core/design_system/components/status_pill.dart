/// Status pill of the Design System (R-072).
///
/// The small status pill from the owner's Light/Dark reference
/// (`~/workspace/goals/locket/design-ref-light-dark-cobalt.jpg`): a
/// cobalt tint — pale blue in light mode, dark blue in dark mode —
/// with cobalt-step text, for example "Active". It is a cobalt tint,
/// never a separate green: status here is an identity state, not the
/// semantic success colour. The text uses the darker/lighter cobalt
/// step ([cobaltStrong] / [cobaltLight]) so it clears 4.5:1 on its
/// tint; raw cobalt text on the tint would not.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';

class LocketStatusPill extends StatelessWidget {
  const LocketStatusPill({
    super.key,
    required this.label,
    this.showDot = true,
  });

  /// Pill text, for example "Active".
  final String label;

  /// Whether to show the small cobalt dot before the label.
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(LocketRadii.full),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: LocketSpacing.md,
        vertical: LocketSpacing.xs,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                color: colors.onPrimaryContainer,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: LocketSpacing.xs),
          ],
          Text(
            label,
            style: LocketTypography.labelMedium.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
