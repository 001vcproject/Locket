import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/backup.dart';
import 'package:locket/core/db/database.dart';

import 'lock_test_support.dart';

BackupService _service(LocketDatabase db) =>
    BackupService(db, kdfParams: PinKdfParams.test);

Future<void> _seed(LocketDatabase db) async {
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
}

void main() {
  const passphrase = 'correct horse battery';

  test(
    'export, wipe, restore returns identical data (4.4 done-check)',
    () async {
      final db = LocketDatabase.memory();
      await _seed(db);
      final service = _service(db);
      final bytes = await service.exportEncrypted(passphrase);

      // No plaintext row values leak into the backup file.
      expect(
        latin1.decode(bytes, allowInvalid: true),
        isNot(contains('plain-probe-value')),
      );

      // Wipe sample data, then restore.
      await db.delete(db.appMeta).go();
      await db.delete(db.syncOutbox).go();
      expect(await db.select(db.appMeta).get(), isEmpty);

      final summary = await service.restore(bytes, passphrase);
      // Step 8.6: the sync queue row no longer enters the backup
      // at all, so only the app_meta probe row round-trips.
      expect(summary.rowCount, 1);
      final metaRows = await db.select(db.appMeta).get();
      // Phase-8 audit: restore also writes the unknown-owner
      // sentinel so restored data cannot silently upload to a
      // different account.
      expect(
        metaRows.singleWhere((r) => r.key == 'sync.ownerUserId').value,
        'unknown-restored',
      );
      final meta = metaRows.singleWhere((r) => r.key != 'sync.ownerUserId');
      expect(meta.value, 'plain-probe-value');
      expect(
        meta.updatedAt.millisecondsSinceEpoch,
        DateTime.utc(2026, 12, 24).millisecondsSinceEpoch,
      );
      // Step 8.4: the offline queue is cleared on restore so
      // restored data re-reconciles with the server from scratch
      // instead of trusting the backup-time sync state.
      expect(await db.select(db.syncOutbox).get(), isEmpty);
      expect(await db.select(db.syncShadow).get(), isEmpty);
      await db.close();
    },
  );

  test('wrong passphrase fails cleanly and leaves data untouched', () async {
    final db = LocketDatabase.memory();
    await _seed(db);
    final service = _service(db);
    final bytes = await service.exportEncrypted(passphrase);
    await expectLater(
      service.restore(bytes, 'wrong passphrase here'),
      throwsA(
        isA<BackupException>().having(
          (e) => e.kind,
          'kind',
          BackupErrorKind.wrongPassphrase,
        ),
      ),
    );
    expect(
      (await db.select(db.appMeta).getSingle()).value,
      'plain-probe-value',
    );
    await db.close();
  });

  test('tampered ciphertext and header are detected', () async {
    final db = LocketDatabase.memory();
    await _seed(db);
    final service = _service(db);
    final bytes = await service.exportEncrypted(passphrase);

    final envelope = (jsonDecode(utf8.decode(bytes)) as Map)
        .cast<String, Object?>();
    final cipher = base64Decode(envelope['cipherText']! as String);
    cipher[0] ^= 0xFF;
    envelope['cipherText'] = base64Encode(cipher);
    await expectLater(
      service.inspect(
        Uint8List.fromList(utf8.encode(jsonEncode(envelope))),
        passphrase,
      ),
      throwsA(isA<BackupException>()),
    );

    // Header tampering (KDF downgrade) breaks the AAD binding.
    final envelope2 = (jsonDecode(utf8.decode(bytes)) as Map)
        .cast<String, Object?>();
    (envelope2['kdf']! as Map)['memoryKiB'] = 512;
    await expectLater(
      service.inspect(
        Uint8List.fromList(utf8.encode(jsonEncode(envelope2))),
        passphrase,
      ),
      throwsA(isA<BackupException>()),
    );
    await db.close();
  });

  test('corrupted and unsupported files fail cleanly', () async {
    final db = LocketDatabase.memory();
    final service = _service(db);
    await expectLater(
      service.inspect(
        Uint8List.fromList(utf8.encode('not a backup')),
        passphrase,
      ),
      throwsA(
        isA<BackupException>().having(
          (e) => e.kind,
          'kind',
          BackupErrorKind.corrupted,
        ),
      ),
    );
    final future = Uint8List.fromList(
      utf8.encode(jsonEncode({'magic': 'locket-backup', 'version': 99})),
    );
    await expectLater(
      service.inspect(future, passphrase),
      throwsA(
        isA<BackupException>().having(
          (e) => e.kind,
          'kind',
          BackupErrorKind.unsupportedVersion,
        ),
      ),
    );
    await db.close();
  });

  test('short passphrase is refused; strength hint scales', () async {
    final db = LocketDatabase.memory();
    await expectLater(
      _service(db).exportEncrypted('short'),
      throwsA(
        isA<BackupException>().having(
          (e) => e.kind,
          'kind',
          BackupErrorKind.weakPassphrase,
        ),
      ),
    );
    expect(backupPassphraseStrength('short'), 0);
    expect(backupPassphraseStrength('abcdefghij'), 1);
    expect(backupPassphraseStrength('Correct-Horse-42!'), 3);
    await db.close();
  });

  test('crafted payload with bad cell/date fails cleanly (audit)', () async {
    final db = LocketDatabase.memory();
    await _seed(db);
    final service = _service(db);

    Future<Uint8List> craft(Map<String, Object?> payload) async {
      final salt = List<int>.filled(16, 7);
      final kek = await Argon2id(
        parallelism: 1,
        memory: PinKdfParams.test.memoryKiB,
        iterations: 1,
        hashLength: 32,
      ).deriveKey(secretKey: SecretKey(utf8.encode(passphrase)), nonce: salt);
      final header = <String, Object?>{
        'magic': BackupService.magic,
        'version': BackupService.formatVersion,
        'kdf': PinKdfParams.test.toJson(),
        'salt': base64Encode(salt),
      };
      final box = await AesGcm.with256bits().encrypt(
        utf8.encode(jsonEncode(payload)),
        secretKey: kek,
        aad: utf8.encode(jsonEncode(header)),
      );
      return Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            ...header,
            'nonce': base64Encode(box.nonce),
            'mac': base64Encode(box.mac.bytes),
            'cipherText': base64Encode(box.cipherText),
          }),
        ),
      );
    }

    Map<String, Object?> payload(Object? cell, String createdAt) => {
      'format': BackupService.magic,
      'version': BackupService.formatVersion,
      'schemaVersion': db.schemaVersion,
      'createdAt': createdAt,
      'tables': {
        'app_meta': {
          'columns': ['key', 'value', 'updated_at'],
          'rows': [
            ['probe', cell, 0],
          ],
        },
      },
    };

    // Boolean cell: invalid type, rejected before any write.
    await expectLater(
      service.restore(
        await craft(payload(true, '2026-12-24T00:00:00Z')),
        passphrase,
      ),
      throwsA(isA<BackupException>()),
    );
    // Unparseable createdAt: inspect fails cleanly, no FormatException.
    await expectLater(
      service.inspect(await craft(payload('x', 'not-a-date')), passphrase),
      throwsA(isA<BackupException>()),
    );
    final rows = await db.select(db.appMeta).get();
    expect(rows.single.value, 'plain-probe-value');
    await db.close();
  });

  testWidgets('backup page exports via fake gateway', (tester) async {
    final app = await testLockApp();
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    // Unlock with PIN 1234.
    for (final digit in ['۱', '۲', '۳', '۴']) {
      await tester.tap(find.text(digit).last);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    await tester.tap(find.text('بیشتر'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('پشتیبان‌گیری و خروجی'), 200);
    await tester.pumpAndSettle();
    await tester.tap(find.text('پشتیبان‌گیری و خروجی').first);
    await tester.pumpAndSettle();
    expect(find.text('ساختن فایل پشتیبان'), findsOneWidget);
    expect(find.text('بازیابی از فایل پشتیبان'), findsOneWidget);
  });
}
