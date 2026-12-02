/// List rows of the Design System (R-072).
///
/// One row pattern for every list in the app (settings, assets,
/// profiles, credentials): a 44 px icon tile, a title, an optional
/// subtitle, and a trailing widget (chevron, switch, value, or action
/// buttons). The icon tile is tinted with the module accent when
/// [module] is given, otherwise with the neutral container tone.
/// Meaning is always carried by the text too, never by colour alone.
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
    this.subtitle,
    this.trailing,
    this.onTap,
    this.module,
    this.iconLabel,
  });

  /// Outlined icon shown in the tile.
  final IconData icon;

  /// Main row text.
  final String title;

  /// Supporting text under the title, if any.
  final String? subtitle;

  /// Widget at the row's end (chevron, switch, value, buttons).
  final Widget? trailing;

  /// Tap action for the whole row, if any.
  final VoidCallback? onTap;

  /// Module whose accent tints the icon tile. Null means neutral.
  final LocketModule? module;

  /// Accessibility label for the icon, announced with the row.
  final String? iconLabel;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final Color tileColor;
    final Color tileIconColor;
    if (module == null) {
      tileColor = colors.surfaceContainerHigh;
      tileIconColor = colors.onSurfaceVariant;
    } else {
      final moduleColors = colors.module(module!);
      tileColor = moduleColors.container;
      tileIconColor = moduleColors.accent;
    }
    final Widget tile = Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: tileColor,
        borderRadius: BorderRadius.circular(LocketRadii.medium),
      ),
      alignment: Alignment.center,
      child: Icon(
        icon,
        size: LocketIconSizes.medium,
        color: tileIconColor,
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
                  style: LocketTypography.bodyLarge.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w600,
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
