import 'dart:convert';
import 'dart:math';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/account/auth_page.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:locket/features/account/sync_crypto.dart';
import 'package:locket/features/account/sync_key_service.dart';
import 'package:material_ui/material_ui.dart';

// Synthetic account only; transport is faked, nothing leaves the
// test process and no real credential or data exists here.
const _email = 'invited@example.com';
const _password = 'synthetic-pass-1';
const _newPassword = 'synthetic-pass-2';
const _userId = 'user-1';

/// Fake Supabase: auth token endpoint + key_wraps REST table with
/// the same upsert semantics as PostgREST.
class _FakeServer {
  final Map<String, Map<String, Object?>> wraps = {};
  String password = _password;
  bool offline = false;

  Future<AuthHttpResponse> call(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    if (offline) {
      throw const AuthException(AuthFailure.offline);
    }
    final decodedBody = body == null ? null : jsonDecode(body);
    final data = decodedBody is Map
        ? decodedBody.cast<String, Object?>()
        : const <String, Object?>{};
    if (uri.path == '/auth/v1/token') {
      if (data['password'] != password) {
        return const AuthHttpResponse(
          400,
          '{"error_code":"invalid_credentials"}',
        );
      }
      return AuthHttpResponse(
        200,
        jsonEncode({
          'access_token': 'access-1',
          'refresh_token': 'refresh-1',
          'expires_at': 4102444800,
          'user': {'id': _userId, 'email': _email},
        }),
      );
    }
    if (uri.path == '/auth/v1/user' && method == 'PUT') {
      password = data['password']! as String;
      return const AuthHttpResponse(200, '{}');
    }
    if (uri.path == '/rest/v1/key_wraps' && method == 'GET') {
      return AuthHttpResponse(200, jsonEncode(wraps.values.toList()));
    }
    if (uri.path == '/rest/v1/key_wraps' && method == 'POST') {
      // Step 8.6: setup inserts both wraps in one batch,
      // insert-only (409 when a kind already exists); single-row
      // upserts still merge (rotation/repair paths).
      if (decodedBody is List) {
        for (final row in decodedBody.cast<Map<String, Object?>>()) {
          if (wraps.containsKey(row['kind'])) {
            return const AuthHttpResponse(409, '{}');
          }
        }
        for (final row in decodedBody.cast<Map<String, Object?>>()) {
          wraps[row['kind']! as String] = row;
        }
        return const AuthHttpResponse(201, '');
      }
      wraps[data['kind']! as String] = data;
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/rest/v1/sync_records' && method == 'GET') {
      return const AuthHttpResponse(200, '[]');
    }
    if (uri.path == '/rest/v1/profiles') {
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/auth/v1/logout') {
      return const AuthHttpResponse(204, '');
    }
    return const AuthHttpResponse(404, '{}');
  }
}

AuthService _auth(_FakeServer server) => AuthService(
  config: const AuthConfig(
    url: 'https://example.supabase.co',
    publishableKey: 'synthetic-publishable-key',
  ),
  store: MemorySecureStore(),
  transport: server.call,
);

SyncKeyService _keys(
  _FakeServer server, {
  LocketDatabase? database,
  int seed = 7,
}) => SyncKeyService(
  auth: _auth(server),
  database: database,
  kdfParams: PinKdfParams.test,
  random: Random(seed),
);

void main() {
  group('record encryption (done-check: ciphertext only)', () {
    test('round-trips every module record type', () async {
      final key = SyncDataKey.generate(Random(1));
      final samples = <String, Map<String, Object?>>{
        'bank_transactions': {
          'amountRial': 123456789,
          'merchant': 'فروشگاه نمونه',
          'tail': '0001',
        },
        'notes': {'title': 'یادداشت', 'body': 'متن خصوصی نمونه'},
        'vault_items': {
          'title': 'سرویس نمونه',
          'secret': 'synthetic-secret-value',
        },
        'reminders': {'title': 'تولد نمونه', 'jalali': '1404-10-05'},
        'obligations': {'person': 'شخص نمونه', 'remainingRial': 5000},
      };
      for (final entry in samples.entries) {
        final envelope = await key.encryptRecord(
          userId: _userId,
          collection: entry.key,
          id: 'record-1',
          version: 3,
          plaintext: entry.value,
        );
        // Server payload is ciphertext: no plaintext markers.
        for (final marker in [
          'فروشگاه',
          'یادداشت',
          'synthetic-secret-value',
          '123456789',
          'شخص نمونه',
        ]) {
          expect(envelope.contains(marker), isFalse, reason: entry.key);
        }
        final back = await key.decryptRecord(
          userId: _userId,
          collection: entry.key,
          id: 'record-1',
          version: 3,
          envelope: envelope,
        );
        expect(back, entry.value);
      }
    });

    test('phone-only collections cannot sync', () async {
      final key = SyncDataKey.generate(Random(2));
      for (final collection in ['sms_inbox_items', 'sync_outbox', 'app_meta']) {
        await expectLater(
          key.encryptRecord(
            userId: _userId,
            collection: collection,
            id: 'r1',
            version: 1,
            plaintext: const {},
          ),
          throwsArgumentError,
        );
      }
    });

    test('tamper, row swap and wrong key all fail', () async {
      final key = SyncDataKey.generate(Random(3));
      final envelope = await key.encryptRecord(
        userId: _userId,
        collection: 'notes',
        id: 'record-1',
        version: 1,
        plaintext: const {'title': 'نمونه'},
      );
      Future<Map<String, Object?>> open(
        SyncDataKey k, {
        String userId = _userId,
        String id = 'record-1',
        int version = 1,
        String? env,
      }) => k.decryptRecord(
        userId: userId,
        collection: 'notes',
        id: id,
        version: version,
        envelope: env ?? envelope,
      );
      // Wrong data key.
      await expectLater(
        open(SyncDataKey.generate(Random(4))),
        throwsA(isA<SyncCryptoException>()),
      );
      // Row swapped to another id / owner / version (AAD binding).
      await expectLater(
        open(key, id: 'record-2'),
        throwsA(isA<SyncCryptoException>()),
      );
      await expectLater(
        open(key, userId: 'user-2'),
        throwsA(isA<SyncCryptoException>()),
      );
      await expectLater(
        open(key, version: 2),
        throwsA(isA<SyncCryptoException>()),
      );
      // Bit flip inside ciphertext.
      final decoded = (jsonDecode(envelope) as Map).cast<String, Object?>();
      final ct = base64Decode(decoded['c']! as String);
      ct[0] ^= 1;
      decoded['c'] = base64Encode(ct);
      await expectLater(
        open(key, env: jsonEncode(decoded)),
        throwsA(isA<SyncCryptoException>()),
      );
      // Garbage envelope.
      await expectLater(
        open(key, env: 'not json'),
        throwsA(isA<SyncCryptoException>()),
      );
    });
  });

  group('recovery key format', () {
    test('formatted key parses back, typos are caught', () async {
      final key = RecoveryKey.generate(Random(5));
      final text = await key.formatted();
      expect(text.split('-').length, 7);
      final parsed = await RecoveryKey.parse(text.toLowerCase());
      expect(parsed.entropy, key.entropy);
      // Spaces instead of dashes and O/I/L folding still parse.
      final spaced = text.replaceAll('-', ' ');
      expect((await RecoveryKey.parse(spaced)).entropy, key.entropy);
      // One changed character breaks the checksum or padding.
      final chars = text.replaceAll('-', '').split('');
      chars[3] = chars[3] == 'A' ? 'B' : 'A';
      await expectLater(
        RecoveryKey.parse(chars.join()),
        throwsA(
          isA<SyncCryptoException>().having(
            (e) => e.failure,
            'failure',
            SyncCryptoFailure.invalidRecoveryKey,
          ),
        ),
      );
      await expectLater(
        RecoveryKey.parse('too-short'),
        throwsA(isA<SyncCryptoException>()),
      );
    });
  });

  group('key wraps (done-check: wrong password / recovery)', () {
    test('password wrap: wrong password cannot unwrap', () async {
      final dataKey = SyncDataKey.generate(Random(6));
      final record = await wrapDataKeyWithPassword(
        userId: _userId,
        dataKey: dataKey,
        password: _password,
        kdfParams: PinKdfParams.test,
        random: Random(6),
      );
      final back = await unwrapDataKeyWithPassword(
        userId: _userId,
        record: record,
        password: _password,
      );
      expect(back.bytes, dataKey.bytes);
      await expectLater(
        unwrapDataKeyWithPassword(
          userId: _userId,
          record: record,
          password: _newPassword,
        ),
        throwsA(
          isA<SyncCryptoException>().having(
            (e) => e.failure,
            'failure',
            SyncCryptoFailure.wrongSecret,
          ),
        ),
      );
      // Wrap is bound to the owner id.
      await expectLater(
        unwrapDataKeyWithPassword(
          userId: 'user-2',
          record: record,
          password: _password,
        ),
        throwsA(isA<SyncCryptoException>()),
      );
    });

    test('crafted KDF parameters are rejected before deriving', () async {
      final record = KeyWrapRecord(
        kind: 'password',
        salt: base64Encode(List<int>.filled(16, 1)),
        kdfParams: const {
          'kdf': 'argon2id',
          'memoryKiB': 999999999,
          'iterations': 3,
          'parallelism': 1,
        },
        wrappedKey: '{}',
      );
      await expectLater(
        unwrapDataKeyWithPassword(
          userId: _userId,
          record: record,
          password: _password,
        ),
        throwsA(
          isA<SyncCryptoException>().having(
            (e) => e.failure,
            'failure',
            SyncCryptoFailure.corrupted,
          ),
        ),
      );
    });
  });

  group('sync key service', () {
    test('setup uploads both wraps and shows recovery key once', () async {
      final server = _FakeServer();
      final db = LocketDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final auth = _auth(server);
      final session = await auth.signIn(_email, _password);
      final keys = SyncKeyService(
        auth: auth,
        database: db,
        kdfParams: PinKdfParams.test,
        random: Random(11),
      );
      expect(await keys.status(session), SyncKeyStatus.needsSetup);
      final result = await keys.setupOrUnlock(session, _password);
      expect(result.recoveryKeyText, isNotNull);
      expect(server.wraps.keys, containsAll(['password', 'recovery']));
      // Server rows hold no key material in the clear.
      final serverJson = jsonEncode(server.wraps);
      expect(serverJson.contains(base64Encode(result.dataKey.bytes)), isFalse);
      expect(await keys.status(session), SyncKeyStatus.ready);
      // Second setup call unlocks instead of rotating the key.
      final again = await keys.setupOrUnlock(session, _password);
      expect(again.recoveryKeyText, isNull);
      expect(again.dataKey.bytes, result.dataKey.bytes);
    });

    test('second device unlocks with account password', () async {
      final server = _FakeServer();
      final first = _keys(server);
      final session = await _auth(server).signIn(_email, _password);
      final setup = await first.setupOrUnlock(session, _password);
      // New device: fresh service, no local cache.
      final secondDb = LocketDatabase(NativeDatabase.memory());
      addTearDown(secondDb.close);
      final second = _keys(server, database: secondDb, seed: 12);
      expect(await second.status(session), SyncKeyStatus.locked);
      final key = await second.unlockWithPassword(session, _password);
      expect(key.bytes, setup.dataKey.bytes);
      expect(await second.status(session), SyncKeyStatus.ready);
      // Wrong password cannot unlock.
      final third = _keys(server, seed: 13);
      await expectLater(
        third.unlockWithPassword(session, _newPassword),
        throwsA(isA<SyncCryptoException>()),
      );
    });

    test('recovery key restores after password reset', () async {
      final server = _FakeServer();
      final session = await _auth(server).signIn(_email, _password);
      final setup = await _keys(server).setupOrUnlock(session, _password);
      // Owner forgot password, reset by email: server password
      // changed, password wrap is now stale.
      server.password = _newPassword;
      final device = _keys(server, seed: 14);
      await expectLater(
        device.unlockWithPassword(session, _newPassword),
        throwsA(isA<SyncCryptoException>()),
      );
      final key = await device.unlockWithRecoveryKey(
        session,
        setup.recoveryKeyText!,
        _newPassword,
      );
      expect(key.bytes, setup.dataKey.bytes);
      // Fresh password wrap now opens with the new password.
      final again = await _keys(
        server,
        seed: 15,
      ).unlockWithPassword(session, _newPassword);
      expect(again.bytes, setup.dataKey.bytes);
    });

    test('password change re-wraps; old password stops working', () async {
      final server = _FakeServer();
      final auth = _auth(server);
      final session = await auth.signIn(_email, _password);
      final keys = SyncKeyService(
        auth: auth,
        kdfParams: PinKdfParams.test,
        random: Random(16),
      );
      final setup = await keys.setupOrUnlock(session, _password);
      // Wrong current password cannot rotate the wrap.
      await expectLater(
        keys.changePassword(session, 'wrong-current', _newPassword),
        throwsA(isA<SyncCryptoException>()),
      );
      expect(server.password, _password);
      await keys.changePassword(session, _password, _newPassword);
      expect(server.password, _newPassword);
      final key = await _keys(
        server,
        seed: 17,
      ).unlockWithPassword(session, _newPassword);
      expect(key.bytes, setup.dataKey.bytes);
      await expectLater(
        _keys(server, seed: 18).unlockWithPassword(session, _password),
        throwsA(isA<SyncCryptoException>()),
      );
      // Recovery wrap still opens the same key.
      final viaRecovery = await _keys(
        server,
        seed: 19,
      ).unlockWithRecoveryKey(session, setup.recoveryKeyText!, _newPassword);
      expect(viaRecovery.bytes, setup.dataKey.bytes);
    });

    test('offline status is honest and cache survives', () async {
      final server = _FakeServer();
      final db = LocketDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final session = await _auth(server).signIn(_email, _password);
      final keys = _keys(server, database: db);
      await keys.setupOrUnlock(session, _password);
      server.offline = true;
      // Cached key: ready even offline.
      expect(await keys.status(session), SyncKeyStatus.ready);
      // No cache + offline: unknown, not a fake locked/setup state.
      expect(
        await _keys(server, seed: 20).status(session),
        SyncKeyStatus.unknownOffline,
      );
      await keys.clearCachedKey(session.userId);
      expect(await keys.cachedKey(session.userId), isNull);
    });
  });

  testWidgets('recovery key shown once, confirm gate before done', (
    tester,
  ) async {
    final server = _FakeServer();
    final auth = _auth(server);
    final keys = SyncKeyService(
      auth: auth,
      kdfParams: PinKdfParams.test,
      random: Random(21),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AuthPage(service: auth, syncKeys: keys),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, _email);
    await tester.enterText(find.byType(TextField).last, _password);
    await tester.tap(find.text('ورود').last);
    await tester.pumpAndSettle();
    // Signed in: setup is offered, recovery key not yet shown.
    expect(find.textContaining('کلید بازیابی'), findsWidgets);
    // Account password confirms wrapping the new data key.
    await tester.enterText(find.byType(TextField).last, _password);
    await tester.tap(find.text('راه‌اندازی رمزنگاری همگام‌سازی'));
    await tester.pumpAndSettle();
    // Recovery key visible once, done button gated by checkbox.
    expect(find.textContaining('فقط همین یک بار'), findsOneWidget);
    final done = find.widgetWithText(FilledButton, 'ذخیره کردم');
    expect(tester.widget<FilledButton>(done).onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(done).onPressed, isNotNull);
    await tester.tap(done);
    await tester.pumpAndSettle();
    // Back to signed-in card, key no longer shown.
    expect(find.textContaining('فقط همین یک بار'), findsNothing);
    expect(find.textContaining('رمزنگاری همگام‌سازی آماده است'), findsWidgets);
  });
}
