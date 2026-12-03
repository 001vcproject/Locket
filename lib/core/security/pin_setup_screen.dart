import 'package:material_ui/material_ui.dart';

import '../design_system/design_system.dart';
import '../l10n/app_strings.dart';
import '../utils/format.dart';
import 'biometric_service.dart';
import 'pin_lock.dart';

/// Screen to set a new PIN or change an existing one. When a PIN already
/// exists the current PIN must be verified first.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({
    super.key,
    required this.locale,
    this.biometricService,
  });

  final String locale;

  /// Injectable for tests; defaults to the real Android-only service.
  final BiometricService? biometricService;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  final TextEditingController _currentController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  final PinLock _pinLock = PinLock();
  late final BiometricService _biometric =
      widget.biometricService ?? BiometricService();
  bool _hasPin = false;
  bool _loadingHasPin = true;
  bool _loadError = false;
  bool _fingerprintCapable = false;
  bool _biometricEnabled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    bool hasPin;
    try {
      hasPin = await _pinLock.hasPin();
    } on PinStorageException {
      // Fail closed: when storage cannot answer, the screen must not
      // pretend no PIN exists (that would let a new PIN overwrite the
      // old one without knowing it). Show the error instead.
      if (mounted) {
        setState(() {
          _loadError = true;
          _loadingHasPin = false;
        });
      }
      return;
    }
    // The fingerprint switch is offered only where the device really
    // supports it (Android with enrolled fingerprints) and only when a
    // PIN exists: fingerprint unlock is an alternative to the PIN, so
    // without a PIN there is nothing to switch on.
    final capability = await _biometric.capability();
    final biometricEnabled = await _pinLock.isBiometricEnabled();
    if (mounted) {
      setState(() {
        _hasPin = hasPin;
        _fingerprintCapable = capability == BiometricCapability.available;
        _biometricEnabled = biometricEnabled;
        _loadError = false;
        _loadingHasPin = false;
      });
    }
  }

  Future<void> _toggleBiometric(bool value) async {
    await _pinLock.setBiometricEnabled(value);
    if (mounted) {
      setState(() {
        _biometricEnabled = value;
      });
    }
  }

  @override
  void dispose() {
    _currentController.dispose();
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final locale = widget.locale;
    final pin = toLatinDigits(_pinController.text.trim());
    final confirm = toLatinDigits(_confirmController.text.trim());
    if (!RegExp(r'^\d{4,6}$').hasMatch(pin)) {
      setState(() {
        _error = AppStrings.t('pinMustBeDigits', locale);
      });
      return;
    }
    if (pin != confirm) {
      setState(() {
        _error = AppStrings.t('pinsDoNotMatch', locale);
      });
      return;
    }
    if (_hasPin) {
      final remaining = await _pinLock.lockoutRemaining();
      if (remaining > Duration.zero) {
        if (mounted) {
          setState(() {
            _error = AppStrings.t('pinLockedOut', locale).replaceFirst(
              '{seconds}',
              toLocalizedDigits('${remaining.inSeconds + 1}', locale),
            );
          });
        }
        return;
      }
      final ok = await _pinLock.verifyPin(
        toLatinDigits(_currentController.text.trim()),
      );
      if (!ok) {
        if (mounted) {
          setState(() {
            _error = AppStrings.t('wrongPin', locale);
          });
        }
        return;
      }
    }
    try {
      await _pinLock.setPin(pin);
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = AppStrings.t('pinMustBeDigits', locale);
        });
      }
      return;
    }
    if (mounted) {
      showLocketSnackBar(context, AppStrings.t('pinSet', locale));
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = LocketTheme.colorsOf(context);
    return Scaffold(
      appBar: AppBar(title: Text(AppStrings.t('setPin', locale))),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(LocketSpacing.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LocketLayout.maxFormWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHigh,
                      shape: BoxShape.circle,
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      Icons.password,
                      size: 30,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: LocketSpacing.lg),
                Text(
                  AppStrings.t('pinHint', locale),
                  style: LocketTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (_error != null) ...[
                  const SizedBox(height: LocketSpacing.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: scheme.error.color,
                      ),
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
                  ),
                ],
                const SizedBox(height: LocketSpacing.xxl),
                if (_loadingHasPin)
                  // U-N3: skeleton bars in place of a bare spinner.
                  const Column(
                    children: [
                      LocketSkeleton(width: 200, height: 20),
                      SizedBox(height: LocketSpacing.lg),
                      LocketSkeleton(width: 280, height: 56),
                      SizedBox(height: LocketSpacing.md),
                      LocketSkeleton(width: 280, height: 56),
                    ],
                  )
                else if (_loadError) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: scheme.error.color,
                      ),
                      const SizedBox(width: LocketSpacing.xs),
                      Flexible(
                        child: Text(
                          AppStrings.t('pinCheckFailed', locale),
                          style: LocketTypography.bodyMedium.copyWith(
                            color: scheme.error.color,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: LocketSpacing.xxl),
                  LocketPrimaryButton(
                    label: AppStrings.t('tryAgain', locale),
                    onPressed: () {
                      setState(() {
                        _loadingHasPin = true;
                        _loadError = false;
                      });
                      _load();
                    },
                  ),
                ] else ...[
                  if (_hasPin) ...[
                    LocketTextField(
                      controller: _currentController,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      maxLength: 6,
                      buildCounter: (
                        context, {
                        required currentLength,
                        required isFocused,
                        required maxLength,
                      }) => null,
                      label: AppStrings.t('currentPin', locale),
                      prefixIcon: const Icon(Icons.lock_outline, size: 20),
                    ),
                    const SizedBox(height: LocketSpacing.md),
                  ],
                  LocketTextField(
                    controller: _pinController,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    maxLength: 6,
                    buildCounter: (
                      context, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) => null,
                    label: AppStrings.t('enterPin', locale),
                    prefixIcon: const Icon(Icons.password, size: 20),
                  ),
                  const SizedBox(height: LocketSpacing.md),
                  LocketTextField(
                    controller: _confirmController,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    maxLength: 6,
                    buildCounter: (
                      context, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) => null,
                    label: AppStrings.t('confirmPin', locale),
                    prefixIcon: const Icon(Icons.repeat, size: 20),
                  ),
                  // Fingerprint unlock (R-024, D-029): offered only on
                  // Android devices with enrolled fingerprints and an
                  // existing PIN. On Windows the switch never appears;
                  // the lock stays PIN only there, honestly.
                  if (_hasPin && _fingerprintCapable) ...[
                    const SizedBox(height: LocketSpacing.lg),
                    SwitchListTile(
                      value: _biometricEnabled,
                      onChanged: _toggleBiometric,
                      title: Text(
                        AppStrings.t('fingerprintUnlockSetting', locale),
                        style: LocketTypography.bodyLarge,
                      ),
                      secondary: const Icon(Icons.fingerprint),
                    ),
                  ],
                  const SizedBox(height: LocketSpacing.xxl),
                  LocketPrimaryButton(
                    label: AppStrings.t('save', locale),
                    expanded: true,
                    onPressed: _save,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
