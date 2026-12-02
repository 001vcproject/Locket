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

/// Thrown when the secure storage holding the PIN cannot be read or
/// written. Callers must treat this as "PIN state unknown" and stay
/// locked: never as "no PIN set" (D-027). A storage failure must never
/// open the app unlocked.
class PinStorageException implements Exception {
  PinStorageException(this.message);

  final String message;

  @override
  String toString() => 'PinStorageException: $message';
}

/// Stores a salted, iterated hash of a 4-6 digit PIN in secure storage,
/// plus the fingerprint-unlock preference. Fingerprint unlock itself is
/// only a faster alternative to the PIN on Android (D-029); disabling
/// it or failing the sensor always falls back to the PIN keypad.
///
/// Hash format (v2): the literal `v2`, then the base64url salt, the
/// iteration count and the base64url derived key, joined by `$`.
/// The derived key is an iterated HMAC-SHA-256 over the PIN. A bare unsalted SHA-256 of a 4-6 digit PIN is
/// instantly crackable if extracted, so new PINs are stored only in
/// the v2 format. A stored bare hash (v1, from before this change) is
/// still accepted exactly once and then re-stored in the v2 format, so
/// existing users are never locked out by the upgrade.
///
/// Failed attempts are counted in secure storage too: after
/// [maxAttemptsBeforeLockout] consecutive wrong PINs the lock screen
/// refuses further attempts for a growing delay (30s, doubling up to
/// 5 minutes). A correct PIN resets the counter.
class PinLock {
  PinLock({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const String _pinKey = 'locket_pin_hash';
  static const String _biometricKey = 'locket_biometric_enabled';
  static const String _attemptsKey = 'locket_pin_attempts';
  static const String _lockoutUntilKey = 'locket_pin_lockout_until';

  /// Wrong PINs in a row before the lockout starts.
  static const int maxAttemptsBeforeLockout = 5;

  /// First lockout length; each further failure doubles it.
  static const int _firstLockoutSeconds = 30;

  /// Longest lockout, however many failures pile up.
  static const int maxLockoutSeconds = 300;

  static const int _hashIterations = 10000;
  static const int _saltBytes = 16;

  final FlutterSecureStorage _storage;

  List<int> _derive(String pin, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, salt);
    var derived = hmac.convert(utf8.encode(pin)).bytes;
    for (var i = 1; i < iterations; i++) {
      derived = hmac.convert(derived).bytes;
    }
    return derived;
  }

  String _hash(String pin) {
    final salt = List<int>.generate(
      _saltBytes,
      (_) => math.Random.secure().nextInt(256),
    );
    final derived = _derive(pin, salt, _hashIterations);
    return 'v2\$${base64Url.encode(salt)}\$$_hashIterations\$${base64Url.encode(derived)}';
  }

  bool _isV2Format(String stored) => stored.startsWith('v2\$');

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) {
      return false;
    }
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  /// Checks [pin] against [stored] without ever revealing which
  /// format or step failed. Returns false for any malformed value.
  bool _matchesStored(String pin, String stored) {
    if (_isV2Format(stored)) {
      try {
        final parts = stored.split('\$');
        if (parts.length != 4) {
          return false;
        }
        final salt = base64Url.decode(parts[1]);
        final iterations = int.tryParse(parts[2]);
        if (iterations == null || iterations < 1) {
          return false;
        }
        final expected = base64Url.decode(parts[3]);
        final derived = _derive(pin, salt, iterations);
        return _constantTimeEquals(derived, expected);
      } catch (_) {
        return false;
      }
    }
    // Legacy format: a bare hex SHA-256. Accepted once so existing
    // users are not locked out; verifyPin re-stores it as v2.
    if (RegExp(r'^[0-9a-f]{64}$').hasMatch(stored)) {
      return stored == sha256.convert(utf8.encode(pin)).toString();
    }
    return false;
  }

  /// How long the current lockout still lasts, or zero when attempts
  /// are allowed. A storage read failure returns zero: the PIN
  /// verification itself fails closed anyway when storage is broken.
  Future<Duration> lockoutRemaining() async {
    try {
      final raw = await _storage.read(key: _lockoutUntilKey);
      final until = int.tryParse(raw ?? '');
      if (until == null) {
        return Duration.zero;
      }
      final remaining =
          until - DateTime.now().millisecondsSinceEpoch;
      return remaining > 0
          ? Duration(milliseconds: remaining)
          : Duration.zero;
    } catch (_) {
      return Duration.zero;
    }
  }

  Future<int> _failedAttempts() async {
    try {
      final raw = await _storage.read(key: _attemptsKey);
      return int.tryParse(raw ?? '') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  Duration _lockoutDelayFor(int failures) {
    var seconds = _firstLockoutSeconds;
    for (var i = maxAttemptsBeforeLockout; i < failures; i++) {
      seconds *= 2;
    }
    return Duration(seconds: math.min(seconds, maxLockoutSeconds));
  }

  Future<void> _recordFailedAttempt() async {
    try {
      final failures = await _failedAttempts() + 1;
      await _storage.write(
        key: _attemptsKey,
        value: failures.toString(),
      );
      if (failures >= maxAttemptsBeforeLockout) {
        final until = DateTime.now()
            .add(_lockoutDelayFor(failures))
            .millisecondsSinceEpoch;
        await _storage.write(
          key: _lockoutUntilKey,
          value: until.toString(),
        );
      }
    } catch (_) {
      // Best effort: a broken storage already fails every
      // verification closed, so a lost counter changes nothing.
    }
  }

  Future<void> _resetAttempts() async {
    try {
      await _storage.delete(key: _attemptsKey);
      await _storage.delete(key: _lockoutUntilKey);
    } catch (_) {
      // Best effort only.
    }
  }

  bool _isValidPin(String pin) {
    return RegExp(r'^\d{4,6}$').hasMatch(pin);
  }

  /// Whether a PIN is set. Throws [PinStorageException] when secure
  /// storage cannot answer (error or timeout): the caller must treat
  /// that as "PIN state unknown, stay locked", never as "no PIN".
  Future<bool> hasPin() async {
    try {
      final value = await _storage.read(key: _pinKey).timeout(
            const Duration(seconds: 5),
            onTimeout: () => throw PinStorageException(
              'secure storage timed out while checking the PIN',
            ),
          );
      return value != null;
    } on PinStorageException {
      rethrow;
    } catch (_) {
      throw PinStorageException('secure storage could not be read');
    }
  }

  Future<void> setPin(String pin) async {
    if (!_isValidPin(pin)) {
      throw ArgumentError('PIN must be 4 to 6 digits.');
    }
    await _storage.write(key: _pinKey, value: _hash(pin));
    await _resetAttempts();
  }

  /// Verifies [pin]. Returns false on a wrong PIN, on a lockout, and
  /// on any storage failure: verification never unlocks on an error.
  /// A correct PIN resets the failed-attempt counter; a legacy bare
  /// hash that verifies is re-stored in the salted v2 format.
  Future<bool> verifyPin(String pin) async {
    if (await lockoutRemaining() > Duration.zero) {
      return false;
    }
    try {
      final stored = await _storage.read(key: _pinKey);
      if (stored == null) {
        return false;
      }
      final ok = _matchesStored(pin, stored);
      if (ok) {
        if (!_isV2Format(stored)) {
          try {
            await _storage.write(key: _pinKey, value: _hash(pin));
          } catch (_) {
            // Best effort: the PIN already verified, so a failed
            // upgrade must not lock the user out.
          }
        }
        await _resetAttempts();
        return true;
      }
      await _recordFailedAttempt();
      return false;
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
      await _resetAttempts();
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
      attempt = const BiometricAttempt(
        success: false,
        userCanceled: false,
      );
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
        _error = AppStrings.t('pinLockedOut', widget.locale)
            .replaceFirst(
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
                Center(
                  child: Container(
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
                else if (_loadError) ...[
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
                          AppStrings.t('pinCheckFailed', locale),
                          style: AppTypography.bodyMedium.copyWith(
                            color: scheme.error,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xxl),
                  FilledButton(
                    onPressed: () {
                      setState(() {
                        _loadingHasPin = true;
                        _loadError = false;
                      });
                      _load();
                    },
                    child: Text(AppStrings.t('tryAgain', locale)),
                  ),
                ] else ...[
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
