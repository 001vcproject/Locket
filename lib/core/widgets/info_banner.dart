import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';

/// Severity of a status banner. Severity is never communicated by
/// colour alone: each level has its own icon and text role (R-052,
/// section 6).
enum BannerSeverity { info, warning, error }

/// A status banner for permission notices, platform limits and scan
/// results: an icon, one message, and an optional action button.
/// Used app-wide so system notices look the same everywhere.
///
/// Phase 2 (R-072): this widget is a thin wrapper over the Design
/// System [LocketBanner], so banners use the system's semantic
/// colours (warning now has its own token instead of reusing a
/// container tone).
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.severity = BannerSeverity.info,
    this.actionLabel,
    this.onAction,
  });

  final String message;
  final BannerSeverity severity;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return LocketBanner(
      message: message,
      severity: switch (severity) {
        BannerSeverity.info => LocketSeverity.info,
        BannerSeverity.warning => LocketSeverity.warning,
        BannerSeverity.error => LocketSeverity.error,
      },
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}
