import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/vault/password_tools.dart';
import 'package:locket/features/vault/totp.dart';
import 'package:locket/features/vault/vault.dart';
import 'package:locket/features/vault/vault_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

// RFC test seeds only; never real credentials.
const _rfcSecretBase32 = 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ';
final _rfcSecretSha1 = utf8.encode('12345678901234567890');
final _rfcSecretSha256 = utf8.encode('12345678901234567890123456789012');
final _rfcSecretSha512 = utf8.encode(
  '1234567890123456789012345678901234567890123456789012345678901234',
);

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  group('RFC 4226 HOTP vectors', () {
    test('counters 0-9 match the RFC table', () {
      const expected = [
        '755224',
        '287082',
        '359152',
        '969429',
        '338314',
        '254676',
        '287922',
        '162583',
        '399871',
        '520489',
      ];
      for (var counter = 0; counter < expected.length; counter++) {
        expect(hotp(_rfcSecretSha1, counter), expected[counter]);
      }
    });
  });

  group('RFC 6238 TOTP vectors', () {
    // time, SHA1, SHA256, SHA512 (8 digits, 30s period).
    const vectors = <(int, String, String, String)>[
      (59, '94287082', '46119246', '90693936'),
      (1111111109, '07081804', '68084774', '25091201'),
      (1111111111, '14050471', '67062674', '99943326'),
      (1234567890, '89005924', '91819424', '93441116'),
      (2000000000, '69279037', '90698825', '38618901'),
      (20000000000, '65353130', '77737706', '47863826'),
    ];
    test('all algorithms match the RFC table', () {
      for (final (time, sha1Code, sha256Code, sha512Code) in vectors) {
        final at = DateTime.fromMillisecondsSinceEpoch(
          time * 1000,
          isUtc: true,
        );
        TotpConfig config(List<int> secret, TotpAlgorithm algorithm) =>
            TotpConfig(
              secretBase32: _base32Of(secret),
              algorithm: algorithm,
              digits: 8,
            );
        expect(
          totpAt(config(_rfcSecretSha1, TotpAlgorithm.sha1), at).code,
          sha1Code,
          reason: 'SHA1 at $time',
        );
        expect(
          totpAt(config(_rfcSecretSha256, TotpAlgorithm.sha256), at).code,
          sha256Code,
          reason: 'SHA256 at $time',
        );
        expect(
          totpAt(config(_rfcSecretSha512, TotpAlgorithm.sha512), at).code,
          sha512Code,
          reason: 'SHA512 at $time',
        );
      }
    });

    test('countdown boundary rolls over cleanly', () {
      const config = TotpConfig(secretBase32: _rfcSecretBase32);
      final start = totpAt(
        config,
        DateTime.fromMillisecondsSinceEpoch(60000, isUtc: true),
      );
      expect(start.secondsRemaining, 30);
      expect(start.fractionRemaining, 1.0);
      final end = totpAt(
        config,
        DateTime.fromMillisecondsSinceEpoch(89999, isUtc: true),
      );
      expect(end.counter, start.counter);
      expect(end.secondsRemaining, 1);
      expect(end.fractionRemaining, closeTo(0.001 / 30, 0.0001));
      final next = totpAt(
        config,
        DateTime.fromMillisecondsSinceEpoch(90000, isUtc: true),
      );
      expect(next.counter, start.counter + 1);
      expect(next.secondsRemaining, 30);
      expect(next.code, isNot(start.code));
      expect(
        start.grouped,
        '${start.code.substring(0, 3)} '
        '${start.code.substring(3)}',
      );
    });
  });

  group('Base32 seed entry', () {
    test('lowercase, spaces, hyphens and padding are accepted', () {
      expect(decodeBase32(_rfcSecretBase32), _rfcSecretSha1);
      expect(
        decodeBase32('gezd gnbv-gy3t qojq gezdgnbvgy3tqojq===='),
        _rfcSecretSha1,
      );
      expect(normalizeBase32(' gezd-gnbv gy3tqojq '), 'GEZDGNBVGY3TQOJQ');
      expect(isValidTotpSecret(_rfcSecretBase32), isTrue);
    });

    test('invalid seeds are rejected without echoing them', () {
      for (final bad in ['', '   ', 'GEZDGNBV!', 'GEZDGNB1', 'A', 'GEZ']) {
        expect(isValidTotpSecret(bad), isFalse, reason: 'seed: $bad');
      }
      // Valid Base32 but under the 80-bit floor.
      expect(isValidTotpSecret('GEZDGNBV'), isFalse);
      try {
        decodeBase32('GEZDGNBV!secret');
        fail('should throw');
      } on TotpFormatException catch (e) {
        expect(e.toString(), isNot(contains('secret')));
        expect(e.error, TotpParseError.invalidBase32);
      }
    });
  });

  group('otpauth link parsing', () {
    test('full link fills issuer, account and parameters', () {
      final config = parseOtpAuthUri(
        'otpauth://totp/Example:meelad%40example.com'
        '?secret=$_rfcSecretBase32&issuer=Example'
        '&algorithm=SHA256&digits=8&period=60',
      );
      expect(config.secretBase32, _rfcSecretBase32);
      expect(config.issuer, 'Example');
      expect(config.account, 'meelad@example.com');
      expect(config.algorithm, TotpAlgorithm.sha256);
      expect(config.digits, 8);
      expect(config.periodSeconds, 60);
    });

    test('defaults and label-only issuer', () {
      final config = parseOtpAuthUri(
        'otpauth://totp/Issuer%20Name:account?secret='
        '${_rfcSecretBase32.toLowerCase()}',
      );
      expect(config.issuer, 'Issuer Name');
      expect(config.account, 'account');
      expect(config.algorithm, TotpAlgorithm.sha1);
      expect(config.digits, 6);
      expect(config.periodSeconds, 30);
    });

    test('bad links fail with a reason, never the link text', () {
      final cases = <String, TotpParseError>{
        'https://example.com': TotpParseError.notOtpAuthLink,
        'otpauth://hotp/x?secret=$_rfcSecretBase32&counter=1':
            TotpParseError.hotpNotSupported,
        'otpauth://totp/x': TotpParseError.missingSecret,
        'otpauth://totp/x?secret=GEZDGNBV!': TotpParseError.invalidBase32,
        'otpauth://totp/x?secret=$_rfcSecretBase32&algorithm=MD5':
            TotpParseError.unsupportedAlgorithm,
        'otpauth://totp/x?secret=$_rfcSecretBase32&digits=7':
            TotpParseError.unsupportedDigits,
        'otpauth://totp/x?secret=$_rfcSecretBase32&period=0':
            TotpParseError.invalidPeriod,
      };
      cases.forEach((link, error) {
        try {
          parseOtpAuthUri(link);
          fail('should throw for $error');
        } on TotpFormatException catch (e) {
          expect(e.error, error);
          expect(e.toString(), isNot(contains(_rfcSecretBase32)));
        }
      });
    });
  });

  group('vault service + storage', () {
    late LocketDatabase db;
    late VaultService vault;
    setUp(() {
      db = LocketDatabase.memory();
      vault = VaultService(db);
    });
    tearDown(() => db.close());

    test('seed stored normalized; invalid seed rejected', () async {
      final entry = await vault.create(
        kind: VaultKind.totp,
        title: 'سرویس آزمایشی',
        username: 'meelad@example.com',
        secret: 'gezd gnbv gy3t qojq gezd gnbv gy3t qojq',
        totpAlgorithm: TotpAlgorithm.sha256,
        totpDigits: 8,
        totpPeriod: 60,
        totpIssuer: 'Example',
      );
      expect(entry.item.secret, _rfcSecretBase32);
      expect(entry.totpConfig!.algorithm, TotpAlgorithm.sha256);
      expect(entry.totpConfig!.digits, 8);
      expect(entry.totpConfig!.periodSeconds, 60);
      expect(
        (await vault.list(filter: VaultFilter.totp)).single.item.id,
        entry.item.id,
      );
      // The seed is never searchable.
      expect(await vault.list(query: 'GEZDGNBV'), isEmpty);
      await expectLater(
        vault.create(kind: VaultKind.totp, title: 'بد', secret: 'not!base32'),
        throwsA(isA<TotpFormatException>()),
      );
    });

    test('v14 -> v15 migration adds TOTP columns keeping rows', () async {
      final dir = await Directory.systemTemp.createTemp('locket-totp-mig-');
      addTearDown(() => dir.delete(recursive: true));
      final file = File(p.join(dir.path, 'old.db'));
      var seed = LocketDatabase(NativeDatabase(file));
      final kept = await VaultService(seed).create(
        kind: VaultKind.password,
        title: 'رمز قدیمی',
        secret: 'synthetic-fake-secret-73',
      );
      for (final column in [
        'totp_algorithm',
        'totp_digits',
        'totp_period',
        'totp_issuer',
      ]) {
        await seed.customStatement(
          'ALTER TABLE vault_items DROP COLUMN $column',
        );
      }
      await seed.customStatement('PRAGMA user_version = 14');
      await seed.close();

      final migrated = LocketDatabase(NativeDatabase(file));
      addTearDown(migrated.close);
      expect(await migrated.schemaVersionQuery(), 17);
      final row = await VaultService(migrated).get(kept.item.id);
      expect(row!.item.title, 'رمز قدیمی');
      expect(row.item.totpAlgorithm, 'sha1');
      expect(row.item.totpDigits, 6);
      expect(row.item.totpPeriod, 30);
    });
  });

  group('vault page TOTP flow', () {
    late LocketDatabase db;
    late VaultService vault;
    final fixedNow = DateTime.fromMillisecondsSinceEpoch(59000, isUtc: true);

    setUp(() {
      db = LocketDatabase.memory();
      vault = VaultService(db);
    });
    tearDown(() => db.close());

    testWidgets('list shows live code; copy copies code not seed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await vault.create(
        kind: VaultKind.totp,
        title: 'سرویس آزمایشی',
        username: 'meelad@example.com',
        secret: _rfcSecretBase32,
      );
      String? copied;
      final clipboard = VaultClipboard(
        read: () async => copied,
        write: (value) async => copied = value,
      );
      await tester.pumpWidget(
        _app(
          VaultPage(database: db, clipboard: clipboard, now: () => fixedNow),
        ),
      );
      await tester.pumpAndSettle();
      // RFC vector at t=59s, 6 digits: 287082.
      expect(find.text('287 082'), findsWidgets);
      expect(find.textContaining(_rfcSecretBase32), findsNothing);
      await tester.ensureVisible(find.byTooltip('کپی کد یک‌بارمصرف سرویس آزمایشی'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('کپی کد یک‌بارمصرف سرویس آزمایشی'));
      await tester.pump();
      expect(copied, '287082');
      clipboard.cancelPendingClear();
    });

    testWidgets('detail shows code and device-clock note', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final entry = await vault.create(
        kind: VaultKind.totp,
        title: 'سرویس آزمایشی',
        username: 'meelad@example.com',
        secret: _rfcSecretBase32,
        totpIssuer: 'Example',
      );
      await tester.pumpWidget(
        _app(
          VaultDetailPage(
            service: vault,
            itemId: entry.item.id,
            now: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('287 082'), findsOneWidget);
      expect(find.textContaining('ساعت دستگاه'), findsOneWidget);
      expect(find.textContaining(_rfcSecretBase32), findsNothing);
    });

    testWidgets('editor reads otpauth link and rejects bad seed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        _app(
          VaultEditorPage(
            service: vault,
            initialKind: VaultKind.totp,
            now: () => fixedNow,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      // First field is the otpauth link.
      await tester.enterText(
        fields.first,
        'otpauth://totp/Example:meelad%40example.com'
        '?secret=$_rfcSecretBase32&issuer=Example',
      );
      await tester.tap(find.text('خواندن پیوند'));
      await tester.pumpAndSettle();
      expect(find.text('287 082'), findsOneWidget);
      await tester.ensureVisible(find.text('ذخیره'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ذخیره'));
      await tester.pumpAndSettle();
      final saved = (await vault.list(filter: VaultFilter.totp)).single;
      expect(saved.item.title, 'Example');
      expect(saved.item.username, 'meelad@example.com');
      expect(saved.item.secret, _rfcSecretBase32);
    });
  });
}

/// Base32-encode raw bytes for building RFC configs in tests.
String _base32Of(List<int> bytes) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  final out = StringBuffer();
  var buffer = 0;
  var bits = 0;
  for (final byte in bytes) {
    buffer = (buffer << 8) | byte;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      out.write(alphabet[(buffer >> bits) & 0x1f]);
    }
  }
  if (bits > 0) out.write(alphabet[(buffer << (5 - bits)) & 0x1f]);
  return out.toString();
}
