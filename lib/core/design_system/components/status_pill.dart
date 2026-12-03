/// Status pill of the Design System (R-075, D-052).
///
/// A small neutral pill, for example "Active": a quiet container
/// tone with surface text and a small dot. Status is shown by the
/// text (and the dot), never by a loud colour — an identity state
/// like "Active" is not a status that needs a colour at all. The
/// text clears 4.5:1 on its container in both themes.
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

  /// Whether to show the small dot before the label.
  final bool showDot;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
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
                color: colors.onSurfaceVariant,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: LocketSpacing.xs),
          ],
          Text(
            label,
            style: LocketTypography.labelMedium.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
