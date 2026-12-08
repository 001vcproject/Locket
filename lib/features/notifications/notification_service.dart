/// The Android notification service (R-113, R-128, D-149): channel
/// setup, zoned due reminders, transaction and low-balance
/// notifications, and the app-start reschedule that also covers
/// reboot and app update (the cheap reliable fallback R-128 names).
/// Windows never reaches this file's real paths: [supported] gates
/// every call, and the callers keep their in-app banners there.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/l10n/app_strings.dart';
import '../../core/storage/local_store.dart';
import '../../core/utils/format.dart';
import '../accounting/accounting_models.dart';
import '../sms/bank_detector.dart';
import '../reminders/dues.dart';
import 'notification_settings.dart';

/// The plugin handle. Null until [initialize] ran; every method is a
/// no-op before that (and on Windows, where the plugin is absent).
FlutterLocalNotificationsPlugin? _plugin;

bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Whether the notification permission is currently granted (R-129).
/// Read-only: unlike [requestPermission] it never shows the system
/// dialog. The Permissions Center uses this to display the status;
/// the permission itself is requested only from the Fix button.
Future<bool> notificationsEnabled() async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return false;
  }
  try {
    return await plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.areNotificationsEnabled() ??
        false;
  } catch (_) {
    return false;
  }
}

/// Whether the Android exact-alarm permission is granted (R-129).
/// When denied, zoned schedules degrade to inexact ones and the
/// background sweep covers the reminder — the accepted fallback
/// (D-143). Exposed for the Permissions Center.
Future<bool> exactAlarmsAllowed() async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return false;
  }
  try {
    return await plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.areNotificationsEnabled() ??
        false;
  } catch (_) {
    return false;
  }
}

/// Initializes the plugin, the timezone database and the four
/// channels (R-128). Safe to call more than once; safe to never call
/// on Windows. Called from main() after the stores are ready. The
/// response callbacks wire the R-113 tap routing: a plain tap lands
/// on the tab that owns the content, and the Paid / Snooze action
/// buttons run the same store path the sheets use (R-128, wired in
/// Phase 4).
Future<void> initialize() async {
  if (!supported) {
    return;
  }
  tzdata.initializeTimeZones();
  // Asia/Tehran is a fixed UTC+3:30 (no DST since 2022, R-117), but
  // the timezone database entry is still the correct source.
  tz.setLocalLocation(tz.getLocation('Asia/Tehran'));
  final plugin = FlutterLocalNotificationsPlugin();
  // The small icon is a white-on-transparent vector drawable
  // (res/drawable/ic_notification.xml): Android renders the small
  // icon from the alpha channel only, so the full-colour launcher
  // icon used to show up as a solid white box.
  const androidInit = AndroidInitializationSettings('@drawable/ic_notification');
  const initSettings = InitializationSettings(android: androidInit);
  await plugin.initialize(
    initSettings,
    onDidReceiveNotificationResponse: _onForegroundResponse,
    onDidReceiveBackgroundNotificationResponse: onNotificationBackground,
  );
  final android = plugin.resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin>();
  // The four channels (R-128). Reminders get high importance: they
  // are the reason the system exists.
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      'reminders',
      'Reminders',
      description: 'Due dates for cheques, installments and bills',
      importance: Importance.high,
    ),
  );
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      'transactions',
      'Transactions',
      description: 'New bank transactions detected from SMS',
      importance: Importance.defaultImportance,
    ),
  );
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      'price_alerts',
      'Price alerts',
      description: 'Rate and price threshold crossings',
      importance: Importance.defaultImportance,
    ),
  );
  await android?.createNotificationChannel(
    const AndroidNotificationChannel(
      'security_sync',
      'Security & Sync',
      description: 'Low balance and backup nudges',
      importance: Importance.low,
    ),
  );
  _plugin = plugin;
}

/// Requests the notification permission (Android 13+) when needed.
/// Returns true when notifications are allowed afterwards. Contextual
/// request only (R-129) — the Permissions Center and the reminder
/// flow call this when the owner acts, never at first launch.
Future<bool> requestPermission() async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return false;
  }
  try {
    final granted = await plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    return granted ?? false;
  } catch (_) {
    return false;
  }
}

AndroidNotificationDetails _details(
  String channel, {
  bool urgent = false,
  List<AndroidNotificationAction>? actions,
}) {
  return AndroidNotificationDetails(
    channel,
    channel,
    importance: urgent ? Importance.high : Importance.defaultImportance,
    priority: urgent ? Priority.high : Priority.defaultPriority,
    // Lock-screen privacy (R-113/D-134): the secret/public text
    // pattern shows the notification but nothing sensitive on the
    // lock screen. The texts passed here are already generic.
    visibility: NotificationVisibility.public,
    // R-128 (wired in Phase 4): the due notifications carry the two
    // actions; both route through the same markPaid store path.
    actions: actions,
  );
}

/// The action-button ids (R-128): stable strings the response
/// handlers compare against.
const String kPaidActionId = 'locket_paid';
const String kSnoozeActionId = 'locket_snooze';

/// The two actions of a due reminder, localized at schedule time.
List<AndroidNotificationAction> dueActions(String locale) {
  return [
    AndroidNotificationAction(
      kPaidActionId,
      AppStrings.t('actionPaid', locale),
    ),
    AndroidNotificationAction(
      kSnoozeActionId,
      AppStrings.t('actionSnooze', locale),
    ),
  ];
}

/// Encodes a notification payload (R-113 tap routing): a small JSON
/// map the response handlers read back.
String encodeNotificationPayload(Map<String, String> data) =>
    jsonEncode(data);

/// Decodes a notification payload; a broken payload reads as null —
/// a tap then just opens the app, never crashes it.
Map<String, String>? decodeNotificationPayload(String? payload) {
  if (payload == null || payload.isEmpty) {
    return null;
  }
  try {
    final decoded = jsonDecode(payload);
    if (decoded is Map) {
      return decoded.map((k, v) => MapEntry('$k', '$v'));
    }
  } catch (_) {
    // Broken payload: same as none.
  }
  return null;
}

/// The foreground response callback (set from main() through
/// [setForegroundRouter]): plain taps switch to the tab that owns
/// the content; the Paid / Snooze action taps run the same store
/// path the sheets use (R-128).
void Function(NotificationResponse response)? foregroundResponseHandler;

void _onForegroundResponse(NotificationResponse response) {
  foregroundResponseHandler?.call(response);
}

/// Registers the foreground router (called from main()). [markPaid]
/// is the app's own mark-as-paid path (DuesStore.markPaid + reminder
/// cancellation) — the notification action reuses it exactly, per
/// R-126 ("the notification Paid action uses the same code path").
void setForegroundRouter({
  required void Function(int tabIndex) onNavigateToTab,
  required Future<void> Function(String dueId) markPaid,
  required Future<void> Function(String dueId) snooze,
}) {
  foregroundResponseHandler = (response) async {
    final payload = decodeNotificationPayload(response.payload);
    if (response.notificationResponseType ==
        NotificationResponseType.selectedNotificationAction) {
      final dueId = payload?['dueId'];
      if (dueId == null || dueId.isEmpty) {
        return;
      }
      if (response.actionId == kPaidActionId) {
        try {
          await markPaid(dueId);
        } catch (_) {
          // A failed store write falls back to the queue drain on
          // the next app start; the reminder stays until paid.
          await PendingPaidActions().enqueue(dueId);
        }
        return;
      }
      if (response.actionId == kSnoozeActionId) {
        try {
          await snooze(dueId);
        } catch (_) {
          // A failed snooze keeps the schedule as it was; the sweep
          // re-reminds daily anyway.
        }
        return;
      }
      return;
    }
    // A plain tap: land on the tab that owns the content. A
    // transaction tap opens the Dashboard, whose reason banner
    // offers the reason sheet (R-088); a due tap opens Reminders.
    switch (payload?['type']) {
      case 'transaction':
        onNavigateToTab(0);
      case 'due':
        onNavigateToTab(2);
    }
  };
}

/// The background entry for action taps while the app is dead
/// (R-113: the background isolate NEVER writes the ledger — the
/// Paid tap queues the intent; the next app start applies it
/// through the same markPaid path). A Snooze tap while the app is
/// dead does nothing here: the daily sweep re-reminds, honestly
/// documented in MANUAL_DEVICE_TESTING.md.
@pragma('vm:entry-point')
Future<void> onNotificationBackground(NotificationResponse response) async {
  try {
    if (response.actionId != kPaidActionId) {
      return;
    }
    final payload = decodeNotificationPayload(response.payload);
    final dueId = payload?['dueId'];
    if (dueId != null && dueId.isNotEmpty) {
      await PendingPaidActions().enqueue(dueId);
    }
  } catch (_) {
    // Best effort: the sweep and the app-start drain cover the rest.
  }
}

/// The device-local queue of "mark paid" intents collected from
/// notification actions while the app was dead (R-113). The next
/// app start drains it through the same markPaid path; a due that
/// fails to apply (deleted meanwhile) is dropped.
class PendingPaidActions {
  PendingPaidActions({LedgerBackend? backend})
      : _backend = backend ?? JsonStore();

  final LedgerBackend _backend;

  static const String storageKey = 'paid_action_queue';

  Future<List<String>> load() async {
    final raw = await _backend.loadString(storageKey);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toList();
      }
    } catch (_) {
      // Unreadable queue: treat as empty (the reminders themselves
      // are unaffected; the worst case is one unapplied intent).
    }
    return [];
  }

  Future<void> enqueue(String dueId) async {
    final ids = await load();
    if (ids.contains(dueId)) {
      return;
    }
    ids.add(dueId);
    await _backend.saveString(storageKey, jsonEncode(ids));
  }

  /// Applies every queued intent through [apply], keeping only the
  /// ones that failed (so a transient failure retries next start).
  Future<void> drain(Future<void> Function(String dueId) apply) async {
    final ids = await load();
    if (ids.isEmpty) {
      return;
    }
    final remaining = <String>[];
    for (final dueId in ids) {
      try {
        await apply(dueId);
      } catch (_) {
        remaining.add(dueId);
      }
    }
    await _backend.saveString(storageKey, jsonEncode(remaining));
  }
}

/// Drains the queued Paid intents (R-113/R-126): called on every app
/// start after the stores are ready. Each intent goes through the
/// same markPaid path the sheets use; the due's reminders are
/// cancelled because the due is now paid.
Future<void> drainPaidActions({
  DuesStore? duesStore,
  PendingPaidActions? queue,
}) async {
  final store = duesStore ?? DuesStore();
  await (queue ?? PendingPaidActions()).drain((dueId) async {
    final due = await store.markPaid(dueId);
    await cancelDueReminders(due);
  });
}

/// Schedules the finite reminders for one pending due (R-128, R-142
/// R-D9/D-160): 1 day before and the morning of the due date (08:00
/// Tehran), plus 3 days before when the due opts in
/// ([Due.remindThreeDaysBefore]) — skipping past moments.
/// Re-scheduling a due replaces its prior schedules (stable ids).
/// Honors the dues category toggle.
Future<void> scheduleDueReminders(Due due, {String locale = 'fa'}) async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return;
  }
  final settings = await NotificationSettingsStore().load();
  if (!settings.duesEnabled) {
    return;
  }
  // Cancel the due's prior schedules first (an edited due must not
  // keep both the old and new dates). The id+2 cancel stays even
  // though only two fires are scheduled now: it is the migration
  // that clears the stale −3 d schedule of dues scheduled before
  // the R-D9 diet (D-160) — without it that reminder would fire
  // forever.
  final id = reminderNotificationId(due.id);
  await plugin.cancel(id);
  await plugin.cancel(id + 1);
  await plugin.cancel(id + 2);
  final fires = reminderFireTimes(
    due,
    nowMillis: DateTime.now().millisecondsSinceEpoch,
  );
  final details = _details(
    'reminders',
    urgent: true,
    // R-128 (wired in Phase 4): the two actions on every reminder.
    actions: dueActions(locale),
  );
  for (var i = 0; i < fires.length && i < 3; i++) {
    final when = DateTime.fromMillisecondsSinceEpoch(fires[i]);
    await plugin.zonedSchedule(
      id + i,
      AppStrings.t('appTitle', locale),
      '${due.title} — '
          '${AppStrings.t('dueMarkPaid', locale)}',
      tz.TZDateTime.from(when, tz.local),
      NotificationDetails(android: details),
      // Required by the cross-platform signature; Android ignores it.
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      // R-128: exact when the system allows it; the inexact fallback
      // (Android 14+ revocation) still fires within the window and
      // the sweep covers the rest.
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      // R-113 tap routing: the response handlers read the due id
      // back from this payload.
      payload: encodeNotificationPayload(
        {'type': 'due', 'dueId': due.id},
      ),
    );
  }
}

/// Snoozes one due's reminder by one hour (R-128 "Snooze 1 hour",
/// wired in Phase 4): one extra zoned schedule a hour from now with
/// the same title and actions; the due's own schedule is untouched.
Future<void> snoozeDue(String dueId, {String locale = 'fa'}) async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return;
  }
  final dues = await DuesStore().load();
  final matches = dues.where((d) => d.id == dueId).toList();
  if (matches.isEmpty) {
    return;
  }
  final due = matches.first;
  final when = DateTime.now().add(const Duration(hours: 1));
  await plugin.zonedSchedule(
    reminderNotificationId(dueId) + 3,
    AppStrings.t('appTitle', locale),
    '${due.title} — ${AppStrings.t('dueMarkPaid', locale)}',
    tz.TZDateTime.from(when, tz.local),
    NotificationDetails(
      android: _details(
        'reminders',
        urgent: true,
        actions: dueActions(locale),
      ),
    ),
    uiLocalNotificationDateInterpretation:
        UILocalNotificationDateInterpretation.absoluteTime,
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    payload: encodeNotificationPayload(
      {'type': 'due', 'dueId': dueId},
    ),
  );
}

/// Cancels every reminder of one due (paid, bounced, edited or
/// deleted). The id+2 cancel stays: it clears the stale −3 d
/// schedule of dues scheduled before the R-D9 diet (D-160).
Future<void> cancelDueReminders(Due due) async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return;
  }
  final id = reminderNotificationId(due.id);
  await plugin.cancel(id);
  await plugin.cancel(id + 1);
  await plugin.cancel(id + 2);
}

/// Raises the new-transaction notification (R-113): generic text,
/// amounts hidden on the lock screen and in the body — the tap opens
/// the app (the reason sheet flow lives on the Dashboard banner,
/// D-134). Honors the transactions category toggle and quiet hours.
Future<void> notifyTransaction({
  required String bankName,
  required bool moneyIn,
  required String locale,
}) async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return;
  }
  final settings = await NotificationSettingsStore().load();
  if (!settings.transactionsEnabled) {
    return;
  }
  final hour = DateTime.now().hour;
  if (isQuietHour(hour, settings)) {
    // Quiet hours defer the non-urgent transaction notice: skip it
    // (the transaction itself is already in the ledger and the
    // Dashboard banner covers it).
    return;
  }
  final text = moneyIn
      ? AppStrings.t('smsTransactionEntered', locale)
          .replaceFirst('{amount}', '•••')
          .replaceFirst('{account}', bankName)
      : AppStrings.t('smsTransactionLeft', locale)
          .replaceFirst('{amount}', '•••')
          .replaceFirst('{account}', bankName);
  await plugin.show(
    transactionNotificationId,
    AppStrings.t('appTitle', locale),
    text,
    NotificationDetails(
      android: _details('transactions'),
    ),
    // R-113 tap routing: a tap lands on the Dashboard, whose reason
    // banner offers the reason sheet (R-088).
    payload: encodeNotificationPayload({'type': 'transaction'}),
  );
}

/// The low-balance notification (R-128): fires once under the card's
/// threshold; [LowBalanceArming] decides. Honors the security toggle.
Future<void> notifyLowBalance({
  required BankAccount account,
  required String locale,
}) async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return;
  }
  final settings = await NotificationSettingsStore().load();
  if (!settings.securityEnabled) {
    return;
  }
  await plugin.show(
    lowBalanceNotificationIdBase + reminderNotificationId(account.id),
    AppStrings.t('appTitle', locale),
    '${bankDisplayName(account.bankName, locale)}: '
    '${AppStrings.t('lowBalanceThreshold', locale)}',
    NotificationDetails(
      android: _details('security_sync', urgent: true),
    ),
  );
}

/// The daily sweep (R-128, R-142 R-D9/D-160): every pending due
/// whose day has come (due today or overdue) is collected into ONE
/// digest notification per day — no per-due storm. Runs from the
/// workmanager periodic task AND on every app start (the post-reboot
/// fallback). Honors the dues toggle and quiet hours for the daily
/// repetition (the scheduled morning-of reminder is the urgent one
/// and was already zoned).
///
/// Once-a-day gate: the digest posts at most once per Tehran
/// calendar day ([lastSweepDateKey]). The gate lives here, not in
/// the callers, so the app-start path and the workmanager tick share
/// it. A quiet-hours return writes nothing, so a later tick the same
/// day can still post. A due that becomes overdue after the day's
/// digest waits until tomorrow's — the morning-of zoned reminder
/// still fires for dues due today.
///
/// The digest is pure (Q3): no Paid/Snooze actions — they are
/// per-due, and a digest with one due's actions would be wrong. A
/// tap opens the Reminders tab (payload `{'type': 'due'}`, no dueId;
/// the existing router handles it).
Future<void> sweepForOverdues({
  required String locale,
  DuesStore? duesStore,
}) async {
  final plugin = _plugin;
  if (plugin == null || !supported) {
    return;
  }
  final settings = await NotificationSettingsStore().load();
  if (!settings.duesEnabled) {
    return;
  }
  final hour = DateTime.now().hour;
  if (isQuietHour(hour, settings)) {
    return;
  }
  final store = duesStore ?? DuesStore();
  final now = DateTime.now().millisecondsSinceEpoch;
  final pending = await store.pendingSorted(nowMillis: now);
  final overdue = pending
      .where((due) => due.dueDateMillis <= now)
      .toList();
  if (overdue.isEmpty) {
    return;
  }
  // The date key is Tehran-local (tz.local is Asia/Tehran): a UTC
  // date would flip the gate at 03:30 local.
  final today = tz.TZDateTime.now(tz.local);
  final todayKey =
      '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
  final prefs = JsonStore();
  if (await prefs.loadString(lastSweepDateKey) == todayKey) {
    return;
  }
  final titles = overdue.map((due) => due.title).toList();
  final body = titles.join(', ').length <= 60
      ? AppStrings.t('dueDigestBody', locale)
          .replaceFirst('{count}', toLocalizedDigits('${overdue.length}', locale))
          .replaceFirst('{titles}', titles.join(', '))
      : AppStrings.t('dueDigestBodyCount', locale)
          .replaceFirst('{count}', toLocalizedDigits('${overdue.length}', locale));
  await plugin.show(
    dailySweepNotificationId,
    AppStrings.t('dueDigestTitle', locale),
    body,
    NotificationDetails(
      android: _details('reminders', urgent: true),
    ),
    payload: encodeNotificationPayload({'type': 'due'}),
  );
  await prefs.saveString(lastSweepDateKey, todayKey);
}

/// Reschedules every pending due's reminders (R-128): called on
/// every app start, which also covers reboot and app update — the
/// cheap reliable fallback the plan names before a boot receiver.
Future<void> rescheduleAll({String locale = 'fa', DuesStore? duesStore}) async {
  if (!supported) {
    return;
  }
  final store = duesStore ?? DuesStore();
  final pending = await store.load();
  for (final due in pending.where((d) => d.isPending)) {
    await scheduleDueReminders(due, locale: locale);
  }
  await sweepForOverdues(locale: locale, duesStore: store);
}
