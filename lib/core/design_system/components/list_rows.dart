/// List rows of the Design System (R-075, D-052).
///
/// One row pattern for every list in the app (settings, assets,
/// profiles, credentials): a 44 px icon tile, a title, an optional
/// subtitle, and a trailing widget (chevron, switch, value, or action
/// buttons). The icon tile is always the neutral container tone —
/// no module or accent tint. Meaning is always carried by the text
/// too, never by colour alone.
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../icons.dart';
import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';

class LocketListRow extends StatelessWidget {
  const LocketListRow({
    super.key,
    required this.icon,
    required this.title,
    this.titleMaxLines = 1,
    this.subtitle,
    this.subtitleDetail,
    this.subtitleMaxLines = 2,
    this.trailing,
    this.onTap,
    this.iconLabel,
    this.iconColor,
  });

  /// Outlined icon shown in the tile.
  final IconData icon;

  /// Main row text.
  final String title;

  /// How many lines [title] may take before it ellipsizes. One line
  /// is the default for every row; a row whose title is a long label
  /// that must read in full passes 2 (UI/UX audit 2026-12-07 L-1:
  /// "Notifications & background" truncated to "Notifications &
  /// backgro…" at 1.3x text scale, hiding the row's meaning).
  final int titleMaxLines;

  /// Supporting text under the title, if any.
  final String? subtitle;

  /// A second supporting line under [subtitle], for a value that
  /// must read as data, not as a caption (R-086 F-16: the stated
  /// balance in history rows). Rendered in [LocketTypography.bodySmall]
  /// in `onSurface`, one step larger and brighter than the caption.
  final String? subtitleDetail;

  /// How many lines [subtitle] may take before it ellipsizes.
  /// Two lines is the default for every row; a row whose subtitle
  /// is a full sentence that must read in full (U-N03: the data
  /// export subtitle, which needs three lines at 320 px) passes 3.
  /// Keep this small: the row must never grow unboundedly.
  final int subtitleMaxLines;

  /// Widget at the row's end (chevron, switch, value, buttons).
  final Widget? trailing;

  /// Tap action for the whole row, if any.
  final VoidCallback? onTap;

  /// Accessibility label for the icon, announced with the row.
  final String? iconLabel;

  /// Icon colour. Defaults to the neutral variant tone; pass a
  /// semantic colour only when the row must signal a state (for
  /// example a sync error), and keep the text carrying the meaning.
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // U-N02: at 320 px the row's fixed chrome (44 px tile, two
        // gaps, trailing) left only 82 px for the text column, so
        // the history "Transaction" title ellipsized and its date
        // wrapped. On a narrow row the horizontal padding drops
        // from 16 px to 12 px, giving the text 8 px more; the
        // history page's own amount slot gives back the rest.
        // At 390 px and wider nothing changes.
        final narrow = constraints.maxWidth < 360;
        final horizontalPadding = narrow ? LocketSpacing.md : LocketSpacing.lg;
        return _buildRow(context, colors, horizontalPadding);
      },
    );
  }

  Widget _buildRow(
    BuildContext context,
    LocketColorScheme colors,
    double horizontalPadding,
  ) {
    final Widget tile = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(LocketRadii.medium),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: LocketIconSizes.medium,
        color: iconColor ?? colors.onSurfaceVariant,
        semanticLabel: iconLabel,
      ),
    );
    final Widget row = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: horizontalPadding,
        vertical: LocketSpacing.md,
      ),
      child: Row(
        children: [
          tile,
          const SizedBox(width: LocketSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: LocketTypography.cardTitle.copyWith(
                    color: colors.onSurface,
                  ),
                  maxLines: titleMaxLines,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: LocketSpacing.hairline),
                  Text(
                    subtitle!,
                    style: LocketTypography.caption.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    maxLines: subtitleMaxLines,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (subtitleDetail != null) ...[
                  const SizedBox(height: LocketSpacing.hairline),
                  Text(
                    subtitleDetail!,
                    style: LocketTypography.bodySmall.copyWith(
                      color: colors.onSurface,
                    ),
                    // V-01 (visual pass): one line truncated the
                    // stated balance ("Stated balance: 950,000 T…")
                    // in the narrow history row, so the value was
                    // unreadable. Two lines let it wrap instead.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: LocketSpacing.sm),
            trailing!,
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: row,
      ),
    );
  }
}
