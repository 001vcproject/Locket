import 'dart:io';

import 'package:another_telephony/telephony.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'sms_models.dart';

/// The only file that imports another_telephony (and permission_handler).
/// Every call is guarded with an Android check and try/catch, so Windows
/// never crashes and a missing plugin never crashes the app. On
/// non-Android, [readInbox] returns an empty list and [startListening]
/// does nothing.
///
/// Permission model: the app declares READ_SMS and RECEIVE_SMS in the
/// manifest and requests the permission_handler SMS permission group
/// (Permission.sms). On Android that group requests every SMS
/// permission declared in the manifest, so both READ_SMS (inbox
/// reading) and RECEIVE_SMS (live incoming broadcast delivery) are
/// requested together. The reported status is the strictest of the
/// group, so a partial grant is surfaced as "permission needed".
class SmsService {
  bool _listening = false;

  /// True only on Android, where SMS reading exists.
  bool get supportsSms => Platform.isAndroid;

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
  /// The 500 cap is applied after the fetch, not in the query: the
  /// plugin's [Telephony.getInboxSms] takes columns, a filter and a
  /// sort order, but no limit, so a very large inbox is fully
  /// materialized by the plugin first and only then truncated
  /// (R-096 S-N05). That plugin-level cost is accepted: the query
  /// asks for the four default columns only, the inbox is a
  /// single-owner phone inbox, and the read runs when the Bank
  /// Accounts page opens, not on a timer.
  Future<List<SmsRecord>> readInbox({int limit = 500}) async {
    if (!supportsSms) {
      return [];
    }
    try {
      final messages = await Telephony.instance.getInboxSms(
        sortOrder: [OrderBy(SmsColumn.DATE, sort: Sort.DESC)],
      );
      final records = <SmsRecord>[];
      for (final message in messages) {
        records.add(
          SmsRecord(
            sender: message.address ?? '',
            body: message.body ?? '',
            dateMillis: message.date ?? 0,
          ),
        );
        if (records.length >= limit) {
          break;
        }
      }
      return records;
    } catch (_) {
      return [];
    }
  }

  /// Starts listening for incoming SMS. The foreground handler delivers
  /// each message to [onMessage]. The background handler only records
  /// the sender and date (see [smsBackgroundMessageHandler]); the
  /// reliable path is the foreground inbox re-scan when the Bank
  /// Accounts page opens, which picks up every message received while
  /// the app was closed. Listening is best-effort and guarded.
  void startListening({required void Function(SmsRecord) onMessage}) {
    if (!supportsSms || _listening) {
      return;
    }
    try {
      _listening = true;
      Telephony.instance.listenIncomingSms(
        onNewMessage: (SmsMessage message) {
          onMessage(
            SmsRecord(
              sender: message.address ?? '',
              body: message.body ?? '',
              dateMillis: message.date ??
                  DateTime.now().millisecondsSinceEpoch,
            ),
          );
        },
        onBackgroundMessage: smsBackgroundMessageHandler,
      );
    } catch (_) {
      _listening = false;
    }
  }
}

/// Top-level background SMS handler, as the plugin requires.
///
/// Background execution on Android is best-effort: the system may kill
/// long work, and the full ledger logic cannot run safely here, so this
/// handler deliberately does NOT write ledger documents. It only records
/// the sender and date of the message in a small pending list. The
/// message itself stays in the inbox, and the foreground re-scan on
/// opening the Bank Accounts page applies it through the ledger.
/// Everything is guarded so a failure here never crashes the app.
@pragma('vm:entry-point')
Future<void> smsBackgroundMessageHandler(SmsMessage message) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final pending = prefs.getStringList('pending_sms') ?? [];
    pending.add('${message.address ?? ''}|${message.date ?? 0}');
    final trimmed =
        pending.length > 50 ? pending.sublist(pending.length - 50) : pending;
    await prefs.setStringList('pending_sms', trimmed);
  } catch (_) {
    // Background work is best-effort; the foreground re-scan covers it.
  }
}
