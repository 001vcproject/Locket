/// Buttons of the Design System (R-093, D-091).
///
/// Three variants, one visual language: primary is a filled cobalt
/// button (white text in both themes — 6.06:1 light, 4.69:1 dark,
/// no exception), secondary is an outlined button with neutral text,
/// text is a quiet neutral button. All three use the Design System
/// tokens, work in light/dark and RTL/LTR from the same code, and
/// keep the 48 px minimum touch target. Labels are passed in already
/// localized by the caller.
///
/// The text button is deliberately neutral (surface text, not
/// cobalt): the single accent is reserved for the primary action,
/// so a screen has one vivid focal point instead of accent text
/// everywhere.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';

/// The filled primary action: cobalt background, contrasting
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
/// Used for the alternative action next to a primary button. With
/// [rounded] the button is fully rounded (pill-shaped); with
/// [loading] it shows a spinner and cannot be pressed.
class LocketSecondaryButton extends StatelessWidget {
  const LocketSecondaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expanded = false,
    this.rounded = false,
    this.loading = false,
    this.foregroundColor,
    this.borderColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expanded;

  /// Fully-rounded (pill) shape. False keeps the standard 12 px
  /// corners.
  final bool rounded;

  /// While true the button shows a spinner instead of its icon and
  /// cannot be pressed.
  final bool loading;

  /// Overrides the default neutral text/border colours, for a
  /// button placed on a surface darker than the theme surface
  /// (R-086 F-23: the QR camera-error screen sits on dark paper
  /// in both themes, so its secondary button needs dark ink).
  final Color? foregroundColor;

  /// Border colour override, paired with [foregroundColor].
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(
        rounded ? LocketRadii.full : LocketRadii.medium,
      ),
    );
    final style = OutlinedButton.styleFrom(
      foregroundColor: foregroundColor ?? colors.onSurface,
      side: BorderSide(color: borderColor ?? colors.outlineVariant),
      shape: shape,
    );
    final contentIcon = loading
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : (icon == null ? null : Icon(icon, size: 20));
    final button = contentIcon == null
        ? OutlinedButton(
            onPressed: loading ? null : onPressed,
            style: style,
            child: Text(label),
          )
        : OutlinedButton.icon(
            onPressed: loading ? null : onPressed,
            style: style,
            icon: contentIcon,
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
