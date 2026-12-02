import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../features/accounting/bank_account_card.dart';
import '../../features/accounting/ledger_store.dart';
import '../../features/accounting/other_assets_page.dart';
import '../../features/daftarche/notebook_models.dart';
import '../../features/daftarche/notebook_store.dart';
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
}

/// The local side of the synchronization (R-026): reads the existing
/// stores, expresses their rows as [SyncRow]s and applies remote rows
/// back into the same stores.
///
/// Identity across devices:
/// - Profiles are identified by the normalized email address, so data
///   that was migrated independently on two devices (both devices ran
///   the v0.3.0 migration with their own random ids) merges into one
///   profile instead of duplicating.
/// - Presets are identified by their lowercase title for the same
///   reason (both devices seed the same initial catalog).
/// - Accounts, documents and credentials use their local ids, which
///   are already stable: accounts and documents are derived
///   deterministically from the SMS content, credentials are created
///   on one device and then replicated.
///
/// What is NOT synchronized (device-local by design):
/// - Notebook secret VALUES and profile passwords: they live only in
///   each device's encrypted storage (D-030). A replicated credential
///   starts without a value on a new device; hasValue/hasPassword are
///   display flags of the local vault only.
/// - Cached account balances and SMS processing marks: balances are
///   recomputed from the ledger documents on every apply, and
///   processed-SMS bookkeeping is a device-local dedup cache.
class SyncRepository {
  SyncRepository({required this.backend});

  final LedgerBackend backend;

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
    await _applyCredentials(
      byEntity[SyncEntities.credential] ?? [],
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
