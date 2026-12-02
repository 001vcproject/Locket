/// Section headers of the Design System (R-072).
///
/// The heading of a section inside a page: a section title, an
/// optional subtitle, and an optional trailing action. When a module
/// is given, a short thick accent bar in the module colour stands
/// before the title — the Swiss Modern rule that marks a section
/// without extra decoration.
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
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
    this.module,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final LocketModule? module;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            if (module != null) ...[
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: colors.module(module!).accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: LocketSpacing.sm),
            ],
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
