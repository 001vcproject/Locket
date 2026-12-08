/// The notification system (R-113, R-128, D-149): Android system
/// notifications through flutter_local_notifications, scheduled with
/// the timezone database (Asia/Tehran, no DST since 2022). Windows
/// has no implementation: every method is a no-op there and the app
/// keeps its in-app banners plus the overdue badge (R-113).
///
/// Channels (R-128): Reminders (high importance), Transactions,
/// Price alerts, Security & Sync.
///
/// Scheduling rules (R-128): a due reminds 3 days before, 1 day
/// before and on the morning of the due date (finite, zoned), and
/// then DAILY until marked paid — the daily repetition is the
/// background sweep's job ([sweepForOverdues], run by workmanager and
/// on every app start, which is the reliable post-reboot fallback
/// per R-128). A new bank SMS transaction raises a transaction
/// notification with a generic lock-screen text (amounts hidden,
/// R-113/D-134). The low-balance alert fires once under the card's
/// threshold and re-arms only after the balance goes back above it.
/// Per-category on/off and quiet hours live in device-local settings
/// that never synchronize.
library;

import 'dart:convert';

import '../../core/storage/local_store.dart';
import '../accounting/accounting_models.dart';

/// Per-category notification settings (R-128): device-local, never
/// synchronized. No master switch — the OS permission is the switch.
class NotificationSettings {
  const NotificationSettings({
    this.duesEnabled = true,
    this.transactionsEnabled = true,
    this.priceAlertsEnabled = true,
    this.securityEnabled = true,
    this.quietStartHour = 22,
    this.quietEndHour = 7,
  });

  final bool duesEnabled;
  final bool transactionsEnabled;
  final bool priceAlertsEnabled;
  final bool securityEnabled;

  /// Quiet hours (R-128): notifications for non-urgent categories
  /// inside [quietStartHour, quietEndHour) are deferred to the end of
  /// the window. Due-date-morning reminders still fire: they are the
  /// urgent category.
  final int quietStartHour;
  final int quietEndHour;

  Map<String, dynamic> toJson() => {
        'duesEnabled': duesEnabled,
        'transactionsEnabled': transactionsEnabled,
        'priceAlertsEnabled': priceAlertsEnabled,
        'securityEnabled': securityEnabled,
        'quietStartHour': quietStartHour,
        'quietEndHour': quietEndHour,
      };

  factory NotificationSettings.fromJson(Map<String, dynamic> json) {
    return NotificationSettings(
      duesEnabled: json['duesEnabled'] as bool? ?? true,
      transactionsEnabled: json['transactionsEnabled'] as bool? ?? true,
      priceAlertsEnabled: json['priceAlertsEnabled'] as bool? ?? true,
      securityEnabled: json['securityEnabled'] as bool? ?? true,
      quietStartHour: (json['quietStartHour'] as num?)?.toInt() ?? 22,
      quietEndHour: (json['quietEndHour'] as num?)?.toInt() ?? 7,
    );
  }

  NotificationSettings copyWith({
    bool? duesEnabled,
    bool? transactionsEnabled,
    bool? priceAlertsEnabled,
    bool? securityEnabled,
    int? quietStartHour,
    int? quietEndHour,
  }) {
    return NotificationSettings(
      duesEnabled: duesEnabled ?? this.duesEnabled,
      transactionsEnabled:
          transactionsEnabled ?? this.transactionsEnabled,
      priceAlertsEnabled: priceAlertsEnabled ?? this.priceAlertsEnabled,
      securityEnabled: securityEnabled ?? this.securityEnabled,
      quietStartHour: quietStartHour ?? this.quietStartHour,
      quietEndHour: quietEndHour ?? this.quietEndHour,
    );
  }
}

/// The settings store: device-local JSON under `notification_settings`.
class NotificationSettingsStore {
  NotificationSettingsStore({LedgerBackend? backend})
      : _backend = backend ?? JsonStore();

  final LedgerBackend _backend;

  static const String storageKey = 'notification_settings';

  Future<NotificationSettings> load() async {
    final raw = await _backend.loadString(storageKey);
    if (raw == null || raw.isEmpty) {
      return const NotificationSettings();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return const NotificationSettings();
      }
      return NotificationSettings.fromJson(decoded);
    } catch (_) {
      // Unreadable settings fall back to the defaults: the
      // notifications keep working, the next save rewrites them.
      return const NotificationSettings();
    }
  }

  Future<void> save(NotificationSettings settings) async {
    await _backend.saveString(
      storageKey,
      jsonEncode(settings.toJson()),
    );
  }
}

/// The low-balance re-arm state (R-128): a card whose alert already
/// fired stays silent until its balance goes back above the
/// threshold. Device-local, one key.
class LowBalanceArming {
  LowBalanceArming({LedgerBackend? backend})
      : _backend = backend ?? JsonStore();

  final LedgerBackend _backend;

  static const String storageKey = 'low_balance_fired';

  Future<Set<String>> _fired() async {
    final raw = await _backend.loadString(storageKey);
    if (raw == null || raw.isEmpty) {
      return {};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded.whereType<String>().toSet();
      }
    } catch (_) {
      // Unreadable state: treat as none fired (an alert may repeat
      // once after a corrupt write; acceptable and rare).
    }
    return {};
  }

  Future<void> _save(Set<String> fired) async {
    await _backend.saveString(storageKey, jsonEncode(fired.toList()));
  }

  /// Evaluates one account against its threshold (R-128, D-143):
  /// fires once when the balance drops under it, re-arms only after
  /// the balance goes back above. Returns true when the caller
  /// should raise the notification.
  Future<bool> shouldFire(BankAccount account) async {
    final threshold = lowBalanceThresholdFor(account);
    final under = account.balanceToman < threshold;
    final fired = await _fired();
    if (under) {
      if (fired.contains(account.id)) {
        return false;
      }
      fired.add(account.id);
      await _save(fired);
      return true;
    }
    // Above the threshold: re-arm.
    if (fired.remove(account.id)) {
      await _save(fired);
    }
    return false;
  }
}

/// True when [hour] falls inside the quiet window (R-128). The
/// window may wrap midnight (22 -> 7).
bool isQuietHour(int hour, NotificationSettings settings) {
  final start = settings.quietStartHour;
  final end = settings.quietEndHour;
  if (start == end) {
    return false;
  }
  if (start < end) {
    return hour >= start && hour < end;
  }
  return hour >= start || hour < end;
}

/// The id for a scheduled reminder of one due. Stable across
/// reschedules, so re-scheduling replaces instead of duplicating.
int reminderNotificationId(String dueId) {
  // flutter_local_notifications takes an int id; fold the due id's
  // characters into a stable 31-bit value.
  var hash = 0;
  for (final code in dueId.codeUnits) {
    hash = (hash * 31 + code) & 0x7FFFFFFF;
  }
  return hash;
}

/// The daily sweep id (one per day, replaceable).
const int dailySweepNotificationId = 42000001;

/// The device-local key for the last day the sweep posted (R-142
/// R-D9, D-160): a Tehran calendar date, `yyyy-MM-dd`, through the
/// same JsonStore preference pattern. The gate lives inside
/// [sweepForOverdues], so both the app-start path and the workmanager
/// tick share it.
const String lastSweepDateKey = 'last_sweep_date';
const int transactionNotificationId = 42000002;
const int lowBalanceNotificationIdBase = 42000010;
