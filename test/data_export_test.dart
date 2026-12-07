import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/features/accounting/accounting_models.dart';
import 'package:locket/features/accounting/ledger_store.dart';
import 'package:locket/features/authenticator/authenticator_models.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:locket/features/authenticator/totp.dart';
import 'package:locket/features/daftarche/notebook_models.dart';
import 'package:locket/features/daftarche/notebook_store.dart';
import 'package:locket/features/more/data_export.dart';
import 'package:locket/features/reminders/dues.dart';

import 'memory_backend.dart';

/// Data export (R-090, D-088): the JSON builder produces a complete
/// file, and no secret value — CVV2, Notebook passwords, Credential
/// values, Authenticator secrets — can appear in it. Tests use
/// synthetic values only.
void main() {
  // Synthetic data. The "secret" strings below are never handed to
  // the builder: they stand for the values that live only in the
  // secure vault, and the test proves none of them reaches the file.
  // The CVV2 is '987' on purpose: '123' would also match the
  // synthetic account number, so it could not prove anything.
  const cvv2 = '987';
  const notebookPassword = 'nb-secret-pw-123';
  const credentialValue = 'cred-secret-value-456';
  const authenticatorSecret = 'JBSWY3DPEHPK3PXP';

  BankAccount syntheticAccount() {
    return BankAccount(
      id: 'acc-1',
      bankName: 'Tejarat',
      cardNumber: '6037991122334455',
      accountNumber: '1234567890',
      iban: 'IR820150000001234567890123',
      balanceToman: 1500000,
      expiry: '08/29',
      sender: '300033',
      accountClue: '4455',
      ledgerAccountId: 'ledger-acc-1',
      createdAtMillis: 1700000000000,
      lastSmsDateMillis: 1700000100000,
      updatedAtMillis: 1700000200000,
    );
  }

  List<LedgerDocument> syntheticDocuments() {
    return [
      LedgerDocument(
        id: 'doc-open-acc-1',
        accountId: 'acc-1',
        kind: 'opening',
        amountToman: 1000000,
        statedBalanceToman: 1000000,
        smsDateMillis: 1700000000000,
        description: 'Opening balance from SMS',
        createdAtMillis: 1700000000000,
      ),
      LedgerDocument(
        id: 'doc-tx-1',
        accountId: 'acc-1',
        kind: 'transaction',
        amountToman: 500000,
        statedBalanceToman: 1500000,
        smsDateMillis: 1700000100000,
        // The reason/source of the transaction, carried in the
        // description (R-088 records reasons the same way).
        description: 'Shopping at the market',
        createdAtMillis: 1700000100000,
      ),
    ];
  }

  List<int> buildBytes() {
    return DataExport.buildBytes(
      accounts: [syntheticAccount()],
      documents: syntheticDocuments(),
      otherAssets: [
        OtherAsset(
          kind: 'cash',
          name: 'Wallet cash',
          amount: 250000,
          id: 'asset-1',
          updatedAtMillis: 1700000000000,
        ),
      ],
      notebookProfiles: [
        EmailProfile(
          id: 'profile-1',
          email: 'owner@example.com',
          description: 'Main mailbox',
          // A password IS stored in the vault for this profile; the
          // export must carry only this flag, never the value.
          hasPassword: true,
          updatedAtMillis: 1700000000000,
          secretUpdatedAtMillis: 1700000000000,
        ),
      ],
      notebookCredentials: [
        NotebookCredential(
          id: 'cred-1',
          profileId: 'profile-1',
          title: 'GitHub PAT',
          hasValue: true,
          updatedAtMillis: 1700000000000,
          secretUpdatedAtMillis: 1700000000000,
        ),
      ],
      notebookPresets: [
        CredentialPreset(
          id: 'preset-1',
          title: 'GitHub PAT',
          updatedAtMillis: 1700000000000,
        ),
      ],
      authenticatorAccounts: [
        AuthenticatorAccount(
          id: 'auth-1',
          issuer: 'GitHub',
          accountName: 'owner@example.com',
          algorithm: TotpAlgorithm.sha1,
          digits: 6,
          period: 30,
          updatedAtMillis: 1700000000000,
          secretUpdatedAtMillis: 1700000000000,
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
      exportedAt: DateTime.utc(2026, 12, 4, 10, 30),
    );
  }

  Map<String, dynamic> decode(List<int> bytes) {
    return jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
  }

  test('file name is locket-export-YYYYMMDD.json in Latin digits', () {
    expect(
      DataExport.fileNameFor(DateTime(2026, 12, 4)),
      'locket-export-20261204.json',
    );
    expect(
      DataExport.fileNameFor(DateTime(2026, 1, 5)),
      'locket-export-20260105.json',
    );
  });

  test('builder produces a complete export file', () {
    final doc = decode(buildBytes());

    expect(doc['format'], 'locket-export');
    expect(doc['formatVersion'], 2);
    expect(doc['app'], 'Locket');
    expect(doc['exportedAt'], '2026-12-04T10:30:00.000Z');

    final accounts = doc['bankAccounts'] as List;
    expect(accounts, hasLength(1));
    expect(accounts.first['bankName'], 'Tejarat');
    expect(accounts.first['cardNumber'], '6037991122334455');
    expect(accounts.first['balanceToman'], 1500000);
    expect(accounts.first['expiry'], '08/29');

    final documents = doc['ledgerDocuments'] as List;
    expect(documents, hasLength(2));
    final transaction = documents.firstWhere(
      (d) => d['kind'] == 'transaction',
    ) as Map<String, dynamic>;
    expect(transaction['amountToman'], 500000);
    expect(transaction['description'], 'Shopping at the market');
    expect(transaction['statedBalanceToman'], 1500000);

    final assets = doc['otherAssets'] as List;
    expect(assets, hasLength(1));
    expect(assets.first['name'], 'Wallet cash');
    expect(assets.first['amount'], 250000);

    // R-119 (v2): dues ride the export, so wipe-and-import equals
    // the original.
    final dues = doc['dues'] as List;
    expect(dues, hasLength(1));
    expect(dues.first['title'], 'Rent cheque');
    expect(dues.first['amountToman'], 3000000);
    expect(dues.first['direction'], 'pay');

    final notebook = doc['notebook'] as Map<String, dynamic>;
    final profiles = notebook['profiles'] as List;
    expect(profiles, hasLength(1));
    expect(profiles.first['email'], 'owner@example.com');
    expect(profiles.first['description'], 'Main mailbox');
    final credentials = notebook['credentials'] as List;
    expect(credentials, hasLength(1));
    expect(credentials.first['title'], 'GitHub PAT');
    expect(credentials.first['profileId'], 'profile-1');
    final presets = notebook['presets'] as List;
    expect(presets, hasLength(1));
    expect(presets.first['title'], 'GitHub PAT');

    final authenticator = doc['authenticator'] as Map<String, dynamic>;
    final authAccounts = authenticator['accounts'] as List;
    expect(authAccounts, hasLength(1));
    expect(authAccounts.first['issuer'], 'GitHub');
    expect(authAccounts.first['accountName'], 'owner@example.com');
    expect(authAccounts.first['algorithm'], 'SHA1');
    expect(authAccounts.first['digits'], 6);
    expect(authAccounts.first['period'], 30);
  });

  test('export contains no secret values and no CVV2', () {
    final bytes = buildBytes();
    final text = utf8.decode(bytes);

    // None of the vault-only values may appear anywhere in the file.
    expect(text, isNot(contains(cvv2)));
    expect(text, isNot(contains(notebookPassword)));
    expect(text, isNot(contains(credentialValue)));
    expect(text, isNot(contains(authenticatorSecret)));

    // No secret-shaped key may exist at all, whatever its value.
    // 'secretUpdatedAtMillis' is the one allowed exception: it is a
    // timestamp (when the secret changed), not a secret, and the
    // sync ordering needs it. 'hasPassword' / 'hasValue' are the
    // matching existence flags, not values.
    final keys = <String>{};
    void collectKeys(Object? node) {
      if (node is Map) {
        for (final entry in node.entries) {
          keys.add(entry.key.toString());
          collectKeys(entry.value);
        }
      } else if (node is List) {
        for (final item in node) {
          collectKeys(item);
        }
      }
    }

    collectKeys(decode(bytes));
    for (final key in keys) {
      final lower = key.toLowerCase();
      expect(lower, isNot('cvv2'));
      expect(lower, isNot('secret'));
      expect(lower, isNot('password'));
      expect(lower, isNot('value'));
      if (lower.contains('secret')) {
        expect(lower, 'secretupdatedatmillis');
      }
    }

    // The structure flags that a secret exists stay; the values do not.
    final doc = decode(bytes);
    final notebook = doc['notebook'] as Map<String, dynamic>;
    final profile =
        (notebook['profiles'] as List).first as Map<String, dynamic>;
    expect(profile['hasPassword'], isTrue);
    expect(profile.containsKey('password'), isFalse);
    final credential =
        (notebook['credentials'] as List).first as Map<String, dynamic>;
    expect(credential['hasValue'], isTrue);
    expect(credential.containsKey('value'), isFalse);
  });

  test('exporter loads every section from the stores', () async {
    final backend = MemoryBackend();
    await backend.saveList(
      LedgerStore.accountsKey,
      [syntheticAccount().toJson()],
    );
    await backend.saveList(
      LedgerStore.documentsKey,
      syntheticDocuments().map((d) => d.toJson()).toList(),
    );
    await backend.saveList(
      DataExporter.otherAssetsKey,
      [
        OtherAsset(
          kind: 'gold',
          name: 'Gold coins',
          amount: 2,
          id: 'asset-2',
        ).toJson(),
      ],
    );
    await backend.saveList(
      NotebookStore.profilesKey,
      [
        EmailProfile(
          id: 'profile-1',
          email: 'owner@example.com',
          hasPassword: true,
        ).toJson(),
      ],
    );
    await backend.saveList(
      NotebookStore.credentialsKey,
      [
        NotebookCredential(
          id: 'cred-1',
          profileId: 'profile-1',
          title: 'API Key',
        ).toJson(),
      ],
    );
    await backend.saveList(
      NotebookStore.presetsKey,
      [CredentialPreset(id: 'preset-1', title: 'API Key').toJson()],
    );
    await backend.saveList(
      AuthenticatorStore.accountsKey,
      [
        AuthenticatorAccount(
          id: 'auth-1',
          issuer: 'GitHub',
          accountName: 'owner@example.com',
        ).toJson(),
      ],
    );

    final doc = decode(
      await DataExporter(backend: backend).build(
        exportedAt: DateTime.utc(2026, 12, 4),
      ),
    );

    expect((doc['bankAccounts'] as List), hasLength(1));
    expect((doc['ledgerDocuments'] as List), hasLength(2));
    expect((doc['otherAssets'] as List).first['name'], 'Gold coins');
    expect(
      ((doc['notebook'] as Map)['profiles'] as List).first['email'],
      'owner@example.com',
    );
    expect(
      ((doc['notebook'] as Map)['credentials'] as List).first['title'],
      'API Key',
    );
    expect(
      ((doc['authenticator'] as Map)['accounts'] as List).first['issuer'],
      'GitHub',
    );
  });

  test('exporter throws on corrupt stored data instead of a partial file',
      () async {
    final backend = MemoryBackend();
    // A stored accounts value that cannot be parsed: the production
    // store throws CorruptStoreException for this (C-01), and the
    // fake mirrors it.
    backend.strings[LedgerStore.accountsKey] = 'not json';
    await expectLater(
      DataExporter(backend: backend).build(),
      throwsA(isA<CorruptStoreException>()),
    );
  });

  test('empty stores export as empty sections, not a failure', () {
    final doc = decode(
      DataExport.buildBytes(
        accounts: const [],
        documents: const [],
        otherAssets: const [],
        notebookProfiles: const [],
        notebookCredentials: const [],
        notebookPresets: const [],
        authenticatorAccounts: const [],
        exportedAt: DateTime.utc(2026, 12, 4),
      ),
    );
    expect(doc['bankAccounts'], isEmpty);
    expect(doc['ledgerDocuments'], isEmpty);
    expect(doc['otherAssets'], isEmpty);
    expect((doc['notebook'] as Map)['profiles'], isEmpty);
    expect((doc['authenticator'] as Map)['accounts'], isEmpty);
  });
}
