import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart' as sqlite;

part 'database.g.dart';

/// Sync-ready columns shared by every synced table (D-012, R-048):
/// client-generated UUID primary key, optional owner id, creation and
/// update timestamps, and soft delete instead of physical removal.
mixin SyncColumns on Table {
  TextColumn get id => text()();
  TextColumn get userId => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  DateTimeColumn get deletedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

/// Small local key/value store for device-only metadata (schema markers,
/// device id, ...). Never synced.
class AppMeta extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Idempotent offline queue of pending sync operations (R-048).
/// Module tables arrive in phases 5-7; the queue shape is fixed now so
/// every later write can enqueue its sync operation in the same
/// transaction.
class SyncOutbox extends Table with SyncColumns {
  TextColumn get entityType => text()();
  TextColumn get entityId => text()();
  TextColumn get operation => text()();
  TextColumn get payload => text()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();
}

/// Persisted app settings (step 4.5): one row per setting key,
/// value encoded as text ('true'/'false', integer, or choice
/// label). Sync-ready like module tables so preferences can sync
/// in phase 8 and travel inside encrypted backups (step 4.4
/// exports every user table). The row id is deterministic
/// ('setting:' + key) so the same setting merges across devices.
class AppSettings extends Table with SyncColumns {
  TextColumn get settingKey => text()();
  TextColumn get value => text()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {settingKey},
  ];
}

/// Parsed bank-SMS items awaiting sender approval / reconciliation
/// (step 5.2). Raw SMS text is never stored (R-047): only parsed
/// fields, the masked tail and a one-way fingerprint for dedupe
/// (R-043). Status: pendingReview | ignored (non-transaction).
/// Sync-ready like module tables; raw text never syncs.
class SmsInboxItems extends Table with SyncColumns {
  TextColumn get sender => text()();
  TextColumn get bank => text()();
  TextColumn get kind => text()();
  TextColumn get fingerprint => text()();
  DateTimeColumn get receivedAt => dateTime()();
  TextColumn get status => text()();
  TextColumn get direction => text().nullable()();
  IntColumn get amountRial => integer().nullable()();
  IntColumn get balanceRial => integer().nullable()();
  IntColumn get feeRial => integer().nullable()();
  TextColumn get accountTail => text().nullable()();
  TextColumn get typeHint => text().nullable()();
  TextColumn get merchant => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get issues => text().nullable()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {fingerprint},
  ];
}

@DriftDatabase(tables: [AppMeta, SyncOutbox, AppSettings, SmsInboxItems])
class LocketDatabase extends _$LocketDatabase {
  LocketDatabase(super.executor);

  /// In-memory database for tests that do not exercise encryption.
  LocketDatabase.memory() : super(NativeDatabase.memory());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      // Step-by-step migrations; never drop user data.
      if (from < 1) {
        await m.createAll();
      } else {
        if (from < 2) {
          // Step 4.5: persisted settings table.
          await m.createTable(appSettings);
        }
        if (from < 3) {
          // Step 5.2: parsed SMS inbox / pending-review items.
          await m.createTable(smsInboxItems);
        }
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON;');
    },
  );

  Future<int> schemaVersionQuery() async {
    final row = await customSelect('PRAGMA user_version;').getSingle();
    return row.read<int>('user_version');
  }
}

/// Applies SQLCipher-format encryption to a raw sqlite3 database handle.
///
/// Fails closed: if the bundled SQLite build has no cipher support
/// (sqlite3mc hook missing), this throws instead of silently writing a
/// plaintext database.
void applySqlCipherKey(sqlite.Database db, String passphrase) {
  if (passphrase.isEmpty) {
    throw ArgumentError.value(passphrase, 'passphrase', 'must not be empty');
  }
  if (db.select('PRAGMA cipher;').isEmpty) {
    throw StateError(
      'Encrypted SQLite (sqlite3mc) is not available in this build; '
      'refusing to open an unencrypted database.',
    );
  }
  final escaped = passphrase.replaceAll("'", "''");
  db.execute("PRAGMA cipher = 'sqlcipher';");
  db.execute('PRAGMA legacy = 4;');
  db.execute("PRAGMA key = '$escaped';");
}

/// Encrypted file executor. The passphrase is injected by the caller;
/// step 4.2 supplies the device key from secure storage. There is no
/// hardcoded production key anywhere in the app.
QueryExecutor encryptedExecutor(File file, String passphrase) {
  if (passphrase.isEmpty) {
    throw ArgumentError.value(passphrase, 'passphrase', 'must not be empty');
  }
  return NativeDatabase(
    file,
    setup: (rawDb) => applySqlCipherKey(rawDb, passphrase),
  );
}

/// Opens the production database in the app support directory, in a
/// background isolate so queries never block the UI.
Future<LocketDatabase> openLocketDatabase(String passphrase) async {
  if (passphrase.isEmpty) {
    throw ArgumentError.value(passphrase, 'passphrase', 'must not be empty');
  }
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, 'locket.db'));
  return LocketDatabase(
    NativeDatabase.createInBackground(
      file,
      setup: (rawDb) => applySqlCipherKey(rawDb, passphrase),
    ),
  );
}
