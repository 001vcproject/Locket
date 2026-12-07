/// PIN keypad styling of the Design System (R-075, D-052).
///
/// The lock screen keypad as a reusable presentational widget: PIN
/// dots, the digit grid (1-9, 0, backspace), an optional fingerprint
/// action, and the wrong-PIN / lockout message. It owns no PIN logic:
/// the caller reports each digit and backspace through the callbacks
/// and tells the keypad how many dots are filled and what error to
/// show. Digits follow the app locale through [locale] and the central
/// formatter (R-055, R-064); the PIN itself is always stored as Latin
/// digits by the caller.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../utils/format.dart';
import '../motion.dart';
import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';

class LocketPinKeypad extends StatefulWidget {
  const LocketPinKeypad({
    super.key,
    required this.filledCount,
    required this.pinLength,
    required this.onDigit,
    required this.onBackspace,
    this.locale = 'en',
    this.errorText,
    this.showFingerprint = false,
    this.onFingerprint,
    this.enabled = true,
  });

  /// How many dots are filled (digits entered so far).
  final int filledCount;

  /// The PIN length the dots show (4-6).
  final int pinLength;

  /// Called with the Latin digit pressed ('0'-'9').
  final ValueChanged<String> onDigit;

  /// Called when the backspace key is pressed.
  final VoidCallback onBackspace;

  /// App locale ('en' or 'fa'); keypad digits follow it.
  final String locale;

  /// Wrong-PIN or lockout message shown under the dots, if any.
  final String? errorText;

  /// Whether to show the fingerprint key (Android only).
  final bool showFingerprint;

  /// Called when the fingerprint key is pressed.
  final VoidCallback? onFingerprint;

  final bool enabled;

  @override
  State<LocketPinKeypad> createState() => _LocketPinKeypadState();
}

class _LocketPinKeypadState extends State<LocketPinKeypad>
    with SingleTickerProviderStateMixin {
  /// One-shot shake played when a new wrong-PIN error arrives.
  late final AnimationController _shakeController;
  late final Animation<double> _shake;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      duration: LocketMotion.long,
      vsync: this,
    );
    _shake = CurvedAnimation(
      parent: _shakeController,
      curve: Curves.linear,
    );
  }

  @override
  void didUpdateWidget(covariant LocketPinKeypad oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new error — not the first paint, not the same message —
    // shakes the keypad once, so a wrong PIN is felt as well as
    // read. Reduced motion skips the shake; the error text still
    // shows.
    if (widget.errorText != null &&
        widget.errorText != oldWidget.errorText &&
        !(MediaQuery.maybeOf(context)?.disableAnimations ?? false)) {
      _shakeController.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    final keypad = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(widget.pinLength, (index) {
            final filled = index < widget.filledCount;
            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: LocketSpacing.sm,
              ),
              // The dot fills with a short cross-fade instead of
              // snapping between filled and empty.
              child: AnimatedContainer(
                duration: LocketMotion.short,
                curve: LocketMotion.standard,
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: filled
                      ? colors.primaryText
                      : colors.surfaceContainerHighest,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: filled ? colors.primaryText : colors.outline,
                    width: 1.5,
                  ),
                ),
              ),
            );
          }),
        ),
        if (widget.errorText != null) ...[
          const SizedBox(height: LocketSpacing.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.error_outline,
                size: 18,
                color: colors.error.color,
              ),
              const SizedBox(width: LocketSpacing.xs),
              Flexible(
                child: Text(
                  widget.errorText!,
                  style: LocketTypography.bodyMedium.copyWith(
                    color: colors.error.color,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: LocketSpacing.xxl),
        _keyRow(context, ['1', '2', '3']),
        const SizedBox(height: LocketSpacing.sm),
        _keyRow(context, ['4', '5', '6']),
        const SizedBox(height: LocketSpacing.sm),
        _keyRow(context, ['7', '8', '9']),
        const SizedBox(height: LocketSpacing.sm),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (widget.showFingerprint)
              _keyButton(
                context,
                child: Icon(
                  Icons.fingerprint,
                  size: 32,
                  color: colors.onSurfaceVariant,
                ),
                onPressed: widget.enabled ? widget.onFingerprint : null,
                label: AppStrings.t('fingerprint', widget.locale),
              )
            else
              const SizedBox(width: 72, height: 72),
            const SizedBox(width: LocketSpacing.sm),
            _keyButton(
              context,
              child: Text(
                toLocalizedDigits('0', widget.locale),
                style: LocketTypography.headlineMedium.copyWith(
                  color: colors.onSurface,
                ),
              ),
              onPressed: widget.enabled ? () => widget.onDigit('0') : null,
              label: toLocalizedDigits('0', widget.locale),
            ),
            const SizedBox(width: LocketSpacing.sm),
            _keyButton(
              context,
              child: Icon(
                Icons.backspace_outlined,
                size: 28,
                color: colors.onSurface,
              ),
              onPressed: widget.enabled ? widget.onBackspace : null,
              label: AppStrings.t('backspace', widget.locale),
            ),
          ],
        ),
      ],
    );
    return AnimatedBuilder(
      animation: _shake,
      builder: (context, child) {
        // Four quick swings that decay: the keypad says "no"
        // without moving far enough to distract.
        final offset = math.sin(_shake.value * 4 * math.pi) *
            8 *
            (1 - _shake.value);
        return Transform.translate(
          offset: Offset(offset, 0),
          child: child,
        );
      },
      child: keypad,
    );
  }

  Widget _keyRow(BuildContext context, List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var i = 0; i < digits.length; i++) ...[
          if (i > 0) const SizedBox(width: LocketSpacing.sm),
          _keyButton(
            context,
            child: Text(
              toLocalizedDigits(digits[i], widget.locale),
              style: LocketTypography.headlineMedium.copyWith(
                color: LocketTheme.colorsOf(context).onSurface,
              ),
            ),
            onPressed:
                widget.enabled ? () => widget.onDigit(digits[i]) : null,
            label: toLocalizedDigits(digits[i], widget.locale),
          ),
        ],
      ],
    );
  }

  Widget _keyButton(
    BuildContext context, {
    required Widget child,
    required VoidCallback? onPressed,
    required String label,
  }) {
    final colors = LocketTheme.colorsOf(context);
    // Round 3 (D-073): a key shrinks slightly while pressed, so
    // each tap has tactile feedback on top of the button fill.
    return LocketPressScale(
      child: SizedBox(
        width: 72,
        height: 72,
        // U-S26: a disabled key used to look exactly like an enabled
        // one (the digit colour was set on the child Text, not the
        // button), so taps during verification looked missed.
        child: Opacity(
          opacity: onPressed == null ? 0.38 : 1.0,
          child: TextButton(
            onPressed: onPressed,
            style: TextButton.styleFrom(
              shape: const CircleBorder(),
              // L-3 (UI/UX audit 2026-12-07, D-157): the SAME key fill
              // in both themes. `surfaceContainerLow` equalled the
              // page surface in light mode (#F6F6F4 on #F6F6F4), so
              // the light keys were bare digits with no visible
              // button, while dark mode showed filled circles. The
              // highest container tone differs from the surface in
              // BOTH themes (light #E9E9E6 on #F6F6F4, dark #2A2A28 on
              // #0C0C0B), so the keypad reads as buttons everywhere.
              backgroundColor: colors.surfaceContainerHighest,
            ),
            child: Semantics(label: label, button: true, child: child),
          ),
        ),
      ),
    );
  }
}
