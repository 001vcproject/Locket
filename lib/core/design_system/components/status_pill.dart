/// Status pill of the Design System (R-075, D-052).
///
/// A small neutral pill, for example "Active": a quiet container
/// tone with surface text and a small dot. Status is shown by the
/// text (and the dot), never by a loud colour — an identity state
/// like "Active" is not a status that needs a colour at all. The
/// text clears 4.5:1 on its container in both themes.
///
/// With [semantic] the pill takes a semantic container instead —
/// live green, amber while connecting, red offline — with the
/// matching on-container text and dot (R-142: the Sync page's
/// hand-rolled pill folded into this component; the pairs clear
/// 4.5:1 in both themes: light 4.58 / 6.19 / 5.11:1, dark 7.62 /
/// 7.97 / 5.59:1). The text always states the state; the colour only
/// reinforces it.
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';

class LocketStatusPill extends StatelessWidget {
  const LocketStatusPill({
    super.key,
    required this.label,
    this.showDot = true,
    this.semantic,
  });

  /// Pill text, for example "Active".
  final String label;

  /// Whether to show the small dot before the label.
  final bool showDot;

  /// Semantic colours for the pill, or null for the neutral pill.
  final SemanticColors? semantic;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final containerColor =
        semantic?.container ?? colors.surfaceContainerHigh;
    final onContainer = semantic?.onContainer ?? colors.onSurface;
    return Container(
      decoration: BoxDecoration(
        color: containerColor,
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
                color: semantic == null
                    ? colors.onSurfaceVariant
                    : onContainer,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: LocketSpacing.xs),
          ],
          Text(
            label,
            style: LocketTypography.labelMedium.copyWith(
              color: onContainer,
            ),
          ),
        ],
      ),
    );
  }
}
