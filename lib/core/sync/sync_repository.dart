import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../features/accounting/accounting_models.dart';
import '../../features/accounting/cvv_store.dart';
import '../../features/accounting/ledger_store.dart';

import '../../features/authenticator/authenticator_models.dart';
import '../../features/authenticator/authenticator_store.dart';
import '../../features/authenticator/totp.dart';
import '../../features/daftarche/notebook_models.dart';
import '../../features/reminders/dues.dart';
import '../../features/daftarche/notebook_store.dart';
import '../../features/daftarche/secret_vault.dart';
import '../storage/local_store.dart';
import '../utils/ids.dart';
import 'sync_models.dart';

part 'sync_repository_apply.dart';

/// What failed locally: the stored data could not be read
/// ([unreadable], for example corrupted JSON) or could not be written
/// ([unwritable]). The engine maps the two to different messages, so
/// the owner can tell damaged local data from a failed save.
enum SyncLocalFailure { unreadable, unwritable }

/// Thrown when applying remote rows (or collecting local rows) could
/// not be persisted locally. The engine treats this as a failed run:
/// the mirror is not updated, so the next run retries the same work.
class SyncLocalException implements Exception {
  SyncLocalException(
    this.message, {
    this.failure = SyncLocalFailure.unwritable,
  });

  final String message;
  final SyncLocalFailure failure;

  @override
  String toString() => 'SyncLocalException: $message';
}

/// Entity type names used as the `entity` column of sync rows.
abstract final class SyncEntities {
  static const String profile = 'profile';
  static const String credential = 'credential';
  static const String preset = 'preset';
  static const String account = 'account';
  static const String document = 'document';
  static const String asset = 'asset';

  /// Dues (R-115, Phase 3 of the v0.11.0 redesign): cheques,
  /// installments, debts and recurring tasks. The payload carries the
  /// full due JSON, so new fields ride along like every other entity.
  static const String due = 'due';
  static const String monitoredSender = 'monitored_sender';
  static const String ignoredSender = 'ignored_sender';

  /// Authenticator accounts (R-070): the structure row holds the
  /// non-secret account fields; the secret row holds the TOTP secret.
  static const String authenticator = 'authenticator';
  static const String authenticatorSecret = 'authenticator_secret';

  /// Notebook secret rows (R-070): the secret value of a profile
  /// password or a credential, kept apart from the structure row so
  /// a device that already holds the structure (from a pre-R-070
  /// sync) still adopts the secret as a fresh row instead of losing
  /// the merge on a last-write-wins tie with the structure row.
  static const String profileSecret = 'profile_secret';
  static const String credentialSecret = 'credential_secret';
}

/// The local side of the synchronization (R-026): reads the existing
/// stores, expresses their rows as [SyncRow]s and applies remote rows
/// back into the same stores.
///
/// Identity across devices:
/// - Profiles are identified by the normalized email address, so data
///   that was migrated independently on two devices (both devices ran
///   the v0.3.0 migration with their own random ids) merges into one
///   profile instead of duplicating. Profile secrets use the same
///   shared id, so a password set on one device attaches to the same
///   profile on the other.
/// - Presets are identified by their lowercase title for the same
///   reason (both devices seed the same initial catalog).
/// - Accounts, documents, credentials and Authenticator accounts use
///   their local ids, which are already stable: accounts and
///   documents are derived deterministically from the SMS content,
///   credentials and Authenticator accounts are created on one device
///   and then replicated. Two Authenticator accounts for the same
///   issuer and account name created independently on two devices
///   therefore appear as two rows (issuer + account name is not a
///   unique key — one service can hold two accounts under the same
///   name — so merging on it could delete a real account); the owner
///   deletes the duplicate. The same row id on both devices merges
///   by last-write-wins, exactly like every other entity.
///
/// Secrets ARE synchronized since R-070 (D-044): Authenticator
/// secrets travel in `authenticator_secret` rows, profile passwords
/// in `profile_secret` rows and credential values in
/// `credential_secret` rows, through the same offline-first engine.
/// They are still stored only in the secret vault on each device —
/// sync is an additional path, not a replacement — and they are
/// never logged. The vault is optional here only so tests can build
/// a repository without one; without a vault no secret row is
/// collected or applied.
///
/// What is NOT synchronized (device-local by design):
/// - Cached account balances and SMS processing marks: balances are
///   recomputed from the ledger documents on every apply, and
///   processed-SMS bookkeeping is a device-local dedup cache.
/// - The pending transaction-reason list (R-088, D-086): the
///   'pending_transaction_reasons' key is never read by
///   [collectLocal] and has no sync entity, so which SMS
///   transactions still await a reason stays on this device only.
///   The reason itself IS synced — it rides on the document row,
///   like every other document field.
class SyncRepository {
  SyncRepository({required this.backend, this._vault});

  final LedgerBackend backend;

  /// The secret vault, or null when this repository has no access to
  /// one: secret rows are then neither collected nor applied.
  final SecretVault? _vault;

  static const String mirrorKey = 'sync_mirror';
  static const String deletedHash = 'DELETED';

  String _hash16(String input) {
    return sha256.convert(utf8.encode(input)).toString().substring(0, 16);
  }

  /// The shared identity of a profile row: derived from the
  /// normalized email, so the same mailbox always maps to one row.
  String profileSyncId(String normalizedEmail) =>
      'profile-${_hash16(normalizedEmail)}';

  /// The shared identity of a preset row: derived from the lowercase
  /// title.
  String presetSyncId(String title) =>
      'preset-${_hash16(title.trim().toLowerCase())}';

  String _senderSyncId(String sender, String entity) =>
      '$entity-${_hash16(sender)}';

  // ---------- Collect ----------

  /// Fails a collect when a stored list holds a row without an id
  /// (C-S05 for documents, R3-C01 for every other entity except
  /// assets): a damaged row would otherwise collapse onto id '' and
  /// be pushed, applied or overwritten as if it were one row, and
  /// the engine skips empty ids on push — so the run fails here
  /// instead of syncing a broken store. Assets are the exception: a
  /// stored asset without an id is legitimate legacy data (saved
  /// before synchronization), and the engine already skips it on
  /// push while the owning page backfills the id on the next save —
  /// throwing here would break that migration (see
  /// sync_engine_test.dart 'rows with an empty id are never
  /// pushed').
  static void _requireRowIds(
    List<Map<String, dynamic>> rows,
    String key,
    String what,
  ) {
    if (rows.any((json) => (json['id'] as String? ?? '').isEmpty)) {
      throw SyncLocalException(
        'stored list $key has a $what without an id',
        failure: SyncLocalFailure.unreadable,
      );
    }
  }

  /// All live local rows, grouped by entity.
  Future<Map<String, List<SyncRow>>> collectLocal() async {
    final result = <String, List<SyncRow>>{};

    final profiles = await _loadJsonList(NotebookStore.profilesKey);
    _requireRowIds(profiles, NotebookStore.profilesKey, 'profile');
    result[SyncEntities.profile] = profiles.map((json) {
      final profile = EmailProfile.fromJson(json);
      return SyncRow(
        entity: SyncEntities.profile,
        id: profileSyncId(profile.normalizedEmail),
        payload: {
          'email': profile.email,
          'description': profile.description,
          'updatedAtMillis': profile.updatedAtMillis,
        },
        updatedAtMs: profile.updatedAtMillis,
      );
    }).toList();

    // Profile passwords (R-070) ride in their own rows: a device
    // that already holds the profile structure from a pre-R-070 sync
    // adopts the password as a fresh row, with no last-write-wins
    // tie against the structure row's timestamp.
    result[SyncEntities.profileSecret] =
        await _collectProfileSecrets(profiles);

    final profilesLive = profiles.map(EmailProfile.fromJson).toList();
    String profileKeyFor(String profileId) {
      final match = profilesLive
          .where((p) => p.id == profileId)
          .toList();
      if (match.isEmpty) {
        return '';
      }
      return profileSyncId(match.first.normalizedEmail);
    }

    final credentials = await _loadJsonList(NotebookStore.credentialsKey);
    _requireRowIds(credentials, NotebookStore.credentialsKey, 'credential');
    result[SyncEntities.credential] = credentials.map((json) {
      final credential = NotebookCredential.fromJson(json);
      return SyncRow(
        entity: SyncEntities.credential,
        id: credential.id,
        payload: {
          // hasValue is deliberately excluded: it describes the local
          // vault, not shared data.
          'profileKey': profileKeyFor(credential.profileId),
          'title': credential.title,
          'updatedAtMillis': credential.updatedAtMillis,
        },
        updatedAtMs: credential.updatedAtMillis,
      );
    }).toList();

    // Credential values (R-070), in their own rows, for the same
    // reason as profile passwords above.
    result[SyncEntities.credentialSecret] =
        await _collectCredentialSecrets(credentials);

    final presets = await _loadJsonList(NotebookStore.presetsKey);
    _requireRowIds(presets, NotebookStore.presetsKey, 'preset');
    result[SyncEntities.preset] = presets.map((json) {
      final preset = CredentialPreset.fromJson(json);
      return SyncRow(
        entity: SyncEntities.preset,
        id: presetSyncId(preset.title),
        payload: {
          'title': preset.title,
          'updatedAtMillis': preset.updatedAtMillis,
        },
        updatedAtMs: preset.updatedAtMillis,
      );
    }).toList();

    final accounts = await _loadJsonList(LedgerStore.accountsKey);
    _requireRowIds(accounts, LedgerStore.accountsKey, 'account');
    result[SyncEntities.account] = accounts.map((json) {
      final account = BankAccount.fromJson(json);
      return SyncRow(
        entity: SyncEntities.account,
        id: account.id,
        payload: {
          // balanceToman and lastSmsDateMillis are deliberately
          // excluded: the balance is the ledger sum, recomputed from
          // the synchronized documents on every device, and the SMS
          // marker is device-local processing state.
          'bankName': account.bankName,
          'cardNumber': account.cardNumber,
          'accountNumber': account.accountNumber,
          'iban': account.iban,
          'sender': account.sender,
          'accountClue': account.accountClue,
          'ledgerAccountId': account.ledgerAccountId,
          'createdAtMillis': account.createdAtMillis,
          'updatedAtMillis': account.updatedAtMillis,
        },
        updatedAtMs: account.updatedAtMillis,
      );
    }).toList();

    final documents = await _loadJsonList(LedgerStore.documentsKey);
    _requireRowIds(documents, LedgerStore.documentsKey, 'document');
    result[SyncEntities.document] = documents.map((json) {
      final document = LedgerDocument.fromJson(json);
      return SyncRow(
        entity: SyncEntities.document,
        id: document.id,
        payload: document.toJson(),
        // The last-modified time, not the creation time: a reason
        // set later must win the merge over a copy of the same SMS
        // created later on another device (C-S01).
        updatedAtMs: document.updatedAtMillis,
      );
    }).toList();

    final assets = await _loadJsonList('other_assets');
    // No empty-id guard here (R3-C01): a stored asset without an id
    // is legitimate legacy data, not damage — the engine skips it on
    // push and the owning page backfills the id on the next save.
    // See the doc comment on [_requireRowIds].
    result[SyncEntities.asset] = assets.map((json) {
      final asset = OtherAsset.fromJson(json);
      return SyncRow(
        entity: SyncEntities.asset,
        id: asset.id,
        payload: {
          'kind': asset.kind,
          'name': asset.name,
          'amount': asset.amount,
          'updatedAtMillis': asset.updatedAtMillis,
        },
        updatedAtMs: asset.updatedAtMillis,
      );
    }).toList();

    // Dues (R-115): the payload is the stored row itself, so every
    // field travels without a field-by-field re-copy.
    final dues = await _loadJsonList(DuesStore.storageKey);
    result[SyncEntities.due] = dues
        .map(Due.fromJson)
        .where((due) => due.id.isNotEmpty)
        .map((due) => SyncRow(
              entity: SyncEntities.due,
              id: due.id,
              payload: due.toJson(),
              updatedAtMs: due.updatedAtMillis,
            ))
        .toList();

    // Authenticator accounts (R-070): the structure row holds the
    // non-secret fields; the TOTP secret rides in its own row, so a
    // device that has never seen the account adopts both as fresh
    // rows. Without a vault neither is collected: a structure row
    // without its secret would create a dead account on the other
    // device, and that device would then fail every sync trying to
    // read the secret it does not have.
    final authAccounts =
        await _loadJsonList(AuthenticatorStore.accountsKey);
    _requireRowIds(
      authAccounts,
      AuthenticatorStore.accountsKey,
      'authenticator account',
    );
    if (_vault == null) {
      result[SyncEntities.authenticator] = [];
      result[SyncEntities.authenticatorSecret] = [];
    } else {
      result[SyncEntities.authenticator] = authAccounts.map((json) {
        final account = AuthenticatorAccount.fromJson(json);
        return SyncRow(
          entity: SyncEntities.authenticator,
          id: account.id,
          payload: {
            'issuer': account.issuer,
            'accountName': account.accountName,
            'algorithm': account.algorithm.uriName,
            'digits': account.digits,
            'period': account.period,
            'updatedAtMillis': account.updatedAtMillis,
          },
          updatedAtMs: account.updatedAtMillis,
        );
      }).toList();
      result[SyncEntities.authenticatorSecret] =
          await _collectAuthenticatorSecrets(authAccounts);
    }

    final monitored = await _loadStringListStrict(
      LedgerStore.monitoredSendersKey,
    );
    result[SyncEntities.monitoredSender] = monitored
        .map((sender) => SyncRow(
              entity: SyncEntities.monitoredSender,
              id: _senderSyncId(sender, SyncEntities.monitoredSender),
              payload: {'sender': sender},
              updatedAtMs: 0,
            ))
        .toList();

    final ignored = await _loadStringListStrict(
      LedgerStore.ignoredSendersKey,
    );
    result[SyncEntities.ignoredSender] = ignored
        .map((sender) => SyncRow(
              entity: SyncEntities.ignoredSender,
              id: _senderSyncId(sender, SyncEntities.ignoredSender),
              payload: {'sender': sender},
              updatedAtMs: 0,
            ))
        .toList();

    return result;
  }

  /// Reads a secret the structure says this device holds. A claimed
  /// secret that cannot be read is corruption, not an absent secret:
  /// returning "no secret" here would make the engine read "row in
  /// the mirror but absent locally" as a deletion and push a
  /// tombstone for a secret another device still holds. It throws
  /// [SyncLocalException] instead, so the run aborts with no push
  /// and no mirror write — the pull step already ran, so a copy the
  /// server holds heals the local vault before the next collect.
  Future<String> _readClaimedSecret(String vaultKey) async {
    final vault = _vault;
    final value = vault == null ? null : await vault.read(vaultKey);
    if (value == null) {
      throw SyncLocalException(
        'a stored secret could not be read',
        failure: SyncLocalFailure.unreadable,
      );
    }
    return value;
  }

  /// The ordering key of a secret: its own change time when the
  /// device recorded one, otherwise the parent row's change time
  /// (data created before R-070 never recorded a separate one).
  static int _secretTimestamp(
    int secretUpdatedAtMillis,
    int updatedAtMillis,
  ) {
    return secretUpdatedAtMillis != 0
        ? secretUpdatedAtMillis
        : updatedAtMillis;
  }

  /// Secret rows for profiles that hold a password. Without a vault
  /// no secret row is collected at all.
  Future<List<SyncRow>> _collectProfileSecrets(
    List<Map<String, dynamic>> profileJson,
  ) async {
    if (_vault == null) {
      return [];
    }
    final rows = <SyncRow>[];
    for (final json in profileJson) {
      final profile = EmailProfile.fromJson(json);
      if (!profile.hasPassword) {
        continue;
      }
      final password = await _readClaimedSecret(
        NotebookStore.profileSecretPrefix + profile.id,
      );
      rows.add(SyncRow(
        entity: SyncEntities.profileSecret,
        id: profileSyncId(profile.normalizedEmail),
        payload: {'password': password},
        updatedAtMs: _secretTimestamp(
          profile.secretUpdatedAtMillis,
          profile.updatedAtMillis,
        ),
      ));
    }
    return rows;
  }

  /// Secret rows for credentials that hold a value.
  Future<List<SyncRow>> _collectCredentialSecrets(
    List<Map<String, dynamic>> credentialJson,
  ) async {
    if (_vault == null) {
      return [];
    }
    final rows = <SyncRow>[];
    for (final json in credentialJson) {
      final credential = NotebookCredential.fromJson(json);
      if (!credential.hasValue) {
        continue;
      }
      final value = await _readClaimedSecret(
        NotebookStore.credentialSecretPrefix + credential.id,
      );
      rows.add(SyncRow(
        entity: SyncEntities.credentialSecret,
        id: credential.id,
        payload: {'value': value},
        updatedAtMs: _secretTimestamp(
          credential.secretUpdatedAtMillis,
          credential.updatedAtMillis,
        ),
      ));
    }
    return rows;
  }

  /// Secret rows for Authenticator accounts. Every stored account
  /// holds a secret: one that cannot be read aborts the run (see
  /// [_readClaimedSecret]) instead of tombstoning it everywhere.
  Future<List<SyncRow>> _collectAuthenticatorSecrets(
    List<Map<String, dynamic>> accountJson,
  ) async {
    if (_vault == null) {
      return [];
    }
    final rows = <SyncRow>[];
    for (final json in accountJson) {
      final account = AuthenticatorAccount.fromJson(json);
      final secret = await _readClaimedSecret(
        AuthenticatorStore.accountSecretPrefix + account.id,
      );
      rows.add(SyncRow(
        entity: SyncEntities.authenticatorSecret,
        id: account.id,
        payload: {'secret': secret},
        updatedAtMs: _secretTimestamp(
          account.secretUpdatedAtMillis,
          account.updatedAtMillis,
        ),
      ));
    }
    return rows;
  }

  // ---------- Apply ----------

  /// Applies remote rows into the local stores, in dependency order
  /// (profiles before credentials, accounts before documents).
  /// Returns the mirror updates for every processed row: after a
  /// successful apply the engine records them so the same remote rows
  /// are not treated as changes again.
  Future<List<SyncRow>> applyRemote(
    List<SyncRow> rows, {
    Map<String, Map<String, dynamic>> knownMirror = const {},
  }) async {
    final mirrorUpdates = <SyncRow>[];
    final byEntity = <String, List<SyncRow>>{};
    for (final row in rows) {
      byEntity.putIfAbsent(row.entity, () => []).add(row);
    }

    await _applyProfiles(
      byEntity[SyncEntities.profile] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyProfileSecrets(
      byEntity[SyncEntities.profileSecret] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyCredentials(
      byEntity[SyncEntities.credential] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyCredentialSecrets(
      byEntity[SyncEntities.credentialSecret] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyPresets(
      byEntity[SyncEntities.preset] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyAccounts(
      byEntity[SyncEntities.account] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyDocuments(
      byEntity[SyncEntities.document] ?? [],
      mirrorUpdates,
    );
    await _refreshAccountBalances();
    await _applyAssets(
      byEntity[SyncEntities.asset] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyDues(
      byEntity[SyncEntities.due] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applySenders(
      byEntity[SyncEntities.monitoredSender] ?? [],
      SyncEntities.monitoredSender,
      LedgerStore.monitoredSendersKey,
      mirrorUpdates,
      knownMirror,
    );
    await _applySenders(
      byEntity[SyncEntities.ignoredSender] ?? [],
      SyncEntities.ignoredSender,
      LedgerStore.ignoredSendersKey,
      mirrorUpdates,
      knownMirror,
    );
    await _applyAuthenticators(
      byEntity[SyncEntities.authenticator] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    await _applyAuthenticatorSecrets(
      byEntity[SyncEntities.authenticatorSecret] ?? [],
      mirrorUpdates,
      knownMirror,
    );
    return mirrorUpdates;
  }

  /// True when the server row should NOT be inserted although the
  /// local row is missing: the mirror (state of the last sync) still
  /// knows the row, so this device deleted it in the meantime and the
  /// deletion must win — the engine pushes a tombstone for it.
  ///
  /// The deletion wins only when the remote row is unchanged since
  /// the last sync. A remote row edited after that sync (its
  /// timestamp is newer than the mirror's) is a newer edit than the
  /// local deletion — the deletion carries no timestamp of its own —
  /// so the edit is kept and applied instead of being tombstoned.
  static bool _knownRowPendingDeletion(
    Map<String, Map<String, dynamic>> knownMirror,
    SyncRow row,
  ) {
    final known = knownMirror['${row.entity}|${row.id}'];
    if (known == null || known['h'] == deletedHash || row.deleted) {
      return false;
    }
    final lastSyncedMs = known['u'] as int? ?? 0;
    return row.updatedAtMs <= lastSyncedMs;
  }

  // ---------- Storage helpers ----------

  /// Reads one stored JSON list. An absent or empty list is empty.
  /// A stored value that cannot be parsed, or parses to the wrong
  /// shape, is corruption — not an empty list: treating it as empty
  /// would make the engine read "row in the mirror but absent
  /// locally" as a deletion and push a tombstone for every mirrored
  /// row of that entity. It throws [SyncLocalException] instead, so
  /// the engine aborts the run with no push and no mirror write.
  ///
  /// The read is strict (C-M01): an undecryptable stored value
  /// throws through [LedgerBackend.loadStringStrict] instead of
  /// reading as missing, exactly like the mirror — the lenient read
  /// was the same mass-tombstone hazard through the entity lists.
  /// A non-map element is corruption too (C-S05): silently dropping
  /// it would let a later save persist the shortened list.
  Future<List<Map<String, dynamic>>> _loadJsonList(String key) async {
    final String? raw;
    try {
      raw = await backend.loadStringStrict(key);
    } on CorruptStoreException {
      throw SyncLocalException(
        'stored list $key could not be read',
        failure: SyncLocalFailure.unreadable,
      );
    }
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        final out = <Map<String, dynamic>>[];
        for (final element in decoded) {
          if (element is! Map) {
            throw SyncLocalException(
              'stored list $key has an invalid entry',
              failure: SyncLocalFailure.unreadable,
            );
          }
          out.add(Map<String, dynamic>.from(element));
        }
        return out;
      }
    } on SyncLocalException {
      rethrow;
    } catch (_) {
      // A list that cannot be parsed is corruption, not an empty
      // list; see the doc comment above.
      throw SyncLocalException(
        'stored list $key could not be parsed',
        failure: SyncLocalFailure.unreadable,
      );
    }
    // Parsed, but the wrong shape (not a list): same corruption.
    throw SyncLocalException(
      'stored list $key has an unexpected shape',
      failure: SyncLocalFailure.unreadable,
    );
  }

  /// Reads one stored string list strictly (C-S08): an entry that
  /// cannot be read back throws [SyncLocalException] instead of
  /// being silently dropped. A dropped sender re-saved by sync
  /// would persist the loss, so the run must fail here instead.
  Future<List<String>> _loadStringListStrict(String key) async {
    try {
      return await backend.loadStringListStrict(key);
    } on CorruptStoreException {
      throw SyncLocalException(
        'stored list $key could not be read',
        failure: SyncLocalFailure.unreadable,
      );
    }
  }

  Future<void> _saveJsonList(
    String key,
    List<Map<String, dynamic>> value,
  ) async {
    if (!await backend.saveString(key, jsonEncode(value))) {
      throw SyncLocalException('local save failed for $key');
    }
  }
}
