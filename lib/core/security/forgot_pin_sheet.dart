import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/app_strings.dart';
import '../utils/format.dart';
import 'pin_lock.dart';
import 'pin_recovery.dart';

/// Opens the forgot-PIN sheet from the lock screen (R-082, D-081).
/// The sheet is capped at the form width like every other bottom
/// sheet; [onResetComplete] runs after the new PIN is saved, and the
/// caller (the lock screen) dismisses the sheet and unlocks.
Future<void> showForgotPinSheet({
  required BuildContext context,
  required String locale,
  required PinRecoveryService recovery,
  required VoidCallback onResetComplete,
  PinLock? pinLock,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: LocketLayout.maxFormWidth),
    builder: (sheetContext) => ForgotPinSheet(
      locale: locale,
      recovery: recovery,
      pinLock: pinLock,
      onResetComplete: () {
        Navigator.of(sheetContext).pop();
        onResetComplete();
      },
    ),
  );
}

/// Two-step forgot-PIN sheet (R-082, D-081).
///
/// Step 1 proves ownership: the owner signs in with the Supabase
/// sync-account email and password. The email is prefilled and locked
/// when the device already has a session; otherwise the owner types
/// it. Step 2 chooses a new 4-6 digit PIN. Only the PIN hash is
/// replaced — every secret stays exactly where it is.
///
/// Any failure keeps the app locked: the sheet only reports the error
/// and never calls [onResetComplete].
class ForgotPinSheet extends StatefulWidget {
  const ForgotPinSheet({
    super.key,
    required this.locale,
    required this.recovery,
    required this.onResetComplete,
    this.pinLock,
  });

  final String locale;
  final PinRecoveryService recovery;
  final VoidCallback onResetComplete;

  /// Injectable for tests; defaults to the real PIN store.
  final PinLock? pinLock;

  @override
  State<ForgotPinSheet> createState() => _ForgotPinSheetState();
}

class _ForgotPinSheetState extends State<ForgotPinSheet> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  late final PinLock _pinLock = widget.pinLock ?? PinLock();

  /// Step 0: prove ownership. Step 1: choose a new PIN.
  int _step = 0;
  bool _emailLocked = false;
  bool _obscurePassword = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOwnerEmail();
  }

  Future<void> _loadOwnerEmail() async {
    final email = await widget.recovery.ownerEmail();
    if (email != null && email.isNotEmpty && mounted) {
      setState(() {
        _emailController.text = email;
        _emailLocked = true;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  String _label(String key) => AppStrings.t(key, widget.locale);

  void _showError(String message) {
    if (mounted) {
      setState(() {
        _error = message;
        _busy = false;
      });
    }
  }

  /// Step 1: fresh password sign-in as the owner.
  Future<void> _verify() async {
    if (_busy) {
      return;
    }
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() {
        _error = _label('requiredField');
      });
      return;
    }
    if (_passwordController.text.isEmpty) {
      setState(() {
        _error = _label('requiredField');
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    // verifyOwner can throw (the transport's session restore, the
    // sign-in call and the post-verification callback are all
    // awaited inside it). An uncaught throw would leave _busy set
    // forever with no error shown, on the lock screen — the one
    // place the owner is stuck if the sheet misbehaves (R-096
    // C-S03). A throw here is a transport failure, so it is
    // reported as a connection problem and the buttons re-enable.
    late final PinRecoveryOutcome outcome;
    try {
      outcome = await widget.recovery.verifyOwner(
        email,
        _passwordController.text,
      );
    } catch (_) {
      _showError(_label('syncErrorNetwork'));
      return;
    }
    if (!mounted) {
      return;
    }
    switch (outcome) {
      case PinRecoveryOutcome.success:
        // The password must not linger in memory longer than needed.
        _passwordController.clear();
        setState(() {
          _step = 1;
          _busy = false;
          _error = null;
        });
      case PinRecoveryOutcome.wrongCredentials:
        _showError(_label('syncSignInFailed'));
      case PinRecoveryOutcome.wrongAccount:
        _showError(_label('forgotPinWrongAccount'));
      case PinRecoveryOutcome.noSyncedData:
        _showError(_label('forgotPinNoSyncedData'));
      case PinRecoveryOutcome.offline:
        _showError(_label('syncErrorNetwork'));
    }
  }

  /// Step 2: replace only the PIN hash, then unlock.
  Future<void> _saveNewPin() async {
    if (_busy) {
      return;
    }
    final pin = toLatinDigits(_pinController.text.trim());
    final confirm = toLatinDigits(_confirmController.text.trim());
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      setState(() {
        _error = _label('pinMustBeDigits');
      });
      return;
    }
    if (pin != confirm) {
      setState(() {
        _error = _label('pinsDoNotMatch');
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _pinLock.setPin(pin);
    } catch (_) {
      // A storage failure must not unlock the app with an unsaved
      // PIN: report it and stay on the sheet, locked.
      _showError(_label('pinCheckFailed'));
      return;
    }
    if (mounted) {
      setState(() {
        _busy = false;
      });
      widget.onResetComplete();
    }
  }

  Widget _stepDot(LocketColorScheme scheme, {required bool filled}) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        // D-156: the step dot is a progress mark, so a reached step
        // is the accent, not the primary action fill.
        color: filled ? scheme.primaryText : scheme.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
    );
  }

  Widget _errorRow(LocketColorScheme scheme) {
    if (_error == null) {
      return const SizedBox.shrink();
    }
    return Row(
      children: [
        Icon(Icons.error_outline, size: 18, color: scheme.error.color),
        const SizedBox(width: LocketSpacing.xs),
        Flexible(
          child: Text(
            _error!,
            style: LocketTypography.bodyMedium.copyWith(
              color: scheme.error.color,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = LocketTheme.colorsOf(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            LocketSpacing.xxl,
            LocketSpacing.md,
            LocketSpacing.xxl,
            LocketSpacing.xxl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 32,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.primaryText,
                    borderRadius: BorderRadius.circular(LocketRadii.full),
                  ),
                ),
              ),
              const SizedBox(height: LocketSpacing.md),
              Row(
                children: [
                  // BOLD (R-093): the sheet's job as an accent tile, so
                  // the reset flow reads as part of the bold lock
                  // screens instead of a plain form.
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius:
                          BorderRadius.circular(LocketRadii.medium),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.lock_reset,
                      size: 24,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: LocketSpacing.md),
                  Expanded(
                    child: Text(
                      _label('forgotPinTitle'),
                      style: LocketTypography.sectionTitle.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: _label('cancel'),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              // Which of the two steps the owner is on: prove
              // ownership, then choose a new PIN. Dots only, no text.
              const SizedBox(height: LocketSpacing.md),
              Row(
                children: [
                  _stepDot(scheme, filled: _step == 0),
                  const SizedBox(width: LocketSpacing.xs),
                  _stepDot(scheme, filled: _step == 1),
                ],
              ),
              const SizedBox(height: LocketSpacing.md),
              if (_step == 0) ...[
                Text(
                  _label('forgotPinIntro'),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: LocketSpacing.lg),
                LocketTextField(
                  controller: _emailController,
                  label: _label('email'),
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  readOnly: _emailLocked,
                  prefixIcon: const Icon(Icons.email_outlined, size: 20),
                  enabled: !_busy,
                ),
                const SizedBox(height: LocketSpacing.md),
                LocketTextField(
                  controller: _passwordController,
                  label: _label('password'),
                  obscureText: _obscurePassword,
                  textDirection: TextDirection.ltr,
                  prefixIcon: const Icon(Icons.lock_outline, size: 20),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                    ),
                    tooltip: _label(
                      _obscurePassword ? 'showPassword' : 'hidePassword',
                    ),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                  enabled: !_busy,
                ),
              ] else ...[
                Text(
                  _label('forgotPinNewPin'),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: LocketSpacing.lg),
                LocketTextField(
                  controller: _pinController,
                  label: _label('enterPin'),
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  maxLength: 6,
                  buildCounter: (
                    context, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) =>
                      null,
                  prefixIcon: const Icon(Icons.password, size: 20),
                  enabled: !_busy,
                ),
                const SizedBox(height: LocketSpacing.md),
                LocketTextField(
                  controller: _confirmController,
                  label: _label('confirmPin'),
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  textDirection: TextDirection.ltr,
                  maxLength: 6,
                  buildCounter: (
                    context, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) =>
                      null,
                  prefixIcon: const Icon(Icons.repeat, size: 20),
                  enabled: !_busy,
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: LocketSpacing.lg),
                _errorRow(scheme),
              ],
              const SizedBox(height: LocketSpacing.xxl),
              LocketPrimaryButton(
                label: _label(_step == 0 ? 'syncSignIn' : 'setPin'),
                expanded: true,
                rounded: true,
                onPressed: _busy ? null : (_step == 0 ? _verify : _saveNewPin),
              ),
              const SizedBox(height: LocketSpacing.md),
              LocketSecondaryButton(
                label: _label('cancel'),
                expanded: true,
                onPressed: _busy ? null : () => Navigator.of(context).pop(),
              ),
              if (_busy) ...[
                const SizedBox(height: LocketSpacing.lg),
                const Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
