/// Motion of the Design System (R-077 Round 3, D-073; R-147 Ocean
/// Drift, D-165).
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

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Central motion tokens. Durations stay short so the app feels
/// responsive, not floaty; the longest (long) is still under half
/// a second, and the slow draw-in (slow) is reserved for lines
/// and rings that are drawn, not for screens.
class LocketMotion {
  /// The quickest motion: key presses, PIN dot pops, chevron
  /// nudges (R-147).
  static const Duration micro = Duration(milliseconds: 100);

  /// Quick feedback: key presses, dot fills, toggles.
  static const Duration short = Duration(milliseconds: 150);

  /// Standard motion: page transitions, entrances, ring sweeps.
  static const Duration medium = Duration(milliseconds: 250);

  /// Slowest motion in the app: the balance count-up.
  static const Duration long = Duration(milliseconds: 400);

  /// The slowest motion: chart draw-ins, hero settle (R-147).
  static const Duration slow = Duration(milliseconds: 600);

  /// The standard ease for motion that starts and ends at rest.
  static const Curve standard = Curves.easeInOutCubic;

  /// The ease for things entering the screen.
  static const Curve enter = Curves.easeOutCubic;

  /// The ease for things leaving the screen.
  static const Curve exit = Curves.easeInCubic;

  /// The signature Ocean Drift overshoot (R-147, D-165): a damped
  /// easeOutBack that peaks at ~1.12x and settles back to 1.0 at
  /// the end of the controller duration, so any use at 350 ms or
  /// less settles inside 350 ms by construction.
  static const Curve spring = LocketSpringCurve();

  /// The ease for drawn lines and rings (chart/ring sweeps, R-147).
  static const Curve drawIn = Curves.easeInOutCubic;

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

/// The Ocean Drift signature curve (R-147, D-165): an easeOutBack
/// damped to a ~1.12x overshoot. Elements arrive 12% past their
/// resting place and settle back — the one personality trait in
/// the motion system, small enough to stay premium. It is a plain
/// Curve, not a SpringSimulation, so it works with CurvedAnimation
/// and completes exactly at the controller duration: any use at
/// 350 ms or less settles inside 350 ms by construction. The
/// alternative (a SpringSimulation with stiffness ~300 / damping
/// ~22) was not used because its settle time depends on the
/// starting velocity and is harder to bound; the curve's peak was
/// measured at 1.121x at t=0.563 (Flutter's easeOutBack peaks at
/// 1.100x — too flat for the signature).
class LocketSpringCurve extends Curve {
  const LocketSpringCurve();

  @override
  double transformInternal(double t) {
    // easeOutBack with the overshoot constant damped from 1.70158
    // to 1.9: peak 1.121x (measured), back to exactly 1.0 at t=1.
    const c1 = 1.9;
    const c3 = c1 + 1.0;
    final u = t - 1.0;
    return 1.0 + c3 * u * u * u + c1 * u * u;
  }
}

/// The app's page transition (R-077 Round 3; R-147 Ocean Drift):
/// the incoming page fades in while rising 16 px and growing from
/// 0.98 to 1, over 300 ms with the enter curve. The outgoing page
/// (a pop) fades out while sinking 8 px, over 200 ms with the exit
/// curve, with no scale. The route's own durations are 300 ms both
/// ways (MaterialPageRoute default); the pop compresses its visible
/// motion into the first 200 ms through an Interval on the reverse
/// curve, so the pop feels snappier than the push. With reduced
/// motion the new page appears at once, with no slide. (The
/// different forward/reverse curves mean an interrupted pop — a
/// cancelled back swipe — jumps once when the direction flips;
/// that is the standard Flutter curve/reverseCurve behaviour and
/// the app's back is a button, not a swipe, so it is accepted.)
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
      reverseCurve: const Interval(1 / 3, 1.0, curve: LocketMotion.exit),
    );
    return AnimatedBuilder(
      animation: curved,
      builder: (context, child) {
        final value = curved.value;
        // The slide direction differs by travel: the push rises,
        // the pop sinks. The parent animation reports the
        // direction through its status.
        final isPopping =
            animation.status == AnimationStatus.reverse ||
            animation.status == AnimationStatus.dismissed;
        final rise = isPopping ? 8.0 : 16.0;
        final scale = isPopping ? 1.0 : 0.98 + 0.02 * value;
        return Opacity(
          opacity: value,
          child: Transform.translate(
            offset: Offset(0, rise * (1 - value)),
            child: Transform.scale(scale: scale, child: child),
          ),
        );
      },
      child: child,
    );
  }
}

/// A gentle entrance: the child fades in while rising [rise] px.
/// [delay] staggers siblings (list items, dashboard sections) so
/// a page settles in one calm wave instead of appearing all at
/// once; keep delays small and capped (see [locketWaveDelay] for
/// the shell wave). [curve] is the entrance ease — [LocketMotion]
/// .enter by default, [LocketMotion.spring] for the hero. With
/// reduced motion the child renders at full opacity immediately.
/// The entrance starts only after the first frame paints, from a
/// post-frame callback (R-143 / D-161): nothing about it runs
/// before the first frame, and the stagger delay is a Timer owned
/// by this state and cancelled in dispose, so it can never outlive
/// the widget.
class LocketEntrance extends StatefulWidget {
  const LocketEntrance({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.curve = LocketMotion.enter,
    this.rise = 12.0,
  });

  final Widget child;

  /// Stagger delay before the entrance starts.
  final Duration delay;

  /// The entrance ease.
  final Curve curve;

  /// How far below its resting place the child starts, in pixels.
  final double rise;

  @override
  State<LocketEntrance> createState() => _LocketEntranceState();
}

class _LocketEntranceState extends State<LocketEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;
  Timer? _startTimer;
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      duration: LocketMotion.medium,
      vsync: this,
    );
    _animation = CurvedAnimation(parent: _controller, curve: widget.curve);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The reduced-motion check reads MediaQuery, which initState
    // cannot depend on — it belongs here, before the first build.
    if (_scheduled) {
      return;
    }
    _scheduled = true;
    if (LocketMotion.reducedMotion(context)) {
      // No motion at all: the child is fully visible from the
      // first frame.
      _controller.value = 1;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      if (widget.delay == Duration.zero) {
        _controller.forward();
      } else {
        _startTimer = Timer(widget.delay, () {
          if (mounted) {
            _controller.forward();
          }
        });
      }
    });
  }

  @override
  void dispose() {
    _startTimer?.cancel();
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
            offset: Offset(0, widget.rise * (1 - _animation.value)),
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// A tab stack that cross-fades between destinations instead of
/// cutting (R-147, Ocean Drift, plan Section 5.2). All pages stay
/// mounted — like an IndexedStack — so switching tabs never loses
/// a page's state or reloads its data. The outgoing page fades out
/// while the incoming page fades in (200 ms, standard curve, no
/// slide); when the fade-out finishes the outgoing page is
/// offstaged (still mounted, no longer painted or hit-tested).
/// Only the active page takes taps. With reduced motion the switch
/// is instant.
class LocketTabStack extends StatefulWidget {
  const LocketTabStack({
    super.key,
    required this.index,
    required this.children,
  });

  /// The index of the visible page.
  final int index;

  /// One page per destination. All stay mounted.
  final List<Widget> children;

  @override
  State<LocketTabStack> createState() => _LocketTabStackState();
}

class _LocketTabStackState extends State<LocketTabStack> {
  late int _index;

  /// Pages fading out after a switch; each leaves the set (and is
  /// offstaged) when its fade-out completes. A set, not a single
  /// index, so a quick double switch keeps both fades correct.
  final Set<int> _fadingOut = <int>{};

  @override
  void initState() {
    super.initState();
    _index = widget.index;
  }

  @override
  void didUpdateWidget(covariant LocketTabStack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.index == _index) {
      return;
    }
    final previous = _index;
    _index = widget.index;
    // A page that was fading out is visible again on a quick
    // switch back.
    _fadingOut.remove(_index);
    if (LocketMotion.reducedMotion(context)) {
      // No fade: the old page leaves at once.
      _fadingOut.clear();
    } else {
      _fadingOut.add(previous);
    }
  }

  void _onFadeOutEnd(int index) {
    if (!mounted || index == _index || !_fadingOut.contains(index)) {
      return;
    }
    setState(() {
      _fadingOut.remove(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    // The plan pins the tab cross-fade at 200 ms (Section 5.2);
    // there is no 200 ms token, so the duration lives here with
    // its citation instead of inventing a token.
    const fadeDuration = Duration(milliseconds: 200);
    final duration = LocketMotion.reducedMotion(context)
        ? Duration.zero
        : fadeDuration;
    return Stack(
      children: [
        for (var i = 0; i < widget.children.length; i++)
          _buildPage(i, duration),
      ],
    );
  }

  Widget _buildPage(int i, Duration duration) {
    final isActive = i == _index;
    final isFadingOut = _fadingOut.contains(i);
    // One fixed wrapper shape (Offstage > IgnorePointer >
    // AnimatedOpacity) for every page at all times: only the
    // flags change. If the wrapper type itself changed between
    // Offstage and IgnorePointer, Flutter would dispose the
    // AnimatedOpacity and recreate it at its target, so the
    // fade-in would jump to 1.0 instead of animating.
    return Offstage(
      offstage: !isActive && !isFadingOut,
      child: IgnorePointer(
        ignoring: !isActive,
        child: AnimatedOpacity(
          opacity: isActive ? 1.0 : 0.0,
          duration: duration,
          curve: LocketMotion.standard,
          onEnd: isFadingOut ? () => _onFadeOutEnd(i) : null,
          child: widget.children[i],
        ),
      ),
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

/// A wave-stagger delay for one shell section (R-147, Ocean Drift):
/// 70 ms per step, so the hero (step 0) leads, then rates (1),
/// overview (2) and shortcuts (3) follow in one wave instead of
/// landing as a block. Capped at 350 ms so a long wave never takes
/// seconds to settle. The dashboard adopts these steps in Phase 2,
/// once R-145/R-146 land (its delays are hardcoded there today
/// and that file is owned by the parallel dashboard jobs).
Duration locketWaveDelay(int step) {
  return Duration(milliseconds: math.min(step * 70, 350));
}
