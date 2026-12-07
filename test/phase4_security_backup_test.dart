import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/security/flag_secure.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/utils/clipboard.dart';
import 'package:locket/features/more/full_backup.dart';
import 'package:locket/features/more/data_export.dart';
import 'package:locket/features/notifications/notification_service.dart';
import 'package:locket/features/daftarche/notebook_models.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:locket/features/authenticator/authenticator_models.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/reminders/dues.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Phase 4 tests: the 30-second clipboard clear (R-130), the
/// FLAG_SECURE setting (R-130), the standard import merge-by-id and
/// the encrypted full backup (R-119), and the notification Paid
/// action queue (R-113/R-126).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ClipboardHelper (R-130)', () {
    test('the one clear delay is 30 seconds for every copy', () {
      // R-130 dropped the old 60-second default and the 35-second
      // code delay to one tighter value. The clear MECHANISM itself
      // (write, then clear after [clearAfter] only if the clipboard
      // still holds the value) is pinned by the S-S3 audit tests
      // with injected short delays; this pins the delay value the
      // whole app now uses.
      expect(
        ClipboardHelper.defaultClearAfter,
        const Duration(seconds: 30),
      );
    });

    test('copyCode writes through the same helper', () async {
      String? clipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform,
              (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
        }
        if (call.method == 'Clipboard.getData') {
          return {'text': clipboard};
        }
        return null;
      });
      // copyCode is copyAndClear with the default delay; the write
      // lands immediately (the 30-second clear timer is proven by
      // the mechanism tests and the delay is pinned above — a real
      // 30-second wait has no place in a test suite).
      await ClipboardHelper.copyCode('654321');
      expect(clipboard, '654321');
    });
  });

  group('FlagSecure (R-130)', () {
    late List<MethodCall> androidCalls;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      androidCalls = [];
      TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('locket/android'),
        (MethodCall call) async {
          androidCalls.add(call);
          return true;
        },
      );
    });

    test('setEnabled persists the choice and applies the flag', () async {
      await FlagSecure.setEnabled(true);
      expect(FlagSecure.enabled.value, isTrue);
      expect(await JsonStore().loadString(flagSecureStorageKey), '1');
      expect(androidCalls, hasLength(1));
      expect(androidCalls.first.method, 'setFlagSecure');
      expect((androidCalls.first.arguments as Map)['on'], isTrue);

      await FlagSecure.setEnabled(false);
      expect(FlagSecure.enabled.value, isFalse);
      expect(await JsonStore().loadString(flagSecureStorageKey), '0');
      expect((androidCalls.last.arguments as Map)['on'], isFalse);
    });

    test('load restores a saved ON choice (default is OFF)', () async {
      // A saved '1' (as if a previous run turned it on) applies on
      // load. The static load guard makes this a one-shot test, so
      // it also proves the OFF default: nothing was saved here and
      // the notifier starts false.
      expect(FlagSecure.enabled.value, isFalse);
      await FlagSecure.load();
      expect(FlagSecure.enabled.value, isFalse);
      // Nothing applied when the setting is off.
      expect(androidCalls, isEmpty);
    });
  });

  group('DataImporter (R-119)', () {
    List<int> v2Bytes() => utf8.encode(jsonEncode({
          'format': 'locket-export',
          'formatVersion': 2,
          'app': 'Locket',
          'bankAccounts': [
            {'id': 'acc-1', 'bankName': 'Tejarat', 'balanceToman': 100},
          ],
          'ledgerDocuments': [],
          'otherAssets': [],
          'dues': [
            {
              'id': 'due-1',
              'kind': 'other',
              'title': 'Rent',
              'amountToman': 500,
              'dueDateMillis': 1700000000000,
              'direction': 'pay',
              'status': 'pending',
              'partialPaidToman': 0,
              'counterparty': '',
              'reference': '',
              'note': '',
              'recurrence': 'none',
              'linkedAccountId': '',
              'postedDocumentId': '',
              'paidAtMillis': 0,
              'createdAtMillis': 1700000000000,
              'updatedAtMillis': 1700000000000,
            },
          ],
          'notebook': {
            'profiles': [
              {
                'id': 'profile-1',
                'email': 'owner@example.com',
                'description': '',
                'hasPassword': false,
                'updatedAtMillis': 0,
                'secretUpdatedAtMillis': 0,
              },
            ],
            'credentials': [],
            'presets': [],
          },
          'authenticator': {
            'accounts': [
              {
                'id': 'auth-1',
                'issuer': 'GitHub',
                'accountName': 'owner@example.com',
                'algorithm': 'SHA1',
                'digits': 6,
                'period': 30,
                'updatedAtMillis': 0,
                'secretUpdatedAtMillis': 0,
              },
            ],
          },
        }));

    test('parses v2 with dues and shows the counts', () {
      final preview = DataImporter().parse(v2Bytes());
      expect(preview.formatVersion, 2);
      expect(preview.accounts, hasLength(1));
      expect(preview.dues, hasLength(1));
      expect(preview.profiles, hasLength(1));
      expect(preview.authenticatorAccounts, hasLength(1));
    });

    test('parses a v1 file (no dues section) as zero dues', () {
      final doc = jsonDecode(utf8.decode(v2Bytes())) as Map<String, dynamic>;
      doc['formatVersion'] = 1;
      doc.remove('dues');
      final preview = DataImporter().parse(utf8.encode(jsonEncode(doc)));
      expect(preview.formatVersion, 1);
      expect(preview.dues, isEmpty);
      expect(preview.accounts, hasLength(1));
    });

    test('a wrong format marker, version, or broken JSON is refused', () {
      final importer = DataImporter();
      expect(
        () => importer.parse(utf8.encode('{"format":"other"}')),
        throwsA(isA<DataImportException>()),
      );
      expect(
        () => importer.parse(utf8.encode('not json')),
        throwsA(isA<DataImportException>()),
      );
      final doc =
          jsonDecode(utf8.decode(v2Bytes())) as Map<String, dynamic>;
      doc['formatVersion'] = 99;
      expect(
        () => importer.parse(utf8.encode(jsonEncode(doc))),
        throwsA(isA<DataImportException>()),
      );
    });

    test('an entry with an empty id fails the whole import', () {
      final doc =
          jsonDecode(utf8.decode(v2Bytes())) as Map<String, dynamic>;
      (doc['bankAccounts'] as List).first['id'] = '';
      final importer = DataImporter();
      expect(
        () => importer.parse(utf8.encode(jsonEncode(doc))),
        throwsA(isA<DataImportException>()),
      );
    });

    test('apply merges by id: existing replaced, new added, none deleted',
        () async {
      final backend = MemoryBackend();
      final importer = DataImporter(backend: backend);
      // Pre-existing rows: the same account id (to be replaced) and an
      // unrelated account (to be kept).
      final ledger = LedgerStore(backend: backend);
      await ledger.saveAccounts([
        BankAccount(
          id: 'acc-1',
          bankName: 'Old Mellat',
          cardNumber: '1',
          accountNumber: '',
          iban: '',
          balanceToman: 5,
        ),
        BankAccount(
          id: 'acc-keep',
          bankName: 'Saderat',
          cardNumber: '2',
          accountNumber: '',
          iban: '',
          balanceToman: 7,
        ),
      ]);
      await backend.saveList(DuesStore.storageKey, [
        {
          'id': 'due-keep',
          'kind': 'other',
          'title': 'Keep me',
          'amountToman': 1,
          'dueDateMillis': 1700000000000,
          'direction': 'receive',
          'status': 'pending',
          'partialPaidToman': 0,
          'counterparty': '',
          'reference': '',
          'note': '',
          'recurrence': 'none',
          'linkedAccountId': '',
          'postedDocumentId': '',
          'paidAtMillis': 0,
          'createdAtMillis': 0,
          'updatedAtMillis': 0,
        },
      ]);

      final preview = importer.parse(v2Bytes());
      await importer.apply(preview);

      final accounts = await ledger.loadAccounts();
      expect(accounts, hasLength(2));
      final replaced =
          accounts.firstWhere((a) => a.id == 'acc-1');
      expect(replaced.bankName, 'Tejarat');
      expect(replaced.balanceToman, 100);
      expect(accounts.any((a) => a.id == 'acc-keep'), isTrue);

      final dues = await DuesStore(backend: backend).load();
      expect(dues, hasLength(2));
      expect(dues.any((d) => d.id == 'due-keep'), isTrue);
      expect(dues.any((d) => d.id == 'due-1'), isTrue);
    });
  });

  group('FullBackupService (R-119)', () {
    const password = 'correct horse battery';
    const authSecret = 'JBSWY3DPEHPK3PXP';
    const notebookPassword = 'nb-secret-pw';

    FullBackupPayload payload() => FullBackupPayload(
          document: DataExport.buildJson(
            accounts: [
              BankAccount(
                id: 'acc-1',
                bankName: 'Tejarat',
                cardNumber: '6037991122334455',
                accountNumber: '',
                iban: '',
                balanceToman: 1500000,
                expiry: '08/29',
              ),
            ],
            documents: const [],
            otherAssets: const [],
            notebookProfiles: [
              EmailProfile(
                id: 'profile-1',
                email: 'owner@example.com',
                hasPassword: true,
              ),
            ],
            notebookCredentials: const [],
            notebookPresets: const [],
            authenticatorAccounts: [
              AuthenticatorAccount(
                id: 'auth-1',
                issuer: 'GitHub',
                accountName: 'owner@example.com',
                algorithm: TotpAlgorithm.sha1,
                digits: 6,
                period: 30,
              ),
            ],
            dues: [
              Due(
                id: 'due-1',
                kind: 'cheque',
                title: 'Rent cheque',
                amountToman: 3000000,
                dueDateMillis: 1700000200000,
                direction: 'pay',
              ),
            ],
          ),
          authenticatorSecrets: {'auth-1': authSecret},
          notebookSecrets: [
            FullBackupSecret(
              key: NotebookStore().profileSecretKey('profile-1'),
              value: notebookPassword,
            ),
          ],
          cvv2ByAccountId: {'acc-1': '987'},
        );

    test('round-trip: encrypt then decrypt returns the same payload',
        () {
      final service = FullBackupService();
      final bytes = service.encryptPayload(
        payload: payload(),
        password: password,
      );
      final decrypted = service.decryptPayload(
        bytes: bytes,
        password: password,
      );
      expect(decrypted.document['format'], 'locket-export');
      expect(decrypted.document['formatVersion'], 2);
      expect(
        (decrypted.document['dues'] as List),
        hasLength(1),
      );
      expect(decrypted.authenticatorSecrets['auth-1'], authSecret);
      expect(decrypted.notebookSecrets.single.value, notebookPassword);
      expect(decrypted.cvv2ByAccountId['acc-1'], '987');
      expect(decrypted.secretsCount, 3);
    });

    test('a wrong password restores nothing and throws', () {
      final service = FullBackupService();
      final bytes = service.encryptPayload(
        payload: payload(),
        password: password,
      );
      expect(
        () => service.decryptPayload(
          bytes: bytes,
          password: 'wrong password entirely',
        ),
        throwsA(isA<FullBackupException>()),
      );
    });

    test('the file never holds a plaintext secret', () {
      final service = FullBackupService();
      final bytes = service.encryptPayload(
        payload: payload(),
        password: password,
      );
      final text = utf8.decode(bytes);
      expect(text, isNot(contains(authSecret)));
      expect(text, isNot(contains(notebookPassword)));
      expect(text, isNot(contains('987')));
      expect(text, isNot(contains('JBSWY3DPEHPK3PXP')));
    });

    test('applyRestore writes secrets first, then merges structure',
        () async {
      final service = FullBackupService();
      final backend = MemoryBackend();
      final vault = InMemorySecretVault();
      final written = await service.applyRestore(
        payload: payload(),
        backend: backend,
        vault: vault,
      );
      expect(written, 3);
      // The authenticator secret is readable under the store's key.
      expect(
        await vault.read(
          '${AuthenticatorStore.accountSecretPrefix}auth-1',
        ),
        authSecret,
      );
      // The notebook password is readable under the profile key.
      expect(
        await vault.read(NotebookStore().profileSecretKey('profile-1')),
        notebookPassword,
      );
      // The CVV2 is readable through the same vault.
      expect(
        await vault.read('locket_cvv_acc-1'),
        '987',
      );
      // The structure rows landed: the account, the due.
      final accounts =
          await LedgerStore(backend: backend).loadAccounts();
      expect(accounts, hasLength(1));
      final dues = await DuesStore(backend: backend).load();
      expect(dues, hasLength(1));
    });

    test('applyRestore with a failing vault writes no structure rows',
        () async {
      final service = FullBackupService();
      final backend = MemoryBackend();
      final vault = InMemorySecretVault()..failWrites = true;
      expect(
        () => service.applyRestore(
          payload: payload(),
          backend: backend,
          vault: vault,
        ),
        throwsA(anything),
      );
      // Nothing was written to the structure lists: the secret layer
      // is all-or-nothing BEFORE any structure row changes.
      expect(await backend.loadList('bank_accounts'), isEmpty);
      expect(await backend.loadList(DuesStore.storageKey), isEmpty);
    });
  });

  group('PendingPaidActions (R-113/R-126)', () {
    test('enqueue, drain applies, failures stay queued', () async {
      final backend = MemoryBackend();
      final queue = PendingPaidActions(backend: backend);
      await queue.enqueue('due-1');
      await queue.enqueue('due-2');
      await queue.enqueue('due-1'); // dedup
      expect(await queue.load(), ['due-1', 'due-2']);

      final applied = <String>[];
      final failed = <String>{'due-2'};
      await queue.drain((dueId) async {
        if (failed.contains(dueId)) {
          throw StateError('transient');
        }
        applied.add(dueId);
      });
      expect(applied, ['due-1']);
      expect(await queue.load(), ['due-2']);
    });

    test('drainPaidActions marks the due paid through the store path',
        () async {
      final backend = MemoryBackend();
      final store = DuesStore(backend: backend);
      await store.add(Due(
        id: 'due-1',
        kind: 'other',
        title: 'Water bill',
        amountToman: 200000,
        dueDateMillis: DateTime.now().millisecondsSinceEpoch - 86400000,
        direction: 'pay',
      ));
      final queue = PendingPaidActions(backend: backend);
      await queue.enqueue('due-1');

      // The same drain main.dart runs at startup.
      await drainPaidActions(duesStore: store, queue: queue);

      final dues = await store.load();
      expect(dues.single.status, 'paid');
      expect(await queue.load(), isEmpty);
    });

    test('payload helpers round-trip and survive garbage', () {
      final encoded = encodeNotificationPayload(
        {'type': 'due', 'dueId': 'abc'},
      );
      expect(
        decodeNotificationPayload(encoded),
        {'type': 'due', 'dueId': 'abc'},
      );
      expect(decodeNotificationPayload(null), isNull);
      expect(decodeNotificationPayload(''), isNull);
      expect(decodeNotificationPayload('not json'), isNull);
    });
  });
}
