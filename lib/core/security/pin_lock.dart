import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';
import '../theme/app_spacing.dart';
import '../theme/app_typography.dart';

/// Stores a SHA-256 hash of a 4-6 digit PIN in secure storage.
class PinLock {
  PinLock({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _pinKey = 'locket_pin_hash';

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
    } catch (_) {
      // Best effort only.
    }
  }
}

/// Fingerprint unlock is a next step, not in v0.1.0: the local_auth
/// Windows plugin fails to compile with MSVC 14.52 (error C2338, STL1011,
/// deprecated experimental coroutine header), so the dependency was removed.
/// PIN unlock is the only lock in v0.1.0.

/// Full-screen PIN entry shown before the app shell when a PIN is set.
/// A numeric keypad, PIN dots, and a clear error state for a wrong PIN.
/// The PIN is submitted when it reaches 6 digits, or with the Unlock
/// button for a 4 or 5 digit PIN.
class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.locale,
    required this.onUnlocked,
  });

  final String locale;
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  final PinLock _pinLock = PinLock();
  String _pin = '';
  String? _error;
  bool _verifying = false;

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

  Widget _pinDots() {
    final scheme = Theme.of(context).colorScheme;
    final hasError = _error != null;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(6, (index) {
        final filled = index < _pin.length;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 16,
          height: 16,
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

  Widget _keyButton(String label, {VoidCallback? onPressed}) {
    return SizedBox(
      width: 72,
      height: 72,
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

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.xxl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(
                    Icons.lock,
                    size: 36,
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
                _pinDots(),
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
                                style: AppTypography.bodyMedium.copyWith(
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
                    padding: const EdgeInsets.only(bottom: AppSpacing.md),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (var i = 0; i < row.length; i++) ...[
                          if (i > 0)
                            const SizedBox(width: AppSpacing.lg),
                          _keyButton(
                            row[i],
                            onPressed: () => _addDigit(row[i]),
                          ),
                        ],
                      ],
                    ),
                  ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(width: 72),
                    const SizedBox(width: AppSpacing.lg),
                    _keyButton('0', onPressed: () => _addDigit('0')),
                    const SizedBox(width: AppSpacing.lg),
                    SizedBox(
                      width: 72,
                      height: 72,
                      child: IconButton(
                        onPressed: _backspace,
                        tooltip: AppStrings.t('backspace', locale),
                        icon: const Icon(Icons.backspace_outlined),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xxl),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed:
                        _pin.length >= 4 && !_verifying ? _unlock : null,
                    child: _verifying
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(AppStrings.t('unlock', locale)),
                  ),
                ),
              ],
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
  const PinSetupScreen({super.key, required this.locale});

  final String locale;

  @override
  State<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends State<PinSetupScreen> {
  final TextEditingController _currentController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  final PinLock _pinLock = PinLock();
  bool _hasPin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _pinLock.hasPin().then((value) {
      if (mounted) {
        setState(() {
          _hasPin = value;
        });
      }
    });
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
    final pin = _pinController.text.trim();
    final confirm = _confirmController.text.trim();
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
      final ok = await _pinLock.verifyPin(_currentController.text.trim());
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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xxl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              AppStrings.t('pinHint', locale),
              style: AppTypography.bodyMedium.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            if (_hasPin) ...[
              TextField(
                controller: _currentController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  labelText: AppStrings.t('currentPin', locale),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            TextField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: AppStrings.t('enterPin', locale),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            TextField(
              controller: _confirmController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: AppStrings.t('confirmPin', locale),
                errorText: _error,
              ),
            ),
            const SizedBox(height: AppSpacing.xxl),
            FilledButton(
              onPressed: _save,
              child: Text(AppStrings.t('save', locale)),
            ),
          ],
        ),
      ),
    );
  }
}
