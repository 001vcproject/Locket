/// Buttons of the Design System (R-072).
///
/// Three variants, one visual language: primary is a filled Electric
/// Cobalt button, secondary is an outlined button, text is a quiet
/// button. All three use the Design System tokens, work in light/dark
/// and RTL/LTR from the same code, and keep the 48 px minimum touch
/// target. Labels are passed in already localized by the caller.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';

/// The filled primary action: Electric Cobalt background, contrasting
/// label. Used once per screen for the main action. With [rounded]
/// the button is fully rounded (pill-shaped): the Dashboard primary
/// action from the owner's Light/Dark reference, for example
/// "+ Add account".
class LocketPrimaryButton extends StatelessWidget {
  const LocketPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expanded = false,
    this.rounded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expanded;

  /// Fully-rounded (pill) shape, the reference's primary-action
  /// button. False keeps the standard 12 px corners.
  final bool rounded;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(
        rounded ? LocketRadii.full : LocketRadii.medium,
      ),
    );
    final button = icon == null
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              shape: shape,
            ),
            child: Text(label),
          )
        : FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: colors.primary,
              foregroundColor: colors.onPrimary,
              shape: shape,
            ),
            icon: Icon(icon, size: 20),
            label: Text(label),
          );
    if (!expanded) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

/// The secondary action: outlined, same label style, primary-coloured
/// text. Used for the alternative action next to a primary button.
class LocketSecondaryButton extends StatelessWidget {
  const LocketSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final button = icon == null
        ? OutlinedButton(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.primary,
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.primary,
              side: BorderSide(color: colors.outlineVariant),
            ),
            icon: Icon(icon, size: 20),
            label: Text(label),
          );
    if (!expanded) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

/// The quiet action: no fill, no border, primary-coloured text. Used
/// for secondary actions inside sheets, banners and empty states.
class LocketTextButton extends StatelessWidget {
  const LocketTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final style = TextButton.styleFrom(
      foregroundColor: colors.primary,
    );
    if (icon == null) {
      return TextButton(
        onPressed: onPressed,
        style: style,
        child: Text(label),
      );
    }
    return TextButton.icon(
      onPressed: onPressed,
      style: style,
      icon: Icon(icon, size: 20),
      label: Text(label),
    );
  }
}

/// A destructive action button (for example "Delete" in a confirm
/// dialog): filled with the semantic error colour.
class LocketDangerButton extends StatelessWidget {
  const LocketDangerButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final style = FilledButton.styleFrom(
      backgroundColor: colors.error.color,
      foregroundColor: colors.onError,
    );
    if (icon == null) {
      return FilledButton(
        onPressed: onPressed,
        style: style,
        child: Text(label),
      );
    }
    return FilledButton.icon(
      onPressed: onPressed,
      style: style,
      icon: Icon(icon, size: 20),
      label: Text(label),
    );
  }
}
