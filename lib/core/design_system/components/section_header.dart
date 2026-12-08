/// Section headers of the Design System (R-075, D-052).
///
/// The heading of a section inside a page: a section title, an
/// optional subtitle, and an optional trailing action. No coloured
/// rules or accent bars: the title and the whitespace around it mark
/// the section.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';
import 'buttons.dart';

class LocketSectionHeader extends StatelessWidget {
  const LocketSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.quiet = false,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  /// Quiet label form (D-052): a small tracked section label in the
  /// variant colour instead of the 18 px section title. Used where a
  /// section needs only a label — the Dashboard sections — so the
  /// hierarchy stays light and the content carries the page.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: quiet
                    ? LocketTypography.sectionLabel.copyWith(
                        color: colors.onSurfaceVariant,
                      )
                    : LocketTypography.sectionTitle.copyWith(
                        color: colors.onSurface,
                      ),
              ),
            ),
            if (actionLabel != null && onAction != null)
              LocketTextButton(
                label: actionLabel!,
                onPressed: onAction,
              ),
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: LocketSpacing.hairline),
          Text(
            subtitle!,
            style: LocketTypography.caption.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}
