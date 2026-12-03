import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';

/// A consistent empty/error state used on every screen: an icon in a
/// tonal circle, one short title, one short explanation, and the next
/// actions as buttons. No screen builds its own ad-hoc empty state
/// (R-050, R-052). The [tone] picks the icon container colour; the
/// meaning is always carried by the title and message text too, never
/// by colour alone.
///
/// Phase 2 (R-072): this widget is a thin wrapper over the Design
/// System [LocketEmptyState], so every empty state in the app shares
/// the system's tokens.
enum EmptyStateTone { neutral, primary, error }

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.tone = EmptyStateTone.primary,
  });

  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final EmptyStateTone tone;

  @override
  Widget build(BuildContext context) {
    return LocketEmptyState(
      icon: icon,
      title: title,
      message: message,
      actionLabel: actionLabel,
      onAction: onAction,
      secondaryActionLabel: secondaryActionLabel,
      onSecondaryAction: onSecondaryAction,
      tone: switch (tone) {
        EmptyStateTone.neutral => LocketEmptyStateTone.neutral,
        EmptyStateTone.primary => LocketEmptyStateTone.primary,
        EmptyStateTone.error => LocketEmptyStateTone.error,
      },
    );
  }
}
