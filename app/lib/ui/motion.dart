import 'package:flutter/services.dart' show HapticFeedback;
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

/// Animated checklist tick (R-087, pattern learned from Open UI's
/// Twodos swipe-check reference; original implementation): the
/// box fills with the accent and the check stroke draws itself
/// with the pop curve. Transform/paint only, 48dp target,
/// instant under reduce-motion.
class LocketAnimatedCheck extends StatelessWidget {
  const LocketAnimatedCheck({
    super.key,
    required this.value,
    required this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      label: semanticLabel,
      checked: value,
      button: true,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onChanged == null ? null : () => onChanged!(!value),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: value ? 1 : 0),
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: LocketMotion.pop,
              builder: (context, t, _) => Transform.scale(
                scale: 1 + 0.12 * (t > 0 && t < 1 ? 1 - (2 * t - 1).abs() : 0),
                child: CustomPaint(
                  size: const Size(26, 26),
                  painter: _CheckPainter(t.clamp(0, 1)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  const _CheckPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(8),
    );
    // Unchecked: hairline outline. Checked: accent fill fades in.
    canvas.drawRRect(
      rect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..color = const Color(0xFF9AA3B8),
    );
    if (t > 0) {
      canvas.drawRRect(
        rect,
        Paint()..color = const Color(0xFF2B3FD6).withValues(alpha: t),
      );
      // Check stroke draws left-to-right with progress t.
      final path = Path()
        ..moveTo(size.width * 0.28, size.height * 0.54)
        ..lineTo(size.width * 0.44, size.height * 0.70)
        ..lineTo(size.width * 0.74, size.height * 0.34);
      final metric = path.computeMetrics().first;
      canvas.drawPath(
        metric.extractPath(0, metric.length * t),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = const Color(0xFFFFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.t != t;
}

/// Swipe-to-act row (R-087, pattern learned from Open UI's CRED
/// recurring-payments card swipe; original implementation): the
/// card slides with the finger revealing a labelled action, a
/// light haptic ticks when the action arms, and releasing past
/// the threshold runs the (reversible) action and springs the
/// card back instead of dismissing it. Buttons/menus remain the
/// primary path; this is a shortcut, never the only way.
class LocketSwipeAction extends StatefulWidget {
  const LocketSwipeAction({
    super.key,
    required this.dismissKey,
    required this.child,
    this.startAction,
    this.endAction,
  });

  final Key dismissKey;
  final Widget child;

  /// Action revealed by swiping from the start edge.
  final ({IconData icon, String label, Color color, VoidCallback run})?
  startAction;

  /// Action revealed by swiping from the end edge.
  final ({IconData icon, String label, Color color, VoidCallback run})?
  endAction;

  @override
  State<LocketSwipeAction> createState() => _LocketSwipeActionState();
}

class _LocketSwipeActionState extends State<LocketSwipeAction> {
  bool _armed = false;

  Widget _background(
    ({IconData icon, String label, Color color, VoidCallback run}) action, {
    required bool fromStart,
  }) => Container(
    margin: const EdgeInsets.symmetric(vertical: 2),
    padding: const EdgeInsets.symmetric(horizontal: 20),
    decoration: BoxDecoration(
      color: action.color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(20),
    ),
    alignment: fromStart
        ? AlignmentDirectional.centerStart
        : AlignmentDirectional.centerEnd,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(action.icon, color: action.color, size: 22),
        const SizedBox(width: 6),
        Text(
          action.label,
          style: TextStyle(color: action.color, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.startAction == null && widget.endAction == null) {
      return widget.child;
    }
    return Dismissible(
      key: widget.dismissKey,
      direction: widget.startAction != null && widget.endAction != null
          ? DismissDirection.horizontal
          : widget.startAction != null
          ? DismissDirection.startToEnd
          : DismissDirection.endToStart,
      dismissThresholds: const {
        DismissDirection.startToEnd: 0.32,
        DismissDirection.endToStart: 0.32,
      },
      movementDuration: motionDuration(
        context,
        const Duration(milliseconds: 320),
      ),
      resizeDuration: null,
      onUpdate: (details) {
        final armed = details.progress >= 0.32;
        if (armed && !_armed) HapticFeedback.selectionClick();
        _armed = armed;
      },
      confirmDismiss: (direction) async {
        final action = direction == DismissDirection.startToEnd
            ? widget.startAction
            : widget.endAction;
        action?.run();
        return false; // spring back; action already ran
      },
      background: widget.startAction == null
          ? const SizedBox.shrink()
          : _background(widget.startAction!, fromStart: true),
      secondaryBackground: widget.endAction == null
          ? const SizedBox.shrink()
          : _background(widget.endAction!, fromStart: false),
      child: widget.child,
    );
  }
}
