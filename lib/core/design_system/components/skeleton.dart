/// Skeleton loading placeholders of the Design System (U-N3).
///
/// Content used to pop in after a bare spinner; a skeleton shows the
/// shape of what is coming (rows of quiet container tone) so the load
/// feels faster and the layout does not jump. Skeletons are static:
/// no shimmer animation, so they are deterministic in tests and cost
/// nothing on low-end phones. They carry no meaning on their own —
/// a loading page also keeps its title and semantics — so they never
/// need a colour-coded state.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';

/// One grey bar: the shape of a line of text or a small block.
/// Give it the width/height of the content it stands in for.
class LocketSkeleton extends StatelessWidget {
  const LocketSkeleton({
    super.key,
    this.width,
    this.height = 16,
    this.radius = LocketRadii.small,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

/// A column of card-shaped skeleton rows, for a list that is still
/// loading: three rows by default, each a full-width rounded block.
class LocketSkeletonList extends StatelessWidget {
  const LocketSkeletonList({super.key, this.rows = 3, this.rowHeight = 72});

  final int rows;
  final double rowHeight;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var i = 0; i < rows; i++) ...[
          LocketSkeleton(
            width: double.infinity,
            height: rowHeight,
            radius: LocketRadii.medium,
          ),
          if (i < rows - 1) const SizedBox(height: LocketSpacing.cardGap),
        ],
      ],
    );
  }
}
