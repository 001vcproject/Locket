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

import '../icons.dart';
import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';

class LocketListRow extends StatelessWidget {
  const LocketListRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.subtitleDetail,
    this.trailing,
    this.onTap,
    this.iconLabel,
    this.iconColor,
  });

  /// Outlined icon shown in the tile.
  final IconData icon;

  /// Main row text.
  final String title;

  /// Supporting text under the title, if any.
  final String? subtitle;

  /// A second supporting line under [subtitle], for a value that
  /// must read as data, not as a caption (R-086 F-16: the stated
  /// balance in history rows). Rendered in [LocketTypography.bodySmall]
  /// in `onSurface`, one step larger and brighter than the caption.
  final String? subtitleDetail;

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
      padding: const EdgeInsets.symmetric(
        horizontal: LocketSpacing.lg,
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
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: LocketTypography.caption.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                if (subtitleDetail != null) ...[
                  const SizedBox(height: 2),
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
