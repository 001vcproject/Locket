/// Deep navy hero and card of the Design System (R-139, D-154, D-156,
/// D-159, R-146).
///
/// A deep navy hero surface, reserved for hero surfaces — the
/// colour-flooded moments of the design. Under D-159 the hero is
/// NEVER the bright accent flood: both themes flood the deep navy
/// `#0D1B2E` with white content — a quiet surface consistent with
/// the dark surfaces, not a glowing block. R-146 gives the flood a
/// subtle gradient ([heroGradient]): the deep navy easing a little
/// toward the on-hero ink, so the hero has depth without changing
/// colour — the D-159 character is kept, both gradient stops are
/// deep navy and white on-hero ink clears 4.5:1 on each of them.
///
/// Content on the hero uses [LocketColorScheme.onHero]: white on the
/// deep navy fill (17.31:1 in both themes) — clears WCAG AA by a
/// wide margin.
///
/// [LocketGradientHero] is the large hero (Dashboard balance, lock
/// screen); [LocketGradientCard] is the card-sized flood. The widget
/// names are kept from the gradient version so call sites do not
/// change. Both take an optional [onTap] and answer a press with the
/// same shrink + ripple as [LocketCard].
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../motion.dart';
import '../spacing.dart';
import '../theme.dart';

/// The hero's subtle deep-navy gradient (R-146): the D-159 hero
/// fill at the top-left easing 8% toward the on-hero ink at the
/// bottom-right. Both stops are deep navy — the lightest is still
/// above 14:1 with white on-hero ink — so the gradient adds depth
/// without changing the hero's colour or its D-159 contrast pair.
/// The value is derived from the scheme's own tokens, so no palette
/// value changes and both themes share the one ramp (the hero fill
/// and the on-hero ink are the same in both).
LinearGradient heroGradient(LocketColorScheme scheme) {
  final end = Color.lerp(scheme.heroFill, scheme.onHero, 0.08)!;
  return LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [scheme.heroFill, end],
  );
}

/// The shared deep-navy fill behind the hero and the card.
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
    // D-159: deep navy hero fill (`#0D1B2E` in both themes), never
    // the bright accent flood. R-146: the fill is the subtle
    // [heroGradient] ramp, not a flat colour.
    final decoration = BoxDecoration(
      gradient: heroGradient(colors),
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

/// A large deep-navy hero surface (Dashboard balance, lock screen).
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

/// A full-screen flood surface (lock screen, PIN setup).
///
/// The whole screen is the hero fill, with the content in a [SafeArea]
/// and a scroll view sized to at least the viewport height (R-095: the
/// panel fills the screen to the bottom, so a tall phone never shows
/// an empty flood band under the keypad or form; when the content is
/// taller than the viewport the intrinsic height wins instead and the
/// screen scrolls, so the 600 px fit the R-064 lockout test needs is
/// kept). The child is usually a stretched [Column] whose last child
/// is an [Expanded] surface panel. The flood itself is the same
/// [LocketColorScheme.heroFill] the hero paints, so the lock and PIN
/// screens are pixel-identical to their hand-rolled flood.
class LocketFloodScreen extends StatelessWidget {
  const LocketFloodScreen({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          color: LocketTheme.colorsOf(context).heroFill,
        ),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: constraints.maxHeight),
                  child: IntrinsicHeight(child: child),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A card-sized deep-navy surface (bank card face).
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
