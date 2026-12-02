import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';
import '../utils/format.dart';
import 'biometric_service.dart';

/// Stores a SHA-256 hash of a 4-6 digit PIN in secure storage, plus the
/// fingerprint-unlock preference. Fingerprint unlock itself is only a
/// faster alternative to the PIN on Android (D-029); disabling it or
/// failing the sensor always falls back to the PIN keypad.
class PinLock {
  PinLock({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _pinKey = 'locket_pin_hash';
  static const String _biometricKey = 'locket_biometric_enabled';

  final FlutterSecureStorage _storage;

  String _hash(String pin) {
    return sha256.convert(utf8.encode(pin)).toString();
  }

  bool _isValidPin(String pin) {
    return RegExp(r'^\d{4,6}$').hasMatch(pin);
  }

  Future<bool> hasPin() async {
    try {
      final value = await _storage.read(key: _pinKey).timeout(
            const Duration(seconds: 5),
            onTimeout: () => null,
          );
      return value != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    if (!_isValidPin(pin)) {
      throw ArgumentError('PIN must be 4 to 6 digits.');
    }
    await _storage.write(key: _pinKey, value: _hash(pin));
  }

  Future<bool> verifyPin(String pin) async {
    try {
      final stored = await _storage.read(key: _pinKey);
      if (stored == null) {
        return false;
      }
      return stored == _hash(pin);
    } catch (_) {
      return false;
    }
  }

  Future<void> clearPin() async {
    try {
      await _storage.delete(key: _pinKey);
      // A removed PIN must not leave fingerprint unlock active: the
      // fingerprint path unlocks the app and would have no PIN behind
      // it any more.
      await _storage.delete(key: _biometricKey);
    } catch (_) {
      // Best effort only.
    }
  }

  /// Whether fingerprint unlock is enabled by the user. Defaults to
  /// false; the switch is only offered when the device reports a usable
  /// fingerprint authenticator (see BiometricService).
  Future<bool> isBiometricEnabled() async {
    try {
      final value = await _storage.read(key: _biometricKey).timeout(
            const Duration(seconds: 5),
            onTimeout: () => null,
          );
      return value == '1';
    } catch (_) {
      return false;
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    try {
      if (enabled) {
        await _storage.write(key: _biometricKey, value: '1');
      } else {
        await _storage.delete(key: _biometricKey);
      }
    } catch (_) {
      // Best effort: the preference failing to persist keeps the
      // safe default (disabled).
    }
  }
}

/// Fingerprint unlock (R-024, D-029): on Android, when the device has
/// enrolled fingerprints and the user enabled the setting, the system
/// BiometricPrompt unlocks the app; the prompt is shown once when the
/// lock screen appears and can be retried with a dedicated button. PIN
/// unlock stays the reliable fallback on every platform and is never
/// bypassed: a cancelled or failed fingerprint attempt leaves the PIN
/// keypad as the only other path. Windows reports no fingerprint
/// capability, so the UI never offers it there.

/// Full-screen PIN entry shown before the app shell when a PIN is set.
/// A numeric keypad, PIN dots, and a clear error state for a wrong PIN.
/// The PIN is submitted when it reaches 6 digits, or with the Unlock
/// button for a 4 or 5 digit PIN.
///
/// The keypad scales with the window so it fits short phone screens and
/// desktop windows, and hardware keyboard digits, backspace and Enter
/// work on Windows (R-052 section I).
class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.locale,
    required this.onUnlocked,
    this.biometricService,
  });

  final String locale;
  final VoidCallback onUnlocked;

  /// Injectable for tests; defaults to the real Android-only service.
  final BiometricService? biometricService;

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
        _fingerprintAvailable = enabled &&
            capability == BiometricCapability.available;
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
    final attempt = await _biometric.authenticate(
      title: AppStrings.t('appTitle', widget.locale),
      subtitle: AppStrings.t('fingerprintDialogSubtitle', widget.locale),
      negativeLabel: AppStrings.t('fingerprintUsePin', widget.locale),
    );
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
      _error = attempt.userCanceled ? null : AppStrings.t(
        'fingerprintFailed',
        widget.locale,
      );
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

  Future<void> _unlock() async {
    if (_pin.length < 4 || _verifying) {
      return;
    }
    setState(() {
      _verifying = true;
    });
    final ok = await _pinLock.verifyPin(_pin);
    if (!mounted) {
      return;
    }
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = AppStrings.t('wrongPin', widget.locale);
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

  Widget _pinDots(int pinLength) {
    final scheme = Theme.of(context).colorScheme;
    final hasError = _error != null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(6, (index) {
        final filled = index < pinLength;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: filled ? 18 : 14,
          height: filled ? 18 : 14,
          margin: const EdgeInsets.symmetric(horizontal: 6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: hasError
                ? scheme.error
                : filled
                    ? scheme.primary
                    : scheme.surfaceContainerHighest,
            border: Border.all(
              color: hasError ? scheme.error : scheme.outline,
              width: 1,
            ),
          ),
        );
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _keyboardFocus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Keys fit narrow phones and stay reasonable on
                  // desktop; short windows shrink the keypad too.
                  final byWidth =
                      ((constraints.maxWidth - AppSpacing.lg * 2) / 3)
                          .clamp(56.0, 78.0);
                  final byHeight =
                      ((constraints.maxHeight - 360) / 4).clamp(56.0, 78.0);
                  final keySize =
                      math.max(56.0, math.min(byWidth, byHeight));
                  Widget keyButton(String label, {VoidCallback? onPressed}) {
                    return SizedBox(
                      width: keySize,
                      height: keySize,
                      child: FilledButton.tonal(
                        onPressed: onPressed,
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                          textStyle: AppTypography.titleLarge,
                        ),
                        child: Text(label),
                      ),
                    );
                  }

                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: Icon(
                          Icons.lock_outline,
                          size: 34,
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      Text(
                        AppStrings.t('appTitle', locale),
                        style: AppTypography.pageTitle,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        AppStrings.t('enterPin', locale),
                        style: AppTypography.sectionTitle,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        AppStrings.t('pinHint', locale),
                        style: AppTypography.bodyMedium.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      _pinDots(_pin.length),
                      const SizedBox(height: AppSpacing.sm),
                      SizedBox(
                        height: 24,
                        child: _error == null
                            ? null
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.error_outline,
                                    size: 18,
                                    color: scheme.error,
                                  ),
                                  const SizedBox(width: AppSpacing.xs),
                                  Flexible(
                                    child: Text(
                                      _error!,
                                      style:
                                          AppTypography.bodyMedium.copyWith(
                                        color: scheme.error,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: AppSpacing.lg),
                      for (final row in [
                        ['1', '2', '3'],
                        ['4', '5', '6'],
                        ['7', '8', '9'],
                      ])
                        Padding(
                          padding:
                              const EdgeInsets.only(bottom: AppSpacing.md),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              for (var i = 0; i < row.length; i++) ...[
                                if (i > 0)
                                  SizedBox(width: AppSpacing.lg),
                                keyButton(
                                  toLocalizedDigits(row[i], locale),
                                  onPressed: () => _addDigit(row[i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(width: keySize),
                          SizedBox(width: AppSpacing.lg),
                          keyButton(
                            toLocalizedDigits('0', locale),
                            onPressed: () => _addDigit('0'),
                          ),
                          SizedBox(width: AppSpacing.lg),
                          SizedBox(
                            width: keySize,
                            height: keySize,
                            child: IconButton(
                              onPressed: _backspace,
                              tooltip: AppStrings.t('backspace', locale),
                              icon: const Icon(
                                Icons.backspace_outlined,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xxl),
                      SizedBox(
                        width: keySize * 3 + AppSpacing.lg * 2,
                        child: FilledButton(
                          onPressed:
                              _pin.length >= 4 && !_verifying
                                  ? _unlock
                                  : null,
                          child: _verifying
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(AppStrings.t('unlock', locale)),
                        ),
                      ),
                      // Fingerprint unlock: only on supported Android
                      // devices with the setting enabled. The prompt is
                      // cancelled or fails -> the PIN keypad above stays
                      // the fallback (R-024).
                      if (_fingerprintAvailable) ...[
                        const SizedBox(height: AppSpacing.lg),
                        _promptingBiometric
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : IconButton.filledTonal(
                                onPressed: _promptBiometric,
                                tooltip: AppStrings.t(
                                  'unlockWithFingerprint',
                                  locale,
                                ),
                                icon: const Icon(Icons.fingerprint),
                                iconSize: 30,
                              ),
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Screen to set a new PIN or change an existing one. When a PIN already
/// exists the current PIN must be verified first.
class PinSetupScreen extends StatefulWidget {
  const PinSetupScreen({super.key, required this.locale, this.biometricService});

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
  bool _fingerprintCapable = false;
  bool _biometricEnabled = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final hasPin = await _pinLock.hasPin();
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppStrings.t('pinSet', locale))),
      );
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('setPin', locale)),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.xxl),
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppLayout.maxFormWidth,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Icon(
                    Icons.password,
                    size: 30,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  AppStrings.t('pinHint', locale),
                  style: AppTypography.bodyMedium.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (_error != null) ...[
                  const SizedBox(height: AppSpacing.lg),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: scheme.error,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      Flexible(
                        child: Text(
                          _error!,
                          style: AppTypography.bodyMedium.copyWith(
                            color: scheme.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: AppSpacing.xxl),
                if (_loadingHasPin)
                  const Center(child: CircularProgressIndicator())
                else ...[
                  if (_hasPin) ...[
                    TextField(
                      controller: _currentController,
                      obscureText: true,
                      keyboardType: TextInputType.number,
                      textDirection: TextDirection.ltr,
                      maxLength: 6,
                      decoration: InputDecoration(
                        labelText: AppStrings.t('currentPin', locale),
                        prefixIcon:
                            const Icon(Icons.lock_outline, size: 20),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                  ],
                  TextField(
                    controller: _pinController,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    maxLength: 6,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('enterPin', locale),
                      prefixIcon:
                          const Icon(Icons.password, size: 20),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _confirmController,
                    obscureText: true,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    maxLength: 6,
                    decoration: InputDecoration(
                      labelText: AppStrings.t('confirmPin', locale),
                      prefixIcon:
                          const Icon(Icons.repeat, size: 20),
                    ),
                  ),
                  // Fingerprint unlock (R-024, D-029): offered only on
                  // Android devices with enrolled fingerprints and an
                  // existing PIN. On Windows the switch never appears;
                  // the lock stays PIN only there, honestly.
                  if (_hasPin && _fingerprintCapable) ...[
                    const SizedBox(height: AppSpacing.lg),
                    SwitchListTile(
                      value: _biometricEnabled,
                      onChanged: _toggleBiometric,
                      title: Text(
                        AppStrings.t('fingerprintUnlockSetting', locale),
                        style: AppTypography.bodyLarge,
                      ),
                      secondary: const Icon(Icons.fingerprint),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.xxl),
                  FilledButton(
                    onPressed: _save,
                    child: Text(AppStrings.t('save', locale)),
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
