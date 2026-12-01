import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/app_strings.dart';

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
  final TextEditingController _pinController = TextEditingController();
  final PinLock _pinLock = PinLock();
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    final ok = await _pinLock.verifyPin(_pinController.text.trim());
    if (!mounted) {
      return;
    }
    if (ok) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = AppStrings.t('wrongPin', widget.locale);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = widget.locale;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('appTitle', locale)),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                AppStrings.t('enterPin', locale),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  labelText: AppStrings.t('enterPin', locale),
                  errorText: _error,
                ),
                onSubmitted: (_) => _unlock(),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _unlock,
                child: Text(AppStrings.t('unlock', locale)),
              ),
            ],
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
    return Scaffold(
      appBar: AppBar(
        title: Text(AppStrings.t('setPin', locale)),
      ),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            if (_hasPin)
              TextField(
                controller: _currentController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: InputDecoration(
                  labelText: AppStrings.t('currentPin', locale),
                ),
              ),
            TextField(
              controller: _pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: InputDecoration(
                labelText: AppStrings.t('enterPin', locale),
              ),
            ),
            const SizedBox(height: 12),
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
            const SizedBox(height: 16),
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
