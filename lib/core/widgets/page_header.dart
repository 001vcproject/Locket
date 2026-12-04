import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';

/// Standard page header shown at the top of every main page: a large
/// title, one supporting line, and optional trailing actions. The app
/// bar stays minimal (brand + global actions), so the page title lives
/// here exactly once and is never duplicated (R-052, section A).
///
/// The title uses the Design System's page title (32 px, w800). Bold
/// (R-093, D-091): a short cobalt rule sits under the title, so the
/// page is identified by its heavy title and one accent mark — the
/// quiet "no coloured rule" note from D-052 is superseded by the
/// Electric Cobalt direction, which puts the accent on the page
/// header instead of on the cards.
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
              const SizedBox(height: LocketSpacing.sm),
              // The bold accent mark: a short cobalt rule, 6 px tall
              // so it is a mark, not a bar. It sits under the title
              // on every page that uses this header.
              Container(
                width: 56,
                height: 6,
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius:
                      BorderRadius.circular(LocketRadii.full),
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
