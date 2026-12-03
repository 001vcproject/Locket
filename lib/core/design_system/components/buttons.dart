/// Buttons of the Design System (R-075, D-052).
///
/// Three variants, one visual language: primary is a filled Deep Teal
/// button (white text in light, dark-paper text in dark — both clear
/// 4.5:1 with no exception), secondary is an outlined button with
/// neutral text, text is a quiet neutral button. All three use the
/// Design System tokens, work in light/dark and RTL/LTR from the same
/// code, and keep the 48 px minimum touch target. Labels are passed
/// in already localized by the caller.
///
/// The text button is deliberately neutral (surface text, not teal):
/// teal text clears 4.5:1 on the plain surface but not on the filled
/// containers a text button can sit on (cards, banners), while the
/// neutral text clears everywhere.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';

/// The filled primary action: Deep Teal background, contrasting
/// label. Used once per screen for the main action. With [rounded]
/// the button is fully rounded (pill-shaped); false keeps the
/// standard 12 px corners.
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

  /// Fully-rounded (pill) shape. False keeps the standard 12 px
  /// corners.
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

/// The secondary action: outlined, same label style, neutral text.
/// Used for the alternative action next to a primary button.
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
              foregroundColor: colors.onSurface,
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: onPressed,
            style: OutlinedButton.styleFrom(
              foregroundColor: colors.onSurface,
              side: BorderSide(color: colors.outlineVariant),
            ),
            icon: Icon(icon, size: 20),
            label: Text(label),
          );
    if (!expanded) return button;
    return SizedBox(width: double.infinity, child: button);
  }
}

/// The quiet action: no fill, no border, neutral text. Used for
/// secondary actions inside sheets, banners and empty states.
class LocketTextButton extends StatelessWidget {
  const LocketTextButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.foregroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Overrides the default neutral text colour, for example the
  /// banner content colour (U-S27).
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final style = TextButton.styleFrom(
      foregroundColor: foregroundColor ?? colors.onSurface,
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
/// dialog): filled with the semantic error colour (warm clay in
/// light, muted clay in dark), with contrasting text.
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
