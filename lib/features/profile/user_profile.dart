/// The owner's basic info (R-150, D-167).
///
/// A display name plus a small set of optional contact fields. The
/// profile identifies the device's owner — it is shown in the header
/// avatar and it is what a future owner of Locket would replace with
/// their own info — so it is stored locally only, as one JSON string
/// under `user_profile` through [JsonStore], the same pattern as the
/// saved locale and theme. It is never synced: the sync engine only
/// carries entity rows, never preferences, and a synced name would
/// follow the app to a buyer.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/storage/local_store.dart';

/// The owner's basic info. Every field is optional and stored exactly
/// as typed (trimmed); an empty profile means the owner has not
/// filled it in yet.
class UserProfile {
  const UserProfile({
    this.displayName = '',
    this.email = '',
    this.phone = '',
  });

  final String displayName;
  final String email;
  final String phone;

  bool get isEmpty =>
      displayName.isEmpty && email.isEmpty && phone.isEmpty;

  /// The avatar letter: the first character of the display name, or
  /// '' when no name is set (the header then shows a person icon).
  /// Runes, not code units, so a leading astral character (an emoji)
  /// is one letter, not half of one.
  String get initial {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    return String.fromCharCode(trimmed.runes.first);
  }

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      displayName: (json['displayName'] as String? ?? '').trim(),
      email: (json['email'] as String? ?? '').trim(),
      phone: (json['phone'] as String? ?? '').trim(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'displayName': displayName,
      'email': email,
      'phone': phone,
    };
  }

  UserProfile copyWith({
    String? displayName,
    String? email,
    String? phone,
  }) {
    return UserProfile(
      displayName: displayName ?? this.displayName,
      email: email ?? this.email,
      phone: phone ?? this.phone,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is UserProfile &&
        other.displayName == displayName &&
        other.email == email &&
        other.phone == phone;
  }

  @override
  int get hashCode => Object.hash(displayName, email, phone);
}

/// The profile store. [current] is the loaded profile, so the shell
/// header avatar updates the moment the profile is saved, without a
/// reload; pages listen to it with a [ValueListenableBuilder].
class UserProfileStore {
  /// SharedPreferences key for the profile JSON.
  static const String storageKey = 'user_profile';

  static final ValueNotifier<UserProfile> current =
      ValueNotifier(const UserProfile());

  /// Parses the stored JSON. A missing, corrupt or wrong-shaped value
  /// reads as the empty default, never as garbage: unlike the ledger
  /// there is no data to lose by resetting it — the owner just fills
  /// the fields in again.
  static UserProfile _parse(String? raw) {
    if (raw == null || raw.isEmpty) {
      return const UserProfile();
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return UserProfile.fromJson(decoded);
      }
      if (decoded is Map) {
        return UserProfile.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Corrupt JSON: fall through to the default below.
    }
    return const UserProfile();
  }

  /// Reads the saved profile (the empty default when nothing is
  /// stored) and publishes it on [current]. Tests pass their own
  /// backend; production uses the real store.
  static Future<UserProfile> load([LedgerBackend? backend]) async {
    final store = backend ?? JsonStore();
    final profile = _parse(await store.loadString(storageKey));
    current.value = profile;
    return profile;
  }

  /// Saves the profile (trimmed) and publishes it on [current].
  /// Returns false when the write failed, in which case [current]
  /// is left unchanged so the header never shows an unsaved name.
  static Future<bool> save(
    UserProfile profile, [
    LedgerBackend? backend,
  ]) async {
    final store = backend ?? JsonStore();
    final trimmed = UserProfile(
      displayName: profile.displayName.trim(),
      email: profile.email.trim(),
      phone: profile.phone.trim(),
    );
    final ok = await store.saveString(
      storageKey,
      jsonEncode(trimmed.toJson()),
    );
    if (ok) {
      current.value = trimmed;
    }
    return ok;
  }
}
