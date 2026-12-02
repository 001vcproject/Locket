/// Countdown ring of the Design System (R-072).
///
/// The ring around an Authenticator code: a circular progress track
/// with the remaining time in the centre. The caller passes the
/// progress (0.0-1.0) and the already-formatted centre label, so the
/// ring never formats numbers itself — the countdown number follows
/// the locale digits through the caller's central formatter (R-055),
/// while the code it guards stays Latin (R-059).
library;

import 'package:material_ui/material_ui.dart';

import '../colors.dart';
import '../theme.dart';
import '../typography.dart';

class LocketCountdownRing extends StatelessWidget {
  const LocketCountdownRing({
    super.key,
    required this.progress,
    required this.label,
    this.size = 48,
    this.module = LocketModule.authenticator,
  });

  /// Fraction of the period left, 1.0 (full) to 0.0 (about to change).
  final double progress;

  /// Centre label, already formatted by the caller (locale digits).
  final String label;

  /// Outer diameter of the ring.
  final double size;

  /// Module whose accent colours the ring.
  final LocketModule module;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final moduleColors = colors.module(module);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox(
            width: size,
            height: size,
            child: CircularProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              strokeWidth: 3,
              color: moduleColors.accent,
              backgroundColor: colors.surfaceContainerHighest,
            ),
          ),
          Text(
            label,
            style: LocketTypography.labelMedium.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
