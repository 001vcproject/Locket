/// Cards of the Design System (R-072).
///
/// A flat card: surfaceContainerLowest background, hairline border,
/// zero elevation, 16 px corners. The layered-surface rule of the old
/// system is kept — the scaffold sits on `surface`, cards sit one
/// layer above it — so the new cards feel like the same product while
/// the colours change.
///
/// A card may carry a module identity: when [module] is given, a thin
/// accent bar in the module colour runs along the top edge, so a
/// module's cards are recognizable at a glance without a colour wash.
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../spacing.dart';
import '../theme.dart';

class LocketCard extends StatelessWidget {
  const LocketCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(LocketSpacing.cardPadding),
    this.module,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final LocketModule? module;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final hairline = colors.outlineVariant.withValues(alpha: 0.55);
    final Widget content = Padding(padding: padding, child: child);
    final Widget card = module == null
        ? content
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                height: 4,
                color: colors.module(module!).accent,
              ),
              content,
            ],
          );
    final Widget decorated = Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(LocketRadii.large),
        border: Border.all(color: hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: card,
    );
    if (onTap == null) return decorated;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(LocketRadii.large),
        child: decorated,
      ),
    );
  }
}
