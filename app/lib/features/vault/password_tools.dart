import 'dart:async';
import 'dart:math';

import 'package:flutter/services.dart' show Clipboard, ClipboardData;

import '../../core/settings.dart';

/// Password generator, strength estimate and clipboard
/// auto-clear (step 7.2, R-017; vault PRD section 4).
///
/// Generation uses [Random.secure] by default. Strength is a
/// local entropy estimate with penalties for common passwords,
/// sequences and repeats; it never leaves the device and the
/// secret itself is never logged. Copying schedules a clipboard
/// clear after the owner's setting (۱۰/۳۰/۶۰ ثانیه) and only
/// clears when the clipboard still holds exactly what we put
/// there, so something the owner copied afterwards survives.
class PasswordGeneratorOptions {
  const PasswordGeneratorOptions({
    this.length = 16,
    this.lowercase = true,
    this.uppercase = true,
    this.digits = true,
    this.symbols = true,
    this.excludeAmbiguous = false,
  });

  final int length;
  final bool lowercase;
  final bool uppercase;
  final bool digits;
  final bool symbols;

  /// Drop look-alike characters (O/0, l/1/I, ...).
  final bool excludeAmbiguous;

  int get classCount =>
      [lowercase, uppercase, digits, symbols].where((v) => v).length;

  PasswordGeneratorOptions copyWith({
    int? length,
    bool? lowercase,
    bool? uppercase,
    bool? digits,
    bool? symbols,
    bool? excludeAmbiguous,
  }) => PasswordGeneratorOptions(
    length: length ?? this.length,
    lowercase: lowercase ?? this.lowercase,
    uppercase: uppercase ?? this.uppercase,
    digits: digits ?? this.digits,
    symbols: symbols ?? this.symbols,
    excludeAmbiguous: excludeAmbiguous ?? this.excludeAmbiguous,
  );
}

const _lower = 'abcdefghijklmnopqrstuvwxyz';
const _upper = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ';
const _digits = '0123456789';
const _symbols = r'!@#$%^&*()-_=+[]{};:,.<>?';
const _ambiguous = 'O0oIl1|`\'"';

List<String> _classes(PasswordGeneratorOptions options) {
  var classes = <String>[
    if (options.lowercase) _lower,
    if (options.uppercase) _upper,
    if (options.digits) _digits,
    if (options.symbols) _symbols,
  ];
  if (options.excludeAmbiguous) {
    classes = classes
        .map((c) => c.split('').where((ch) => !_ambiguous.contains(ch)).join())
        .toList();
  }
  return classes.where((c) => c.isNotEmpty).toList();
}

/// Generate a password meeting [options]: exact length, only
/// chosen character classes, at least one character from every
/// chosen class. Throws [ArgumentError] for impossible options.
String generatePassword(PasswordGeneratorOptions options, {Random? random}) {
  final rng = random ?? Random.secure();
  final classes = _classes(options);
  if (classes.isEmpty) {
    throw ArgumentError('at least one character class must be chosen');
  }
  if (options.length < classes.length || options.length > 128) {
    throw ArgumentError('password length out of range');
  }
  final pool = classes.join();
  final chars = <String>[
    // One guaranteed character per chosen class, then fill.
    for (final c in classes) c[rng.nextInt(c.length)],
    for (var i = classes.length; i < options.length; i++)
      pool[rng.nextInt(pool.length)],
  ];
  // Fisher-Yates so the guaranteed characters are not in front.
  for (var i = chars.length - 1; i > 0; i--) {
    final j = rng.nextInt(i + 1);
    final tmp = chars[i];
    chars[i] = chars[j];
    chars[j] = tmp;
  }
  return chars.join();
}

/// Strength score 0 (very weak) to 4 (very strong) with a
/// Persian label and the effective entropy estimate in bits.
class PasswordStrength {
  const PasswordStrength(this.score, this.bits);

  final int score;
  final double bits;

  String get label => switch (score) {
    0 => 'خیلی ضعیف',
    1 => 'ضعیف',
    2 => 'متوسط',
    3 => 'قوی',
    _ => 'خیلی قوی',
  };

  /// 0..1 fill for the meter bar.
  double get fraction => (score + 1) / 5;
}

const _commonPasswords = {
  'password',
  '123456',
  '12345678',
  '123456789',
  '12345',
  '123123',
  'qwerty',
  'abc123',
  'admin',
  'letmein',
  'iloveyou',
  'welcome',
  'monkey',
  'dragon',
  'football',
  'sunshine',
  'master',
  'shadow',
  'superman',
  'trustno1',
  'iran',
  'tehran',
  'locket',
};

/// Local strength estimate: pool entropy minus penalties for
/// common passwords, long sequences (abc/123/qwerty rows),
/// repeated characters and a single repeated pattern.
PasswordStrength estimatePasswordStrength(String password) {
  if (password.isEmpty) return const PasswordStrength(0, 0);
  var pool = 0;
  if (password.contains(RegExp(r'[a-z]'))) pool += 26;
  if (password.contains(RegExp(r'[A-Z]'))) pool += 26;
  if (password.contains(RegExp(r'[0-9]'))) pool += 10;
  if (password.contains(RegExp(r'[^a-zA-Z0-9]'))) pool += 33;
  if (pool == 0) pool = 10;
  var bits = password.length * (log(pool) / ln2);

  final lower = password.toLowerCase();
  // A common password anywhere inside (password1, myqwerty!)
  // caps the score at very weak/weak.
  for (final common in _commonPasswords) {
    if (lower == common) {
      bits = min(bits, 12);
      break;
    }
    if (common.length >= 5 && lower.contains(common)) {
      bits -= 18;
      break;
    }
  }
  // Decoration does not rescue a common core (phase-7 audit):
  // Password1!, Sunshine2024! and leetspeak P@ssw0rd! all rated
  // متوسط/قوی before. Strip digits/symbols (after undoing the
  // usual leet swaps); if the remaining letters are exactly a
  // common password, the whole thing stays weak.
  // Trim decoration from both ends first, so a year suffix
  // (Sunshine2024!) does not leak letters into the core.
  final trimmed = lower.replaceAll(RegExp(r'^[^a-z]+|[^a-z]+$'), '');
  final leet = trimmed
      .replaceAll('@', 'a')
      .replaceAll('0', 'o')
      .replaceAll('1', 'i')
      .replaceAll('3', 'e')
      .replaceAll(r'$', 's')
      .replaceAll('5', 's')
      .replaceAll('7', 't');
  final core = leet.replaceAll(RegExp(r'[^a-z]'), '');
  if (_commonPasswords.contains(core)) {
    bits = min(bits, 26);
  }
  // Sequences of 3+ (abc, 321, qwerty row) are predictable.
  bits -= _sequencePenalty(lower);
  // Repeated characters and one repeated block (ababab).
  final unique = password.split('').toSet().length;
  if (unique <= 2) bits = min(bits, password.length * 1.5);
  for (var block = 1; block <= password.length ~/ 2; block++) {
    if (password.length % block == 0 &&
        password == password.substring(0, block) * (password.length ~/ block)) {
      bits = min(bits, block * (log(pool) / ln2) + 4);
      break;
    }
  }
  // Digits only (PIN-like) stays weak unless long.
  if (RegExp(r'^[0-9]+$').hasMatch(password)) {
    bits = min(bits, password.length * (log(10) / ln2));
  }
  bits = max(0, bits);
  final score = bits < 28
      ? 0
      : bits < 42
      ? 1
      : bits < 60
      ? 2
      : bits < 82
      ? 3
      : 4;
  return PasswordStrength(score, bits);
}

double _sequencePenalty(String lower) {
  const rows = [
    'abcdefghijklmnopqrstuvwxyz',
    '0123456789',
    'qwertyuiop',
    'asdfghjkl',
    'zxcvbnm',
  ];
  var penalty = 0.0;
  for (final row in rows) {
    for (final direction in [row, row.split('').reversed.join()]) {
      var run = 1;
      for (var i = 1; i < lower.length; i++) {
        final prev = direction.indexOf(lower[i - 1]);
        final cur = direction.indexOf(lower[i]);
        if (prev >= 0 && cur == prev + 1) {
          run++;
          if (run >= 3) penalty += 4;
        } else {
          run = 1;
        }
      }
    }
  }
  return penalty;
}

/// Parse the owner's clipboard-clear choice ('۱۰ ثانیه' /
/// '۳۰ ثانیه' / '۶۰ ثانیه') into a duration. Unknown values
/// fall back to 30 seconds.
Duration clipboardClearDuration([String? label]) {
  final text = label ?? clipboardClearSetting.value;
  final digits = text.replaceAll(RegExp(r'[^0-9۰-۹]'), '').split('').map((c) {
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    final i = fa.indexOf(c);
    return i >= 0 ? '$i' : c;
  }).join();
  final seconds = int.tryParse(digits);
  if (seconds == null || seconds <= 0) return const Duration(seconds: 30);
  return Duration(seconds: seconds);
}

/// Clipboard copy with scheduled auto-clear. Read/write are
/// injectable for tests; production uses the platform clipboard.
class VaultClipboard {
  VaultClipboard({
    Future<String?> Function()? read,
    Future<void> Function(String value)? write,
  }) : _read = read ?? _platformRead,
       _write = write ?? _platformWrite;

  final Future<String?> Function() _read;
  final Future<void> Function(String value) _write;
  Timer? _timer;
  String? _pendingValue;
  Future<void>? _inFlightWrite;

  static Future<String?> _platformRead() async =>
      (await Clipboard.getData(Clipboard.kTextPlain))?.text;

  static Future<void> _platformWrite(String value) =>
      Clipboard.setData(ClipboardData(text: value));

  bool get clearPending => _timer?.isActive ?? false;

  /// Copy [value], then clear the clipboard after [clearAfter]
  /// (default: the owner's setting) only if it still holds
  /// exactly [value]. Returns the scheduled delay so the UI can
  /// tell the owner. A newer copy replaces the older schedule.
  Future<Duration> copy(String value, {Duration? clearAfter}) async {
    final delay = clearAfter ?? clipboardClearDuration();
    // Phase-9 audit: register the pending value before the
    // async write, so a lock/close clearNow() during the write
    // still knows the secret and clears it after it lands; a
    // failed write restores the previous schedule.
    final previousValue = _pendingValue;
    _pendingValue = value;
    try {
      _inFlightWrite = _write(value);
      await _inFlightWrite;
    } catch (_) {
      _pendingValue = previousValue;
      rethrow;
    }
    _timer?.cancel();
    _timer = Timer(delay, () => unawaited(_clearIfUnchanged()));
    return delay;
  }

  Future<void> _clearIfUnchanged() async {
    final value = _pendingValue;
    _pendingValue = null;
    if (value == null) return;
    try {
      if (await _read() == value) await _write('');
    } catch (_) {
      // Clipboard unavailable (platform quirk): nothing safe to
      // do, and the secret must not end up in a log.
    }
  }

  /// Clear immediately if the clipboard still holds our value
  /// (step 8.6: app lock must not leave a copied secret behind
  /// for the scheduled timer).
  Future<void> clearNow() async {
    _timer?.cancel();
    _timer = null;
    // A copy write may still be in flight; wait for it to
    // land, then clear (phase-9 audit race).
    try {
      await _inFlightWrite;
    } catch (_) {}
    await _clearIfUnchanged();
  }

  /// Cancel a scheduled clear (tests / teardown).
  void cancelPendingClear() {
    _timer?.cancel();
    _timer = null;
    _pendingValue = null;
  }
}

/// Shared instance so a second copy cancels the first schedule.
final vaultClipboard = VaultClipboard();
