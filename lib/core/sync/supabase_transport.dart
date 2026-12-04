import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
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
    // A non-https URL is refused at configuration time (S-S02): the
    // anon key, the session tokens and the synced secrets would
    // otherwise travel over cleartext. An empty URL means "not
    // configured" and stays allowed — the app then works offline.
    if (url.isNotEmpty && !url.startsWith('https://')) {
      throw ArgumentError('SUPABASE_URL must use https://');
    }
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
///   Sync failures carry a diagnostic detail — the PostgREST status
///   code, a timeout, or the exception type (R-100) — so the real
///   cause can be seen on the sync page instead of only the generic
///   message. No token, row payload or full URL is ever put into an
///   error message, and the detail is truncated.
class SupabaseSyncTransport implements SyncTransport {
  SupabaseSyncTransport({
    required SyncConfig config,
    SupabaseClient? client,
    http.Client? httpClient,
  }) : _client = client ?? _realClient(config, httpClient: httpClient) {
    // The restore starts at construction but is awaited through
    // [ready]: the controller must not check the sign-in state before
    // it finishes, or it reads "signed out" while the session is
    // still being restored and skips the initial sync.
    _ready = _restoreSession();
  }

  /// Builds the real client for [config], refusing a non-https URL
  /// (S-S02) the same way [SyncConfig.fromEnvironment] does — so a
  /// config built by hand cannot smuggle a cleartext URL past the
  /// environment check. A client injected by tests is the test's own
  /// responsibility and is used as given.
  static SupabaseClient _realClient(
    SyncConfig config, {
    http.Client? httpClient,
  }) {
    if (config.url.isNotEmpty && !config.url.startsWith('https://')) {
      throw ArgumentError('SUPABASE_URL must use https://');
    }
    // R-099: the client uses the implicit flow, not the default PKCE
    // flow. PKCE needs an async storage for its code verifier, and
    // this app passes none (the session lives in the app's own secure
    // storage instead) — with the PKCE default, gotrue's signUp threw
    // a null-check error before any request was sent, so "Create
    // account" failed instantly while sign-in (which never touches
    // the PKCE verifier) worked. Implicit flow sends no code
    // challenge and the server returns the session directly.
    return SupabaseClient(
      config.url,
      config.anonKey,
      authOptions: const AuthClientOptions(
        authFlowType: AuthFlowType.implicit,
      ),
      httpClient: httpClient,
    );
  }

  static const String _sessionKey = 'locket_sync_session_json';
  static const String _table = 'locket_sync_items';

  /// Bound on every Supabase call (S-S01): a stalled network must
  /// fail the call after 30 seconds instead of leaving a sync run
  /// hanging indefinitely with the UI showing "syncing" forever.
  static const Duration _callTimeout = Duration(seconds: 30);

  /// Most rows one fetch may return in total (S-S01): the owner's
  /// data is dozens of rows, so ten thousand is far above any real
  /// account and still bounds the memory a bloated or hostile
  /// dataset can force the app to buffer. Exceeding it fails the
  /// run instead of returning a partial list — a partial list would
  /// make the diff read the missing rows as deletions.
  static const int maxFetchedRows = 10000;

  /// Most rows in one upsert request (C-S07): a first sync after
  /// long offline use is chunked, so one large request cannot fail
  /// the whole run and be retried identically.
  static const int upsertChunkSize = 100;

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
      ).timeout(_callTimeout);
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
      await _client.auth
          .signInWithPassword(
            email: email,
            password: password,
          )
          .timeout(_callTimeout);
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
      final response = await _client.auth
          .signUp(
            email: email,
            password: password,
          )
          .timeout(_callTimeout);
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
      await _client.auth.signOut().timeout(_callTimeout);
    } catch (_) {
      // Signing out must never fail visibly.
    }
    await _persistSession();
  }

  String _authMessage(AuthException error) {
    final message = error.message.toLowerCase();
    // Sign-ups are closed on this project (R-081, S-N01): the server
    // answers sign-up attempts with the signup_disabled error code.
    // The code is checked first; the message text is the fallback
    // for responses that carry no code. There is no AppStrings key
    // for this message, so it is returned as a plain string like the
    // other branches here, not as a new key.
    if (error.code == 'signup_disabled' ||
        message.contains('signup_disabled') ||
        message.contains('signups not allowed')) {
      return 'Sign-ups are closed on this project.';
    }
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

  /// Renders the underlying failure for the diagnostic detail (R-100):
  /// the PostgREST status code when the server answered, a timeout
  /// when the 30 s call timeout fired, otherwise the exception type
  /// and a short message. Never contains credentials: PostgREST
  /// messages and Dart HTTP errors carry no tokens, and the text is
  /// truncated to one short line.
  String _describeError(Object error) {
    String truncated(String text) => text.length > 120
        ? '${text.substring(0, 120)}…'
        : text;
    if (error is PostgrestException) {
      final code = error.code == null ? '' : ' ${error.code}';
      // Review minor 2 (R-100): this branch was not truncated
      // although the comment promised truncation.
      return truncated('PostgREST$code: ${error.message}'.trim());
    }
    if (error is TimeoutException) {
      return 'timeout after ${_callTimeout.inSeconds}s';
    }
    return truncated(error.toString());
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
            .range(from, from + pageSize - 1)
            .timeout(_callTimeout);
        final list = result as List<dynamic>;
        for (final item in list) {
          rows.add(_rowFromDb(Map<String, dynamic>.from(item as Map)));
        }
        if (rows.length > maxFetchedRows) {
          throw SyncTransportException(
            'The synchronized data is too large to read.',
          );
        }
        if (list.length < pageSize) {
          break;
        }
        from += pageSize;
      }
      return rows;
    } on SyncTransportException {
      rethrow;
    } catch (error) {
      throw SyncTransportException(
        'Could not read the synchronized data. Check the connection. '
        '(${_describeError(error)})',
      );
    }
  }

  @override
  Future<void> upsert(List<SyncRow> rows) async {
    if (rows.isEmpty) {
      return;
    }
    // Chunked (C-S07): each chunk is its own request, and a failed
    // chunk does not stop the rest — the failure is reported at the
    // end instead. The engine treats the run as failed and retries,
    // and the remote primary key makes repeated pushes a no-op, so
    // the chunks that did land are never duplicated.
    Object? firstFailure;
    for (var start = 0; start < rows.length; start += upsertChunkSize) {
      final end = (start + upsertChunkSize).clamp(0, rows.length);
      final chunk = rows.sublist(start, end);
      try {
        await _client
            .from(_table)
            .upsert(
              chunk.map(_rowToDb).toList(),
              // R-101: the conflict target is the full row identity
              // (user_id, entity, id). A structure row and its secret
              // row share one id by design, so 'user_id, id' made
              // PostgreSQL reject the batch with 21000 ("ON CONFLICT
              // DO UPDATE command cannot affect row a second time").
              onConflict: 'user_id, entity, id',
            )
            .timeout(_callTimeout);
      } catch (error) {
        firstFailure ??= error;
      }
    }
    if (firstFailure != null) {
      throw SyncTransportException(
        'Could not send the local changes. Check the connection. '
        '(${_describeError(firstFailure)})',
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
