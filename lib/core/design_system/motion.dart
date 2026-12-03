/// Motion of the Design System (R-077 Round 3, D-073).
///
/// One place owns every animation in the app: durations, curves,
/// page transitions, entrance motion, the balance count-up, and
/// press feedback. Nothing in the app invents its own duration or
/// curve — a new animation takes its timing from [LocketMotion].
/// Every animation respects reduced motion: when the platform
/// reports [MediaQuery.disableAnimations], motion collapses to the
/// final state immediately instead of animating.
///
/// The palette is untouched (D-052/D-053): motion is timing and
/// shape only, never colour. All motion is restrained on purpose —
/// short durations, small distances, no bounce — and every animated
/// widget rebuilds only its own subtree, never a whole screen.
/// (R4-N2: the one exception is the Authenticator ticker, which
/// calls setState on its whole page every 200 ms while the tab is
/// active — the ring interpolation is scoped, the tick is not.)
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Central motion tokens. Durations stay short so the app feels
/// responsive, not floaty; the longest (long) is still under half
/// a second.
class LocketMotion {
  /// Quick feedback: key presses, dot fills, toggles.
  static const Duration short = Duration(milliseconds: 150);

  /// Standard motion: page transitions, entrances, ring sweeps.
  static const Duration medium = Duration(milliseconds: 250);

  /// Slowest motion in the app: the balance count-up.
  static const Duration long = Duration(milliseconds: 400);

  /// The standard ease for motion that starts and ends at rest.
  static const Curve standard = Curves.easeInOutCubic;

  /// The ease for things entering the screen.
  static const Curve enter = Curves.easeOutCubic;

  /// The ease for things leaving the screen.
  static const Curve exit = Curves.easeInCubic;

  /// Whether the platform asks for motion to be turned off
  /// (reduced-motion accessibility setting).
  static bool reducedMotion(BuildContext context) {
    return MediaQuery.disableAnimationsOf(context);
  }

  /// A token duration, or zero when reduced motion is on, so the
  /// caller jumps to the final state instead of animating.
  static Duration durationFor(BuildContext context, Duration duration) {
    return reducedMotion(context) ? Duration.zero : duration;
  }
}

/// The app's page transition (R-077 Round 3): the incoming page
/// fades in while rising 12 px, over the route's own duration.
/// Pushed routes and destination switches share the same motion,
/// so navigation feels like one app instead of a different
/// animation per screen. With reduced motion the new page appears
/// at once, with no slide.
class LocketPageTransitionsBuilder extends PageTransitionsBuilder {
  const LocketPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (LocketMotion.reducedMotion(context)) {
      return child;
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: LocketMotion.enter,
      reverseCurve: LocketMotion.exit,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.03),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      ),
    );
  }
}

/// A gentle entrance: the child fades in while rising 8 px.
/// [delay] staggers siblings (list items, dashboard sections) so
/// a page settles in one calm wave instead of appearing all at
/// once; keep delays small (0-240 ms) and capped. With reduced
/// motion the child renders at full opacity immediately.
class LocketEntrance extends StatefulWidget {
  const LocketEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
  });

  final Widget child;

  /// Stagger delay before the entrance starts.
  final Duration delay;

  @override
  State<LocketEntrance> createState() => _LocketEntranceState();
}

class _LocketEntranceState extends State<LocketEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: LocketMotion.medium,
      vsync: this,
    );
    _animation = CurvedAnimation(
      parent: _controller,
      curve: LocketMotion.enter,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The reduced-motion check reads MediaQuery, which initState
    // cannot depend on — it belongs here, before the first build.
    if (_started) {
      return;
    }
    _started = true;
    if (LocketMotion.reducedMotion(context)) {
      // No motion at all: the child is fully visible from the
      // first frame.
      _controller.value = 1;
    } else if (widget.delay == Duration.zero) {
      _controller.forward();
    } else {
      Future.delayed(widget.delay, () {
        if (mounted) {
          _controller.forward();
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Opacity(
          opacity: _animation.value,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - _animation.value)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// A number that counts up to its value: the Dashboard hero
/// balance animates from zero on first load and from the previous
/// total whenever the balance changes, instead of jumping. The
/// caller formats the animated value, so the count-up goes through
/// the central formatter (locale digits, "Toman") exactly like a
/// static balance. With reduced motion the final value shows at
/// once. Only this widget rebuilds while counting — never the
/// page around it.
class LocketCountUp extends StatefulWidget {
  const LocketCountUp({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.duration = LocketMotion.long,
  });

  /// The target value to count to.
  final double value;

  /// Formats the animated value for display.
  final String Function(double value) format;

  final TextStyle? style;

  final Duration duration;

  @override
  State<LocketCountUp> createState() => _LocketCountUpState();
}

class _LocketCountUpState extends State<LocketCountUp> {
  /// Where the last count-up started: zero on first load, the
  /// previous total after that.
  double _from = 0;

  @override
  void didUpdateWidget(covariant LocketCountUp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != oldWidget.value) {
      _from = oldWidget.value;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (LocketMotion.reducedMotion(context)) {
      return Text(widget.format(widget.value), style: widget.style);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: _from, end: widget.value),
      duration: widget.duration,
      curve: LocketMotion.enter,
      builder: (context, animatedValue, _) {
        return Text(
          widget.format(animatedValue),
          style: widget.style,
          maxLines: 1,
        );
      },
    );
  }
}

/// Subtle press feedback: the child shrinks to 96% while pressed
/// and springs back on release. It only listens — it never
/// consumes the tap — so it wraps buttons, cards and keypad keys
/// without changing what the tap does. With reduced motion the
/// scale is skipped and the child's own ripple is the only
/// feedback.
class LocketPressScale extends StatefulWidget {
  const LocketPressScale({super.key, required this.child});

  final Widget child;

  @override
  State<LocketPressScale> createState() => _LocketPressScaleState();
}

class _LocketPressScaleState extends State<LocketPressScale> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    if (LocketMotion.reducedMotion(context)) {
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) {
        if (mounted) {
          setState(() {
            _pressed = true;
          });
        }
      },
      onPointerUp: (_) {
        if (mounted) {
          setState(() {
            _pressed = false;
          });
        }
      },
      onPointerCancel: (_) {
        if (mounted) {
          setState(() {
            _pressed = false;
          });
        }
      },
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: LocketMotion.short,
        curve: LocketMotion.standard,
        child: widget.child,
      ),
    );
  }
}

/// A stagger delay for one list item: 60 ms per position, capped
/// at 180 ms, so a long list does not take seconds to settle.
Duration locketStaggerDelay(int index) {
  return Duration(milliseconds: math.min(index * 60, 180));
}
