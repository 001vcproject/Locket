/// Cards of the Design System (R-093, R-123, D-144, R-139, D-154,
/// R-146).
///
/// A light card: the plain card surface (`--surface`: white in light
/// mode, one tonal step above the scaffold in dark mode), a subtle
/// shadow tinted with the token file's shadow colour, no border, 20 px
/// corners. The card is lifted by its shadow, not by a tinted panel or
/// a hairline edge. No accent bars, no module colours: a card is
/// identified by its content, never by a coloured edge. The one
/// exception is the solid accent hero ([LocketGradientHero]), which is
/// a deliberate colour flood. R-146 adds the opt-in [LocketCard]
/// gradient: dashboard cards may ease from the card surface into the
/// next surface step down, a subtle Ocean Blue ramp that keeps the
/// card light in both themes; every other card stays flat.
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../motion.dart';
import '../spacing.dart';
import '../theme.dart';

/// The dashboard cards' subtle gradient (R-146): the card surface
/// easing into the next surface step down (`--surface-2` in the
/// token file: `#F4F8FF` in light, `#10233B` in dark). Both stops
/// are Ocean Blue surface tokens, so the ramp is a quiet tint shift
/// that keeps the card light and its text contrast untouched.
LinearGradient cardGradient(LocketColorScheme scheme) {
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [scheme.cardSurface, scheme.surfaceContainerLow],
  );
}

class LocketCard extends StatelessWidget {
  const LocketCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(LocketSpacing.cardPadding),
    this.onTap,
    this.gradient = false,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  /// R-146: paint the subtle [cardGradient] ramp instead of the
  /// flat card surface. Opt-in and off by default — only the
  /// dashboard cards use it; every other card stays flat.
  final bool gradient;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    // The ripple paints on this same Material: the old structure
    // put an opaque inner card above a transparent outer Material,
    // so the InkWell ripple was hidden behind the card (U-S4) and
    // tappable cards felt dead.
    final content = onTap == null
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
          );
    if (!gradient) {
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
        child: content,
      );
    }
    // R-146: the gradient paints on an Ink above the transparent
    // Material (the same pattern as the hero surface), so the
    // shadow still comes from the Material elevation and the
    // InkWell ripple still paints above the gradient.
    return Material(
      color: Colors.transparent,
      elevation: 2,
      shadowColor: colors.shadowTint.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(LocketRadii.large),
      ),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: cardGradient(colors),
          borderRadius: BorderRadius.circular(LocketRadii.large),
        ),
        child: content,
      ),
    );
  }
}
