/// Countdown ring of the Design System (R-075, D-052).
///
/// The ring around an Authenticator code: a circular progress track
/// with the remaining time in the centre. The ring uses the single
/// teal accent; the track is the neutral container tone. The caller
/// passes the progress (0.0-1.0) and the already-formatted centre
/// label, so the ring never formats numbers itself — the countdown
/// number follows the locale digits through the caller's central
/// formatter (R-055), while the code it guards stays Latin (R-059).
///
/// Round 3 (D-073): the ring sweeps continuously. The caller ticks
/// every 200 ms (U-S23), and the ring interpolates between ticks
/// over the same 200 ms, so the arc moves smoothly instead of
/// stepping. With reduced motion the ring jumps straight to each
/// tick's value. Note (R4-N2): the interpolation itself is scoped to
/// the ring, but the caller's 200 ms ticker rebuilds its whole page
/// on every tick — the ring is the only thing that visibly moves.
library;

import 'package:material_ui/material_ui.dart';

import '../motion.dart';
import '../theme.dart';
import '../typography.dart';

class LocketCountdownRing extends StatefulWidget {
  const LocketCountdownRing({
    super.key,
    required this.progress,
    required this.label,
    this.size = 48,
  });

  /// Fraction of the period left, 1.0 (full) to 0.0 (about to change).
  final double progress;

  /// Centre label, already formatted by the caller (locale digits).
  final String label;

  /// Outer diameter of the ring.
  final double size;

  @override
  State<LocketCountdownRing> createState() => _LocketCountdownRingState();
}

class _LocketCountdownRingState extends State<LocketCountdownRing> {
  /// The progress the last sweep started from. On first build it
  /// is the current progress, so the ring never sweeps in from
  /// zero when it appears.
  late double _previousProgress = widget.progress;

  @override
  void didUpdateWidget(covariant LocketCountdownRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.progress != oldWidget.progress) {
      _previousProgress = oldWidget.progress;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final progress = widget.progress.clamp(0.0, 1.0);
    final indicator = LocketMotion.reducedMotion(context)
        ? CircularProgressIndicator(
            value: progress,
            strokeWidth: 3,
            color: colors.primary,
            backgroundColor: colors.surfaceContainerHighest,
          )
        : TweenAnimationBuilder<double>(
            tween: Tween<double>(
              begin: _previousProgress.clamp(0.0, 1.0),
              end: progress,
            ),
            // The caller's 200 ms tick (U-S23): the sweep between
            // two ticks takes exactly one tick, so the arc never
            // pauses and never lags behind the label.
            duration: const Duration(milliseconds: 200),
            curve: Curves.linear,
            builder: (context, animatedProgress, _) {
              return CircularProgressIndicator(
                value: animatedProgress,
                strokeWidth: 3,
                color: colors.primary,
                backgroundColor: colors.surfaceContainerHighest,
              );
            },
          );
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: widget.size,
            height: widget.size,
            child: indicator,
          ),
          Text(
            widget.label,
            style: LocketTypography.labelMedium.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
