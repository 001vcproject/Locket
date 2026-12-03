import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';

/// Standard page header shown at the top of every main page: a large
/// title, one supporting line, and optional trailing actions. The app
/// bar stays minimal (brand + global actions), so the page title lives
/// here exactly once and is never duplicated (R-052, section A).
///
/// The title uses the Design System's page title (30 px, w600);
/// no coloured rule sits under it (D-051, kept by D-052): a page is
/// identified by its title, never by a colour.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
  });

  final String title;
  final String? subtitle;
  final List<Widget>? actions;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: LocketTypography.pageTitle.copyWith(
                  color: colors.onSurface,
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: LocketSpacing.xs),
                Text(
                  subtitle!,
                  style: LocketTypography.bodyMedium.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (actions != null && actions!.isNotEmpty) ...[
          const SizedBox(width: LocketSpacing.md),
          ...actions!,
        ],
      ],
    );
  }
}
