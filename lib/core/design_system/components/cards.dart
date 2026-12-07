/// Cards of the Design System (R-093, R-123, D-144, R-139, D-154).
///
/// A light card: the plain card surface (`--surface`: white in light
/// mode, one tonal step above the scaffold in dark mode), a subtle
/// shadow tinted with the token file's shadow colour, no border, 20 px
/// corners. The card is lifted by its shadow, not by a tinted panel or
/// a hairline edge. No accent bars, no module colours: a card is
/// identified by its content, never by a coloured edge. The one
/// exception is the solid accent hero ([LocketGradientHero]), which is
/// a deliberate colour flood.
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
    // The ripple paints on this same Material: the old structure
    // put an opaque inner card above a transparent outer Material,
    // so the InkWell ripple was hidden behind the card (U-S4) and
    // tappable cards felt dead.
    return Material(
      color: colors.cardSurface,
      // R-123: a subtle shadow lifts the card; the value sits
      // between the level-1 (1) and level-2 (3) tokens on purpose.
      // The tint is the token file's shadow colour (R-139).
      elevation: 2,
      shadowColor: colors.shadowTint.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadii.large),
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
