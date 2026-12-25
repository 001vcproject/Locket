import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Blocks screenshots and the recents preview while a sensitive
/// screen is visible (design system section 12: PIN and vault).
/// Android sets FLAG_SECURE through the platform channel in
/// MainActivity; Windows (step 9.3) maps the same channel to
/// SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE) in the
/// runner, excluding the window from capture on Windows 10
/// 2004+. Other platforms have no handler and ignore it.
///
/// Holders are counted: unlocking replaces the PIN page with the
/// shell, and locking replaces the shell with the PIN page, so a
/// plain on/off from each page could clear the flag the other page
/// just set depending on dispose order.
abstract final class SecureWindow {
  static const _channel = MethodChannel('ir.locket.locket/secure_window');
  static int _holders = 0;

  @visibleForTesting
  static int get holders => _holders;

  static void acquire() {
    _holders++;
    // Phase-9 audit: re-send on every acquire, not only the
    // 0->1 edge, so one refused/failed call does not leave the
    // whole holder session capturable.
    _set(true);
  }

  static void release() {
    if (_holders > 0) _holders--;
    if (_holders == 0) _set(false);
  }

  static Future<void> _set(bool secure) async {
    try {
      await _channel.invokeMethod<void>('setSecure', secure);
    } on MissingPluginException {
      // Platform without a secure-window handler.
    } on PlatformException {
      // Never let a privacy-flag failure break navigation.
    }
  }
}
