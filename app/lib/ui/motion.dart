import 'package:material_ui/material_ui.dart';

/// iOS-character motion system (step 10.2b, R-070).
///
/// One place owns every duration and curve so the whole app moves
/// with the same springy, settled feel: quick to start, soft to
/// land, never bouncy enough to look playful. Only transform and
/// opacity animate (no layout work per frame), and every helper
/// collapses to an instant change when the owner or the system
/// asked for reduced motion (MediaQuery.disableAnimations, which
/// main.dart already merges with the Settings toggle and
/// accessible navigation).
abstract final class LocketMotion {
  /// The signature spring: fast attack, long soft settle. This is
  /// the curve family iOS uses for pushes and sheets.
  static const spring = Cubic(0.32, 0.72, 0, 1);

  /// Slight overshoot for small pops (dots, icons, dialogs).
  static const pop = Cubic(0.34, 1.4, 0.64, 1);

  /// Press feedback: down fast, release with the spring.
  static const press = Cubic(0.25, 0.9, 0.35, 1);

  static const fast = Duration(milliseconds: 180);
  static const medium = Duration(milliseconds: 320);
  static const slow = Duration(milliseconds: 460);
}

/// [duration], or zero when animations are disabled. Every
/// implicit animation in the app goes through this so reduce
/// motion is honored by construction, not per call site memory.
Duration motionDuration(BuildContext context, Duration duration) =>
    MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;

/// iOS-style press feedback: the surface dips to [scale] under the
/// finger and springs back on release. A Listener (not a gesture
/// detector) so taps, ripples, focus and semantics underneath are
/// untouched; it only paints a transform.
class LocketPressScale extends StatefulWidget {
  const LocketPressScale({
    super.key,
    required this.child,
    this.enabled = true,
    this.scale = 0.97,
  });

  final Widget child;
  final bool enabled;
  final double scale;

  @override
  State<LocketPressScale> createState() => _LocketPressScaleState();
}

class _LocketPressScaleState extends State<LocketPressScale> {
  bool _pressed = false;

  void _set(bool value) {
    if (_pressed != value && mounted) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.enabled || MediaQuery.disableAnimationsOf(context)) {
      return widget.child;
    }
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _pressed ? widget.scale : 1,
        duration: _pressed
            ? const Duration(milliseconds: 110)
            : const Duration(milliseconds: 280),
        curve: _pressed ? LocketMotion.press : LocketMotion.spring,
        child: widget.child,
      ),
    );
  }
}

/// Subtle entrance for list rows and home sections: fade in while
/// rising a few points and settling from 98.5% scale, staggered by
/// [index] (capped, so long lists never crawl). Runs once when the
/// row first appears; rebuilds with the same key do not replay it.
class LocketEntrance extends StatefulWidget {
  const LocketEntrance({super.key, required this.child, this.index = 0});

  final Widget child;
  final int index;

  @override
  State<LocketEntrance> createState() => _LocketEntranceState();
}

class _LocketEntranceState extends State<LocketEntrance> {
  bool _shown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _shown = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return widget.child;
    final stagger = (widget.index.clamp(0, 8)) * 45;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: _shown ? 1 : 0),
      duration: Duration(milliseconds: 420 + stagger),
      curve: LocketMotion.spring,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0, 1),
        child: Transform.translate(
          offset: Offset(0, 14 * (1 - t)),
          child: Transform.scale(scale: 0.985 + 0.015 * t, child: child),
        ),
      ),
      child: widget.child,
    );
  }
}

/// Dialog pop: scale from 92% with a soft overshoot while fading
/// in, like an iOS alert. Used as a route transition builder.
Widget locketDialogTransition(
  BuildContext context,
  Animation<double> animation,
  Animation<double> secondaryAnimation,
  Widget child,
) {
  if (MediaQuery.disableAnimationsOf(context)) return child;
  final curved = CurvedAnimation(
    parent: animation,
    curve: LocketMotion.pop,
    reverseCurve: Curves.easeInCubic,
  );
  return FadeTransition(
    opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
    child: ScaleTransition(
      scale: Tween<double>(begin: 0.92, end: 1).animate(curved),
      child: child,
    ),
  );
}
