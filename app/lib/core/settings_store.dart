import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';

import 'app_lock.dart' show SecureKeyValueStore;
import 'db/database.dart';
import 'settings.dart';

/// Persistence for the settings notifiers (step 4.5).
///
/// Canonical store is the encrypted database `app_settings` table:
/// settings survive restart, travel inside encrypted backups and
/// can sync later. The database only opens after PIN/fingerprint
/// unlock, so appearance (reduce transparency/motion, text size)
/// and hide-amounts are additionally mirrored to platform secure
/// storage and loaded in main() before the first frame, letting the
/// lock page itself honor them. PIN length, fingerprint and
/// auto-lock already persist in secure storage (steps 4.2-4.3) and
/// are not duplicated here.
///
/// Lifecycle: [loadAppearance] at startup, [attach] right after
/// unlock opens the database (loads values, seeds missing keys,
/// then writes every change), [detach] before the database closes
/// on lock. [reload] re-reads after a backup restore.
class SettingsPersistence {
  SettingsPersistence._();

  static const _mirrorPrefix = 'locket.settings.';
  static const _clipboardOptions = ['۱۰ ثانیه', '۳۰ ثانیه', '۶۰ ثانیه'];
  static const _textScaleOptions = [100, 130, 160, 200];

  static LocketDatabase? _db;
  static SecureKeyValueStore? _mirror;
  static bool _applying = false;
  static bool _listening = false;
  static final List<Future<void>> _pending = [];

  /// key -> (notifier, encode, decode-and-apply, mirrored)
  static final Map<String, _Setting> _settings = {
    'hide_amounts': _bool(hideAmountsSetting, mirrored: true),
    'reduce_transparency': _bool(reduceTransparencySetting, mirrored: true),
    'reduce_motion': _bool(reduceMotionSetting, mirrored: true),
    'text_scale_percent': _Setting(
      notifier: textScalePercentSetting,
      mirrored: true,
      encode: () => textScalePercentSetting.value?.toString(),
      apply: (raw) {
        final value = raw == null ? null : int.tryParse(raw);
        if (value == null || _textScaleOptions.contains(value)) {
          textScalePercentSetting.value = value;
        }
      },
    ),
    'category_suggest': _bool(categorySuggestSetting),
    'transfer_detect': _bool(transferDetectSetting),
    'silent_notifications': _bool(silentNotificationsSetting),
    'sms_tracking': _bool(smsTrackingSetting),
    'auto_sync': _bool(autoSyncSetting),
    'wifi_only': _bool(wifiOnlySetting),
    'offline_simulation': _bool(offlineSimulationSetting),
    'clipboard_clear': _Setting(
      notifier: clipboardClearSetting,
      mirrored: false,
      encode: () => clipboardClearSetting.value,
      apply: (raw) {
        if (raw != null && _clipboardOptions.contains(raw)) {
          clipboardClearSetting.value = raw;
        }
      },
    ),
  };

  static _Setting _bool(ValueNotifier<bool> notifier, {bool mirrored = false}) {
    return _Setting(
      notifier: notifier,
      mirrored: mirrored,
      encode: () => notifier.value.toString(),
      apply: (raw) {
        if (raw == 'true' || raw == 'false') {
          notifier.value = raw == 'true';
        }
      },
    );
  }

  /// Startup: apply mirrored appearance/hide-amounts before the
  /// first frame. A missing or unreadable mirror leaves defaults;
  /// the database values win once unlocked.
  static Future<void> loadAppearance(SecureKeyValueStore mirror) async {
    _mirror = mirror;
    _ensureListening();
    _applying = true;
    try {
      // Step 10.2: mirrored reads in parallel -- first frame
      // waited on four sequential secure-storage reads.
      final mirrored = [
        for (final entry in _settings.entries)
          if (entry.value.mirrored) entry,
      ];
      final values = await Future.wait([
        for (final entry in mirrored) mirror.read('$_mirrorPrefix${entry.key}'),
      ]);
      for (var i = 0; i < mirrored.length; i++) {
        mirrored[i].value.apply(values[i]);
      }
    } finally {
      _applying = false;
    }
  }

  /// After unlock: load database values over the mirror/defaults,
  /// seed keys the database does not have yet with current values,
  /// and persist every later change.
  static Future<void> attach(LocketDatabase db) async {
    _ensureListening();
    _db = db;
    await _loadFromDb(seedMissing: true);
  }

  /// Re-read after a backup restore replaced table contents.
  static Future<void> reload() async {
    if (_db == null) return;
    await _loadFromDb(seedMissing: false);
    // Keep the pre-unlock mirror in step with restored values.
    for (final entry in _settings.entries) {
      if (entry.value.mirrored) _writeMirror(entry.key, entry.value);
    }
    await flush();
  }

  /// Before locking/closing the database. Change listeners stay
  /// registered but write nowhere until the next [attach]; the
  /// mirror still updates so appearance survives.
  static void detach() => _db = null;

  /// Awaits queued writes (tests, and before lock if needed).
  static Future<void> flush() async {
    while (_pending.isNotEmpty) {
      final pending = List<Future<void>>.of(_pending);
      _pending.clear();
      await Future.wait(pending);
    }
  }

  /// Test hook: forget database/mirror between cases.
  @visibleForTesting
  static void resetForTest() {
    _db = null;
    _mirror = null;
    _pending.clear();
  }

  static Future<void> _loadFromDb({required bool seedMissing}) async {
    final db = _db!;
    final rows = await db.select(db.appSettings).get();
    final stored = {for (final row in rows) row.settingKey: row.value};
    _applying = true;
    try {
      for (final entry in _settings.entries) {
        if (stored.containsKey(entry.key)) {
          entry.value.apply(stored[entry.key]);
        }
      }
    } finally {
      _applying = false;
    }
    if (seedMissing) {
      for (final entry in _settings.entries) {
        if (!stored.containsKey(entry.key)) {
          final encoded = entry.value.encode();
          if (encoded != null) {
            await _writeDb(entry.key, encoded, seed: true);
          }
        }
      }
    }
  }

  static void _ensureListening() {
    if (_listening) return;
    _listening = true;
    for (final entry in _settings.entries) {
      entry.value.notifier.addListener(() => _onChanged(entry.key));
    }
  }

  static void _onChanged(String key) {
    if (_applying) return;
    final setting = _settings[key]!;
    final encoded = setting.encode();
    if (setting.mirrored) _writeMirror(key, setting);
    if (_db != null && encoded != null) {
      _track(_writeDb(key, encoded));
    }
  }

  static void _writeMirror(String key, _Setting setting) {
    final mirror = _mirror;
    if (mirror == null) return;
    final encoded = setting.encode();
    _track(
      encoded == null
          ? mirror.delete('$_mirrorPrefix$key')
          : mirror.write('$_mirrorPrefix$key', encoded),
    );
  }

  static Future<void> _writeDb(
    String key,
    String value, {
    bool seed = false,
  }) async {
    final db = _db;
    if (db == null) return;
    // Seeded defaults carry a fixed past stamp (step 8.4) so a
    // fresh second device never outranks the owner's real
    // settings in sync conflict resolution.
    final now = seed ? DateTime.utc(2020) : DateTime.now().toUtc();
    final existing = await (db.select(
      db.appSettings,
    )..where((t) => t.settingKey.equals(key))).getSingleOrNull();
    if (existing == null) {
      await db
          .into(db.appSettings)
          .insert(
            AppSettingsCompanion.insert(
              id: 'setting:$key',
              settingKey: key,
              value: value,
              createdAt: now,
              updatedAt: now,
            ),
          );
    } else {
      await (db.update(
        db.appSettings,
      )..where((t) => t.settingKey.equals(key))).write(
        AppSettingsCompanion(
          value: Value(value),
          updatedAt: Value(now),
          deletedAt: const Value(null),
        ),
      );
    }
  }

  static void _track(Future<void> write) {
    // A failed settings write must not crash the UI; the in-memory
    // value still applies for the session and the next change
    // retries the write.
    _pending.add(write.catchError((Object _) {}));
  }
}

class _Setting {
  const _Setting({
    required this.notifier,
    required this.mirrored,
    required this.encode,
    required this.apply,
  });

  final ValueNotifier<Object?> notifier;
  final bool mirrored;
  final String? Function() encode;
  final void Function(String? raw) apply;
}
