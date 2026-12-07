/// FLAG_SECURE as a Lock setting (R-130, D-143).
///
/// FLAG_SECURE hides the app from screenshots and the recents
/// snapshot. It was removed entirely in R-084 (D-083) because the
/// owner could not take screenshots any more; the overnight spec
/// brings it back as an OPT-IN setting in Lock settings, default
/// OFF (D-143(3), superseding the D-083 "do not re-add" comment in
/// MainActivity.kt). When it is off, screenshots work exactly as
/// before; when it is on, Android blanks the app in the task
/// switcher and refuses captures.
///
/// The choice is device-local (a preference like the balance-hide
/// eye, R-122): it lives under the `flag_secure` key through the
/// same JsonStore path, never synchronizes, and is applied on every
/// app start before the first frame (main.dart), so a restart never
/// shows the app unprotected for a moment.
///
/// The Android side is one method on the existing `locket/android`
/// channel (MainActivity.kt): `setFlagSecure` sets or clears the
/// window flag. On Windows (and in test hosts) the channel call is
/// a best-effort no-op — Windows has no FLAG_SECURE equivalent and
/// the setting simply persists for a future Android install.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../storage/local_store.dart';

/// The MethodChannel MainActivity listens on (shared with the
/// biometric bridge, which is why the method name is namespaced by
/// its argument, not by a channel of its own).
const MethodChannel _androidChannel = MethodChannel('locket/android');

/// The SharedPreferences key for the saved choice ('1'/'0').
const String flagSecureStorageKey = 'flag_secure';

class FlagSecure {
  const FlagSecure._();

  /// The current setting, mirrored in a notifier so a widget can
  /// listen (the BalanceVisibility pattern, D-144). Null until
  /// [load] ran; null means the default (off).
  static final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  static bool _loaded = false;

  /// Loads the persisted choice and applies it to the window. Safe
  /// to call more than once; a storage failure leaves the setting
  /// off — the same fallback as before the setting existed.
  static Future<void> load() async {
    if (_loaded) {
      return;
    }
    _loaded = true;
    try {
      final raw = await JsonStore().loadString(flagSecureStorageKey);
      enabled.value = raw == '1';
    } catch (_) {
      enabled.value = false;
    }
    if (enabled.value) {
      // Applied on start so a cold open is protected from the first
      // frame. Best effort: without Android the call does nothing.
      _apply(true);
    }
  }

  /// Sets the choice, persists it and applies it to the window.
  /// The notifier updates first (the D-145 lesson: a failed write
  /// must never break the toggle), the write is best effort.
  static Future<void> setEnabled(bool value) async {
    enabled.value = value;
    _apply(value);
    try {
      await JsonStore().saveString(
        flagSecureStorageKey,
        value ? '1' : '0',
      );
    } catch (_) {
      // Best effort: the in-memory choice holds until the next load.
    }
  }

  /// Calls the Android side. Any error (no plugin in a test host,
  /// Windows, the channel not yet ready) is swallowed: the flag is
  /// defence-in-depth, not the only protection — the lock screen
  /// already covers the recents path by locking on backgrounding
  /// (S-S12).
  static void _apply(bool value) {
    if (kIsWeb) {
      return;
    }
    try {
      _androidChannel.invokeMethod<bool>('setFlagSecure', {
        'on': value,
      }).catchError((_) => false);
    } catch (_) {
      // Best effort, same as above.
    }
  }
}
