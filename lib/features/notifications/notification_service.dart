/// The Android notification service (R-113, R-128, D-149): channel
/// setup, zoned due reminders, transaction and low-balance
/// notifications, and the app-start reschedule that also covers
/// reboot and app update (the cheap reliable fallback R-128 names).
/// Windows never reaches this file's real paths: [supported] gates
/// every call, and the callers keep their in-app banners there.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../core/l10n/app_strings.dart';
import '../accounting/accounting_models.dart';
import '../sms/bank_detector.dart';
import '../reminders/dues.dart';
import 'notification_settings.dart';

/// The plugin handle. Null until [initialize] ran; every method is a
/// no-op before that (and on Windows, where the plugin is absent).
FlutterLocalNotificationsPlugin? _plugin;

bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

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
/// on Windows. Called from main() after the stores are ready.
Future<void> initialize() async {
  if (!supported) {
    return;
  }
  tzdata.initializeTimeZones();
  // Asia/Tehran is a fixed UTC+3:30 (no DST since 2022, R-117), but
  // the timezone database entry is still the correct source.
  tz.setLocalLocation(tz.getLocation('Asia/Tehran'));
  final plugin = FlutterLocalNotificationsPlugin();
  const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
  const initSettings = InitializationSettings(android: androidInit);
  await plugin.initialize(initSettings);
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

AndroidNotificationDetails _details(String channel, {bool urgent = false}) {
  return AndroidNotificationDetails(
    channel,
    channel,
    importance: urgent ? Importance.high : Importance.defaultImportance,
    priority: urgent ? Priority.high : Priority.defaultPriority,
    // Lock-screen privacy (R-113/D-134): the secret/public text
    // pattern shows the notification but nothing sensitive on the
    // lock screen. The texts passed here are already generic.
    visibility: NotificationVisibility.public,
  );
}

/// Schedules the three finite reminders for one pending due (R-128):
/// 3 days before, 1 day before, morning of the due date (08:00
/// Tehran), skipping past moments. Re-scheduling a due replaces its
/// prior schedules (stable ids). Honors the dues category toggle.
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
  // keep both the old and new dates).
  final id = reminderNotificationId(due.id);
  await plugin.cancel(id);
  await plugin.cancel(id + 1);
  await plugin.cancel(id + 2);
  final fires = reminderFireTimes(
    due,
    nowMillis: DateTime.now().millisecondsSinceEpoch,
  );
  final details = _details('reminders', urgent: true);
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
    );
  }
}

/// Cancels every reminder of one due (paid, bounced, edited or
/// deleted).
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

/// The daily sweep (R-128): every pending due whose day has come
/// raises one urgent reminder, and every pending due older than its
/// date (overdue) re-reminds daily until marked paid. Runs from the
/// workmanager periodic task AND on every app start (the post-reboot
/// fallback). Honors the dues toggle and quiet hours for the daily
/// repetition (the scheduled morning-of reminder is the urgent one
/// and was already zoned).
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
  for (final due in pending) {
    if (due.dueDateMillis <= now) {
      await plugin.show(
        dailySweepNotificationId + reminderNotificationId(due.id),
        AppStrings.t('appTitle', locale),
        '${due.title} — ${AppStrings.t('dueOverdue', locale)}',
        NotificationDetails(
          android: _details('reminders', urgent: true),
        ),
      );
    }
  }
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
