import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import '../../features/accounting/bank_account_card.dart';
import '../../features/accounting/ledger_store.dart';
import '../../features/accounting/other_assets_page.dart';
import '../../features/authenticator/authenticator_models.dart';
import '../../features/authenticator/authenticator_store.dart';
import '../../features/authenticator/totp.dart';
import '../../features/daftarche/notebook_models.dart';
import '../../features/daftarche/notebook_store.dart';
import '../../features/daftarche/secret_vault.dart';
import '../storage/local_store.dart';
import '../utils/ids.dart';
import 'sync_models.dart';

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

  /// All live local rows, grouped by entity.
  Future<Map<String, List<SyncRow>>> collectLocal() async {
    final result = <String, List<SyncRow>>{};

    final profiles = await _loadJsonList(NotebookStore.profilesKey);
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
    result[SyncEntities.document] = documents.map((json) {
      final document = LedgerDocument.fromJson(json);
      return SyncRow(
        entity: SyncEntities.document,
        id: document.id,
        payload: document.toJson(),
        updatedAtMs: document.createdAtMillis,
      );
    }).toList();

    final assets = await _loadJsonList('other_assets');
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

    // Authenticator accounts (R-070): the structure row holds the
    // non-secret fields; the TOTP secret rides in its own row, so a
    // device that has never seen the account adopts both as fresh
    // rows. Without a vault neither is collected: a structure row
    // without its secret would create a dead account on the other
    // device, and that device would then fail every sync trying to
    // read the secret it does not have.
    final authAccounts =
        await _loadJsonList(AuthenticatorStore.accountsKey);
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

    final monitored = await backend.loadStringList(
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

    final ignored = await backend.loadStringList(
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

  Future<void> _applyProfiles(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final list = (await _loadJsonList(NotebookStore.profilesKey))
        .map(EmailProfile.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      if (row.deleted) {
        // A tombstone carries no payload, so the profile it names
        // is found by its shared id (derived from the normalized
        // email), not by the email in the payload — an empty-payload
        // check here would silently drop every profile deletion.
        // The tombstone deletes the local row only when it is newer
        // than the local edit: the same last-write-wins rule as for
        // live rows, where a tie keeps the local row. The losing
        // tombstone is still recorded in the mirror (below), so the
        // diff step pushes the surviving local edit.
        final tombstoneIndex = list.indexWhere(
          (p) => profileSyncId(p.normalizedEmail) == row.id,
        );
        if (tombstoneIndex >= 0 &&
            row.updatedAtMs > list[tombstoneIndex].updatedAtMillis) {
          list.removeAt(tombstoneIndex);
          changed = true;
        }
        mirrorUpdates.add(row);
        continue;
      }
      final email = row.payload['email'] as String? ?? '';
      if (email.isEmpty) {
        continue;
      }
      final normalized = normalizeEmail(email);
      final index = list
          .indexWhere((p) => p.normalizedEmail == normalized);
      if (index < 0 &&
          _knownRowPendingDeletion(knownMirror, row)) {
        // A pending local deletion: skip the insert; the tombstone is
        // pushed by the diff step.
      } else if (index < 0) {
        list.add(EmailProfile(
          id: newLocalId(),
          email: email,
          description: row.payload['description'] as String? ?? '',
          // The vault of this device does not hold the password.
          hasPassword: false,
          updatedAtMillis: row.updatedAtMs,
        ));
        changed = true;
      } else {
        final local = list[index];
        if (row.updatedAtMs > local.updatedAtMillis) {
          list[index] = local.copyWith(
            email: email,
            description: row.payload['description'] as String? ?? '',
            updatedAtMillis: row.updatedAtMs,
          );
          changed = true;
        }
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        NotebookStore.profilesKey,
        list.map((p) => p.toJson()).toList(),
      );
    }
  }

  /// Writes a synchronized secret into the vault and reads it back,
  /// exactly like the stores do on a save: a secret that cannot be
  /// verified is a failed run, not a silent loss — the mirror is not
  /// updated, so the next run retries the same row.
  Future<void> _writeSecretVerified(
    SecretVault vault,
    String key,
    String value,
  ) async {
    try {
      await vault.write(key, value);
      final readBack = await vault.read(key);
      if (readBack != value) {
        throw SyncLocalException(
          'a synchronized secret could not be verified',
          failure: SyncLocalFailure.unwritable,
        );
      }
    } on SyncLocalException {
      rethrow;
    } catch (_) {
      throw SyncLocalException(
        'a synchronized secret could not be stored',
        failure: SyncLocalFailure.unwritable,
      );
    }
  }

  /// Applies profile password rows (R-070).
  ///
  /// Merge rules, on the secret's own change time (see
  /// [_secretTimestamp]), never the parent's: a description edit
  /// must not make an old password look newer than a password edited
  /// on another device.
  ///
  /// A live row writes the password into this device's vault and
  /// marks the profile as holding one when it is strictly newer than
  /// everything this device knows about the secret (its own change
  /// time and the last synced version in the mirror). One exception:
  /// a profile that never held or changed a password on this device
  /// and never saw the row adopts it outright — the equal-timestamp
  /// tie of a structure row replicated before R-070 must not block
  /// the first sync of its password. A row whose profile is not on
  /// this device yet is an orphan: it is skipped without a mirror
  /// update, so the next run attaches it once the profile arrives
  /// (same pattern as orphaned credentials).
  ///
  /// A tombstone deletes the vault entry and clears the flag, again
  /// only when newer than the local secret; the losing tombstone is
  /// still recorded in the mirror, so the diff step pushes the
  /// surviving local secret.
  Future<void> _applyProfileSecrets(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty || _vault == null) {
      return;
    }
    final vault = _vault;
    final list = (await _loadJsonList(NotebookStore.profilesKey))
        .map(EmailProfile.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere(
        (p) => profileSyncId(p.normalizedEmail) == row.id,
      );
      final known = knownMirror['${row.entity}|${row.id}'];
      final knownMs = known == null ? 0 : (known['u'] as int? ?? 0);
      if (row.deleted) {
        if (index >= 0) {
          final localSecretTs = _secretTimestamp(
            list[index].secretUpdatedAtMillis,
            list[index].updatedAtMillis,
          );
          if (row.updatedAtMs > localSecretTs) {
            await vault.delete(
              NotebookStore.profileSecretPrefix + list[index].id,
            );
            list[index] = list[index].copyWith(
              hasPassword: false,
              secretUpdatedAtMillis: row.updatedAtMs,
              updatedAtMillis:
                  max(list[index].updatedAtMillis, row.updatedAtMs),
            );
            changed = true;
          }
        }
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0) {
        // Orphaned secret: the profile is not on this device yet.
        continue;
      }
      if (_knownRowPendingDeletion(knownMirror, row)) {
        // A pending local removal: skip the insert; the tombstone
        // is pushed by the diff step.
        mirrorUpdates.add(row);
        continue;
      }
      final password = row.payload['password'] as String? ?? '';
      if (password.isEmpty) {
        continue;
      }
      final local = list[index];
      final localSecretTs = _secretTimestamp(
        local.secretUpdatedAtMillis,
        local.updatedAtMillis,
      );
      // Fresh adoption: this device never held or changed a password
      // for the profile and never saw the row, so there is nothing
      // a tie could protect.
      final freshAdoption = !local.hasPassword &&
          local.secretUpdatedAtMillis == 0 &&
          known == null;
      if (freshAdoption ||
          row.updatedAtMs > max(localSecretTs, knownMs)) {
        await _writeSecretVerified(
          vault,
          NotebookStore.profileSecretPrefix + local.id,
          password,
        );
        list[index] = local.copyWith(
          hasPassword: true,
          secretUpdatedAtMillis: row.updatedAtMs,
          updatedAtMillis:
              max(local.updatedAtMillis, row.updatedAtMs),
        );
        changed = true;
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        NotebookStore.profilesKey,
        list.map((p) => p.toJson()).toList(),
      );
    }
  }

  Future<void> _applyCredentials(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final list = (await _loadJsonList(NotebookStore.credentialsKey))
        .map(NotebookCredential.fromJson)
        .toList();
    final profiles = (await _loadJsonList(NotebookStore.profilesKey))
        .map(EmailProfile.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere((c) => c.id == row.id);
      if (row.deleted) {
        // A tombstone deletes the local row only when it is newer
        // than the local edit: the same last-write-wins rule as for
        // live rows, where a tie keeps the local row.
        if (index >= 0 &&
            row.updatedAtMs > list[index].updatedAtMillis) {
          list.removeAt(index);
          changed = true;
        }
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0 && _knownRowPendingDeletion(knownMirror, row)) {
        // A pending local deletion: skip the insert.
        mirrorUpdates.add(row);
        continue;
      }
      // Orphaned credential (its profile is not on this device): keep
      // it out of the local stores for now. If the profile appears
      // later (same normalized email), the next run attaches it.
      final profileKey = row.payload['profileKey'] as String? ?? '';
      final profileExists = profiles.any(
        (p) => profileSyncId(p.normalizedEmail) == profileKey,
      );
      if (!profileExists) {
        continue;
      }
      final profileId = profiles
          .firstWhere(
            (p) => profileSyncId(p.normalizedEmail) == profileKey,
          )
          .id;
      if (index < 0) {
        list.add(NotebookCredential(
          id: row.id,
          profileId: profileId,
          title: row.payload['title'] as String? ?? '',
          // No value on this device until the owner enters one.
          hasValue: false,
          updatedAtMillis: row.updatedAtMs,
        ));
        changed = true;
      } else {
        final local = list[index];
        if (row.updatedAtMs > local.updatedAtMillis) {
          list[index] = local.copyWith(
            profileId: profileId,
            title: row.payload['title'] as String? ?? '',
            updatedAtMillis: row.updatedAtMs,
          );
          changed = true;
        }
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        NotebookStore.credentialsKey,
        list.map((c) => c.toJson()).toList(),
      );
    }
  }

  /// Applies credential value rows (R-070). Same merge rules as
  /// [_applyProfileSecrets]: a live row writes the value into the
  /// vault and marks the credential as holding one only when newer
  /// than everything this device knows about the value (its own
  /// change time and the last synced version), except for the fresh
  /// adoption of a value this device never held or changed and never
  /// saw; a tombstone deletes the vault entry and clears the flag
  /// only when newer; an orphaned row (its credential is not on
  /// this device yet) is skipped without a mirror update. A
  /// credential deleted locally is handled by the credential
  /// tombstone; a secret tombstone whose credential is already gone
  /// still deletes the vault entry, because the vault key is derived
  /// from the credential id itself.
  Future<void> _applyCredentialSecrets(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty || _vault == null) {
      return;
    }
    final vault = _vault;
    final list = (await _loadJsonList(NotebookStore.credentialsKey))
        .map(NotebookCredential.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere((c) => c.id == row.id);
      final known = knownMirror['${row.entity}|${row.id}'];
      final knownMs = known == null ? 0 : (known['u'] as int? ?? 0);
      if (row.deleted) {
        // The vault key is the credential id itself, so the entry
        // is removed even when the credential row is already gone.
        await vault.delete(
          NotebookStore.credentialSecretPrefix + row.id,
        );
        if (index >= 0) {
          final localSecretTs = _secretTimestamp(
            list[index].secretUpdatedAtMillis,
            list[index].updatedAtMillis,
          );
          if (row.updatedAtMs > localSecretTs) {
            list[index] = list[index].copyWith(
              hasValue: false,
              secretUpdatedAtMillis: row.updatedAtMs,
              updatedAtMillis:
                  max(list[index].updatedAtMillis, row.updatedAtMs),
            );
            changed = true;
          }
        }
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0) {
        // Orphaned secret: the credential is not on this device yet.
        continue;
      }
      if (_knownRowPendingDeletion(knownMirror, row)) {
        // A pending local removal: skip the insert; the tombstone
        // is pushed by the diff step.
        mirrorUpdates.add(row);
        continue;
      }
      final value = row.payload['value'] as String? ?? '';
      if (value.isEmpty) {
        continue;
      }
      final local = list[index];
      final localSecretTs = _secretTimestamp(
        local.secretUpdatedAtMillis,
        local.updatedAtMillis,
      );
      final freshAdoption = !local.hasValue &&
          local.secretUpdatedAtMillis == 0 &&
          known == null;
      if (freshAdoption ||
          row.updatedAtMs > max(localSecretTs, knownMs)) {
        await _writeSecretVerified(
          vault,
          NotebookStore.credentialSecretPrefix + local.id,
          value,
        );
        list[index] = local.copyWith(
          hasValue: true,
          secretUpdatedAtMillis: row.updatedAtMs,
          updatedAtMillis:
              max(local.updatedAtMillis, row.updatedAtMs),
        );
        changed = true;
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        NotebookStore.credentialsKey,
        list.map((c) => c.toJson()).toList(),
      );
    }
  }

  Future<void> _applyPresets(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final list = (await _loadJsonList(NotebookStore.presetsKey))
        .map(CredentialPreset.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final title = row.payload['title'] as String? ?? '';
      final index = list
          .indexWhere((p) => presetSyncId(p.title) == row.id);
      if (row.deleted) {
        // A tombstone deletes the local row only when it is newer
        // than the local edit: the same last-write-wins rule as for
        // live rows, where a tie keeps the local row.
        if (index >= 0 &&
            row.updatedAtMs > list[index].updatedAtMillis) {
          list.removeAt(index);
          changed = true;
        }
      } else if (index < 0 &&
          _knownRowPendingDeletion(knownMirror, row)) {
        // A pending local deletion: skip the insert.
      } else if (index < 0) {
        list.add(CredentialPreset(
          id: newLocalId(),
          title: title,
          updatedAtMillis: row.updatedAtMs,
        ));
        changed = true;
      } else {
        final local = list[index];
        if (row.updatedAtMs > local.updatedAtMillis) {
          list[index] = local.copyWith(
            title: title,
            updatedAtMillis: row.updatedAtMs,
          );
          changed = true;
        }
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        NotebookStore.presetsKey,
        list.map((p) => p.toJson()).toList(),
      );
    }
  }

  Future<void> _applyAccounts(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final list = (await _loadJsonList(LedgerStore.accountsKey))
        .map(BankAccount.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere((a) => a.id == row.id);
      if (row.deleted) {
        // A tombstone deletes the local row only when it is newer
        // than the local edit: the same last-write-wins rule as for
        // live rows, where a tie keeps the local row.
        if (index >= 0 &&
            row.updatedAtMs > list[index].updatedAtMillis) {
          list.removeAt(index);
          changed = true;
        }
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0 && _knownRowPendingDeletion(knownMirror, row)) {
        // A pending local deletion: skip the insert.
        mirrorUpdates.add(row);
        continue;
      }
      final next = BankAccount(
        id: row.id,
        bankName: row.payload['bankName'] as String? ?? '',
        cardNumber: row.payload['cardNumber'] as String? ?? '',
        accountNumber: row.payload['accountNumber'] as String? ?? '',
        iban: row.payload['iban'] as String? ?? '',
        // The balance is recomputed from the documents afterwards.
        balanceToman: index >= 0 ? list[index].balanceToman : 0,
        sender: row.payload['sender'] as String? ?? '',
        accountClue: row.payload['accountClue'] as String? ?? '',
        ledgerAccountId: row.payload['ledgerAccountId'] as String? ?? '',
        createdAtMillis:
            (row.payload['createdAtMillis'] as num?)?.toInt() ?? 0,
        updatedAtMillis: row.updatedAtMs,
      );
      if (index < 0) {
        list.add(next);
        changed = true;
      } else {
        final local = list[index];
        if (row.updatedAtMs > local.updatedAtMillis) {
          // Keep the local processing marker: it describes this
          // device's SMS state, not shared data.
          list[index] = BankAccount(
            id: next.id,
            bankName: next.bankName,
            cardNumber: next.cardNumber,
            accountNumber: next.accountNumber,
            iban: next.iban,
            balanceToman: local.balanceToman,
            sender: next.sender,
            accountClue: next.accountClue,
            ledgerAccountId: next.ledgerAccountId,
            createdAtMillis: next.createdAtMillis,
            lastSmsDateMillis: local.lastSmsDateMillis,
            updatedAtMillis: next.updatedAtMillis,
          );
          changed = true;
        }
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        LedgerStore.accountsKey,
        list.map((a) => a.toJson()).toList(),
      );
    }
  }

  Future<void> _applyDocuments(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final list = (await _loadJsonList(LedgerStore.documentsKey))
        .map(LedgerDocument.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere((d) => d.id == row.id);
      if (row.deleted) {
        // Documents are append-only and are never deleted; a stray
        // tombstone is recorded in the mirror and otherwise ignored.
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0) {
        list.add(LedgerDocument.fromJson({
          ...row.payload,
          'id': row.id,
        }));
        changed = true;
      } else {
        // Same deterministic id means the same SMS: content is
        // identical in practice; on a mismatch the newer write wins.
        final local = list[index];
        if (row.updatedAtMs > local.createdAtMillis) {
          list[index] = LedgerDocument.fromJson({
            ...row.payload,
            'id': row.id,
          });
          changed = true;
        }
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        LedgerStore.documentsKey,
        list.map((d) => d.toJson()).toList(),
      );
    }
  }

  /// Recomputes every account's cached balance from the local ledger
  /// documents, so balances converge once documents are replicated.
  Future<void> _refreshAccountBalances() async {
    final accounts = (await _loadJsonList(LedgerStore.accountsKey))
        .map(BankAccount.fromJson)
        .toList();
    if (accounts.isEmpty) {
      return;
    }
    final documents = (await _loadJsonList(LedgerStore.documentsKey))
        .map(LedgerDocument.fromJson)
        .toList();
    var changed = false;
    for (var i = 0; i < accounts.length; i++) {
      final sum = LedgerStore.balanceOf(documents, accounts[i].id);
      if (sum != accounts[i].balanceToman) {
        final a = accounts[i];
        accounts[i] = BankAccount(
          id: a.id,
          bankName: a.bankName,
          cardNumber: a.cardNumber,
          accountNumber: a.accountNumber,
          iban: a.iban,
          balanceToman: sum,
          sender: a.sender,
          accountClue: a.accountClue,
          ledgerAccountId: a.ledgerAccountId,
          createdAtMillis: a.createdAtMillis,
          lastSmsDateMillis: a.lastSmsDateMillis,
          updatedAtMillis: a.updatedAtMillis,
        );
        changed = true;
      }
    }
    if (changed) {
      await _saveJsonList(
        LedgerStore.accountsKey,
        accounts.map((a) => a.toJson()).toList(),
      );
    }
  }

  Future<void> _applyAssets(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final list = (await _loadJsonList('other_assets'))
        .map(OtherAsset.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere((a) => a.id == row.id);
      if (row.deleted) {
        // A tombstone deletes the local row only when it is newer
        // than the local edit: the same last-write-wins rule as for
        // live rows, where a tie keeps the local row.
        if (index >= 0 &&
            row.updatedAtMs > list[index].updatedAtMillis) {
          list.removeAt(index);
          changed = true;
        }
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0 && _knownRowPendingDeletion(knownMirror, row)) {
        // A pending local deletion: skip the insert.
        mirrorUpdates.add(row);
        continue;
      }
      final next = OtherAsset(
        kind: row.payload['kind'] as String? ?? 'cash',
        name: row.payload['name'] as String? ?? '',
        amount: (row.payload['amount'] as num?)?.toDouble() ?? 0,
        id: row.id,
        updatedAtMillis: row.updatedAtMs,
      );
      if (index < 0) {
        list.add(next);
        changed = true;
      } else if (row.updatedAtMs > list[index].updatedAtMillis) {
        list[index] = next;
        changed = true;
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        'other_assets',
        list.map((a) => a.toJson()).toList(),
      );
    }
  }

  Future<void> _applySenders(
    List<SyncRow> rows,
    String entity,
    String listKey,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final senders = await backend.loadStringList(listKey);
    var changed = false;
    for (final row in rows) {
      if (row.deleted) {
        // A tombstone carries no payload, so the sender it names is
        // found by hashing the local senders: the row id is derived
        // from the sender string. An empty-payload check here would
        // silently drop every sender deletion. Sender rows carry no
        // edit time (their updatedAtMs is always 0), so there is no
        // last-write-wins comparison to make: a tombstone removes
        // the sender. The pending-deletion guard below still keeps a
        // locally removed sender from being re-added by an unchanged
        // remote row.
        final match = senders
            .where((s) => _senderSyncId(s, entity) == row.id)
            .toList();
        if (match.isNotEmpty && senders.remove(match.first)) {
          changed = true;
        }
        mirrorUpdates.add(row);
        continue;
      }
      final sender = row.payload['sender'] as String? ?? '';
      if (sender.isEmpty) {
        continue;
      }
      if (!senders.contains(sender) &&
          !_knownRowPendingDeletion(knownMirror, row)) {
        senders.add(sender);
        changed = true;
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      if (!await backend.saveStringList(listKey, senders)) {
        throw SyncLocalException('sender list could not be persisted');
      }
    }
  }

  /// Applies Authenticator structure rows (R-070). Same merge rules
  /// as accounts: a live row inserts or replaces by last-write-wins
  /// on updatedAtMillis (a tie keeps the local row); a tombstone
  /// deletes the local account only when newer. The secret itself
  /// rides in the separate `authenticator_secret` row applied next,
  /// so a deleted account's vault entry is removed by that row; an
  /// account that arrives without its secret yet (a realtime batch
  /// that carried only the structure row) simply has no secret until
  /// the secret row arrives with the next full sync.
  Future<void> _applyAuthenticators(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty) {
      return;
    }
    final list = (await _loadJsonList(AuthenticatorStore.accountsKey))
        .map(AuthenticatorAccount.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere((a) => a.id == row.id);
      if (row.deleted) {
        if (index >= 0 &&
            row.updatedAtMs > list[index].updatedAtMillis) {
          list.removeAt(index);
          changed = true;
        }
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0 && _knownRowPendingDeletion(knownMirror, row)) {
        // A pending local deletion: skip the insert; the tombstone
        // is pushed by the diff step.
        mirrorUpdates.add(row);
        continue;
      }
      final next = AuthenticatorAccount(
        id: row.id,
        issuer: row.payload['issuer'] as String? ?? '',
        accountName: row.payload['accountName'] as String? ?? '',
        algorithm:
            TotpAlgorithm.parse(row.payload['algorithm'] as String?),
        digits: (row.payload['digits'] as num?)?.toInt() ?? 6,
        period: (row.payload['period'] as num?)?.toInt() ?? 30,
        updatedAtMillis: row.updatedAtMs,
        // The structure row carries no secret time: the local one is
        // kept, so a metadata edit never resets the secret's own
        // change time (R-070).
        secretUpdatedAtMillis:
            index >= 0 ? list[index].secretUpdatedAtMillis : 0,
      );
      if (index < 0) {
        list.add(next);
        changed = true;
      } else if (row.updatedAtMs > list[index].updatedAtMillis) {
        list[index] = next;
        changed = true;
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        AuthenticatorStore.accountsKey,
        list.map((a) => a.toJson()).toList(),
      );
    }
  }

  /// Applies Authenticator secret rows (R-070). Same merge rules as
  /// [_applyProfileSecrets]: a live row writes the TOTP secret into
  /// the vault only when newer than everything this device knows
  /// about the secret (its own change time and the last synced
  /// version), except for the fresh adoption of a secret this device
  /// never held or changed and never saw; a tombstone deletes the
  /// vault entry only when newer, and deletes it even when the
  /// account row is already gone, because the vault key is derived
  /// from the account id itself. An orphaned row (its account is
  /// not on this device yet) is skipped without a mirror update, so
  /// the next run attaches it once the account arrives.
  Future<void> _applyAuthenticatorSecrets(
    List<SyncRow> rows,
    List<SyncRow> mirrorUpdates,
    Map<String, Map<String, dynamic>> knownMirror,
  ) async {
    if (rows.isEmpty || _vault == null) {
      return;
    }
    final vault = _vault;
    final list = (await _loadJsonList(AuthenticatorStore.accountsKey))
        .map(AuthenticatorAccount.fromJson)
        .toList();
    var changed = false;
    for (final row in rows) {
      final index = list.indexWhere((a) => a.id == row.id);
      final known = knownMirror['${row.entity}|${row.id}'];
      final knownMs = known == null ? 0 : (known['u'] as int? ?? 0);
      if (row.deleted) {
        // The vault key is the account id itself, so the entry is
        // removed even when the account row is already gone.
        await vault.delete(
          AuthenticatorStore.accountSecretPrefix + row.id,
        );
        if (index >= 0) {
          final localSecretTs = _secretTimestamp(
            list[index].secretUpdatedAtMillis,
            list[index].updatedAtMillis,
          );
          if (row.updatedAtMs > localSecretTs) {
            list[index] = list[index].copyWith(
              secretUpdatedAtMillis: row.updatedAtMs,
              updatedAtMillis:
                  max(list[index].updatedAtMillis, row.updatedAtMs),
            );
            changed = true;
          }
        }
        mirrorUpdates.add(row);
        continue;
      }
      if (index < 0) {
        // Orphaned secret: the account is not on this device yet.
        continue;
      }
      if (_knownRowPendingDeletion(knownMirror, row)) {
        // A pending local removal: skip the insert; the tombstone
        // is pushed by the diff step.
        mirrorUpdates.add(row);
        continue;
      }
      final secret = row.payload['secret'] as String? ?? '';
      if (secret.isEmpty) {
        continue;
      }
      final local = list[index];
      final localSecretTs = _secretTimestamp(
        local.secretUpdatedAtMillis,
        local.updatedAtMillis,
      );
      // Fresh adoption: this device never held or changed a secret
      // for the account and never saw the row. (An account always
      // holds a secret once created, so this covers accounts that
      // arrived as structure rows before their secret row did.)
      final freshAdoption =
          local.secretUpdatedAtMillis == 0 && known == null;
      if (freshAdoption ||
          row.updatedAtMs > max(localSecretTs, knownMs)) {
        await _writeSecretVerified(
          vault,
          AuthenticatorStore.accountSecretPrefix + local.id,
          secret,
        );
        list[index] = local.copyWith(
          secretUpdatedAtMillis: row.updatedAtMs,
          updatedAtMillis:
              max(local.updatedAtMillis, row.updatedAtMs),
        );
        changed = true;
      }
      mirrorUpdates.add(row);
    }
    if (changed) {
      await _saveJsonList(
        AuthenticatorStore.accountsKey,
        list.map((a) => a.toJson()).toList(),
      );
    }
  }

  // ---------- Storage helpers ----------

  /// Reads one stored JSON list. An absent or empty list is empty.
  /// A stored value that cannot be parsed, or parses to the wrong
  /// shape, is corruption — not an empty list: treating it as empty
  /// would make the engine read "row in the mirror but absent
  /// locally" as a deletion and push a tombstone for every mirrored
  /// row of that entity. It throws [SyncLocalException] instead, so
  /// the engine aborts the run with no push and no mirror write.
  Future<List<Map<String, dynamic>>> _loadJsonList(String key) async {
    final raw = await backend.loadString(key);
    if (raw == null || raw.isEmpty) {
      return [];
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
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

  Future<void> _saveJsonList(
    String key,
    List<Map<String, dynamic>> value,
  ) async {
    if (!await backend.saveString(key, jsonEncode(value))) {
      throw SyncLocalException('local save failed for $key');
    }
  }
}
