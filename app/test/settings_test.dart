import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/settings.dart';
import 'package:locket/core/settings_store.dart';
import 'package:path/path.dart' as p;

void _resetSettings() {
  hideAmountsSetting.value = false;
  reduceTransparencySetting.value = false;
  reduceMotionSetting.value = false;
  textScalePercentSetting.value = null;
  categorySuggestSetting.value = true;
  transferDetectSetting.value = true;
  silentNotificationsSetting.value = true;
  autoSyncSetting.value = true;
  wifiOnlySetting.value = false;
  offlineSimulationSetting.value = false;
  clipboardClearSetting.value = '۳۰ ثانیه';
}

void main() {
  setUp(() {
    SettingsPersistence.resetForTest();
    _resetSettings();
  });
  tearDown(() async {
    await SettingsPersistence.flush();
    SettingsPersistence.resetForTest();
    _resetSettings();
  });

  test('settings survive an encrypted database restart', () async {
    final dir = await Directory.systemTemp.createTemp('locket_settings');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'locket.db'));
    const passphrase = 'test-only-settings-key';

    var db = LocketDatabase(encryptedExecutor(file, passphrase));
    await SettingsPersistence.attach(db);
    hideAmountsSetting.value = true;
    reduceTransparencySetting.value = true;
    reduceMotionSetting.value = true;
    textScalePercentSetting.value = 160;
    categorySuggestSetting.value = false;
    transferDetectSetting.value = false;
    silentNotificationsSetting.value = false;
    autoSyncSetting.value = false;
    wifiOnlySetting.value = true;
    offlineSimulationSetting.value = true;
    clipboardClearSetting.value = '۶۰ ثانیه';
    await SettingsPersistence.flush();
    SettingsPersistence.detach();
    await db.close();

    // Simulate a fresh process: defaults in memory, then reopen.
    _resetSettings();
    db = LocketDatabase(encryptedExecutor(file, passphrase));
    await SettingsPersistence.attach(db);
    expect(hideAmountsSetting.value, isTrue);
    expect(reduceTransparencySetting.value, isTrue);
    expect(reduceMotionSetting.value, isTrue);
    expect(textScalePercentSetting.value, 160);
    expect(categorySuggestSetting.value, isFalse);
    expect(transferDetectSetting.value, isFalse);
    expect(silentNotificationsSetting.value, isFalse);
    expect(autoSyncSetting.value, isFalse);
    expect(wifiOnlySetting.value, isTrue);
    expect(offlineSimulationSetting.value, isTrue);
    expect(clipboardClearSetting.value, '۶۰ ثانیه');
    SettingsPersistence.detach();
    await db.close();
  });

  test('appearance mirror loads before unlock and follows changes', () async {
    final mirror = MemorySecureStore({
      'locket.settings.reduce_motion': 'true',
      'locket.settings.text_scale_percent': '130',
      'locket.settings.hide_amounts': 'true',
    });
    await SettingsPersistence.loadAppearance(mirror);
    expect(reduceMotionSetting.value, isTrue);
    expect(textScalePercentSetting.value, 130);
    expect(hideAmountsSetting.value, isTrue);

    reduceTransparencySetting.value = true;
    textScalePercentSetting.value = null;
    await SettingsPersistence.flush();
    expect(mirror.values['locket.settings.reduce_transparency'], 'true');
    expect(
      mirror.values.containsKey('locket.settings.text_scale_percent'),
      isFalse,
    );
  });

  test('invalid stored values are ignored, defaults stay', () async {
    final db = LocketDatabase.memory();
    final now = DateTime.utc(2026, 12, 24);
    for (final (key, value) in [
      ('reduce_motion', 'yes'),
      ('text_scale_percent', '999'),
      ('clipboard_clear', 'هرگز'),
    ]) {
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
    }
    await SettingsPersistence.attach(db);
    expect(reduceMotionSetting.value, isFalse);
    expect(textScalePercentSetting.value, isNull);
    expect(clipboardClearSetting.value, '۳۰ ثانیه');
    SettingsPersistence.detach();
    await db.close();
  });

  test('schema v1 database migrates to v6 keeping its data', () async {
    final dir = await Directory.systemTemp.createTemp('locket_migrate');
    addTearDown(() => dir.delete(recursive: true));
    final file = File(p.join(dir.path, 'locket.db'));
    const passphrase = 'test-only-migrate-key';

    var db = LocketDatabase(encryptedExecutor(file, passphrase));
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'probe',
            value: 'kept',
            updatedAt: DateTime.utc(2026, 12, 24),
          ),
        );
    // Roll the file back to a v1 shape: no settings table.
    await db.customStatement('DROP TABLE app_settings;');
    await db.customStatement('PRAGMA user_version = 1;');
    await db.close();

    db = LocketDatabase(encryptedExecutor(file, passphrase));
    expect(await db.schemaVersionQuery(), 17);
    final meta = await db.select(db.appMeta).getSingle();
    expect(meta.value, 'kept');
    expect(await db.select(db.appSettings).get(), isEmpty);
    await db.close();
  });
}
