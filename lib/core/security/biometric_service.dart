import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

/// Android fingerprint authentication through the native BiometricPrompt
/// (R-024, D-029).
///
/// The app talks to Android's BiometricPrompt through the
/// `locket/android` method channel implemented in MainActivity (which
/// extends FlutterFragmentActivity so BiometricPrompt can attach to it).
/// No third-party plugin is involved: the previous local_auth attempt
/// broke the Windows build (its Windows plugin does not compile with
/// MSVC 14.52), so fingerprint authentication is implemented
/// Android-only, exactly as the owner-approved plan allows, and the
/// PIN keypad stays the reliable fallback on every platform.
///
/// On Windows and in tests [capability] reports unsupported, so the UI
/// never advertises fingerprint unlock where it cannot really work.
class BiometricService {
  BiometricService({MethodChannel? channel, bool? androidOverride})
      : _channel = channel ?? const MethodChannel('locket/android'),
        _androidPlatformValue = androidOverride;

  final MethodChannel _channel;

  /// Null in production (the real platform check); tests override it so
  /// the Android-only gate is decidable without the host platform.
  final bool? _androidPlatformValue;

  bool get _isAndroid => _androidPlatformValue ?? Platform.isAndroid;

  /// Result of one authentication attempt.
  /// [success] is true only when the sensor accepted the user.
  /// [userCanceled] is true when the user backed out of the dialog
  /// (cancel, or the negative button) — an expected, non-error outcome.
  /// [errorCode] carries the native error code on a failure.
  BiometricAttempt decodeAttempt(Map<Object?, Object?>? result) {
    return BiometricAttempt(
      success: result?['success'] == true,
      userCanceled: result?['canceled'] == true,
      errorCode: (result?['code'] as num?)?.toInt(),
    );
  }

  /// Maps a BiometricManager.canAuthenticate result code to the
  /// capability the UI may rely on.
  BiometricCapability decodeCapability(int? code) {
    switch (code) {
      case 0: // BiometricManager.BIOMETRIC_SUCCESS
        return BiometricCapability.available;
      case 11: // BIOMETRIC_ERROR_NONE_ENROLLED
        return BiometricCapability.notEnrolled;
      default: // no hardware / hardware unavailable / others
        return BiometricCapability.unsupported;
    }
  }

  Future<BiometricCapability> capability() async {
    if (!_isAndroid) {
      return BiometricCapability.unsupported;
    }
    try {
      final code = await _channel.invokeMethod<int>('canAuthenticate');
      return decodeCapability(code);
    } on MissingPluginException {
      return BiometricCapability.unsupported;
    } catch (_) {
      return BiometricCapability.unsupported;
    }
  }

  /// Shows the system biometric dialog. Returns success on a accepted
  /// fingerprint; a cancellation is reported through
  /// [BiometricAttempt.userCanceled]; every other error is a plain
  /// failure with its native code.
  Future<BiometricAttempt> authenticate({
    required String title,
    required String subtitle,
    required String negativeLabel,
  }) async {
    if (!_isAndroid) {
      return BiometricAttempt(
        success: false,
        userCanceled: false,
        errorCode: null,
      );
    }
    try {
      final result = await _channel
          .invokeMethod<Map<Object?, Object?>>('authenticate', <String, String>{
        'title': title,
        'subtitle': subtitle,
        'negativeLabel': negativeLabel,
      });
      return decodeAttempt(result);
    } on MissingPluginException {
      return BiometricAttempt(
        success: false,
        userCanceled: false,
        errorCode: null,
      );
    } on PlatformException catch (error) {
      // A native crash inside the dialog is surfaced as a plain
      // failure; the message is never shown to the user (it may name
      // internals) — the generic retry state is used instead.
      // details is untyped platform data: it may be a String, so
      // only a num is read as the error code (a blind cast threw a
      // TypeError on the lock screen).
      return BiometricAttempt(
        success: false,
        userCanceled: error.code == 'user_cancel',
        errorCode:
            error.details is num ? (error.details as num).toInt() : null,
      );
    } catch (_) {
      return BiometricAttempt(
        success: false,
        userCanceled: false,
        errorCode: null,
      );
    }
  }
}

/// Whether the device can offer fingerprint unlock.
enum BiometricCapability {
  /// Fingerprint hardware with enrolled fingerprints (or the OS
  /// reports the authenticator combination is ready).
  available,

  /// Hardware exists but no fingerprint is enrolled.
  notEnrolled,

  /// No usable biometric hardware, or the platform does not support
  /// the implementation (Windows, tests).
  unsupported,
}

/// One authentication attempt's outcome.
class BiometricAttempt {
  const BiometricAttempt({
    required this.success,
    required this.userCanceled,
    this.errorCode,
  });

  final bool success;
  final bool userCanceled;
  final int? errorCode;
}

/// Pure decision helper for the lifecycle re-lock. Extracted from the
/// shell so both platform behaviours are unit-testable without the
/// host platform.
///
/// Android re-locks at the first step away from the foreground,
/// including `inactive` (a permission dialog or the notification
/// shade): frames are still rendered at that point, so the lock
/// screen is on screen BEFORE the OS takes the recents-app snapshot
/// at `hidden` (from which on the framework disables frames and
/// nothing can render any more). Desktop windows re-lock on
/// `hidden` or `inactive` too: a window that stays unlocked while
/// another window is in front (focus loss, Alt-tab, screen share)
/// shows bank details and secrets to anyone who can see the screen
/// (S-S12). Locking on a mere focus loss is the intended behaviour
/// on desktop, not an accident of the check below.
bool shouldRelockOnLifecycle(AppLifecycleState state, bool isAndroid) {
  if (isAndroid) {
    return state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused;
  }
  // Desktop (Windows): also lock on inactive (focus loss / Alt-tab
  // / screen share). A window that stays unlocked while another
  // window is in front shows bank details and secrets to anyone who
  // can see the screen (S-S12).
  return state == AppLifecycleState.hidden ||
      state == AppLifecycleState.inactive;
}
