import 'dart:math';

import 'package:drift/drift.dart';

import '../../core/db/database.dart';
import '../notebook/notes.dart' show normalizeNoteSearch;
import 'totp.dart';

/// Vault service (step 7.1, R-017/R-037).
///
/// Passwords, service tokens and TOTP seeds with live codes
/// (step 7.3; see totp.dart). There is no separate
/// vault lock: entering the app with PIN/fingerprint is enough
/// (R-037). Items live only in the encrypted database, so they
/// travel inside encrypted backups and will sync device-side
/// encrypted in phase 8 (R-040). Secrets are never logged, never
/// put in notifications and never searchable; search covers
/// title, username and URL only. Surfaces mask by default with
/// a fixed-length mask that leaks neither the secret nor its
/// length; reveal/copy/generator live in password_tools.dart
/// and vault_page.dart (step 7.2). Trashing is the sync soft
/// delete (deletedAt) so restore is exact; permanent delete
/// removes the row.
enum VaultKind {
  password('رمز عبور'),
  token('توکن'),
  totp('کد یک‌بارمصرف');

  const VaultKind(this.label);

  final String label;

  static VaultKind fromName(String name) => VaultKind.values.firstWhere(
    (k) => k.name == name,
    orElse: () => VaultKind.password,
  );
}

enum VaultFilter { all, favorites, passwords, tokens, totp, trash }

/// One vault row plus display helpers. [maskedSecret] is a
/// fixed eight bullets for every item, whatever the real length.
class VaultEntry {
  const VaultEntry(this.item);

  final VaultItem item;

  VaultKind get kind => VaultKind.fromName(item.kind);

  /// Live-code parameters for a TOTP item (step 7.3), else null.
  TotpConfig? get totpConfig => kind != VaultKind.totp
      ? null
      : TotpConfig(
          secretBase32: item.secret,
          algorithm:
              TotpAlgorithm.fromName(item.totpAlgorithm) ?? TotpAlgorithm.sha1,
          digits: item.totpDigits == 8 ? 8 : 6,
          // Clamp a crafted/corrupt period (phase-7 audit): the
          // editor and otpauth links only ever write 10..300.
          periodSeconds: item.totpPeriod >= 10 && item.totpPeriod <= 300
              ? item.totpPeriod
              : 30,
          issuer: item.totpIssuer,
          account: item.username,
        );

  /// False for a TOTP row whose stored seed no longer decodes
  /// (crafted backup, hand-edited row). The UI shows a warning
  /// instead of crashing on the code (phase-7 audit).
  bool get totpValid =>
      kind != VaultKind.totp || isValidTotpSecret(item.secret);

  bool get trashed => item.deletedAt != null;
  String get maskedSecret => '••••••••';

  /// List subtitle: username when present, else the kind label.
  /// Never the secret or the notes.
  String get subtitle {
    final username = item.username?.trim() ?? '';
    return username.isEmpty ? kind.label : username;
  }
}

class VaultService {
  VaultService(this.db, {DateTime Function()? clock, Random? random})
    : _clock = clock ?? (() => DateTime.now().toUtc()),
      _random = random ?? Random.secure();

  final LocketDatabase db;
  final DateTime Function() _clock;
  final Random _random;

  String _newId() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'vault:${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }

  static String? _clean(String? value) {
    final trimmed = value?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }

  /// Title and secret are required. Error messages never echo
  /// the secret value.
  static void _validate(String title, String secret) {
    if (title.trim().isEmpty) {
      throw ArgumentError('vault title must not be empty');
    }
    if (secret.isEmpty) {
      throw ArgumentError('vault secret must not be empty');
    }
  }

  /// A TOTP seed is validated and stored normalized (uppercase
  /// Base32, no spaces); other secrets stay exactly as typed.
  /// Throws [TotpFormatException] without echoing the seed.
  static String _prepareSecret(VaultKind kind, String secret) {
    if (kind != VaultKind.totp) return secret;
    final normalized = normalizeBase32(secret);
    decodeBase32(normalized);
    return normalized;
  }

  /// Items for one filter, favorites first then most recently
  /// edited. Search matches title, username and URL (normalized
  /// for Arabic/Persian variants); the secret and notes are
  /// never part of the haystack.
  Future<List<VaultEntry>> list({
    VaultFilter filter = VaultFilter.all,
    String query = '',
  }) async {
    final rows =
        await (db.select(db.vaultItems)..orderBy([
              (t) => OrderingTerm.desc(t.favorite),
              (t) => OrderingTerm.desc(t.updatedAt),
            ]))
            .get();
    final q = normalizeNoteSearch(query);
    return rows.map(VaultEntry.new).where((e) {
      final inFilter = switch (filter) {
        VaultFilter.all => !e.trashed,
        VaultFilter.favorites => !e.trashed && e.item.favorite,
        VaultFilter.passwords => !e.trashed && e.kind == VaultKind.password,
        VaultFilter.tokens => !e.trashed && e.kind == VaultKind.token,
        VaultFilter.totp => !e.trashed && e.kind == VaultKind.totp,
        VaultFilter.trash => e.trashed,
      };
      if (!inFilter) return false;
      if (q.isEmpty) return true;
      // Issuer and kind label join the haystack (phase-7 audit):
      // searching the service name or «توکن» used to miss items
      // whose title said neither. Secret/notes stay out.
      final haystack = normalizeNoteSearch(
        '${e.item.title} ${e.item.username ?? ''} ${e.item.url ?? ''} '
        '${e.item.totpIssuer ?? ''} ${e.kind.label}',
      );
      return q.split(RegExp(r'\s+')).every(haystack.contains);
    }).toList();
  }

  Future<VaultEntry?> get(String id) async {
    final row = await (db.select(
      db.vaultItems,
    )..where((t) => t.id.equals(id))).getSingleOrNull();
    return row == null ? null : VaultEntry(row);
  }

  Future<VaultEntry> create({
    required VaultKind kind,
    required String title,
    String? username,
    required String secret,
    String? url,
    String? notes,
    bool favorite = false,
    TotpAlgorithm totpAlgorithm = TotpAlgorithm.sha1,
    int totpDigits = 6,
    int totpPeriod = 30,
    String? totpIssuer,
  }) async {
    _validate(title, secret);
    final preparedSecret = _prepareSecret(kind, secret);
    final now = _clock();
    final id = _newId();
    await db
        .into(db.vaultItems)
        .insert(
          VaultItemsCompanion.insert(
            id: id,
            createdAt: now,
            updatedAt: now,
            kind: Value(kind.name),
            title: title.trim(),
            username: Value(_clean(username)),
            // The secret is stored exactly as typed; leading or
            // trailing spaces can be part of a password. A TOTP
            // seed is the exception: normalized Base32.
            secret: preparedSecret,
            totpAlgorithm: Value(totpAlgorithm.name),
            totpDigits: Value(totpDigits == 8 ? 8 : 6),
            totpPeriod: Value(totpPeriod),
            totpIssuer: Value(_clean(totpIssuer)),
            url: Value(_clean(url)),
            notes: Value(_clean(notes)),
            favorite: Value(favorite),
          ),
        );
    return (await get(id))!;
  }

  Future<void> update(
    String id, {
    required VaultKind kind,
    required String title,
    String? username,
    required String secret,
    String? url,
    String? notes,
    required bool favorite,
    TotpAlgorithm totpAlgorithm = TotpAlgorithm.sha1,
    int totpDigits = 6,
    int totpPeriod = 30,
    String? totpIssuer,
  }) async {
    _validate(title, secret);
    final preparedSecret = _prepareSecret(kind, secret);
    await (db.update(db.vaultItems)..where((t) => t.id.equals(id))).write(
      VaultItemsCompanion(
        kind: Value(kind.name),
        title: Value(title.trim()),
        username: Value(_clean(username)),
        secret: Value(preparedSecret),
        totpAlgorithm: Value(totpAlgorithm.name),
        totpDigits: Value(totpDigits == 8 ? 8 : 6),
        totpPeriod: Value(totpPeriod),
        totpIssuer: Value(_clean(totpIssuer)),
        url: Value(_clean(url)),
        notes: Value(_clean(notes)),
        favorite: Value(favorite),
        updatedAt: Value(_clock()),
      ),
    );
  }

  Future<void> setFavorite(String id, bool favorite) async {
    await (db.update(db.vaultItems)..where((t) => t.id.equals(id))).write(
      VaultItemsCompanion(
        favorite: Value(favorite),
        updatedAt: Value(_clock()),
      ),
    );
  }

  /// Move to trash (soft delete). Restore is exact.
  Future<void> trash(String id) async {
    final now = _clock();
    await (db.update(db.vaultItems)..where((t) => t.id.equals(id))).write(
      VaultItemsCompanion(deletedAt: Value(now), updatedAt: Value(now)),
    );
  }

  Future<void> restore(String id) async {
    await (db.update(db.vaultItems)..where((t) => t.id.equals(id))).write(
      VaultItemsCompanion(
        deletedAt: const Value(null),
        updatedAt: Value(_clock()),
      ),
    );
  }

  /// Permanent delete. The UI confirms first; no undo after this.
  Future<void> deleteForever(String id) async {
    await (db.delete(db.vaultItems)..where((t) => t.id.equals(id))).go();
  }

  /// Live items with the same kind, title and username (all
  /// normalized), so the editor can warn before saving a second
  /// copy. Trashed items do not count.
  Future<List<VaultEntry>> findDuplicates({
    required VaultKind kind,
    required String title,
    String? username,
    String? excludeId,
  }) async {
    final wantedTitle = normalizeNoteSearch(title);
    final wantedUser = normalizeNoteSearch(username ?? '');
    final rows = await db.select(db.vaultItems).get();
    return rows
        .map(VaultEntry.new)
        .where(
          (e) =>
              !e.trashed &&
              e.item.id != excludeId &&
              e.kind == kind &&
              normalizeNoteSearch(e.item.title) == wantedTitle &&
              normalizeNoteSearch(e.item.username ?? '') == wantedUser,
        )
        .toList();
  }
}
