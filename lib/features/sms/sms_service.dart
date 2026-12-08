import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import 'sms_models.dart';

/// The only file that imports permission_handler. Every call is guarded
/// with an Android check and try/catch, so Windows never crashes and a
/// missing plugin never crashes the app. On non-Android, [readInbox]
/// returns an empty list and [startListening] does nothing.
///
/// Permission model: the app declares READ_SMS and RECEIVE_SMS in the
/// manifest and requests the permission_handler SMS permission group
/// (Permission.sms). On Android that group requests every SMS
/// permission declared in the manifest, so both READ_SMS (inbox
/// reading) and RECEIVE_SMS (live incoming broadcast delivery) are
/// requested together. The reported status is the strictest of the
/// group, so a partial grant is surfaced as "permission needed".
///
/// The inbox read and the live listener speak to the app's own native
/// channel `locket/android/sms` (R-141, D-158) instead of the
/// another_telephony plugin. The plugin stored its last channel reply
/// forever and re-executed it whenever a permission result with request
/// code 1 arrived — the same code the notifications plugin uses for
/// POST_NOTIFICATIONS — which crashed the app (IllegalStateException:
/// Reply already submitted) the moment the notification dialog was
/// granted. The native side is guarded end to end: a permission failure
/// reads as an empty inbox, a listener start failure just leaves the
/// re-scan path in place, and no platform error can crash the app.
class SmsService {
  /// Test hook: force the Android behaviour in widget tests, where the
  /// real platform is the host OS. Null (the default) uses the actual
  /// platform check.
  final bool? forAndroidOverride;

  SmsService({this.forAndroidOverride});

  static const MethodChannel _channel = MethodChannel('locket/android/sms');

  bool _listening = false;
  void Function(SmsRecord)? _onMessage;

  /// True only on Android, where SMS reading exists.
  bool get supportsSms => forAndroidOverride ?? Platform.isAndroid;

  Future<bool> get isPermissionGranted async {
    if (!supportsSms) {
      return false;
    }
    try {
      return await Permission.sms.isGranted;
    } catch (_) {
      return false;
    }
  }

  /// Requests the SMS permission and returns true when granted.
  Future<bool> requestPermission() async {
    if (!supportsSms) {
      return false;
    }
    try {
      final status = await Permission.sms.request();
      return status.isGranted;
    } catch (_) {
      return false;
    }
  }

  Future<void> openSettings() async {
    try {
      await openAppSettings();
    } catch (_) {
      // Best effort only.
    }
  }

  /// Reads the inbox, most recent first, bounded by [limit].
  ///
  /// The native side runs one bounded ContentResolver query (date DESC,
  /// at most [limit] rows), so a very large inbox never has to be fully
  /// materialized. Any failure — a missing permission, a platform
  /// error, a missing handler — reads as an empty list: the Bank
  /// Accounts page then shows its own "permission needed" flow. The
  /// read runs when the Bank Accounts page opens, not on a timer.
  Future<List<SmsRecord>> readInbox({int limit = 500}) async {
    if (!supportsSms) {
      return [];
    }
    try {
      final rows = await _channel
          .invokeMethod<List<dynamic>>('readSmsInbox', {'limit': limit});
      if (rows == null) {
        return [];
      }
      final records = <SmsRecord>[];
      for (final row in rows) {
        if (row is Map) {
          records.add(_recordFrom(row));
          if (records.length >= limit) {
            break;
          }
        }
      }
      return records;
    } catch (_) {
      return [];
    }
  }

  /// Parses one native row ({sender, body, dateMillis}) into a record.
  /// Unknown or missing fields fall back to their empty values so one
  /// malformed row cannot take down the whole read.
  static SmsRecord _recordFrom(Map<dynamic, dynamic> row) {
    return SmsRecord(
      sender: row['sender'] as String? ?? '',
      body: row['body'] as String? ?? '',
      dateMillis: (row['dateMillis'] as num?)?.toInt() ?? 0,
    );
  }

  /// Starts listening for incoming SMS. The native receiver delivers
  /// each message to [onMessage] through an onIncomingSms invoke on the
  /// same channel. The foreground handler is live only while the Bank
  /// Accounts page has started it; the reliable path is the foreground
  /// inbox re-scan when the Bank Accounts page opens, which picks up
  /// every message received while the page was closed. Listening is
  /// best-effort and guarded: without the RECEIVE_SMS permission the
  /// native side simply reports false and nothing is registered.
  void startListening({required void Function(SmsRecord) onMessage}) {
    if (!supportsSms || _listening) {
      return;
    }
    _onMessage = onMessage;
    _listening = true;
    // The handler is wired BEFORE the native registration, so an
    // incoming message delivered between the two calls is never lost.
    _channel.setMethodCallHandler(_handleIncoming);
    _channel.invokeMethod<void>('startSmsListening').then(
          (_) {},
          onError: (Object _) {
            _listening = false;
          },
        );
  }

  /// Stops the native receiver and detaches the handler.
  void stopListening() {
    if (!_listening) {
      return;
    }
    _listening = false;
    _onMessage = null;
    _channel.setMethodCallHandler(null);
    _channel.invokeMethod<void>('stopSmsListening').then(
          (_) {},
          onError: (_) {},
        );
  }

  /// The onIncomingSms entry point the native receiver invokes.
  Future<dynamic> _handleIncoming(MethodCall call) async {
    if (call.method != 'onIncomingSms') {
      return null;
    }
    final arguments = call.arguments;
    if (arguments is Map) {
      try {
        _onMessage?.call(_recordFrom(arguments));
      } catch (_) {
        // One broken payload must not break the caller.
      }
    }
    return null;
  }
}
