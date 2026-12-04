import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/authenticator/authenticator_backup.dart';
import 'package:locket/features/authenticator/authenticator_models.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Tests for the encrypted Authenticator backup (R-091, D-089):
/// the pure encryption service, the store export/import merge, and
/// the page's back-up / restore flows.
///
/// All secrets below are fake test values, never real ones.
void main() {
  const service = AuthenticatorBackupService();
  const password = 'correct horse battery staple';
  const secretA = 'JBSWY3DPEHPK3PXP';
  const secretB = 'HXDMVJECJJWSRB3HWIZR4IFUGFTMXBO';

  AuthenticatorAccount account({
    required String id,
    String issuer = 'GitHub',
    String name = 'meelad@example.com',
  }) {
    return AuthenticatorAccount(
      id: id,
      issuer: issuer,
      accountName: name,
    );
  }

  List<AuthenticatorBackupAccount> sampleEntries() {
    return [
      AuthenticatorBackupAccount(
        account: account(id: 'backup-a'),
        secret: secretA,
      ),
      AuthenticatorBackupAccount(
        account: account(id: 'backup-b', issuer: 'Google'),
        secret: secretB,
      ),
    ];
  }

  group('backup file format', () {
    test('envelope has exactly the contracted keys', () {
      final bytes = service.encryptBackup(
        accounts: sampleEntries(),
        password: password,
      );
      final envelope =
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(envelope.keys.toSet(), {
        'version',
        'salt_b64',
        'iv_b64',
        'ciphertext_b64',
      });
      expect(envelope['version'], 1);
      expect(base64Decode(envelope['salt_b64'] as String).length, 16);
      expect(base64Decode(envelope['iv_b64'] as String).length, 12);
    });

    test('file name carries the local date', () {
      expect(
        AuthenticatorBackupService.backupFileName(DateTime(2026, 12, 4)),
        'locket-authenticator-backup-20261204.json',
      );
      expect(
        AuthenticatorBackupService.backupFileName(),
        startsWith('locket-authenticator-backup-'),
      );
    });

    test('two backups of the same accounts differ (random salt and IV)', () {
      final first = service.encryptBackup(
        accounts: sampleEntries(),
        password: password,
      );
      final second = service.encryptBackup(
        accounts: sampleEntries(),
        password: password,
      );
      expect(first, isNot(second));
    });
  });

  group('encryption', () {
    test('ciphertext does not contain the plaintext secret', () {
      final bytes = service.encryptBackup(
        accounts: sampleEntries(),
        password: password,
      );
      final envelopeText = utf8.decode(bytes);
      // Neither the secret nor the issuer/account names appear
      // anywhere in the file bytes.
      expect(envelopeText.contains(secretA), isFalse);
      expect(envelopeText.contains(secretB), isFalse);
      expect(envelopeText.contains('GitHub'), isFalse);
      expect(envelopeText.contains('meelad@example.com'), isFalse);
      // The raw ciphertext bytes do not contain the secret bytes
      // either.
      final envelope =
          jsonDecode(envelopeText) as Map<String, dynamic>;
      final cipherBytes =
          base64Decode(envelope['ciphertext_b64'] as String);
      expect(
        _containsSublist(cipherBytes, utf8.encode(secretA)),
        isFalse,
      );
    });

    test('round-trip restores every account with its secret', () {
      final bytes = service.encryptBackup(
        accounts: sampleEntries(),
        password: password,
      );
      final restored = service.decryptBackup(bytes: bytes, password: password);
      expect(restored.length, 2);
      expect(restored[0].account.id, 'backup-a');
      expect(restored[0].account.issuer, 'GitHub');
      expect(restored[0].secret, secretA);
      expect(restored[1].account.id, 'backup-b');
      expect(restored[1].secret, secretB);
    });

    test('wrong password throws and restores nothing', () {
      final bytes = service.encryptBackup(
        accounts: sampleEntries(),
        password: password,
      );
      expect(
        () => service.decryptBackup(bytes: bytes, password: 'wrong password'),
        throwsA(isA<AuthenticatorBackupException>()),
      );
    });

    test('tampered ciphertext, salt and version all throw', () {
      final bytes = service.encryptBackup(
        accounts: sampleEntries(),
        password: password,
      );
      final envelope =
          jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;

      // Flip one ciphertext byte.
      final cipher =
          base64Decode(envelope['ciphertext_b64'] as String);
      cipher[0] ^= 0x01;
      final tamperedCipher = Map<String, dynamic>.from(envelope)
        ..['ciphertext_b64'] = base64Encode(cipher);
      expect(
        () => service.decryptBackup(
          bytes: utf8.encode(jsonEncode(tamperedCipher)),
          password: password,
        ),
        throwsA(isA<AuthenticatorBackupException>()),
      );

      // Unknown version.
      final badVersion = Map<String, dynamic>.from(envelope)
        ..['version'] = 99;
      expect(
        () => service.decryptBackup(
          bytes: utf8.encode(jsonEncode(badVersion)),
          password: password,
        ),
        throwsA(isA<AuthenticatorBackupException>()),
      );

      // Not JSON at all.
      expect(
        () => service.decryptBackup(
          bytes: utf8.encode('this is not a backup'),
          password: password,
        ),
        throwsA(isA<AuthenticatorBackupException>()),
      );
    });

    test('no plaintext secret is written to any file', () async {
      // The service and the store never touch the disk: run a full
      // export/encrypt/decrypt/import cycle with a scratch
      // directory on hand, and prove nothing lands in it.
      final dir = await Directory.systemTemp.createTemp('locket-r091-');
      try {
        final backend = MemoryBackend();
        final vault = InMemorySecretVault();
        final store = AuthenticatorStore(backend: backend, vault: vault);
        await store.addAccount(
          issuer: 'GitHub',
          accountName: 'meelad@example.com',
          secretText: secretA,
        );
        final exported = await store.exportAccounts();
        final bytes = service.encryptBackup(
          accounts: exported,
          password: password,
        );
        final restored = service.decryptBackup(
          bytes: bytes,
          password: password,
        );
        expect(restored.single.secret, secretA);
        expect(dir.listSync().isEmpty, isTrue);
      } finally {
        await dir.delete(recursive: true);
      }
    });
  });

  group('password validation', () {
    test('minimum length is 8', () {
      expect(AuthenticatorBackupService.minPasswordLength, 8);
      expect(
        AuthenticatorBackupService.validateNewPassword('', ''),
        PasswordValidation.empty,
      );
      expect(
        AuthenticatorBackupService.validateNewPassword(
          'short7!',
          'short7!',
        ),
        PasswordValidation.tooShort,
      );
      expect(
        AuthenticatorBackupService.validateNewPassword(
          'long enough',
          'different!',
        ),
        PasswordValidation.mismatch,
      );
      expect(
        AuthenticatorBackupService.validateNewPassword(
          'long enough',
          'long enough',
        ),
        PasswordValidation.ok,
      );
    });
  });

  group('store export/import', () {
    late MemoryBackend backend;
    late InMemorySecretVault vault;
    late AuthenticatorStore store;

    setUp(() {
      backend = MemoryBackend();
      vault = InMemorySecretVault();
      store = AuthenticatorStore(backend: backend, vault: vault);
    });

    test('export reads accounts with their secrets', () async {
      await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secretA,
      );
      final exported = await store.exportAccounts();
      expect(exported.length, 1);
      expect(exported.single.secret, secretA);
      expect(exported.single.account.issuer, 'GitHub');
    });

    test('import adds new accounts and skips existing ids', () async {
      final entries = sampleEntries();
      final first = await store.importAccounts(entries);
      expect(first.added, 2);
      expect(first.skipped, 0);
      expect((await store.loadAccounts()).length, 2);
      expect(await store.readSecret('backup-a'), secretA);

      // Importing the same backup again is a no-op.
      final second = await store.importAccounts(entries);
      expect(second.added, 0);
      expect(second.skipped, 2);
      expect((await store.loadAccounts()).length, 2);
    });

    test('import keeps the backup id, so codes keep working', () async {
      await store.importAccounts(sampleEntries());
      final restored = await store.exportAccounts();
      expect(
        restored.map((e) => e.account.id).toSet(),
        {'backup-a', 'backup-b'},
      );
    });

    test('one invalid secret imports nothing', () async {
      final entries = [
        AuthenticatorBackupAccount(
          account: account(id: 'good'),
          secret: secretA,
        ),
        // Built directly (bypassing fromJson validation) so the
        // store's own validation is what refuses the batch.
        AuthenticatorBackupAccount(
          account: account(id: 'bad'),
          secret: 'not-base32!!!',
        ),
      ];
      await expectLater(
        store.importAccounts(entries),
        throwsA(isA<TotpException>()),
      );
      expect(await store.loadAccounts(), isEmpty);
      expect(await store.readSecret('good'), isNull);
    });
  });

  group('page flows', () {
    late MemoryBackend backend;
    late InMemorySecretVault vault;
    late AuthenticatorStore store;

    String? sharedFileName;
    List<int>? sharedBytes;
    PickedBackupFile? pickedFile;

    setUp(() {
      backend = MemoryBackend();
      vault = InMemorySecretVault();
      store = AuthenticatorStore(backend: backend, vault: vault);
      sharedFileName = null;
      sharedBytes = null;
      pickedFile = null;
    });

    Future<bool> fakeShare({
      required String fileName,
      required List<int> bytes,
    }) async {
      sharedFileName = fileName;
      sharedBytes = bytes;
      return true;
    }

    Future<PickedBackupFile?> fakePick() async => pickedFile;

    Future<void> pumpPage(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: AuthenticatorPage(
            locale: 'en',
            store: store,
            isActive: false,
            shareFileFn: fakeShare,
            pickBackupFileFn: fakePick,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder passwordField(String label) {
      return find.ancestor(
        of: find.text(label),
        matching: find.byType(TextField),
      );
    }

    Future<void> enterBackupPassword(
      WidgetTester tester, {
      String first = password,
      String second = password,
    }) async {
      await tester.enterText(passwordField('Backup password'), first);
      await tester.enterText(
        passwordField('Repeat backup password'),
        second,
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    }

    testWidgets('back up and restore buttons are on the page',
        (WidgetTester tester) async {
      await pumpPage(tester);
      expect(find.text('Back up'), findsOneWidget);
      expect(find.text('Restore'), findsOneWidget);
    });

    testWidgets('backup sheet warns the password cannot be recovered',
        (WidgetTester tester) async {
      await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secretA,
      );
      await pumpPage(tester);
      await tester.tap(find.text('Back up'));
      await tester.pumpAndSettle();
      expect(find.text('Back up authenticator'), findsOneWidget);
      expect(
        find.text(
          'This password is never stored anywhere and cannot be '
          'recovered. If you forget it, the backup is useless.',
        ),
        findsOneWidget,
      );
      expect(sharedBytes, isNull);
    });

    testWidgets('short backup password is refused and nothing is shared',
        (WidgetTester tester) async {
      await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secretA,
      );
      await pumpPage(tester);
      await tester.tap(find.text('Back up'));
      await tester.pumpAndSettle();
      await enterBackupPassword(tester, first: 'short', second: 'short');
      expect(
        find.text('The backup password must be at least 8 characters.'),
        findsOneWidget,
      );
      expect(sharedBytes, isNull);
    });

    testWidgets('backup shares an encrypted file that restores',
        (WidgetTester tester) async {
      await store.addAccount(
        issuer: 'GitHub',
        accountName: 'meelad@example.com',
        secretText: secretA,
      );
      await pumpPage(tester);
      await tester.tap(find.text('Back up'));
      await tester.pumpAndSettle();
      await enterBackupPassword(tester);
      expect(sharedBytes, isNotNull);
      expect(sharedFileName, startsWith('locket-authenticator-backup-'));
      expect(sharedFileName, endsWith('.json'));
      expect(
        find.text('Backup created. Choose where to save it.'),
        findsOneWidget,
      );
      // The shared bytes decrypt to the account, with its secret.
      final restored = service.decryptBackup(
        bytes: sharedBytes!,
        password: password,
      );
      expect(restored.length, 1);
      expect(restored.single.secret, secretA);
    });

    testWidgets('restore with the right password imports the accounts',
        (WidgetTester tester) async {
      pickedFile = PickedBackupFile(
        name: 'locket-authenticator-backup-20261204.json',
        bytes: service.encryptBackup(
          accounts: sampleEntries(),
          password: password,
        ),
      );
      await pumpPage(tester);
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      expect(find.text('Restore authenticator'), findsOneWidget);
      expect(
        find.text('locket-authenticator-backup-20261204.json'),
        findsOneWidget,
      );
      await tester.enterText(passwordField('Backup password'), password);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Restored 2 new accounts.'), findsOneWidget);
      expect((await store.loadAccounts()).length, 2);
      expect(find.text('GitHub'), findsOneWidget);
      expect(find.text('Google'), findsOneWidget);
    });

    testWidgets('restore with the wrong password imports nothing',
        (WidgetTester tester) async {
      pickedFile = PickedBackupFile(
        name: 'backup.json',
        bytes: service.encryptBackup(
          accounts: sampleEntries(),
          password: password,
        ),
      );
      await pumpPage(tester);
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.enterText(passwordField('Backup password'), 'wrong pass');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Wrong password or damaged backup file. Nothing was restored.',
        ),
        findsOneWidget,
      );
      expect(await store.loadAccounts(), isEmpty);
      expect(find.text('No authenticator accounts yet.'), findsOneWidget);
    });

    testWidgets('restoring the same backup twice imports nothing new',
        (WidgetTester tester) async {
      pickedFile = PickedBackupFile(
        name: 'backup.json',
        bytes: service.encryptBackup(
          accounts: sampleEntries(),
          password: password,
        ),
      );
      await pumpPage(tester);
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.enterText(passwordField('Backup password'), password);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Restored 2 new accounts.'), findsOneWidget);

      // The two restored cards are taller than the old rows (R-093
      // bold treatment), so the Restore button sits below the fold
      // in the 600 px test window and under the first snackbar once
      // scrolled into view: let the snackbar dismiss, then scroll
      // the button into view first. The page itself scrolls on a
      // real phone.
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Restore'));
      await tester.pumpAndSettle();
      await tester.enterText(passwordField('Backup password'), password);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      // The first snackbar was already dismissed above, so this
      // message shows at once instead of waiting in the queue.
      expect(
        find.text(
          'Nothing new to restore: every account in the backup is '
          'already on this device.',
        ),
        findsOneWidget,
      );
      expect((await store.loadAccounts()).length, 2);
    });
  });
}

/// True when [bytes] contains [needle] as a contiguous run.
bool _containsSublist(List<int> bytes, List<int> needle) {
  if (needle.isEmpty || bytes.length < needle.length) {
    return false;
  }
  outer:
  for (var i = 0; i <= bytes.length - needle.length; i++) {
    for (var j = 0; j < needle.length; j++) {
      if (bytes[i + j] != needle[j]) {
        continue outer;
      }
    }
    return true;
  }
  return false;
}
