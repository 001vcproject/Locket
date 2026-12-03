import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';

/// Standard page header shown at the top of every main page: a large
/// title, one supporting line, and optional trailing actions. The app
/// bar stays minimal (brand + global actions), so the page title lives
/// here exactly once and is never duplicated (R-052, section A).
///
/// Phase 2 (R-072): the title uses the Design System's large bold
/// page title (30 px, w800, Swiss Modern), and [module] paints a
/// short accent rule under the title in the owning module's colour,
/// so each section carries its identity without recolouring the page.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    this.module,
  });

  final String title;
  final String? subtitle;
  final List<Widget>? actions;

  /// The module that owns this page; its accent colours the small
  /// rule under the title. Null keeps the header neutral.
  final LocketModule? module;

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
              if (module != null) ...[
                const SizedBox(height: LocketSpacing.sm),
                Container(
                  width: 48,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.module(module!).accent,
                    borderRadius: BorderRadius.circular(LocketRadii.full),
                  ),
                ),
              ],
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
