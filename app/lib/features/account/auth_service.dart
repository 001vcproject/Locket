import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/app_lock.dart';

/// Invite-only email/password account (step 8.2, R-018, R-039).
///
/// Registration is enforced server-side (auth hook + trigger on
/// auth.users checking the invites table); this client only talks to
/// the Supabase Auth REST API. The publishable (anon) key is safe to
/// ship with RLS and is injected at build time, never committed:
///
///   flutter build apk \
///     --dart-define=SUPABASE_URL=https://REF.supabase.co \
///     --dart-define=SUPABASE_PUBLISHABLE_KEY=PUBLISHABLE_KEY
///
/// The service-role key must never enter the app. Without the defines
/// the account page honestly reports that sync is not configured in
/// this build, and the app keeps working fully offline (R-006).
///
/// The session (access + refresh token) lives only in platform secure
/// storage. The account password is never stored; it is sent once over
/// HTTPS to sign in / register and then dropped. Step 8.3 derives the
/// data-encryption key from it at that moment.
class AuthConfig {
  const AuthConfig({required this.url, required this.publishableKey});

  static const fromEnvironment = AuthConfig(
    url: String.fromEnvironment('SUPABASE_URL'),
    publishableKey: String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
  );

  final String url;
  final String publishableKey;

  /// Step 8.6: only an HTTPS endpoint counts as configured (an
  /// http:// URL would send the account password and session in
  /// clear), and a secret/service-role key is refused outright --
  /// the app must only ever carry the publishable key.
  bool get isConfigured =>
      url.startsWith('https://') &&
      publishableKey.isNotEmpty &&
      !publishableKey.startsWith('sb_secret_') &&
      _jwtRole(publishableKey) != 'service_role';

  static String? _jwtRole(String key) {
    final parts = key.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is Map && payload['role'] is String) {
        return payload['role'] as String;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

class AuthSession {
  const AuthSession({
    required this.userId,
    required this.email,
    required this.accessToken,
    required this.refreshToken,
    required this.expiresAt,
    this.sessionId,
  });

  final String userId;
  final String email;
  final String accessToken;
  final String refreshToken;

  /// Unix seconds when the access token expires.
  final int expiresAt;

  /// GoTrue session id (the access token's session_id claim).
  /// Step 8.5 binds the registered device row to it, so revoking
  /// the device blocks exactly this session server-side. Null for
  /// tokens without the claim.
  final String? sessionId;

  bool isExpiredAt(DateTime now) =>
      now.millisecondsSinceEpoch ~/ 1000 >= expiresAt - 30;

  Map<String, Object?> toJson() => {
    'userId': userId,
    'email': email,
    'accessToken': accessToken,
    'refreshToken': refreshToken,
    'expiresAt': expiresAt,
    'sessionId': sessionId,
  };

  static AuthSession? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final userId = raw['userId'];
    final email = raw['email'];
    final access = raw['accessToken'];
    final refresh = raw['refreshToken'];
    final expires = raw['expiresAt'];
    final sessionId = raw['sessionId'];
    if (userId is! String ||
        email is! String ||
        access is! String ||
        refresh is! String ||
        expires is! int) {
      return null;
    }
    return AuthSession(
      userId: userId,
      email: email,
      accessToken: access,
      refreshToken: refresh,
      expiresAt: expires,
      sessionId: sessionId is String ? sessionId : sessionIdFromToken(access),
    );
  }
}

/// Failure kinds the UI maps to Persian messages. Server messages are
/// never shown raw (they can echo the email) and never logged.
enum AuthFailure {
  notConfigured,
  inviteRequired,
  emailNotConfirmed,
  invalidCredentials,
  weakPassword,
  emailTaken,
  rateLimited,
  deviceRevoked,
  offline,
  server,
  unknown,
}

class AuthException implements Exception {
  const AuthException(this.failure);
  final AuthFailure failure;
  @override
  String toString() => 'AuthException($failure)';
}

class AuthHttpResponse {
  const AuthHttpResponse(this.statusCode, this.body);
  final int statusCode;
  final String body;
}

/// Injectable transport so tests never touch the network.
typedef AuthTransport = Future<AuthHttpResponse> Function(
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body,
);

Future<AuthHttpResponse> _ioTransport(
  String method,
  Uri uri,
  Map<String, String> headers,
  String? body,
) async {
  // Step 10.2: one shared client so per-minute sync requests
  // reuse the TLS connection instead of handshaking each time.
  final client = _sharedClient;
  try {
    final request = await client.openUrl(method, uri);
    headers.forEach(request.headers.set);
    if (body != null) request.write(body);
    final response = await request.close().timeout(const Duration(seconds: 30));
    // Step 8.6: cap the response body so a hostile/broken server
    // cannot OOM the app with an unbounded payload. The largest
    // legitimate body is a 500-record pull page of ciphertext.
    const maxBodyBytes = 64 * 1024 * 1024;
    final chunks = <int>[];
    await for (final chunk in response) {
      chunks.addAll(chunk);
      if (chunks.length > maxBodyBytes) {
        throw const HttpException('response too large');
      }
    }
    return AuthHttpResponse(response.statusCode, utf8.decode(chunks));
  } catch (_) {
    // A poisoned pooled connection must not fail every later
    // request: drop the client so the next call reconnects.
    _sharedClient.close(force: true);
    _sharedClient = _newClient();
    rethrow;
  }
}

HttpClient _newClient() => HttpClient()
  ..connectionTimeout = const Duration(seconds: 15)
  ..idleTimeout = const Duration(minutes: 2);

HttpClient _sharedClient = _newClient();

class AuthService {
  AuthService({
    this._config = AuthConfig.fromEnvironment,
    SecureKeyValueStore? store,
    AuthTransport? transport,
    DateTime Function()? clock,
  }) : _store = store ?? PlatformSecureStore(),
       _transport = transport ?? _ioTransport,
       _clock = clock ?? DateTime.now;

  static const _sessionKey = 'locket.auth.session.v1';

  /// Step 8.6: refresh is single-flight across every AuthService
  /// instance (shell, account page, devices page each build their
  /// own over one secure store). Parallel refreshes would present
  /// the same rotating refresh token twice, which GoTrue reuse
  /// detection can treat as theft and revoke the session family.
  /// The generation counter stops a refresh that was in flight
  /// during sign-out from resurrecting the deleted session.
  static Future<AuthSession?>? _refreshInFlight;
  static String? _refreshTokenInFlight;
  static int _generation = 0;

  final AuthConfig _config;
  final SecureKeyValueStore _store;
  final AuthTransport _transport;
  final DateTime Function() _clock;

  bool get isConfigured => _config.isConfigured;

  /// Register an account (R-073). The very first account ever
  /// becomes the main admin and needs no invite (server-enforced
  /// bootstrap, atomic); everyone after needs an invited email +
  /// invite code, so [inviteToken] is optional here and the
  /// server decides. When email confirmation is off server-side
  /// the sign-up response already carries a session, which is
  /// saved and returned so onboarding continues without a second
  /// sign-in; otherwise null means "confirm, then sign in".
  Future<AuthSession?> register(
    String email,
    String password, {
    String inviteToken = '',
  }) async {
    final response = await _call('POST', '/auth/v1/signup', {
      'email': email.trim().toLowerCase(),
      'password': password,
      if (inviteToken.trim().isNotEmpty)
        'data': {'invite_token': inviteToken.trim()},
    });
    if (response.statusCode != 200) {
      throw AuthException(_mapFailure(response));
    }
    try {
      final session = _sessionFrom(response, fallbackEmail: email.trim());
      _generation++;
      await _save(session);
      await _ensureProfile(session);
      return session;
    } on AuthException {
      // No session in the response: email confirmation pending.
      return null;
    }
  }

  /// Account role from the profile row ('admin' for the first
  /// account, R-073; 'member' otherwise). Null when it cannot be
  /// read (offline / older server): the UI then hides admin
  /// tools instead of guessing.
  Future<String?> fetchRole(AuthSession session) async {
    try {
      final response = await rest(
        'GET',
        '/rest/v1/profiles?select=role&id=eq.${session.userId}',
        session,
      );
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(response.body);
      if (decoded is List && decoded.isNotEmpty) {
        final role = (decoded.first as Map?)?['role'];
        if (role is String && role.isNotEmpty) return role;
      }
    } catch (_) {
      // Role is a UI hint; the server enforces admin actions.
    }
    return null;
  }

  /// Admin only (R-073): create a single-use invite for [email]
  /// and return the code to hand over. The server stores only
  /// the code hash, expires it in 30 days, and rejects calls
  /// from non-admins; the code is shown once in the UI.
  Future<String> createInvite(AuthSession session, String email) async {
    final response = await rest(
      'POST',
      '/rest/v1/rpc/create_invite',
      session,
      body: {'email': email.trim().toLowerCase()},
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(_mapFailure(response));
    }
    final decoded = jsonDecode(response.body);
    if (decoded is String && decoded.isNotEmpty) return decoded;
    if (decoded is Map) {
      for (final key in ['code', 'invite_code', 'create_invite']) {
        final value = decoded[key];
        if (value is String && value.isNotEmpty) return value;
      }
    }
    if (decoded is List && decoded.isNotEmpty) {
      final first = decoded.first;
      if (first is String && first.isNotEmpty) return first;
      if (first is Map) {
        for (final key in ['code', 'invite_code', 'create_invite']) {
          final value = first[key];
          if (value is String && value.isNotEmpty) return value;
        }
      }
    }
    throw const AuthException(AuthFailure.unknown);
  }

  Future<AuthSession> signIn(String email, String password) async {
    final response = await _call('POST', '/auth/v1/token?grant_type=password', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    final session = _sessionFrom(response);
    _generation++;
    await _save(session);
    await _ensureProfile(session);
    return session;
  }

  /// Check an email/password pair against the server without
  /// disturbing the stored session (step 8.6: the password used
  /// to wrap the sync data key must be the real account password,
  /// or a typo silently makes the wrap unopenable on a new
  /// device). The throwaway session is logged out immediately.
  Future<bool> verifyPassword(String email, String password) async {
    final response = await _call('POST', '/auth/v1/token?grant_type=password', {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    if (response.statusCode != 200) return false;
    try {
      final session = _sessionFrom(response);
      await _call(
        'POST',
        '/auth/v1/logout?scope=local',
        null,
        bearer: session.accessToken,
      );
    } catch (_) {
      // The password proved itself; the throwaway session expires
      // on its own if the logout call could not land.
    }
    return true;
  }

  /// Send the password-reset email. The server answers the same way
  /// whether or not the account exists, and so does this client.
  Future<void> requestPasswordReset(String email) async {
    final response = await _call('POST', '/auth/v1/recover', {
      'email': email.trim().toLowerCase(),
    });
    if (response.statusCode == 200) return;
    throw AuthException(_mapFailure(response));
  }

  /// Resend the sign-up confirmation email (phase-8 audit: the
  /// first email can be lost or expire; without this the invited
  /// account is stuck). Same anti-enumeration answer as reset.
  Future<void> resendConfirmation(String email) async {
    final response = await _call('POST', '/auth/v1/resend', {
      'type': 'signup',
      'email': email.trim().toLowerCase(),
    });
    if (response.statusCode == 200) return;
    throw AuthException(_mapFailure(response));
  }

  /// Restore the stored session at app start. An expired access token
  /// is refreshed when online; offline the stored session is kept so
  /// the app stays usable and sync can retry later (R-006). A refresh
  /// the server rejects (revoked/rotated) clears the session.
  Future<AuthSession?> restoreSession({bool forceRefresh = false}) async {
    final raw = await _store.read(_sessionKey);
    if (raw == null) return null;
    AuthSession? session;
    try {
      session = AuthSession.fromJson(jsonDecode(raw));
    } on FormatException {
      session = null;
    }
    if (session == null) {
      await _store.delete(_sessionKey);
      return null;
    }
    if ((!session.isExpiredAt(_clock()) && !forceRefresh) ||
        !_config.isConfigured) {
      return session;
    }
    final inFlight = _refreshInFlight;
    if (inFlight != null && _refreshTokenInFlight == session.refreshToken) {
      return inFlight;
    }
    final generation = _generation;
    final current = session;
    late final Future<AuthSession?> future;
    future = () async {
      try {
        final response = await _call(
          'POST',
          '/auth/v1/token?grant_type=refresh_token',
          {'refresh_token': current.refreshToken},
        );
        final refreshed = _sessionFrom(response, fallbackEmail: current.email);
        if (generation != _generation) {
          // Signed out (or into another account) mid-refresh: do
          // not resurrect the old session.
          return null;
        }
        await _save(refreshed);
        return refreshed;
      } on AuthException catch (e) {
        if (e.failure == AuthFailure.offline ||
            e.failure == AuthFailure.rateLimited ||
            e.failure == AuthFailure.server) {
          // Transient: keep the stored session for a later retry
          // instead of signing the owner out (phase-8 audit).
          return current;
        }
        if (generation == _generation) {
          await _store.delete(_sessionKey);
        }
        return null;
      } finally {
        if (identical(_refreshInFlight, future)) {
          _refreshInFlight = null;
          _refreshTokenInFlight = null;
        }
      }
    }();
    _refreshInFlight = future;
    _refreshTokenInFlight = session.refreshToken;
    return future;
  }

  /// Sign out on this device only (scope=local; GoTrue's default
  /// scope is global, which would sign out every device). The
  /// local session is always cleared, even offline; the server
  /// call is best-effort revocation of this session's refresh
  /// token.
  Future<void> signOut() async {
    _generation++;
    // Refresh first when the access token already expired, so the
    // server logout can actually revoke the refresh token instead
    // of 401ing and leaving it valid (step 8.6).
    await restoreSession();
    _generation++;
    final raw = await _store.read(_sessionKey);
    await _store.delete(_sessionKey);
    if (raw == null || !_config.isConfigured) return;
    try {
      final session = AuthSession.fromJson(jsonDecode(raw));
      if (session == null) return;
      await _call(
        'POST',
        '/auth/v1/logout?scope=local',
        null,
        bearer: session.accessToken,
      );
    } catch (_) {
      // Offline or already revoked: local sign-out already happened.
    }
  }

  /// Sign out everywhere (step 8.5): revoke every session's
  /// refresh token server-side (scope=global), then clear the
  /// local session. Unlike [signOut] this must reach the server,
  /// so failures throw and the local session is kept for retry.
  /// Already-issued access tokens stay valid until they expire,
  /// which is why the device service also revokes every device
  /// row first: RLS then blocks sync immediately (D-022).
  Future<void> signOutEverywhere(AuthSession session) async {
    // A stale (expired) access token must not strand the retry
    // after devices were already revoked (phase-8 audit).
    final fresh = await restoreSession();
    final token = fresh?.userId == session.userId
        ? fresh!.accessToken
        : session.accessToken;
    final response = await _call(
      'POST',
      '/auth/v1/logout?scope=global',
      null,
      bearer: token,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw AuthException(_mapFailure(response));
    }
    _generation++;
    await _store.delete(_sessionKey);
  }

  /// Change the account password (step 8.3 re-wraps the sync data
  /// key under the new password right after this succeeds).
  Future<void> updatePassword(AuthSession session, String newPassword) async {
    final fresh = await restoreSession();
    final token = fresh?.userId == session.userId
        ? fresh!.accessToken
        : session.accessToken;
    final response = await _call('PUT', '/auth/v1/user', {
      'password': newPassword,
    }, bearer: token);
    if (response.statusCode != 200) {
      throw AuthException(_mapFailure(response));
    }
  }

  /// Authenticated PostgREST call for the sync key service
  /// (step 8.3 key_wraps; step 8.4 sync records). Same transport
  /// and error mapping as the auth calls; the caller interprets
  /// non-2xx statuses for REST semantics.
  Future<AuthHttpResponse> rest(
    String method,
    String path,
    AuthSession session, {
    Object? body,
    Map<String, String> extraHeaders = const {},
  }) async {
    final response = await _call(
      method,
      path,
      body,
      bearer: session.accessToken,
      extraHeaders: extraHeaders,
    );
    if (response.statusCode != 401) return response;
    // Step 8.6: a mid-run token expiry is not a device revocation.
    // Refresh once and retry before the caller concludes anything.
    final refreshed = await restoreSession(forceRefresh: true);
    if (refreshed == null || refreshed.userId != session.userId) {
      return response;
    }
    return _call(
      method,
      path,
      body,
      bearer: refreshed.accessToken,
      extraHeaders: extraHeaders,
    );
  }

  /// Project URL + publishable key for the realtime socket
  /// (step 8.4). The publishable key is safe to ship with RLS;
  /// the session access token still gates every row.
  String get projectUrl => _config.url;
  String get publishableKey => _config.publishableKey;

  Future<void> _save(AuthSession session) =>
      _store.write(_sessionKey, jsonEncode(session.toJson()));

  /// Profile row is created by a server trigger at sign-up; this
  /// upsert is a belt-and-braces no-op for accounts created before it.
  Future<void> _ensureProfile(AuthSession session) async {
    try {
      await _call(
        'POST',
        '/rest/v1/profiles',
        {'id': session.userId},
        bearer: session.accessToken,
        extraHeaders: const {'Prefer': 'resolution=ignore-duplicates'},
      );
    } catch (_) {
      // Sign-in must not fail because the profile upsert did.
    }
  }

  AuthSession _sessionFrom(
    AuthHttpResponse response, {
    String fallbackEmail = '',
  }) {
    if (response.statusCode != 200) {
      throw AuthException(_mapFailure(response));
    }
    Object? decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      decoded = null;
    }
    if (decoded is Map) {
      final access = decoded['access_token'];
      final refresh = decoded['refresh_token'];
      final expiresAt = decoded['expires_at'];
      final user = decoded['user'];
      if (access is String && refresh is String && user is Map) {
        final id = user['id'];
        final email = user['email'];
        if (id is String) {
          return AuthSession(
            userId: id,
            email: email is String ? email : fallbackEmail,
            accessToken: access,
            refreshToken: refresh,
            expiresAt: expiresAt is int
                ? expiresAt
                : _clock().millisecondsSinceEpoch ~/ 1000 + 3600,
            sessionId: sessionIdFromToken(access),
          );
        }
      }
    }
    throw const AuthException(AuthFailure.unknown);
  }

  AuthFailure _mapFailure(AuthHttpResponse response) {
    var message = '';
    var code = '';
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map) {
        message =
            '${decoded['msg'] ?? decoded['message'] ?? decoded['error_description'] ?? ''}';
        code = '${decoded['error_code'] ?? decoded['code'] ?? ''}';
      }
    } on FormatException {
      // Non-JSON error body: fall through to status mapping.
    }
    final text = '$code $message'.toLowerCase();
    if (text.contains('invite_required')) return AuthFailure.inviteRequired;
    if (text.contains('email_not_confirmed') ||
        text.contains('email not confirmed')) {
      return AuthFailure.emailNotConfirmed;
    }
    if (text.contains('invalid_credentials') ||
        text.contains('invalid login credentials')) {
      return AuthFailure.invalidCredentials;
    }
    if (text.contains('weak_password') || text.contains('password')) {
      return AuthFailure.weakPassword;
    }
    if (text.contains('user_already_exists') ||
        text.contains('already registered')) {
      return AuthFailure.emailTaken;
    }
    if (response.statusCode == 429 || text.contains('rate limit')) {
      return AuthFailure.rateLimited;
    }
    if (response.statusCode >= 500) return AuthFailure.server;
    return AuthFailure.unknown;
  }

  Future<AuthHttpResponse> _call(
    String method,
    String path,
    Object? body, {
    String? bearer,
    Map<String, String> extraHeaders = const {},
  }) async {
    if (!_config.isConfigured) {
      throw const AuthException(AuthFailure.notConfigured);
    }
    try {
      return await _transport(method, Uri.parse('${_config.url}$path'), {
        'apikey': _config.publishableKey,
        'Authorization': 'Bearer ${bearer ?? _config.publishableKey}',
        'Content-Type': 'application/json',
        ...extraHeaders,
      }, body == null ? null : jsonEncode(body));
    } on SocketException {
      throw const AuthException(AuthFailure.offline);
    } on TimeoutException {
      throw const AuthException(AuthFailure.offline);
    } on HttpException {
      throw const AuthException(AuthFailure.offline);
    }
  }
}

/// Read the session_id claim from a JWT access token without
/// verifying it (the server verifies; the client only needs the
/// value to register its device row, step 8.5). Returns null for
/// non-JWT tokens.
String? sessionIdFromToken(String accessToken) {
  final parts = accessToken.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final decoded = jsonDecode(payload);
    if (decoded is Map) {
      final sessionId = decoded['session_id'];
      if (sessionId is String && sessionId.isNotEmpty) return sessionId;
    }
  } on FormatException {
    // Not a JWT payload: no session binding.
  }
  return null;
}
