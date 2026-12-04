/// Solid cobalt hero and card of the Design System (R-093, D-091,
/// D-093).
///
/// A solid cobalt flood, reserved for hero surfaces and bank
/// cards — the colour-flooded moments of the bold direction. It is
/// the only place a solid accent flood may appear: every other
/// surface stays flat (see [LocketCard]). The flood was a cobalt ->
/// pink gradient in D-091; the owner reviewed the R-095 screenshots
/// and said the gradient looks bad, so D-093 replaced it with solid
/// cobalt (light `#494FDF`, dark `#5B61F5`) and deleted the pink.
///
/// Content on the flood is always white. White on the light flood
/// `#494FDF` is 6.06:1 and on the dark flood `#5B61F5` is 4.69:1.
///
/// [LocketGradientHero] is the large hero (Dashboard balance, lock
/// screen); [LocketGradientCard] is the card-sized flood (bank card
/// face). The widget names are kept from the gradient version so call
/// sites do not change. Both take an optional [onTap] and answer a
/// press with the same shrink + ripple as [LocketCard].
library;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../spacing.dart';
import '../theme.dart';

/// The shared solid-cobalt flood behind the hero and the card.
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
    // D-093: solid cobalt fill (the theme primary), not a gradient.
    final decoration = BoxDecoration(
      color: colors.primary,
      borderRadius: BorderRadius.circular(borderRadius),
    );
    // The ripple paints on this Ink, above the flood; an opaque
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

/// A large solid-cobalt hero surface (Dashboard balance, lock screen).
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

/// A card-sized solid-cobalt surface (bank card face).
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
