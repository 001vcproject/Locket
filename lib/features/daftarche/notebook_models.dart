/// Data models for the redesigned Notebook (R-053).
///
/// The hierarchy is Notebook -> Email Profiles -> Credentials. Every
/// profile represents exactly one email account. A Credential has
/// exactly two fields, a title and a value; duplicate titles are
/// allowed. Secret values (email passwords and Credential values) are
/// never stored in these models or in the JSON structure store; they
/// live only in the secret vault (see secret_vault.dart).
library;

import 'dart:math';

/// One email profile: a required email address, an optional email
/// password, and an optional description. The password itself is not
/// part of this model; [hasPassword] only records whether the secret
/// vault holds one, so the UI can show a masked row without reading
/// the secret.
class EmailProfile {
  EmailProfile({
    required this.id,
    required this.email,
    this.description = '',
    this.hasPassword = false,
    this.updatedAtMillis = 0,
    this.secretUpdatedAtMillis = 0,
  });

  final String id;

  /// The email address exactly as the user entered it (trimmed).
  /// Uniqueness is decided on the normalized form, see
  /// [normalizeEmail].
  final String email;

  /// Optional free-text description, may be empty.
  final String description;

  /// True when an email password is stored in the secret vault.
  final bool hasPassword;

  /// Last local modification, the ordering key for last-write-wins
  /// synchronization merges (R-026).
  final int updatedAtMillis;

  /// Last local change of the email password itself (R-070): the
  /// ordering key for the separate `profile_secret` sync row. It is
  /// kept apart from [updatedAtMillis] because a description edit
  /// must not make an old password look newer than a password edited
  /// on another device. Zero means the password was never set or
  /// removed on this device (for example data migrated before R-070);
  /// the sync then falls back to [updatedAtMillis].
  final int secretUpdatedAtMillis;

  /// The normalized form used to detect duplicate profiles: trimmed
  /// and lowercased, so "Me@Example.com " and "me@example.com" are the
  /// same profile email.
  String get normalizedEmail => normalizeEmail(email);

  factory EmailProfile.fromJson(Map<String, dynamic> json) {
    return EmailProfile(
      id: json['id'] as String? ?? '',
      email: json['email'] as String? ?? '',
      description: json['description'] as String? ?? '',
      hasPassword: json['hasPassword'] as bool? ?? false,
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
      secretUpdatedAtMillis:
          (json['secretUpdatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'description': description,
      'hasPassword': hasPassword,
      'updatedAtMillis': updatedAtMillis,
      'secretUpdatedAtMillis': secretUpdatedAtMillis,
    };
  }

  EmailProfile copyWith({
    String? email,
    String? description,
    bool? hasPassword,
    int? updatedAtMillis,
    int? secretUpdatedAtMillis,
  }) {
    return EmailProfile(
      id: id,
      email: email ?? this.email,
      description: description ?? this.description,
      hasPassword: hasPassword ?? this.hasPassword,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
      secretUpdatedAtMillis:
          secretUpdatedAtMillis ?? this.secretUpdatedAtMillis,
    );
  }
}

/// One Credential of a profile: exactly a title and a value. The value
/// is not part of this model; [hasValue] only records whether the
/// secret vault holds it. Duplicate titles across credentials are
/// allowed, and the title is stored standalone here: renaming or
/// removing a preset never changes this field (R-053).
class NotebookCredential {
  NotebookCredential({
    required this.id,
    required this.profileId,
    required this.title,
    this.hasValue = true,
    this.updatedAtMillis = 0,
    this.secretUpdatedAtMillis = 0,
  });

  final String id;
  final String profileId;

  /// The standalone title of this credential. It may equal a preset
  /// title or be fully custom; it never changes when the preset
  /// catalog changes.
  final String title;

  /// True when a value is stored in the secret vault.
  final bool hasValue;

  /// Last local modification, the ordering key for last-write-wins
  /// synchronization merges (R-026). Since R-070 the secret value
  /// itself travels in a separate `credential_secret` sync row with
  /// this same timestamp, so a value edited on one device replaces
  /// the value on the other when it is newer.
  final int updatedAtMillis;

  /// Last local change of the credential value itself (R-070): the
  /// ordering key for the `credential_secret` sync row, kept apart
  /// from [updatedAtMillis] so a title edit must not make an old
  /// value look newer than a value edited on another device. Zero
  /// means the value was never changed on this device (for example
  /// data migrated before R-070); the sync then falls back to
  /// [updatedAtMillis].
  final int secretUpdatedAtMillis;

  factory NotebookCredential.fromJson(Map<String, dynamic> json) {
    return NotebookCredential(
      id: json['id'] as String? ?? '',
      profileId: json['profileId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      hasValue: json['hasValue'] as bool? ?? true,
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
      secretUpdatedAtMillis:
          (json['secretUpdatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'profileId': profileId,
      'title': title,
      'hasValue': hasValue,
      'updatedAtMillis': updatedAtMillis,
      'secretUpdatedAtMillis': secretUpdatedAtMillis,
    };
  }

  NotebookCredential copyWith({
    String? profileId,
    String? title,
    bool? hasValue,
    int? updatedAtMillis,
    int? secretUpdatedAtMillis,
  }) {
    return NotebookCredential(
      id: id,
      profileId: profileId ?? this.profileId,
      title: title ?? this.title,
      hasValue: hasValue ?? this.hasValue,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
      secretUpdatedAtMillis:
          secretUpdatedAtMillis ?? this.secretUpdatedAtMillis,
    );
  }
}

/// One entry of the editable preset title catalog. A preset is only a
/// suggestion for the title of a new Credential; it never holds or
/// changes saved Credential data.
class CredentialPreset {
  CredentialPreset({required this.id, required this.title, this.updatedAtMillis = 0});

  final String id;
  final String title;

  /// Last local modification, the ordering key for last-write-wins
  /// synchronization merges (R-026).
  final int updatedAtMillis;

  factory CredentialPreset.fromJson(Map<String, dynamic> json) {
    return CredentialPreset(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      updatedAtMillis: (json['updatedAtMillis'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'title': title, 'updatedAtMillis': updatedAtMillis};
  }

  CredentialPreset copyWith({String? title, int? updatedAtMillis}) {
    return CredentialPreset(
      id: id,
      title: title ?? this.title,
      updatedAtMillis: updatedAtMillis ?? this.updatedAtMillis,
    );
  }
}

/// Normalizes an email address for duplicate detection: trim and
/// lowercase, which covers the case differences that matter for the
/// same mailbox on common providers.
String normalizeEmail(String raw) => raw.trim().toLowerCase();

/// Simple, pragmatic email validation: one "@", non-empty local and
/// domain parts, and a dot in the domain. It rejects obvious typos
/// without trying to implement the full RFC address grammar.
bool isValidEmail(String raw) {
  final value = raw.trim();
  return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);
}

/// Generates a short unique identifier for profiles, credentials and
/// presets. Random and timestamp based, so parallel saves cannot
/// collide and no counter state is needed.
String newNotebookId() {
  final random = Random.secure();
  final suffix = List.generate(6, (_) {
    return random.nextInt(36).toRadixString(36);
  }).join();
  return DateTime.now().microsecondsSinceEpoch.toRadixString(36) + suffix;
}

/// The initial preset catalog seeded on first run (R-053). Titles are
/// deduplicated across the approved groups (for example "Access Token"
/// exists for both Supabase and Vercel), because the catalog is a flat
/// list of title suggestions; the grouping in the requirement is for
/// discoverability, not storage.
const List<String> initialPresetTitles = [
  // GitHub
  'GitHub PAT',
  'SSH Private Key',
  // Supabase
  'Publishable / Anon Key',
  'Secret / Service Role Key',
  'Database Password',
  'Access Token',
  'Project URL',
  // Vercel
  'Project ID',
  'Team ID',
  // Netlify
  'Personal Access Token',
  'Site ID',
  // OpenRouter
  'API Key',
  // Other AI providers
  'AI Provider API Key',
];
