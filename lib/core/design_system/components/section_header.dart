/// Section headers of the Design System (R-075, D-052).
///
/// The heading of a section inside a page: a section title, an
/// optional subtitle, and an optional trailing action. No coloured
/// rules or accent bars: the title and the whitespace around it mark
/// the section.
library;

import 'package:material_ui/material_ui.dart';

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
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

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
                style: LocketTypography.sectionTitle.copyWith(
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
          const SizedBox(height: 2),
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
