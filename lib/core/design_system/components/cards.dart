/// Cards of the Design System (R-093, D-091).
///
/// A flat card: surfaceContainerLowest background (pale cobalt in
/// light mode, deep navy in dark mode), hairline border, zero
/// elevation, 20 px corners. The layered-surface rule is kept — the
/// scaffold sits on `surface`, cards sit one layer above it — so
/// cards read as tinted panels on the background. No accent bars, no
/// module colours: a card is identified by its content, never by a
/// coloured edge. The one exception is the solid cobalt hero/card
/// ([LocketGradientCard]), which is a deliberate colour flood.
library;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../spacing.dart';
import '../theme.dart';

class LocketCard extends StatelessWidget {
  const LocketCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(LocketSpacing.cardPadding),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final hairline = colors.outlineVariant.withValues(alpha: 0.55);
    // The ripple paints on this same Material: the old structure
    // put an opaque inner card above a transparent outer Material,
    // so the InkWell ripple was hidden behind the card (U-S4) and
    // tappable cards felt dead.
    return Material(
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadii.large),
        side: BorderSide(color: hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          // Round 3 (D-073): a tappable card answers a press with a
          // subtle shrink on top of the ripple, so the tap feels
          // answered even before the navigation lands.
          : LocketPressScale(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(LocketRadii.large),
                child: Padding(padding: padding, child: child),
              ),
            ),
    );
  }
}
