import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/app_strings.dart';
import '../utils/format.dart';
import 'biometric_service.dart';
import 'forgot_pin_sheet.dart';
import 'pin_lock.dart';
import 'pin_recovery.dart';

/// The keypad scales with the window so it fits short phone screens and
/// desktop windows, and hardware keyboard digits, backspace and Enter
/// work on Windows (R-052 section I).
class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.locale,
    required this.onUnlocked,
    this.biometricService,
    this.recoveryService,
  });

  final String locale;
  final VoidCallback onUnlocked;

  /// Injectable for tests; defaults to the real Android-only service.
  final BiometricService? biometricService;

  /// The forgot-PIN proof (R-082, D-081). Null when the build has no
  /// sync configured: with no account to prove ownership with, no
  /// recovery link is shown at all.
  final PinRecoveryService? recoveryService;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final PinLock _pinLock = PinLock();
  late final BiometricService _biometric =
      widget.biometricService ?? BiometricService();
  final FocusNode _keyboardFocus = FocusNode();
  String _pin = '';
  String? _error;
  bool _verifying = false;
  bool _fingerprintAvailable = false;
  bool _promptingBiometric = false;
  bool _autoPrompted = false;

  @override
  void initState() {
    super.initState();
    _prepareBiometric();
  }

  /// Offers fingerprint unlock only when the device supports it AND the
  /// user enabled the setting. Auto-prompts once per lock screen
  /// appearance; the manual button handles later retries.
  Future<void> _prepareBiometric() async {
    try {
      final enabled = await _pinLock.isBiometricEnabled();
      final capability = await _biometric.capability();
      if (!mounted) {
        return;
      }
      setState(() {
        _fingerprintAvailable =
            enabled && capability == BiometricCapability.available;
      });
      if (_fingerprintAvailable && !_autoPrompted) {
        _autoPrompted = true;
        _promptBiometric();
      }
    } catch (_) {
      // Any failure keeps the safe default: PIN only.
      if (mounted) {
        setState(() {
          _fingerprintAvailable = false;
        });
      }
    }
  }

  Future<void> _promptBiometric() async {
    if (_promptingBiometric) {
      return;
    }
    setState(() {
      _promptingBiometric = true;
      _error = null;
    });
    // authenticate() reports failures as attempts, but never let an
    // unexpected throw escape: this is called fire-and-forget from
    // _prepareBiometric, so an uncaught error here would surface as
    // an unhandled async error on the lock screen.
    BiometricAttempt attempt;
    try {
      attempt = await _biometric.authenticate(
        title: AppStrings.t('appTitle', widget.locale),
        subtitle: AppStrings.t('fingerprintDialogSubtitle', widget.locale),
        negativeLabel: AppStrings.t('fingerprintUsePin', widget.locale),
      );
    } catch (_) {
      attempt = const BiometricAttempt(success: false, userCanceled: false);
    }
    if (!mounted) {
      return;
    }
    if (attempt.success) {
      // Stop the spinner before handing over: the shell swaps this
      // screen out, but a lingering mounted screen must not keep an
      // endless animation (and tests pump until things settle).
      if (mounted) {
        setState(() {
          _promptingBiometric = false;
        });
      }
      widget.onUnlocked();
      return;
    }
    setState(() {
      _promptingBiometric = false;
      // A user cancellation is an expected path and shows no error; a
      // failed match does.
      _error = attempt.userCanceled
          ? null
          : AppStrings.t('fingerprintFailed', widget.locale);
    });
  }

  @override
  void dispose() {
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _addDigit(String digit) {
    if (_verifying || _pin.length >= 6) {
      return;
    }
    setState(() {
      _pin += digit;
      _error = null;
    });
    if (_pin.length == 6) {
      _unlock();
    }
  }

  void _backspace() {
    if (_pin.isEmpty || _verifying) {
      return;
    }
    setState(() {
      _pin = _pin.substring(0, _pin.length - 1);
      _error = null;
    });
  }

  /// The lockout message for [locale], with the remaining seconds
  /// filled in. Shows the wrong-PIN message when not locked out.
  Future<String> _failedAttemptMessage() async {
    final remaining = await _pinLock.lockoutRemaining();
    if (remaining <= Duration.zero) {
      return AppStrings.t('wrongPin', widget.locale);
    }
    return AppStrings.t('pinLockedOut', widget.locale).replaceFirst(
      '{seconds}',
      toLocalizedDigits('${remaining.inSeconds + 1}', widget.locale),
    );
  }

  /// Opens the forgot-PIN sheet (R-082, D-081). The sheet proves
  /// ownership before any PIN is replaced, and a failure there never
  /// unlocks: this callback only runs after a new PIN was saved.
  Future<void> _openForgotPin() async {
    final recovery = widget.recoveryService;
    if (recovery == null) {
      return;
    }
    await showForgotPinSheet(
      context: context,
      locale: widget.locale,
      recovery: recovery,
      pinLock: _pinLock,
      onResetComplete: widget.onUnlocked,
    );
  }

  Future<void> _unlock() async {
    if (_pin.length < 4 || _verifying) {
      return;
    }
    setState(() {
      _verifying = true;
    });
    // A lockout refuses the attempt outright instead of burning
    // another verification against the counter.
    final remaining = await _pinLock.lockoutRemaining();
    if (remaining > Duration.zero) {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = AppStrings.t('pinLockedOut', widget.locale).replaceFirst(
          '{seconds}',
          toLocalizedDigits('${remaining.inSeconds + 1}', widget.locale),
        );
        _pin = '';
        _verifying = false;
      });
      return;
    }
    final ok = await _pinLock.verifyPin(_pin);
    if (!mounted) {
      return;
    }
    if (ok) {
      widget.onUnlocked();
    } else {
      final message = await _failedAttemptMessage();
      if (!mounted) {
        return;
      }
      setState(() {
        _error = message;
        _pin = '';
        _verifying = false;
      });
    }
  }

  /// Hardware keys that enter a digit: the top-row digit keys and the
  /// numpad keys, so PIN entry works on a Windows keyboard too.
  /// Not a const map: LogicalKeyboardKey overrides ==.
  static final Map<LogicalKeyboardKey, String> _digitKeys = {
    LogicalKeyboardKey.digit0: '0',
    LogicalKeyboardKey.digit1: '1',
    LogicalKeyboardKey.digit2: '2',
    LogicalKeyboardKey.digit3: '3',
    LogicalKeyboardKey.digit4: '4',
    LogicalKeyboardKey.digit5: '5',
    LogicalKeyboardKey.digit6: '6',
    LogicalKeyboardKey.digit7: '7',
    LogicalKeyboardKey.digit8: '8',
    LogicalKeyboardKey.digit9: '9',
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final digit = _digitKeys[key];
    if (digit != null) {
      _addDigit(digit);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      _unlock();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    // BOLD (R-093): the lock screen is the colour-flooded moment —
    // the full screen is the cobalt -> pink gradient (MAE yellow /
    // ING orange precedent), with the logo, app name and prompt in
    // white on the cobalt end of the gradient. The keypad itself
    // sits on a surface panel: LocketPinKeypad is token-driven and
    // cannot be re-tinted from here (the Design System owns it), so
    // ink digits on the cobalt gradient would fail contrast and the
    // cobalt dots would vanish into it. On the panel every token
    // keeps its verified contrast, and the wrong-PIN shake, error
    // text, fingerprint key and forgot-PIN path are unchanged.
    const white = Color(0xFFFFFFFF);
    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        body: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [scheme.gradientStart, scheme.gradientEnd],
            ),
          ),
          child: SafeArea(
            // R-095: the panel fills the screen to the bottom. The
            // scroll view sizes to at least the viewport height and
            // the panel takes the remaining space, so a tall phone
            // never shows an empty gradient band under the keypad.
            // When the content is taller than the viewport the
            // intrinsic height wins instead and the screen scrolls,
            // so the 600 px fit the R-064 lockout test needs is kept.
            child: LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            // Compact on purpose: the whole screen — header,
                            // keypad and Unlock button — must fit a 600 px
                            // tall window even with the wrong-PIN error row
                            // showing (R-064 lockout test), so the header
                            // keeps small paddings and a 56 px logo.
                            padding: const EdgeInsets.fromLTRB(
                              LocketSpacing.xxl,
                              LocketSpacing.lg,
                              LocketSpacing.xxl,
                              LocketSpacing.lg,
                            ),
                            child: Column(
                              children: [
                                // U-N8: the owner's L logo instead of a generic
                                // lock icon — the lock screen is the first thing
                                // the owner sees every time he opens the app.
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(
                                    LocketRadii.medium,
                                  ),
                                  child: SvgPicture.asset(
                                    'assets/brand/locket-logo.svg',
                                    width: 56,
                                    height: 56,
                                  ),
                                ),
                                const SizedBox(height: LocketSpacing.lg),
                                Text(
                                  AppStrings.t('appTitle', locale),
                                  style: LocketTypography.pageTitle.copyWith(
                                    color: white,
                                  ),
                                ),
                                const SizedBox(height: LocketSpacing.sm),
                                Text(
                                  AppStrings.t('enterPin', locale),
                                  style: LocketTypography.sectionTitle.copyWith(
                                    color: white,
                                  ),
                                ),
                                const SizedBox(height: LocketSpacing.xs),
                                Text(
                                  AppStrings.t('pinHint', locale),
                                  style: LocketTypography.bodyMedium.copyWith(
                                    color: white,
                                  ),
                                  textAlign: TextAlign.center,
                                ),
                              ],
                            ),
                          ),
                          // A Material panel, not a decorated Container: any
                          // ListTile inside (and the keypad's ink effects)
                          // paint on the nearest Material ancestor, and a
                          // DecoratedBox between them hides those effects.
                          // Expanded (R-095): the panel stretches to the
                          // bottom of the viewport instead of ending above
                          // an empty gradient band.
                          Expanded(
                            child: Material(
                              color: scheme.surface,
                              shape: const RoundedRectangleBorder(
                                borderRadius: BorderRadius.vertical(
                                  top: Radius.circular(LocketRadii.extraLarge),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  LocketSpacing.xxl,
                                  LocketSpacing.xl,
                                  LocketSpacing.xxl,
                                  LocketSpacing.lg,
                                ),
                                child: Column(
                                  children: [
                                    // K1 (AUDIT_R077.md U-M4, D-056): the stored PIN
                                    // length is not recorded, and a PIN may be 4, 5
                                    // or 6 digits. The dots therefore show exactly
                                    // the digits entered so far (at least 4 slots,
                                    // so an empty keypad still shows the shape) and
                                    // never show empty slots that imply more digits
                                    // are required. Auto-submit still happens only
                                    // at 6 digits; the Unlock button enables at 4.
                                    LocketPinKeypad(
                                      filledCount: _pin.length,
                                      pinLength: _pin.isEmpty ? 4 : _pin.length,
                                      locale: locale,
                                      errorText: _error,
                                      showFingerprint: _fingerprintAvailable,
                                      onFingerprint: _promptBiometric,
                                      enabled:
                                          !_verifying && !_promptingBiometric,
                                      onDigit: _addDigit,
                                      onBackspace: _backspace,
                                    ),
                                    const SizedBox(height: LocketSpacing.lg),
                                    SizedBox(
                                      width: 72 * 3 + LocketSpacing.sm * 2,
                                      child: LocketPrimaryButton(
                                        label: AppStrings.t('unlock', locale),
                                        expanded: true,
                                        rounded: true,
                                        onPressed:
                                            _pin.length >= 4 && !_verifying
                                            ? _unlock
                                            : null,
                                      ),
                                    ),
                                    // R-082: the recovery path. Shown only when a
                                    // sync account exists to prove ownership with;
                                    // it never bypasses the lock on its own.
                                    if (widget.recoveryService != null) ...[
                                      const SizedBox(height: LocketSpacing.md),
                                      LocketTextButton(
                                        label: AppStrings.t(
                                          'forgotPin',
                                          locale,
                                        ),
                                        foregroundColor: scheme.primaryText,
                                        onPressed: _openForgotPin,
                                      ),
                                    ],
                                    if (_verifying) ...[
                                      const SizedBox(height: LocketSpacing.lg),
                                      const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
