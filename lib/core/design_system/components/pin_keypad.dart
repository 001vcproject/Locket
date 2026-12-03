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

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_strings.dart';
import '../../utils/format.dart';
import '../spacing.dart';
import '../theme.dart';
import '../typography.dart';

class LocketPinKeypad extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final colors = LocketTheme.colorsOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(pinLength, (index) {
            final filled = index < filledCount;
            return Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: LocketSpacing.sm,
              ),
              child: Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: filled
                      ? colors.primary
                      : colors.surfaceContainerHighest,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: filled ? colors.primary : colors.outline,
                    width: 1.5,
                  ),
                ),
              ),
            );
          }),
        ),
        if (errorText != null) ...[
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
                  errorText!,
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
            if (showFingerprint)
              _keyButton(
                context,
                child: Icon(
                  Icons.fingerprint,
                  size: 32,
                  color: colors.onSurfaceVariant,
                ),
                onPressed: enabled ? onFingerprint : null,
                label: AppStrings.t('fingerprint', locale),
              )
            else
              const SizedBox(width: 72, height: 72),
            const SizedBox(width: LocketSpacing.sm),
            _keyButton(
              context,
              child: Text(
                toLocalizedDigits('0', locale),
                style: LocketTypography.headlineMedium.copyWith(
                  color: colors.onSurface,
                ),
              ),
              onPressed: enabled ? () => onDigit('0') : null,
              label: toLocalizedDigits('0', locale),
            ),
            const SizedBox(width: LocketSpacing.sm),
            _keyButton(
              context,
              child: Icon(
                Icons.backspace_outlined,
                size: 28,
                color: colors.onSurface,
              ),
              onPressed: enabled ? onBackspace : null,
              label: AppStrings.t('backspace', locale),
            ),
          ],
        ),
      ],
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
              toLocalizedDigits(digits[i], locale),
              style: LocketTypography.headlineMedium.copyWith(
                color: LocketTheme.colorsOf(context).onSurface,
              ),
            ),
            onPressed: enabled ? () => onDigit(digits[i]) : null,
            label: toLocalizedDigits(digits[i], locale),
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
    return SizedBox(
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
            backgroundColor: colors.surfaceContainerLow,
          ),
          child: Semantics(label: label, button: true, child: child),
        ),
      ),
    );
  }
}
