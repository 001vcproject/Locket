import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase/supabase.dart';

import 'realtime_source.dart';
import 'sync_models.dart';
import 'sync_transport.dart';

/// Configuration for the sync service, provided at build time with
/// --dart-define. The URL and the anon key are public client
/// credentials by design: all data access is protected by Row Level
/// Security on the project, so the anon key alone grants nothing and
/// every row is bound to the signed-in owner's user id. No
/// service-role key ever reaches the client.
class SyncConfig {
  const SyncConfig({required this.url, required this.anonKey});

  factory SyncConfig.fromEnvironment() {
    const url = String.fromEnvironment('SUPABASE_URL');
    const anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
    return SyncConfig(url: url, anonKey: anonKey);
  }

  final String url;
  final String anonKey;

  bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}

/// Real [SyncTransport] over the Supabase REST client (R-026, D-030).
///
/// - Authentication: the owner's email and password through Supabase
///   Auth. The session token is stored in the platform's encrypted
///   storage (the same vault the PIN hash and Notebook secrets use),
///   never in plain preferences, and is restored on the next start.
/// - Data: the `locket_sync_items` table; the client sends only its
///   own rows and Row Level Security makes every other user's rows
///   invisible and unwritable.
/// - Failures are translated into [SyncAuthException] /
///   [SyncTransportException] with short, human-readable messages.
///   No token, row payload or internal detail is ever put into an
///   error message.
class SupabaseSyncTransport implements SyncTransport {
  SupabaseSyncTransport({required SyncConfig config, SupabaseClient? client})
      : _client = client ?? SupabaseClient(config.url, config.anonKey) {
    // The restore starts at construction but is awaited through
    // [ready]: the controller must not check the sign-in state before
    // it finishes, or it reads "signed out" while the session is
    // still being restored and skips the initial sync.
    _ready = _restoreSession();
  }

  static const String _sessionKey = 'locket_sync_session_json';
  static const String _table = 'locket_sync_items';

  final SupabaseClient _client;
  final FlutterSecureStorage _storage = const FlutterSecureStorage();

  late final Future<void> _ready;

  @override
  Future<void> get ready => _ready;

  /// The single realtime source for this transport (R-057). Created
  /// lazily, once: the controller starts and stops this same instance
  /// across sign-ins, never a fresh one per access.
  @override
  late final RealtimeSyncSource realtimeSource =
      SupabaseRealtimeSource(_client);

  /// Restores the persisted session if there is one. Failures leave
  /// the transport signed out; the owner just signs in again.
  Future<void> _restoreSession() async {
    try {
      final raw = await _storage.read(key: _sessionKey);
      if (raw == null || raw.isEmpty) {
        return;
      }
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final session = Session.fromJson(map);
      final refreshToken = session?.refreshToken;
      if (refreshToken == null || refreshToken.isEmpty) {
        return;
      }
      await _client.auth.setSession(
        refreshToken,
        accessToken: session?.accessToken,
      );
    } catch (_) {
      // A stale or unreadable session is simply discarded.
    }
  }

  Future<void> _persistSession() async {
    try {
      final session = _client.auth.currentSession;
      if (session == null) {
        await _storage.delete(key: _sessionKey);
        return;
      }
      await _storage.write(
        key: _sessionKey,
        value: jsonEncode(session.toJson()),
      );
    } catch (_) {
      // Best effort: a failed persistence just means the owner signs
      // in again after the next start; it never leaks the token.
    }
  }

  @override
  Future<bool> isSignedIn() async {
    try {
      return _client.auth.currentSession != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String?> currentUserEmail() async {
    try {
      return _client.auth.currentUser?.email;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> signIn(String email, String password) async {
    try {
      await _client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      await _persistSession();
    } on AuthException catch (error) {
      throw SyncAuthException(_authMessage(error));
    } catch (_) {
      throw SyncAuthException('Could not sign in. Check the connection.');
    }
  }

  @override
  Future<void> signUp(String email, String password) async {
    try {
      final response = await _client.auth.signUp(
        email: email,
        password: password,
      );
      if (response.session == null) {
        throw SyncAuthException(
          'Sign-up needs e-mail confirmation, which this project has '
          'disabled. Check the project settings.',
        );
      }
      await _persistSession();
    } on SyncAuthException {
      rethrow;
    } on AuthException catch (error) {
      throw SyncAuthException(_authMessage(error));
    } catch (_) {
      throw SyncAuthException('Could not create the account.');
    }
  }

  @override
  Future<void> signOut() async {
    try {
      await _client.auth.signOut();
    } catch (_) {
      // Signing out must never fail visibly.
    }
    await _persistSession();
  }

  String _authMessage(AuthException error) {
    final message = error.message.toLowerCase();
    if (message.contains('invalid login') ||
        message.contains('invalid credentials')) {
      return 'Wrong email or password.';
    }
    if (message.contains('already registered')) {
      return 'An account with this email already exists. Sign in instead.';
    }
    if (message.contains('password')) {
      return 'The password is too weak. Use at least 6 characters.';
    }
    if (message.contains('rate limit')) {
      return 'Too many attempts. Please wait a moment.';
    }
    if (message.contains('email')) {
      return 'Please enter a valid email address.';
    }
    return 'Sign-in failed. Please try again.';
  }

  @override
  Future<List<SyncRow>> fetchAll() async {
    try {
      final rows = <SyncRow>[];
      const pageSize = 500;
      var from = 0;
      while (true) {
        final result = await _client
            .from(_table)
            .select()
            .range(from, from + pageSize - 1);
        final list = result as List<dynamic>;
        for (final item in list) {
          rows.add(_rowFromDb(Map<String, dynamic>.from(item as Map)));
        }
        if (list.length < pageSize) {
          break;
        }
        from += pageSize;
      }
      return rows;
    } catch (_) {
      throw SyncTransportException(
        'Could not read the synchronized data. Check the connection.',
      );
    }
  }

  @override
  Future<void> upsert(List<SyncRow> rows) async {
    if (rows.isEmpty) {
      return;
    }
    try {
      await _client.from(_table).upsert(
            rows.map(_rowToDb).toList(),
            onConflict: 'user_id, id',
          );
    } catch (_) {
      throw SyncTransportException(
        'Could not send the local changes. Check the connection.',
      );
    }
  }

  Map<String, dynamic> _rowToDb(SyncRow row) {
    return {
      'id': row.id,
      'entity': row.entity,
      'payload': row.payload,
      'updated_at': DateTime.fromMillisecondsSinceEpoch(
        row.updatedAtMs,
      ).toUtc().toIso8601String(),
      'deleted': row.deleted,
    };
  }

  SyncRow _rowFromDb(Map<String, dynamic> json) =>
      SyncRow.fromDbJson(json);
}
