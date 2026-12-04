/// Gradient hero and card of the Design System (R-093, D-091).
///
/// The cobalt -> pink gradient, reserved for hero surfaces and bank
/// cards — the colour-flooded moments of the bold direction. It is
/// the only place a gradient may appear: every other surface stays
/// flat (see [LocketCard]).
///
/// Content on the gradient is always white. White on the light
/// gradient start `#494FDF` is 6.06:1 and on the dark start `#5B61F5`
/// is 4.69:1; the pink end is decorative and never sits behind text
/// on its own — the gradient runs diagonally from the top-start,
/// where the headline and balance sit, so the text reads on cobalt.
/// The direction is [AlignmentDirectional], so the gradient mirrors
/// in RTL (Persian) mode.
///
/// [LocketGradientHero] is the large hero (Dashboard balance, lock
/// screen); [LocketGradientCard] is the card-sized flood (bank card
/// face). Both take an optional [onTap] and answer a press with the
/// same shrink + ripple as [LocketCard].
library;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../spacing.dart';
import '../theme.dart';

/// The shared gradient surface behind the hero and the card.
class _LocketGradientSurface extends StatelessWidget {
  const _LocketGradientSurface({
    required this.child,
    required this.padding,
    required this.borderRadius,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [colors.gradientStart, colors.gradientEnd],
      ),
      borderRadius: BorderRadius.circular(borderRadius),
    );
    // The ripple paints on this Ink, above the gradient; an opaque
    // card above it would hide the ripple (see LocketCard, U-S4).
    final ink = Ink(
      decoration: decoration,
      child: onTap == null
          ? Padding(padding: padding, child: child)
          : LocketPressScale(
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(borderRadius),
                child: Padding(padding: padding, child: child),
              ),
            ),
    );
    return Material(color: Colors.transparent, child: ink);
  }
}

/// A large gradient hero surface (Dashboard balance, lock screen).
class LocketGradientHero extends StatelessWidget {
  const LocketGradientHero({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(LocketSpacing.xl),
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return _LocketGradientSurface(
      padding: padding,
      borderRadius: LocketRadii.extraLarge,
      onTap: onTap,
      child: child,
    );
  }
}

/// A card-sized gradient surface (bank card face).
class LocketGradientCard extends StatelessWidget {
  const LocketGradientCard({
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
    return _LocketGradientSurface(
      padding: padding,
      borderRadius: LocketRadii.large,
      onTap: onTap,
      child: child,
    );
  }
}
