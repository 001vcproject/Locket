import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart';

import 'app_lock.dart' show PinKdfParams;
import 'db/database.dart';

/// Encrypted local backup/export and restore (R-048, step 4.4, D-015).
///
/// Format v1 is a JSON envelope: a plaintext header (magic, format
/// version, Argon2id parameters, salt, nonce, MAC) plus AES-256-GCM
/// ciphertext, with the header bound as additional authenticated
/// data so tampering with KDF parameters is detected. The backup
/// passphrase is chosen by the user for the backup only and is
/// separate from the app PIN, so a backup file can be restored on a
/// new device where no PIN exists yet. Nothing plaintext (no device
/// key, no PIN, no row values) is stored in the file.
///
/// The encrypted payload is a table-level export of the user tables
/// in the database, discovered from sqlite_master, so module tables
/// added in phases 5-7 are included automatically. Step 8.6
/// exclusions: phone-only/transient tables (pending raw SMS inbox,
/// sync queue/shadow) never enter the file, and neither do the
/// `sync.*`/`device.*` app_meta rows -- the cached sync data key
/// must not ride along in a backup, or whoever decrypts an old
/// backup could decrypt future server records forever. Restore
/// strips the same material from older backups and clears it
/// locally, forcing a fresh account-password/recovery unlock.
/// Restore replaces
/// the contents of the current database tables inside one
/// transaction, re-encrypted under the current device key simply
/// because rows are written into the already-encrypted database; the
/// device key and PIN/fingerprint slots are never touched.
class BackupException implements Exception {
  const BackupException(this.kind, this.message);
  final BackupErrorKind kind;
  final String message;
  @override
  String toString() => 'BackupException($kind): $message';
}

enum BackupErrorKind {
  wrongPassphrase,
  corrupted,
  unsupportedVersion,
  weakPassphrase,
}

/// Production Argon2id parameters for a backup passphrase. Stronger
/// than the PIN baseline (D-013) because a backup file can be
/// attacked offline without any lockout; export/restore are rare,
/// so a slower derivation is acceptable.
const backupKdfProduction = PinKdfParams(
  memoryKiB: 65536,
  iterations: 3,
  parallelism: 1,
);

/// Minimum backup passphrase length. A passphrase, not a PIN: the
/// UI explains it must differ from the app PIN.
const backupPassphraseMinLength = 10;

/// Rough strength score 0..3 for the UI hint. Length dominates;
/// character variety adds a point. Not a security boundary.
int backupPassphraseStrength(String passphrase) {
  if (passphrase.length < backupPassphraseMinLength) return 0;
  var score = 1;
  if (passphrase.length >= 12) score++;
  final classes = [
    RegExp(r'[a-z]'),
    RegExp(r'[A-Z]'),
    RegExp(r'[0-9]'),
    RegExp(r'[^A-Za-z0-9]'),
  ].where((r) => r.hasMatch(passphrase)).length;
  if (classes >= 3) score++;
  return score.clamp(0, 3);
}

class BackupService {
  BackupService(
    this._db, {
    this._kdfParams = backupKdfProduction,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random ?? Random.secure();

  static const magic = 'locket-backup';
  static const formatVersion = 1;
  static const fileExtension = 'locketbak';

  /// Tables that never enter a backup file (step 8.6): pending
  /// raw SMS stays on the phone (R-047); queue/shadow describe
  /// server state at backup time and are rebuilt after restore.
  static const excludedTables = {
    'sms_inbox_items',
    'sync_outbox',
    'sync_shadow',
  };

  /// app_meta key prefixes that never enter a backup: the cached
  /// sync data key, watermarks, owner binding, device row id.
  static bool _isExcludedMetaKey(Object? key) =>
      key is String && (key.startsWith('sync.') || key.startsWith('device.'));

  /// Upper bound accepted from a file header, so a crafted file
  /// cannot make restore allocate unbounded memory (DoS guard).
  static const _maxKdfMemoryKiB = 262144;
  static const _maxKdfIterations = 10;
  static const _maxFileBytes = 512 * 1024 * 1024;

  final LocketDatabase _db;
  final PinKdfParams _kdfParams;
  final DateTime Function() _now;
  final Random _random;

  String suggestedFileName() {
    final t = _now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'locket-backup-${t.year}${two(t.month)}${two(t.day)}'
        '-${two(t.hour)}${two(t.minute)}.$fileExtension';
  }

  /// Exports every user table, encrypted under [passphrase].
  Future<Uint8List> exportEncrypted(String passphrase) async {
    if (passphrase.length < backupPassphraseMinLength) {
      throw const BackupException(
        BackupErrorKind.weakPassphrase,
        'Backup passphrase is too short.',
      );
    }
    final payload = await _exportPayload();
    final salt = _randomBytes(16);
    final kek = await _deriveKek(passphrase, salt, _kdfParams);
    final header = <String, Object?>{
      'magic': magic,
      'version': formatVersion,
      'kdf': _kdfParams.toJson(),
      'salt': base64Encode(salt),
    };
    final box = await AesGcm.with256bits().encrypt(
      utf8.encode(jsonEncode(payload)),
      secretKey: kek,
      aad: utf8.encode(jsonEncode(header)),
    );
    final envelope = <String, Object?>{
      ...header,
      'nonce': base64Encode(box.nonce),
      'mac': base64Encode(box.mac.bytes),
      'cipherText': base64Encode(box.cipherText),
    };
    return Uint8List.fromList(utf8.encode(jsonEncode(envelope)));
  }

  /// Decrypts and validates a backup file without touching the
  /// database, returning a summary for the confirmation UI.
  Future<BackupSummary> inspect(Uint8List bytes, String passphrase) async {
    return _summary(await _decrypt(bytes, passphrase));
  }

  /// Restores [bytes] over the current database contents in one
  /// transaction. Any validation failure leaves the database
  /// untouched. Rows land in the current encrypted database, so
  /// they end up protected by the current device key (D-015).
  Future<BackupSummary> restore(Uint8List bytes, String passphrase) async {
    final payload = await _decrypt(bytes, passphrase);
    final schemaVersion = payload['schemaVersion']! as int;
    if (schemaVersion > _db.schemaVersion) {
      throw const BackupException(
        BackupErrorKind.unsupportedVersion,
        'Backup was made by a newer version of Locket.',
      );
    }
    final tables = (payload['tables']! as Map).cast<String, Object?>();
    // Older backups may carry excluded tables/keys (step 8.6):
    // strip them instead of restoring them.
    tables.removeWhere((name, _) => excludedTables.contains(name));
    final current = await _currentTables();
    // Validate everything before writing anything.
    for (final entry in tables.entries) {
      final columns = current[entry.key];
      if (columns == null) {
        throw BackupException(
          BackupErrorKind.unsupportedVersion,
          'Backup contains unknown table ${entry.key}.',
        );
      }
      final table = (entry.value! as Map).cast<String, Object?>();
      final backupColumns = (table['columns']! as List).cast<String>();
      if (!_sameColumns(backupColumns, columns)) {
        throw BackupException(
          BackupErrorKind.unsupportedVersion,
          'Backup table ${entry.key} does not match this app version.',
        );
      }
      for (final row in (table['rows']! as List)) {
        if (row is! List || row.length != columns.length) {
          throw const BackupException(
            BackupErrorKind.corrupted,
            'Backup row shape is invalid.',
          );
        }
        // Validate cell types before the transaction starts, so a
        // crafted payload fails cleanly instead of mid-restore
        // (phase-4 audit).
        for (final cell in row) {
          _variable(cell);
        }
      }
    }
    await _db.transaction(() async {
      // Clear children before parents is unnecessary with FK checks
      // deferred inside the transaction; defer so replace order
      // never matters as module tables gain foreign keys.
      await _db.customStatement('PRAGMA defer_foreign_keys = ON;');
      for (final name in current.keys) {
        await _db.customStatement('DELETE FROM ${_quote(name)};');
      }
      for (final entry in tables.entries) {
        final table = (entry.value! as Map).cast<String, Object?>();
        final columns = (table['columns']! as List).cast<String>();
        final sql =
            'INSERT INTO ${_quote(entry.key)} '
            '(${columns.map(_quote).join(', ')}) '
            'VALUES (${List.filled(columns.length, '?').join(', ')});';
        final keyIndex = entry.key == 'app_meta' ? columns.indexOf('key') : -1;
        for (final row in (table['rows']! as List)) {
          // Never re-plant sync/device meta (above all the cached
          // data key) from a backup, old or new.
          if (keyIndex >= 0 && _isExcludedMetaKey((row as List)[keyIndex])) {
            continue;
          }
          await _db.customInsert(
            sql,
            variables: [for (final value in (row as List)) _variable(value)],
          );
        }
      }
      // Inside the same transaction (step 8.6): no window where a
      // periodic sync can push restored state under a stale key
      // or shadow. Restored data re-syncs from scratch: shadow,
      // queue, watermarks, owner binding and cached data keys
      // are cleared, so the next sync pulls everything,
      // reconciles by edit stamp, and pushes what the restored
      // state wins -- after the owner unlocks sync again with
      // the account password or recovery key. Pending raw SMS
      // from before the restore is discarded with the old data.
      await _db.delete(_db.syncShadow).go();
      await _db.delete(_db.syncOutbox).go();
      await _db.customStatement(
        "DELETE FROM app_meta WHERE key LIKE 'sync.%' "
        "OR key LIKE 'device.%';",
      );
      await _db.customStatement('DELETE FROM sms_inbox_items;');
      // Unknown-owner sentinel (phase-8 audit): restored data
      // must not silently upload to whichever account signs in
      // next; sync asks merge-vs-wipe first.
      await _db
          .into(_db.appMeta)
          .insertOnConflictUpdate(
            AppMetaCompanion.insert(
              key: 'sync.ownerUserId',
              value: 'unknown-restored',
              updatedAt: DateTime.now().toUtc(),
            ),
          );
    });
    return _summary(payload);
  }

  static BackupSummary _summary(Map<String, Object?> payload) => BackupSummary(
    createdAt: DateTime.parse(payload['createdAt']! as String),
    schemaVersion: payload['schemaVersion']! as int,
    tableCount: (payload['tables']! as Map).length,
    rowCount: (payload['tables']! as Map).values.fold<int>(
      0,
      (sum, t) => sum + ((t as Map)['rows']! as List).length,
    ),
  );

  Future<Map<String, Object?>> _exportPayload() async {
    final tables = await _currentTables();
    final exported = <String, Object?>{};
    // One read transaction: a consistent snapshot even while a
    // sync apply lands mid-export (step 8.6).
    await _db.transaction(() async {
      for (final entry in tables.entries) {
        if (excludedTables.contains(entry.key)) continue;
        final rows = await _db
            .customSelect('SELECT * FROM ${_quote(entry.key)};')
            .get();
        exported[entry.key] = {
          'columns': entry.value,
          'rows': [
            for (final row in rows)
              if (entry.key != 'app_meta' ||
                  !_isExcludedMetaKey(row.data['key']))
                [
                  for (final column in entry.value)
                    _encodeValue(row.data[column]),
                ],
          ],
        };
      }
    });
    return {
      'format': magic,
      'version': formatVersion,
      'schemaVersion': _db.schemaVersion,
      'createdAt': _now().toUtc().toIso8601String(),
      'tables': exported,
    };
  }

  /// User tables and their columns, from the live schema.
  Future<Map<String, List<String>>> _currentTables() async {
    final rows = await _db
        .customSelect(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name NOT LIKE 'sqlite_%' ORDER BY name;",
        )
        .get();
    final tables = <String, List<String>>{};
    for (final row in rows) {
      final name = row.read<String>('name');
      final info = await _db
          .customSelect('PRAGMA table_info(${_quote(name)});')
          .get();
      tables[name] = [for (final c in info) c.read<String>('name')];
    }
    return tables;
  }

  Future<Map<String, Object?>> _decrypt(
    Uint8List bytes,
    String passphrase,
  ) async {
    if (bytes.length > _maxFileBytes) {
      throw const BackupException(
        BackupErrorKind.corrupted,
        'Backup file is too large.',
      );
    }
    final Map<String, Object?> envelope;
    try {
      envelope = (jsonDecode(utf8.decode(bytes)) as Map)
          .cast<String, Object?>();
    } catch (_) {
      throw const BackupException(
        BackupErrorKind.corrupted,
        'Backup file is not a Locket backup.',
      );
    }
    if (envelope['magic'] != magic) {
      throw const BackupException(
        BackupErrorKind.corrupted,
        'Backup file is not a Locket backup.',
      );
    }
    if (envelope['version'] != formatVersion) {
      throw const BackupException(
        BackupErrorKind.unsupportedVersion,
        'Unsupported backup format version.',
      );
    }
    try {
      final kdf = PinKdfParams.fromJson(
        (envelope['kdf']! as Map).cast<String, Object?>(),
      );
      if (kdf.memoryKiB <= 0 ||
          kdf.memoryKiB > _maxKdfMemoryKiB ||
          kdf.iterations <= 0 ||
          kdf.iterations > _maxKdfIterations ||
          kdf.parallelism <= 0 ||
          kdf.parallelism > 8) {
        throw const BackupException(
          BackupErrorKind.corrupted,
          'Backup KDF parameters are out of range.',
        );
      }
      final salt = base64Decode(envelope['salt']! as String);
      final header = <String, Object?>{
        'magic': magic,
        'version': formatVersion,
        'kdf': kdf.toJson(),
        'salt': envelope['salt'],
      };
      final kek = await _deriveKek(passphrase, salt, kdf);
      final clear = await AesGcm.with256bits().decrypt(
        SecretBox(
          base64Decode(envelope['cipherText']! as String),
          nonce: base64Decode(envelope['nonce']! as String),
          mac: Mac(base64Decode(envelope['mac']! as String)),
        ),
        secretKey: kek,
        aad: utf8.encode(jsonEncode(header)),
      );
      final payload = (jsonDecode(utf8.decode(clear)) as Map)
          .cast<String, Object?>();
      if (payload['format'] != magic ||
          payload['version'] != formatVersion ||
          payload['tables'] is! Map ||
          payload['schemaVersion'] is! int ||
          payload['createdAt'] is! String ||
          DateTime.tryParse(payload['createdAt']! as String) == null) {
        throw const BackupException(
          BackupErrorKind.corrupted,
          'Backup payload is invalid.',
        );
      }
      return payload;
    } on BackupException {
      rethrow;
    } on SecretBoxAuthenticationError {
      throw const BackupException(
        BackupErrorKind.wrongPassphrase,
        'Wrong backup passphrase or corrupted file.',
      );
    } catch (_) {
      throw const BackupException(
        BackupErrorKind.corrupted,
        'Backup file is corrupted.',
      );
    }
  }

  Future<SecretKey> _deriveKek(
    String passphrase,
    List<int> salt,
    PinKdfParams params,
  ) {
    final argon = Argon2id(
      parallelism: params.parallelism,
      memory: params.memoryKiB,
      iterations: params.iterations,
      hashLength: 32,
    );
    return argon.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  List<int> _randomBytes(int count) =>
      List<int>.generate(count, (_) => _random.nextInt(256));

  static String _quote(String identifier) =>
      '"${identifier.replaceAll('"', '""')}"';

  static bool _sameColumns(List<String> a, List<String> b) =>
      a.length == b.length &&
      List.generate(a.length, (i) => a[i] == b[i]).every((e) => e);

  /// JSON-safe cell encoding. Blobs are tagged so they round-trip;
  /// ints, doubles, strings and null are native JSON values. Drift
  /// stores DateTime/bool as ints, so they restore exactly.
  static Object? _encodeValue(Object? value) {
    if (value is List<int>) return {'\$blob': base64Encode(value)};
    return value;
  }

  static Variable<Object> _variable(Object? value) {
    if (value is Map && value['\$blob'] is String) {
      return Variable<Uint8List>(
        Uint8List.fromList(base64Decode(value['\$blob'] as String)),
      );
    }
    if (value is int) return Variable<int>(value);
    if (value is double) return Variable<double>(value);
    if (value is String) return Variable<String>(value);
    if (value == null) return const Variable<String>(null);
    throw const BackupException(
      BackupErrorKind.corrupted,
      'Backup cell type is invalid.',
    );
  }
}

class BackupSummary {
  const BackupSummary({
    required this.createdAt,
    required this.schemaVersion,
    required this.tableCount,
    required this.rowCount,
  });

  final DateTime createdAt;
  final int schemaVersion;
  final int tableCount;
  final int rowCount;
}
