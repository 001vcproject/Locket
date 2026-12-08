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
