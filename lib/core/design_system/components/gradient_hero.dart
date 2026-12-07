/// Solid accent hero and card of the Design System (R-139, D-154).
///
/// A solid accent flood, reserved for hero surfaces — the
/// colour-flooded moments of the design. It is the only place a solid
/// accent flood may appear: every other surface stays flat (see
/// [LocketCard]). Under the owner's token file (R-139, D-154) the
/// Electric Cobalt hero becomes the ACCENT flood (`--accent`, light
/// `#2056D6`, dark `#7AA7FF`): where the cobalt look and the tokens
/// conflicted, the tokens won.
///
/// Content on the flood uses `--on-accent` ([LocketColorScheme.onHero]):
/// white on the light flood `#2056D6` (6.24:1) and near-black on the
/// dark flood `#7AA7FF` (7.91:1) — both clear WCAG AA.
///
/// [LocketGradientHero] is the large hero (Dashboard balance, lock
/// screen); [LocketGradientCard] is the card-sized flood. The widget
/// names are kept from the gradient version so call sites do not
/// change. Both take an optional [onTap] and answer a press with the
/// same shrink + ripple as [LocketCard].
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
    // D-154: solid accent fill (the token file's `--accent`), not a
    // gradient.
    final decoration = BoxDecoration(
      color: colors.heroFill,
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
