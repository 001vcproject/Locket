import 'dart:convert';

import '../../core/storage/local_store.dart';
import 'notebook_models.dart';
import 'secret_vault.dart';

/// Thrown when a profile with the same normalized email already
/// exists. The UI shows the existing address instead of creating a
/// silent duplicate (R-053).
class DuplicateProfileException implements Exception {
  DuplicateProfileException(this.existingEmail);

  final String existingEmail;

  @override
  String toString() =>
      'DuplicateProfileException: profile exists for $existingEmail';
}

/// Thrown when a preset title would duplicate an existing preset.
class DuplicatePresetException implements Exception {
  DuplicatePresetException(this.title);

  final String title;

  @override
  String toString() => 'DuplicatePresetException: $title';
}

/// Thrown when the legacy Notebook migration has to abort. The legacy
/// data is never deleted or changed in that case, so nothing is lost;
/// the migration retries on the next start.
class NotebookMigrationException implements Exception {
  NotebookMigrationException(this.message);

  final String message;

  @override
  String toString() => 'NotebookMigrationException: $message';
}

/// Thrown when a Notebook structure write did not reach storage. The
/// caller must report the failure (the UI shows the secret-save error)
/// instead of acting as if the profile, credential or preset was
/// saved: a discarded write result used to look like a success while
/// the entry vanished on restart.
class NotebookStructureException implements Exception {
  NotebookStructureException(this.message);

  final String message;

  @override
  String toString() => 'NotebookStructureException: $message';
}

/// Storage for the redesigned Notebook model (R-053, R-054).
///
/// Two layers:
///
/// 1. The JSON structure store ([LedgerBackend], SharedPreferences in
///    production) holds everything that is not a secret: profiles with
///    email and description, credentials with their standalone titles,
///    the preset catalog, and the migration bookkeeping.
/// 2. The secret vault ([SecretVault], flutter_secure_storage in
///    production) holds every secret value: email passwords and
///    Credential values. Secrets are encrypted at rest by the platform
///    (Android Keystore, Windows Credential Manager/DPAPI) and are
///    read only when the user explicitly reveals or copies a value.
///
/// Migration (R-054): the legacy flat entry list under
/// [legacyKey] is converted to profiles + credentials on the first
/// start. A verbatim backup is written before anything else; secrets
/// are written to the vault and read back for verification before the
/// new structure is saved; the new structure is read back and verified
/// before the flag is set; only then are the legacy keys removed. Any
/// failure aborts the migration and leaves the legacy data untouched.
class NotebookStore {
  NotebookStore({LedgerBackend? backend, SecretVault? vault})
      : _backend = backend ?? JsonStore(),
        _vault = vault ?? SecureSecretVault();

  final LedgerBackend _backend;
  final SecretVault _vault;

  // Structure keys (non-secret JSON in SharedPreferences).
  static const String profilesKey = 'daftarche_profiles_v2';
  static const String credentialsKey = 'daftarche_credentials_v2';
  static const String presetsKey = 'daftarche_presets_v2';
  static const String presetsSeededKey = 'daftarche_presets_seeded';
  static const String modelFlagKey = 'daftarche_model_v2';

  // Legacy keys, read during migration and removed only after a
  // verified migration. Never written by the new model.
  static const String legacyKey = 'daftarche_entries';
  static const String legacyBackupKey = 'daftarche_legacy_backup';

  // Secret vault key prefixes. The suffix is the profile or
  // credential id, which is a storage address, not a secret.
  static const String profileSecretPrefix = 'locket_notebook_profile_';
  static const String credentialSecretPrefix = 'locket_notebook_cred_';

  // ---------- Loads ----------

  Future<List<EmailProfile>> loadProfiles() async {
    final list = await _backend.loadList(profilesKey);
    final profiles = list.map(EmailProfile.fromJson).toList();
    // A profile with an empty id is corruption, not an empty row:
    // the id addresses the profile's password in the vault, so an
    // empty id would read and write another profile's secret
    // (R3-C01, same fail-closed rule as ledger documents, C-S05).
    if (profiles.any((p) => p.id.isEmpty)) {
      throw CorruptStoreException(profilesKey);
    }
    return profiles;
  }

  Future<List<NotebookCredential>> loadCredentials() async {
    final list = await _backend.loadList(credentialsKey);
    final credentials = list.map(NotebookCredential.fromJson).toList();
    // A credential with an empty id is corruption, not an empty row:
    // the id is the sync row id and the vault address of its value
    // (R3-C01, same fail-closed rule as ledger documents, C-S05).
    if (credentials.any((c) => c.id.isEmpty)) {
      throw CorruptStoreException(credentialsKey);
    }
    return credentials;
  }

  /// Credentials of one profile, in stored order.
  Future<List<NotebookCredential>> credentialsOf(String profileId) async {
    final all = await loadCredentials();
    return all.where((c) => c.profileId == profileId).toList();
  }

  Future<List<CredentialPreset>> loadPresets() async {
    final list = await _backend.loadList(presetsKey);
    final presets = list.map(CredentialPreset.fromJson).toList();
    // A preset with an empty id is corruption, not an empty row
    // (R3-C01, same fail-closed rule as ledger documents, C-S05):
    // presets are deleted by id, so an empty id would match nothing
    // — or, after a damaged save, every empty-id row at once.
    if (presets.any((p) => p.id.isEmpty)) {
      throw CorruptStoreException(presetsKey);
    }
    return presets;
  }

  // ---------- Secrets ----------

  String profileSecretKey(String profileId) =>
      '$profileSecretPrefix$profileId';

  String credentialSecretKey(String credentialId) =>
      '$credentialSecretPrefix$credentialId';

  /// Reads the stored email password of a profile, or null when none
  /// is stored or the vault could not be read.
  Future<String?> readProfilePassword(String profileId) async {
    return _vault.read(profileSecretKey(profileId));
  }

  /// Reads the stored value of a credential, or null when the vault
  /// could not be read.
  Future<String?> readCredentialValue(String credentialId) async {
    return _vault.read(credentialSecretKey(credentialId));
  }

  // ---------- Profiles ----------

  /// Adds a profile. Throws [DuplicateProfileException] when another
  /// profile already uses the same normalized email.
  Future<EmailProfile> addProfile({
    required String email,
    String password = '',
    String description = '',
  }) async {
    final profiles = await loadProfiles();
    final normalized = normalizeEmail(email);
    final existing = profiles.any((p) => p.normalizedEmail == normalized);
    if (existing) {
      throw DuplicateProfileException(email.trim());
    }
    var profile = EmailProfile(
      id: newNotebookId(),
      email: email.trim(),
      description: description.trim(),
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    if (password.isNotEmpty) {
      await _writeProfileSecret(profile.id, password);
      profile = profile.copyWith(
        hasPassword: true,
        // The password was set now: record its own change time so
        // the sync can order password edits apart from description
        // edits (R-070).
        secretUpdatedAtMillis: profile.updatedAtMillis,
      );
    }
    try {
      await _saveProfiles([...profiles, profile]);
    } catch (_) {
      // The structure never landed: drop the orphaned secret so a
      // retry starts clean, then report the failure.
      if (password.isNotEmpty) {
        try {
          await _vault.delete(profileSecretKey(profile.id));
        } catch (_) {
          // Best effort; the orphan is unreachable without a profile.
        }
      }
      rethrow;
    }
    return profile;
  }

  /// Updates a profile. [password] semantics: null keeps the stored
  /// password, an empty string removes it, a non-empty string
  /// replaces it. The email cannot collide with another profile.
  Future<void> updateProfile({
    required String id,
    String? email,
    String? description,
    String? password,
  }) async {
    final profiles = await loadProfiles();
    final index = profiles.indexWhere((p) => p.id == id);
    if (index < 0) {
      return;
    }
    if (email != null) {
      final normalized = normalizeEmail(email);
      final conflict = profiles
          .where((p) => p.id != id)
          .any((p) => p.normalizedEmail == normalized);
      if (conflict) {
        throw DuplicateProfileException(email.trim());
      }
    }
    var updated = profiles[index];
    if (email != null) {
      updated = updated.copyWith(email: email.trim());
    }
    if (description != null) {
      updated = updated.copyWith(description: description.trim());
    }
    if (password != null) {
      if (password.isEmpty) {
        await _vault.delete(profileSecretKey(id));
        updated = updated.copyWith(hasPassword: false);
      } else {
        await _writeProfileSecret(id, password);
        updated = updated.copyWith(hasPassword: true);
      }
      // The password changed (set or removed): record its own change
      // time, apart from the description/email edit time (R-070).
      updated = updated.copyWith(
        secretUpdatedAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
    }
    updated = updated.copyWith(
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    final next = [...profiles]..[index] = updated;
    await _saveProfiles(next);
  }

  /// Deletes a profile with all of its credentials and their secrets.
  Future<void> deleteProfile(String id) async {
    final profiles =
        (await loadProfiles()).where((p) => p.id != id).toList();
    final credentials = await loadCredentials();
    final removed = credentials.where((c) => c.profileId == id).toList();
    // Structure first, secrets last (S-N5): if a structure save
    // throws, the profile still exists and its secrets are intact.
    // Deleting secrets first would destroy them while the profile
    // still points at them.
    await _saveProfiles(profiles);
    await _saveCredentials(
      credentials.where((c) => c.profileId != id).toList(),
    );
    await _vault.delete(profileSecretKey(id));
    for (final credential in removed) {
      await _vault.delete(credentialSecretKey(credential.id));
    }
  }

  Future<void> _writeProfileSecret(String id, String value) async {
    final key = profileSecretKey(id);
    await _vault.write(key, value);
    final readBack = await _vault.read(key);
    if (readBack != value) {
      throw SecretStorageException('verify write', key);
    }
  }

  Future<void> _saveProfiles(List<EmailProfile> profiles) async {
    final saved = await _backend.saveList(
      profilesKey,
      profiles.map((p) => p.toJson()).toList(),
    );
    if (!saved) {
      throw NotebookStructureException('profiles could not be saved');
    }
  }

  // ---------- Credentials ----------

  /// Adds a credential to a profile. Titles may repeat; the value is
  /// required and is stored only in the secret vault.
  Future<NotebookCredential> addCredential({
    required String profileId,
    required String title,
    required String value,
  }) async {
    final credentials = await loadCredentials();
    final now = DateTime.now().millisecondsSinceEpoch;
    final credential = NotebookCredential(
      id: newNotebookId(),
      profileId: profileId,
      title: title.trim(),
      updatedAtMillis: now,
      // The value is set now: record its own change time so the sync
      // can order value edits apart from title edits (R-070).
      secretUpdatedAtMillis: now,
    );
    final key = credentialSecretKey(credential.id);
    await _vault.write(key, value);
    final readBack = await _vault.read(key);
    if (readBack != value) {
      throw SecretStorageException('verify write', key);
    }
    try {
      await _saveCredentials([...credentials, credential]);
    } catch (_) {
      // The structure never landed: drop the orphaned secret so a
      // retry starts clean, then report the failure.
      try {
        await _vault.delete(key);
      } catch (_) {
        // Best effort; the orphan is unreachable without a credential.
      }
      rethrow;
    }
    return credential;
  }

  /// Updates a credential. [value] semantics: null keeps the stored
  /// value, a non-empty string replaces it (a credential always has a
  /// value; both fields are required).
  Future<void> updateCredential({
    required String id,
    String? title,
    String? value,
  }) async {
    final credentials = await loadCredentials();
    final index = credentials.indexWhere((c) => c.id == id);
    if (index < 0) {
      return;
    }
    var updated = credentials[index];
    if (title != null) {
      updated = updated.copyWith(title: title.trim());
    }
    if (value != null) {
      await _writeCredentialSecret(id, value);
      updated = updated.copyWith(
        hasValue: true,
        // The value changed now: record its own change time, apart
        // from the title edit time (R-070).
        secretUpdatedAtMillis: DateTime.now().millisecondsSinceEpoch,
      );
    }
    updated = updated.copyWith(
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    final next = [...credentials]..[index] = updated;
    await _saveCredentials(next);
  }

  /// Deletes a credential and its stored secret.
  Future<void> deleteCredential(String id) async {
    final credentials =
        (await loadCredentials()).where((c) => c.id != id).toList();
    await _saveCredentials(credentials);
    await _vault.delete(credentialSecretKey(id));
  }

  Future<void> _writeCredentialSecret(String id, String value) async {
    final key = credentialSecretKey(id);
    await _vault.write(key, value);
    final readBack = await _vault.read(key);
    if (readBack != value) {
      throw SecretStorageException('verify write', key);
    }
  }

  Future<void> _saveCredentials(List<NotebookCredential> credentials) async {
    final saved = await _backend.saveList(
      credentialsKey,
      credentials.map((c) => c.toJson()).toList(),
    );
    if (!saved) {
      throw NotebookStructureException('credentials could not be saved');
    }
  }

  // ---------- Preset catalog ----------

  /// Seeds the initial preset catalog on first use. The seeded flag is
  /// stored separately, so removing every preset is a real user action
  /// that is not undone by a later start.
  Future<void> ensurePresetsSeeded() async {
    final seeded = await _backend.loadString(presetsSeededKey);
    if (seeded != null) {
      return;
    }
    final existing = await loadPresets();
    if (existing.isEmpty) {
      final presets = initialPresetTitles
          .map((title) => CredentialPreset(
                id: newNotebookId(),
                title: title,
              ))
          .toList();
      await _savePresets(presets);
    }
    final flagSaved = await _backend.saveString(presetsSeededKey, '1');
    if (!flagSaved) {
      throw NotebookStructureException(
        'preset seed flag could not be saved',
      );
    }
  }

  /// Adds a preset. Titles are unique in the catalog (case
  /// insensitive); a duplicate throws [DuplicatePresetException].
  Future<void> addPreset(String title) async {
    final value = title.trim();
    if (value.isEmpty) {
      throw ArgumentError('Preset title must not be empty.');
    }
    final presets = await loadPresets();
    if (presets.any(
      (p) => p.title.trim().toLowerCase() == value.toLowerCase(),
    )) {
      throw DuplicatePresetException(value);
    }
    presets.add(CredentialPreset(
      id: newNotebookId(),
      title: value,
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    ));
    await _savePresets(presets);
  }

  /// Renames a preset. Only the catalog row changes: every saved
  /// Credential keeps its own standalone title (R-053).
  Future<void> renamePreset(String id, String newTitle) async {
    final value = newTitle.trim();
    if (value.isEmpty) {
      throw ArgumentError('Preset title must not be empty.');
    }
    final presets = await loadPresets();
    final index = presets.indexWhere((p) => p.id == id);
    if (index < 0) {
      return;
    }
    if (presets.any(
      (p) => p.id != id && p.title.trim().toLowerCase() == value.toLowerCase(),
    )) {
      throw DuplicatePresetException(value);
    }
    presets[index] = presets[index].copyWith(
      title: value,
      updatedAtMillis: DateTime.now().millisecondsSinceEpoch,
    );
    await _savePresets(presets);
  }

  /// Removes a preset. Saved Credentials are never modified, renamed
  /// or deleted by this (R-053).
  Future<void> removePreset(String id) async {
    final presets =
        (await loadPresets()).where((p) => p.id != id).toList();
    await _savePresets(presets);
  }

  Future<void> _savePresets(List<CredentialPreset> presets) async {
    final saved = await _backend.saveList(
      presetsKey,
      presets.map((p) => p.toJson()).toList(),
    );
    if (!saved) {
      throw NotebookStructureException('presets could not be saved');
    }
  }

  // ---------- Legacy migration ----------

  /// Returns true when a legacy migration ran to completion in this
  /// call. Never deletes legacy data unless the new data was saved and
  /// verified first; on any failure the legacy data stays exactly as
  /// it was and the migration retries on the next start (R-054).
  Future<bool> migrateLegacyIfNeeded() async {
    final flag = await _backend.loadString(modelFlagKey);
    if (flag != null) {
      return false;
    }
    final legacy = await _backend.loadList(legacyKey);
    if (legacy.isEmpty) {
      // Nothing to migrate; mark the model as current and seed the
      // catalog for a fresh install.
      await ensurePresetsSeeded();
      final flagSaved = await _backend.saveString(modelFlagKey, '1');
      if (!flagSaved) {
        throw NotebookMigrationException(
          'model flag could not be saved',
        );
      }
      return false;
    }

    // 1. Verbatim backup of the legacy records, verified by reading
    //    it back. This is the recovery path while migrating.
    final backupJson = jsonEncode(legacy);
    await _backend.saveString(legacyBackupKey, backupJson);
    final backupCheck = await _backend.loadString(legacyBackupKey);
    if (backupCheck != backupJson) {
      throw NotebookMigrationException('legacy backup could not be verified');
    }

    // 2. Convert in memory: group legacy entries by normalized email,
    //    so every entry keeps its data and same-mailbox entries merge
    //    into one profile instead of colliding.
    final profiles = <EmailProfile>[];
    final credentials = <NotebookCredential>[];
    final pendingSecrets = <String, String>{};
    final profilePasswordIds = <String>{};
    final indexByEmail = <String, int>{};

    for (final raw in legacy) {
      final service = (raw['service'] as String? ?? '').trim();
      final username = (raw['username'] as String? ?? '').trim();
      final password = raw['password'] as String? ?? '';
      final token = raw['token'] as String? ?? '';
      final notes = (raw['notes'] as String? ?? '').trim();

      // The profile email comes from the legacy username; when it is
      // empty the service name carries the identity instead. Migrated
      // values are kept as-is (no validation) so no data is dropped.
      final email = username.isNotEmpty ? username : service;
      final identity = email.isNotEmpty ? normalizeEmail(email) : '(no email)';
      final descriptionParts = <String>[
        if (username.isNotEmpty && service.isNotEmpty) service,
        if (notes.isNotEmpty) notes,
      ];
      final description = descriptionParts.join(' · ');

      final profileIndex = indexByEmail[identity];
      if (profileIndex == null) {
        final profile = EmailProfile(
          id: newNotebookId(),
          email: email.isNotEmpty ? email : identity,
          description: description,
          hasPassword: password.isNotEmpty,
        );
        profiles.add(profile);
        indexByEmail[identity] = profiles.length - 1;
        if (password.isNotEmpty) {
          pendingSecrets[profileSecretKey(profile.id)] = password;
          profilePasswordIds.add(profile.id);
        }
      } else {
        final profile = profiles[profileIndex];
        final mergedParts = <String>[
          if (profile.description.isNotEmpty) profile.description,
          if (description.isNotEmpty) description,
        ];
        var merged = profile.copyWith(
          description: mergedParts.join(' · '),
        );
        if (password.isNotEmpty &&
            !profilePasswordIds.contains(profile.id)) {
          pendingSecrets[profileSecretKey(profile.id)] = password;
          profilePasswordIds.add(profile.id);
          merged = merged.copyWith(hasPassword: true);
        }
        profiles[profileIndex] = merged;
      }

      if (token.isNotEmpty) {
        final credential = NotebookCredential(
          id: newNotebookId(),
          profileId: profiles[indexByEmail[identity]!].id,
          title: 'Token',
        );
        credentials.add(credential);
        pendingSecrets[credentialSecretKey(credential.id)] = token;
      }
    }

    // 3. Write every secret to the vault and read it back. Any
    //    failure aborts here, before the structure changes.
    for (final entry in pendingSecrets.entries) {
      await _vault.write(entry.key, entry.value);
      final readBack = await _vault.read(entry.key);
      if (readBack != entry.value) {
        throw NotebookMigrationException(
          'secret verification failed during migration',
        );
      }
    }

    // 4. Save the new structure.
    await _savePresets(
      initialPresetTitles
          .map((title) => CredentialPreset(
                id: newNotebookId(),
                title: title,
              ))
          .toList(),
    );
    final seededSaved = await _backend.saveString(presetsSeededKey, '1');
    if (!seededSaved) {
      throw NotebookMigrationException(
        'preset seed flag could not be saved during migration',
      );
    }
    await _saveProfiles(profiles);
    await _saveCredentials(credentials);

    // 5. Verify the saved structure by reloading it.
    final savedProfiles = await loadProfiles();
    final savedCredentials = await loadCredentials();
    if (savedProfiles.length != profiles.length ||
        savedCredentials.length != credentials.length) {
      throw NotebookMigrationException(
        'migrated structure could not be verified after saving',
      );
    }
    for (final profile in profiles) {
      final saved = savedProfiles.firstWhere(
        (p) => p.id == profile.id,
        orElse: () => throw NotebookMigrationException(
          'migrated profile missing after save',
        ),
      );
      if (saved.email != profile.email ||
          saved.hasPassword != profilePasswordIds.contains(profile.id)) {
        throw NotebookMigrationException(
          'migrated profile content could not be verified',
        );
      }
    }
    for (final credential in credentials) {
      final saved = savedCredentials.firstWhere(
        (c) => c.id == credential.id,
        orElse: () => throw NotebookMigrationException(
          'migrated credential missing after save',
        ),
      );
      if (saved.title != credential.title ||
          saved.profileId != credential.profileId) {
        throw NotebookMigrationException(
          'migrated credential content could not be verified',
        );
      }
    }

    // 6. Success: mark the model as current, clean orphaned secrets
    //    from earlier aborted attempts, and only now remove the
    //    legacy records.
    final flagSaved = await _backend.saveString(modelFlagKey, '1');
    if (!flagSaved) {
      throw NotebookMigrationException(
        'model flag could not be saved after migration',
      );
    }
    await _cleanupOrphanSecrets(
      activeKeys: pendingSecrets.keys.toSet(),
    );
    await _backend.remove(legacyKey);
    await _backend.remove(legacyBackupKey);
    return true;
  }

  /// Deletes Notebook vault entries that no saved profile or
  /// credential references, for example secrets left behind by an
  /// earlier aborted migration attempt. Best effort: enumeration is
  /// not available on every backend, and a leftover orphan is only
  /// unreachable data, never a visible one.
  Future<void> _cleanupOrphanSecrets({required Set<String> activeKeys}) async {
    // S-N4: readAll() dumps every secret into one in-memory map;
    // keep it restricted to this cleanup path and clear it promptly
    // after use instead of letting it linger in scope.
    Map<String, String> all = {};
    try {
      all = await _vault.readAll();
      for (final key in all.keys) {
        final isNotebookKey = key.startsWith(profileSecretPrefix) ||
            key.startsWith(credentialSecretPrefix);
        if (isNotebookKey && !activeKeys.contains(key)) {
          await _vault.delete(key);
        }
      }
    } catch (_) {
      // Best effort; orphans are harmless.
    } finally {
      all.clear();
    }
  }
}
