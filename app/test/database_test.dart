import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

void main() {
  late Directory dir;
  late File dbFile;
  // Throwaway test passphrase only; production key is injected in step 4.2.
  const passphrase = "test-only-key-'quoted'";

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('locket_db_test');
    dbFile = File(p.join(dir.path, 'locket.db'));
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('opens, writes, closes and reopens an encrypted database', () async {
    final db = LocketDatabase(encryptedExecutor(dbFile, passphrase));
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'probe',
            value: 'plain-probe-value',
            updatedAt: DateTime.utc(2026, 12, 24),
          ),
        );
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: '00000000-0000-4000-8000-000000000001',
            entityType: 'note',
            entityId: '00000000-0000-4000-8000-000000000002',
            operation: 'upsert',
            payload: '{"title":"probe"}',
            createdAt: DateTime.utc(2026, 12, 24),
            updatedAt: DateTime.utc(2026, 12, 24),
          ),
        );
    expect(await db.schemaVersionQuery(), 13);
    await db.close();

    // The file on disk must not be a plain SQLite database and must not
    // leak the stored plaintext.
    final bytes = await dbFile.readAsBytes();
    expect(
      utf8.decode(bytes.take(15).toList(), allowMalformed: true),
      isNot('SQLite format 3'),
    );
    expect(
      latin1.decode(bytes, allowInvalid: true),
      isNot(contains('plain-probe-value')),
    );

    final reopened = LocketDatabase(encryptedExecutor(dbFile, passphrase));
    final meta = await reopened.select(reopened.appMeta).getSingle();
    expect(meta.value, 'plain-probe-value');
    final outbox = await reopened.select(reopened.syncOutbox).getSingle();
    expect(outbox.deletedAt, isNull);
    expect(outbox.attempts, 0);
    await reopened.close();
  });

  test('wrong passphrase cannot open the encrypted database', () async {
    final db = LocketDatabase(encryptedExecutor(dbFile, passphrase));
    await db
        .into(db.appMeta)
        .insert(
          AppMetaCompanion.insert(
            key: 'probe',
            value: 'secret',
            updatedAt: DateTime.utc(2026, 12, 24),
          ),
        );
    await db.close();

    final wrong = LocketDatabase(encryptedExecutor(dbFile, 'wrong-key'));
    await expectLater(wrong.select(wrong.appMeta).get(), throwsA(anything));
    await wrong.close();
  });

  test('empty passphrase is rejected before opening', () {
    expect(() => encryptedExecutor(dbFile, ''), throwsArgumentError);
  });

  test('migrates an empty encrypted v0 file to schema v4', () async {
    // Create an encrypted file with user_version 0 and no tables, as a
    // pre-schema database would look, then let Drift migrate it.
    final raw = sqlite.sqlite3.open(dbFile.path);
    applySqlCipherKey(raw, passphrase);
    raw.execute('PRAGMA user_version = 0;');
    raw.close();

    final db = LocketDatabase(encryptedExecutor(dbFile, passphrase));
    expect(await db.schemaVersionQuery(), 13);
    final tables = await db
        .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
        .get();
    final names = tables.map((r) => r.read<String>('name')).toSet();
    expect(
      names,
      containsAll(<String>[
        'app_meta',
        'sync_outbox',
        'app_settings',
        'sms_inbox_items',
      ]),
    );
    await db.close();
  });

  test('soft delete keeps the row with deletedAt set', () async {
    final db = LocketDatabase.memory();
    final now = DateTime.utc(2026, 12, 24);
    await db
        .into(db.syncOutbox)
        .insert(
          SyncOutboxCompanion.insert(
            id: 'id-1',
            entityType: 'note',
            entityId: 'entity-1',
            operation: 'upsert',
            payload: '{}',
            createdAt: now,
            updatedAt: now,
          ),
        );
    await (db.update(db.syncOutbox)..where((t) => t.id.equals('id-1'))).write(
      SyncOutboxCompanion(deletedAt: Value(now)),
    );
    final row = await db.select(db.syncOutbox).getSingle();
    expect(row.deletedAt?.millisecondsSinceEpoch, now.millisecondsSinceEpoch);
    await db.close();
  });
}
