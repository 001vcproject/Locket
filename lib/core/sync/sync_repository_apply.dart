// Part of sync_repository.dart (C-S02): the remote-apply half of
// SyncRepository — one `_apply*` method per entity. It is a part file,
// not a separate class, because every method reads the repository's
// private backend, vault and helpers; moving it out as a class would
// have meant widening all of those to public.
part of 'sync_repository.dart';

/// Safe read of one field of an untrusted remote payload at the sync
/// trust boundary (R3-S01, R3-S02). A value of the wrong type reads as
/// absent (null) instead of throwing [TypeError] on an `as` cast: one
/// bad row used to wedge every sync run, because
/// [SyncRepository.applyRemote] has no try/catch and the mirror only
/// advances after the whole run succeeds. Every `row.payload` read in
/// this file goes through this helper; a missing field still reads as
/// its default, exactly like before.
T? _payloadField<T>(Map<String, dynamic> payload, String key) {
  final value = payload[key];
  return value is T ? value : null;
}

/// True when [key] is present in [payload] with a value of the wrong
/// type: present, but [_payloadField] reads it as absent. A
/// wrong-typed value is invalid data, like a bad value — the apply
/// branches skip the whole row on this instead of applying it with
/// guessed defaults, so the row is retried on the next run instead of
/// landing damaged and being recorded as synced.
bool _payloadFieldWrongType<T>(
  Map<String, dynamic> payload,
  String key,
) {
  return payload[key] != null && _payloadField<T>(payload, key) == null;
}

/// Apply half of [SyncRepository], as an extension in the same
/// library so it still reads the repository's private backend, vault
/// and helpers.
extension SyncRepositoryApply on SyncRepository {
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
        final email = _payloadField<String>(row.payload, 'email') ?? '';
        final description =
            _payloadField<String>(row.payload, 'description') ?? '';
        if (row.id.isEmpty) {
          // A remote row with no id addresses nothing: skip it
          // without a mirror update, so it never lands as an
          // empty-id profile (R3-C01).
          continue;
        }
        // A wrong-typed field is invalid data, like a bad value
        // (R3-S02): skip the row instead of applying it with a
        // guessed default.
        if (_payloadFieldWrongType<String>(row.payload, 'email') ||
            _payloadFieldWrongType<String>(row.payload, 'description')) {
          continue;
        }
        if (email.isEmpty) {
          continue;
        }
        final normalized = normalizeEmail(email);
        final index = list
            .indexWhere((p) => p.normalizedEmail == normalized);
        if (index < 0 &&
            SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local deletion: skip the insert; the tombstone is
          // pushed by the diff step.
        } else if (index < 0) {
          list.add(EmailProfile(
            id: newLocalId(),
            email: email,
            description: description,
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
              description: description,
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

    /// Deletes a synchronized secret from the vault and reads it
    /// back: a secret that cannot be verified gone is a failed run,
    /// not a silent loss — the mirror is not updated, so the next run
    /// retries the same row instead of recording a tombstone for a
    /// secret that is still stored (S-S04). The read-back only proves
    /// the delete when the vault can still be read: a wholly dead
    /// vault reads as "no value" too, so a delete failure there stays
    /// invisible — the same limit the verified write has in reverse.
    Future<void> _deleteSecretVerified(
      SecretVault vault,
      String key,
    ) async {
      try {
        await vault.delete(key);
        final readBack = await vault.read(key);
        if (readBack != null) {
          throw SyncLocalException(
            'a synchronized secret could not be deleted',
            failure: SyncLocalFailure.unwritable,
          );
        }
      } on SyncLocalException {
        rethrow;
      } catch (_) {
        throw SyncLocalException(
          'a synchronized secret could not be deleted',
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
            final localSecretTs = SyncRepository._secretTimestamp(
              list[index].secretUpdatedAtMillis,
              list[index].updatedAtMillis,
            );
            if (row.updatedAtMs > localSecretTs) {
              await _deleteSecretVerified(
                vault,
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
        if (SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local removal: skip the insert; the tombstone
          // is pushed by the diff step.
          mirrorUpdates.add(row);
          continue;
        }
        final password =
            _payloadField<String>(row.payload, 'password') ?? '';
        // A wrong-typed value is invalid data (R3-S02): skip the row
        // instead of throwing TypeError and wedging the run.
        if (_payloadFieldWrongType<String>(row.payload, 'password')) {
          continue;
        }
        if (password.isEmpty) {
          continue;
        }
        final local = list[index];
        final localSecretTs = SyncRepository._secretTimestamp(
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
        if (row.id.isEmpty) {
          // A remote row with no id addresses nothing: skip it
          // without a mirror update, so it never lands as an
          // empty-id credential (R3-C01).
          continue;
        }
        if (index < 0 && SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local deletion: skip the insert.
          mirrorUpdates.add(row);
          continue;
        }
        // Orphaned credential (its profile is not on this device): keep
        // it out of the local stores for now. If the profile appears
        // later (same normalized email), the next run attaches it.
        final profileKey =
            _payloadField<String>(row.payload, 'profileKey') ?? '';
        final title = _payloadField<String>(row.payload, 'title') ?? '';
        // A wrong-typed field is invalid data, like a bad value
        // (R3-S02): skip the row instead of applying it with a
        // guessed default.
        if (_payloadFieldWrongType<String>(row.payload, 'profileKey') ||
            _payloadFieldWrongType<String>(row.payload, 'title')) {
          continue;
        }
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
            title: title,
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
          // is removed even when the credential row is already gone
          // — but only when the tombstone wins (C-M02): a stale
          // tombstone must not wipe a newer local secret. With no
          // local row there is no newer secret to protect, so the
          // delete still happens.
          final localSecretTs = index >= 0
              ? SyncRepository._secretTimestamp(
                  list[index].secretUpdatedAtMillis,
                  list[index].updatedAtMillis,
                )
              : null;
          if (localSecretTs == null ||
              row.updatedAtMs > localSecretTs) {
            await _deleteSecretVerified(
              vault,
              NotebookStore.credentialSecretPrefix + row.id,
            );
          }
          if (index >= 0) {
            if (row.updatedAtMs > localSecretTs!) {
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
        if (SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local removal: skip the insert; the tombstone
          // is pushed by the diff step.
          mirrorUpdates.add(row);
          continue;
        }
        final value = _payloadField<String>(row.payload, 'value') ?? '';
        // A wrong-typed value is invalid data (R3-S02): skip the row
        // instead of throwing TypeError and wedging the run.
        if (_payloadFieldWrongType<String>(row.payload, 'value')) {
          continue;
        }
        if (value.isEmpty) {
          continue;
        }
        final local = list[index];
        final localSecretTs = SyncRepository._secretTimestamp(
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
        final title = _payloadField<String>(row.payload, 'title') ?? '';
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
          mirrorUpdates.add(row);
          continue;
        }
        if (row.id.isEmpty) {
          // A remote row with no id addresses nothing: skip it
          // without a mirror update, so it never lands as an
          // empty-id preset (R3-C01).
          continue;
        }
        // A wrong-typed title is invalid data, like a bad value
        // (R3-S02): skip the row instead of applying it with a
        // guessed default.
        if (_payloadFieldWrongType<String>(row.payload, 'title')) {
          continue;
        }
        if (index < 0 &&
            SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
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
          // live rows, where a tie keeps the local row. The CVV2
          // lives in the vault under the account id, so a winning
          // tombstone deletes it too (S-S05): otherwise the deleted
          // card's CVV2 lingers and silently reattaches when the
          // same bank account is re-created (the account id is
          // deterministic). A row that is already gone still drops a
          // lingering CVV2; a losing tombstone deletes nothing.
          if (index >= 0 &&
              row.updatedAtMs > list[index].updatedAtMillis) {
            list.removeAt(index);
            changed = true;
            final vault = _vault;
            if (vault != null) {
              await _deleteSecretVerified(
                vault,
                CvvStore.keyPrefix + row.id,
              );
            }
          } else if (index < 0) {
            final vault = _vault;
            if (vault != null) {
              await _deleteSecretVerified(
                vault,
                CvvStore.keyPrefix + row.id,
              );
            }
          }
          mirrorUpdates.add(row);
          continue;
        }
        if (row.id.isEmpty) {
          // A remote row with no id addresses nothing: skip it
          // without a mirror update, so it never lands as an
          // empty-id account (R3-C01).
          continue;
        }
        if (index < 0 && SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local deletion: skip the insert.
          mirrorUpdates.add(row);
          continue;
        }
        final bankName =
            _payloadField<String>(row.payload, 'bankName') ?? '';
        final cardNumber =
            _payloadField<String>(row.payload, 'cardNumber') ?? '';
        final accountNumber =
            _payloadField<String>(row.payload, 'accountNumber') ?? '';
        final iban = _payloadField<String>(row.payload, 'iban') ?? '';
        final sender = _payloadField<String>(row.payload, 'sender') ?? '';
        final accountClue =
            _payloadField<String>(row.payload, 'accountClue') ?? '';
        final ledgerAccountId =
            _payloadField<String>(row.payload, 'ledgerAccountId') ?? '';
        final createdAtMillis =
            _payloadField<num>(row.payload, 'createdAtMillis')?.toInt() ??
            0;
        // A wrong-typed field is invalid data, like a bad value
        // (R3-S02): skip the row instead of applying it with a
        // guessed default.
        if (_payloadFieldWrongType<String>(row.payload, 'bankName') ||
            _payloadFieldWrongType<String>(row.payload, 'cardNumber') ||
            _payloadFieldWrongType<String>(row.payload, 'accountNumber') ||
            _payloadFieldWrongType<String>(row.payload, 'iban') ||
            _payloadFieldWrongType<String>(row.payload, 'sender') ||
            _payloadFieldWrongType<String>(row.payload, 'accountClue') ||
            _payloadFieldWrongType<String>(row.payload, 'ledgerAccountId') ||
            _payloadFieldWrongType<num>(row.payload, 'createdAtMillis')) {
          continue;
        }
        final next = BankAccount(
          id: row.id,
          bankName: bankName,
          cardNumber: cardNumber,
          accountNumber: accountNumber,
          iban: iban,
          // The balance is recomputed from the documents afterwards.
          balanceToman: index >= 0 ? list[index].balanceToman : 0,
          sender: sender,
          accountClue: accountClue,
          ledgerAccountId: ledgerAccountId,
          createdAtMillis: createdAtMillis,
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
        if (row.id.isEmpty) {
          // A remote row with no id addresses nothing: skip it
          // without a mirror update, so it never lands as an
          // empty-id document (C-S05).
          continue;
        }
        // Trust-boundary type check (R3-S02): the document is built
        // with LedgerDocument.fromJson, whose casts would throw
        // TypeError on a wrong-typed value and wedge the run. A row
        // with a wrong-typed field is invalid: skip it without a
        // mirror update, like the TOTP branch skips bad settings.
        if (_payloadFieldWrongType<String>(row.payload, 'accountId') ||
            _payloadFieldWrongType<String>(row.payload, 'kind') ||
            _payloadFieldWrongType<num>(row.payload, 'amountToman') ||
            _payloadFieldWrongType<num>(
              row.payload,
              'statedBalanceToman',
            ) ||
            _payloadFieldWrongType<num>(row.payload, 'smsDateMillis') ||
            _payloadFieldWrongType<String>(row.payload, 'description') ||
            _payloadFieldWrongType<num>(row.payload, 'createdAtMillis') ||
            _payloadFieldWrongType<num>(row.payload, 'updatedAtMillis') ||
            _payloadFieldWrongType<String>(row.payload, 'reason') ||
            _payloadFieldWrongType<String>(row.payload, 'source')) {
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
          // identical in practice; on a mismatch the newer write wins,
          // ordered on the last-modified time (C-S01), not the
          // creation time. Field-wise reason merge: the incoming copy
          // wins on time, but a reason the owner typed on this device
          // must not be wiped by a reasonless copy. Keep the local
          // reason and bump the last-modified time, so the merged
          // document re-pushes and converges on every device.
          final local = list[index];
          if (row.updatedAtMs > local.updatedAtMillis) {
            var incoming = LedgerDocument.fromJson({
              ...row.payload,
              'id': row.id,
            });
            if (incoming.reason.isEmpty && local.reason.isNotEmpty) {
              incoming = incoming.copyWith(
                reason: local.reason,
                updatedAtMillis:
                    DateTime.now().millisecondsSinceEpoch,
              );
            }
            list[index] = incoming;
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
        if (row.id.isEmpty) {
          // A remote row with no id addresses nothing: skip it
          // without a mirror update, so it never lands as an
          // empty-id asset (R3-C01).
          continue;
        }
        if (index < 0 && SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local deletion: skip the insert.
          mirrorUpdates.add(row);
          continue;
        }
        final kind = _payloadField<String>(row.payload, 'kind') ?? 'cash';
        final assetName = _payloadField<String>(row.payload, 'name') ?? '';
        final amount =
            _payloadField<num>(row.payload, 'amount')?.toDouble() ?? 0;
        // A wrong-typed field is invalid data, like a bad value
        // (R3-S02): skip the row instead of applying it with a
        // guessed default.
        if (_payloadFieldWrongType<String>(row.payload, 'kind') ||
            _payloadFieldWrongType<String>(row.payload, 'name') ||
            _payloadFieldWrongType<num>(row.payload, 'amount')) {
          continue;
        }
        final next = OtherAsset(
          kind: kind,
          name: assetName,
          amount: amount,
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

    /// Dues (R-115): the payload is the full due JSON, validated at
    /// the trust boundary for the string fields whose reader would
    /// throw on a wrong type, then applied by id with the same
    /// last-write-wins + tombstone rules as every other entity.
    Future<void> _applyDues(
      List<SyncRow> rows,
      List<SyncRow> mirrorUpdates,
      Map<String, Map<String, dynamic>> knownMirror,
    ) async {
      if (rows.isEmpty) {
        return;
      }
      final list =
          (await _loadJsonList(DuesStore.storageKey)).map(Due.fromJson).toList();
      var changed = false;
      const stringFields = [
        'id',
        'kind',
        'direction',
        'title',
        'status',
        'recurrence',
      ];
      for (final row in rows) {
        final index = list.indexWhere((d) => d.id == row.id);
        if (row.deleted) {
          if (index >= 0 &&
              row.updatedAtMs > list[index].updatedAtMillis) {
            list.removeAt(index);
            changed = true;
          }
          mirrorUpdates.add(row);
          continue;
        }
        if (row.id.isEmpty) {
          continue;
        }
        if (index < 0 &&
            SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          mirrorUpdates.add(row);
          continue;
        }
        if (stringFields.any(
          (field) => _payloadFieldWrongType<String>(row.payload, field),
        )) {
          continue;
        }
        final next = Due.fromJson({
          ...row.payload,
          'id': row.id,
          'updatedAtMillis': row.updatedAtMs,
        });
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
          DuesStore.storageKey,
          list.map((d) => d.toJson()).toList(),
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
      // Strict read (C-S08): a shortened list must never be saved
      // back. A dropped sender re-saved here would persist the loss,
      // so an unreadable entry fails the run instead.
      final List<String> senders;
      try {
        senders = await backend.loadStringListStrict(listKey);
      } on CorruptStoreException {
        throw SyncLocalException(
          'stored list $listKey could not be read',
          failure: SyncLocalFailure.unreadable,
        );
      }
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
        final sender = _payloadField<String>(row.payload, 'sender') ?? '';
        // A wrong-typed value is invalid data (R3-S02): skip the row
        // instead of throwing TypeError and wedging the run.
        if (_payloadFieldWrongType<String>(row.payload, 'sender')) {
          continue;
        }
        if (sender.isEmpty) {
          continue;
        }
        if (!senders.contains(sender) &&
            !SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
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
        if (row.id.isEmpty) {
          // A remote row with no id addresses nothing: skip it
          // without a mirror update, so it never lands as an
          // empty-id account (R3-C01).
          continue;
        }
        if (index < 0 && SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local deletion: skip the insert; the tombstone
          // is pushed by the diff step.
          mirrorUpdates.add(row);
          continue;
        }
        // Trust-boundary validation (S-M01): a remote row with TOTP
        // settings no real authenticator accepts — an unknown
        // algorithm, digits other than 6 or 8, a period outside
        // 1..86400 — is skipped without a mirror update, like an
        // orphaned secret. Throwing here would wedge every sync run
        // on the same row, and recording the row in the mirror would
        // make the diff push a tombstone for it.
        //
        // The values are type-checked before they are read (R3-S01,
        // R3-S02): a wrong-typed value is invalid, like a bad value,
        // so the row is skipped instead of throwing TypeError on an
        // `as` cast and wedging the run.
        final algorithm =
            TotpAlgorithm.tryParse(
              _payloadField<String>(row.payload, 'algorithm'),
            );
        final digits = _payloadField<num>(row.payload, 'digits')?.toInt();
        final period = _payloadField<num>(row.payload, 'period')?.toInt();
        final issuer = _payloadField<String>(row.payload, 'issuer') ?? '';
        final accountName =
            _payloadField<String>(row.payload, 'accountName') ?? '';
        if (_payloadFieldWrongType<String>(row.payload, 'algorithm') ||
            _payloadFieldWrongType<num>(row.payload, 'digits') ||
            _payloadFieldWrongType<num>(row.payload, 'period') ||
            _payloadFieldWrongType<String>(row.payload, 'issuer') ||
            _payloadFieldWrongType<String>(row.payload, 'accountName')) {
          continue;
        }
        if (algorithm == null ||
            (digits != null && !isValidTotpDigits(digits)) ||
            (period != null && !isValidTotpPeriod(period))) {
          continue;
        }
        final next = AuthenticatorAccount(
          id: row.id,
          issuer: issuer,
          accountName: accountName,
          algorithm: algorithm,
          digits: digits ?? 6,
          period: period ?? 30,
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
          // removed even when the account row is already gone — but
          // only when the tombstone wins (C-M02): a stale tombstone
          // must not wipe a newer local secret. With no local row
          // there is no newer secret to protect, so the delete still
          // happens.
          final localSecretTs = index >= 0
              ? SyncRepository._secretTimestamp(
                  list[index].secretUpdatedAtMillis,
                  list[index].updatedAtMillis,
                )
              : null;
          if (localSecretTs == null ||
              row.updatedAtMs > localSecretTs) {
            await _deleteSecretVerified(
              vault,
              AuthenticatorStore.accountSecretPrefix + row.id,
            );
          }
          if (index >= 0) {
            if (row.updatedAtMs > localSecretTs!) {
              // A winning secret tombstone leaves a structure row
              // that can never hold a secret again — and every later
              // collect would try to read the missing secret and
              // abort the run. Unlike credentials and profiles, an
              // Authenticator account carries no "holds a secret"
              // flag, so the row itself must go: an account without
              // its secret cannot generate codes, and the only way a
              // secret tombstone is generated is alongside the
              // account's deletion. Keeping the row would wedge
              // every later sync run on the surviving zombie.
              list.removeAt(index);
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
        if (SyncRepository._knownRowPendingDeletion(knownMirror, row)) {
          // A pending local removal: skip the insert; the tombstone
          // is pushed by the diff step.
          mirrorUpdates.add(row);
          continue;
        }
        final secret = _payloadField<String>(row.payload, 'secret') ?? '';
        // A wrong-typed value is invalid data (R3-S02): skip the row
        // instead of throwing TypeError and wedging the run.
        if (_payloadFieldWrongType<String>(row.payload, 'secret')) {
          continue;
        }
        if (secret.isEmpty) {
          continue;
        }
        final local = list[index];
        final localSecretTs = SyncRepository._secretTimestamp(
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
}
