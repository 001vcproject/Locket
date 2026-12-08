/// Buttons of the Design System (R-093, D-091, R-139, D-154, D-156,
/// D-159).
///
/// Three variants, one visual language: primary is a filled button
/// in the literal `--primary` token (blue with white text in light
/// mode, blue with deep-navy text in dark mode — both clear 4.5:1,
/// no exception), secondary is an outlined button with neutral text
/// and the strong `--border-strong` edge, text is a quiet neutral
/// button. All three use the Design System tokens, work in
/// light/dark and RTL/LTR from the same code, and keep the 48 px
/// minimum touch target. Labels are passed in already localized by
/// the caller.
///
/// The text button is deliberately neutral (surface text, not
/// accent): the single accent is reserved for icons and active /
/// selected states, so a screen has one vivid focal point — the
/// primary action — instead of accent text everywhere.
library;

import 'package:material_ui/material_ui.dart';

import '../spacing.dart';
import '../theme.dart';

/// The filled primary action: the literal `--primary` fill with its
/// on-colour label (D-156). Used once per screen for the main action.
/// With [rounded] the button is fully rounded (pill-shaped); false
/// keeps the standard 12 px corners.
///
/// [backgroundColor]/[foregroundColor] override the theme tokens, for
/// a primary action on a surface darker than the theme surface
/// (UI/UX audit 2026-12-07 M-4, D-157: the QR camera-error screen is
/// always black, so its "Try again" uses the dark scheme's pale-blue
/// surface text (`dark.onSurface`, `#EAF2FC`) with navy text
/// (`dark.surface`, `#0D1B2E`, 15.33:1). The override dates from when
/// the light-theme primary was the near-black fill that vanished into
/// the camera surface; it is kept per R-D12, the scanner stays dark).
/// The same override precedent as [LocketSecondaryButton] (R-086
/// F-23).
class LocketPrimaryButton extends StatelessWidget {
  const LocketPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.expanded = false,
    this.rounded = false,
    this.backgroundColor,
    this.foregroundColor,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool expanded;

  /// Fully-rounded (pill) shape. False keeps the standard 12 px
  /// corners.
  final bool rounded;

  /// Fill override, paired with [foregroundColor], for a primary on a
  /// surface the theme primary would disappear against.
  final Color? backgroundColor;

  /// Label colour override, paired with [backgroundColor].
  final Color? foregroundColor;

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(
        rounded ? LocketRadii.full : LocketRadii.medium,
      ),
    );
    final fill = backgroundColor ?? colors.primary;
    final ink = foregroundColor ?? colors.onPrimary;
    final button = icon == null
        ? FilledButton(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: fill,
              foregroundColor: ink,
              shape: shape,
            ),
            child: Text(label),
          )
        : FilledButton.icon(
            onPressed: onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: fill,
              foregroundColor: ink,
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
      // D-156: the secondary button carries the strong control
      // border (`--border-strong`, 3:1), not the near-invisible
      // card border — the theme's outlined buttons do the same.
      side: BorderSide(color: borderColor ?? colors.outline),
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
