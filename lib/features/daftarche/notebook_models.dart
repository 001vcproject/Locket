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
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'description': description,
      'hasPassword': hasPassword,
    };
  }

  EmailProfile copyWith({
    String? email,
    String? description,
    bool? hasPassword,
  }) {
    return EmailProfile(
      id: id,
      email: email ?? this.email,
      description: description ?? this.description,
      hasPassword: hasPassword ?? this.hasPassword,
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
  });

  final String id;
  final String profileId;

  /// The standalone title of this credential. It may equal a preset
  /// title or be fully custom; it never changes when the preset
  /// catalog changes.
  final String title;

  /// True when a value is stored in the secret vault.
  final bool hasValue;

  factory NotebookCredential.fromJson(Map<String, dynamic> json) {
    return NotebookCredential(
      id: json['id'] as String? ?? '',
      profileId: json['profileId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      hasValue: json['hasValue'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'profileId': profileId,
      'title': title,
      'hasValue': hasValue,
    };
  }
}

/// One entry of the editable preset title catalog. A preset is only a
/// suggestion for the title of a new Credential; it never holds or
/// changes saved Credential data.
class CredentialPreset {
  CredentialPreset({required this.id, required this.title});

  final String id;
  final String title;

  factory CredentialPreset.fromJson(Map<String, dynamic> json) {
    return CredentialPreset(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {'id': id, 'title': title};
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
