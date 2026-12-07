/// Deep neutral hero and card of the Design System (R-139, D-154, D-156).
///
/// A deep neutral hero surface, reserved for hero surfaces — the
/// colour-flooded moments of the design. It is the only place a solid
/// flood may appear: every other surface stays flat (see
/// [LocketCard]). Under D-156 the hero is NEVER the bright accent
/// flood: light floods the near-black `--primary` (`#141414`, the
/// same fill as the big primary button) with white content, dark
/// floods the deep `--surface-variant` step (`#1F1F1D`, one step
/// above the card surface) with off-white content — a quiet surface
/// consistent with the dark surfaces, not a glowing block.
///
/// Content on the hero uses [LocketColorScheme.onHero]: white on the
/// light fill (about 18:1) and off-white on the dark fill (about
/// 14:1) — both clear WCAG AA by a wide margin.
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

/// The shared deep-neutral fill behind the hero and the card.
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
    // D-156: deep neutral hero fill (light `--primary`, dark deep
    // `--surface-variant`), never the bright accent flood.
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

/// A large deep-neutral hero surface (Dashboard balance, lock screen).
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

/// A card-sized deep-neutral surface (bank card face).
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
