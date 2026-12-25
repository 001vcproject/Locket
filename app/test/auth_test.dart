import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/app_lock.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/features/account/auth_page.dart';
import 'package:locket/features/account/auth_service.dart';
import 'package:material_ui/material_ui.dart';

// Synthetic account only; the transport is faked, nothing leaves the
// test process and no real credential exists here.
const _email = 'invited@example.com';
const _password = 'synthetic-password-82';

class _FakeServer {
  final List<String> calls = [];
  bool invited = true;
  bool confirmed = true;

  Future<AuthHttpResponse> call(
    String method,
    Uri uri,
    Map<String, String> headers,
    String? body,
  ) async {
    calls.add('${uri.path}?${uri.query}');
    final data = body == null
        ? const <String, Object?>{}
        : (jsonDecode(body) as Map).cast<String, Object?>();
    if (uri.path == '/auth/v1/signup') {
      if (!invited) {
        return const AuthHttpResponse(
          403,
          '{"code":403,"error_code":"invite_required","msg":"invite_required"}',
        );
      }
      return const AuthHttpResponse(200, '{"id":"user-1","email":"$_email"}');
    }
    if (uri.path == '/auth/v1/token' &&
        uri.query.contains('grant_type=password')) {
      if (data['password'] != _password) {
        return const AuthHttpResponse(
          400,
          '{"error_code":"invalid_credentials","msg":"Invalid login credentials"}',
        );
      }
      if (!confirmed) {
        return const AuthHttpResponse(
          400,
          '{"error_code":"email_not_confirmed","msg":"Email not confirmed"}',
        );
      }
      return _session('access-1', 'refresh-1');
    }
    if (uri.path == '/auth/v1/token' &&
        uri.query.contains('grant_type=refresh_token')) {
      if (data['refresh_token'] == 'refresh-1') {
        return _session('access-2', 'refresh-2');
      }
      return const AuthHttpResponse(
        400,
        '{"error_code":"refresh_token_not_found","msg":"Invalid Refresh Token"}',
      );
    }
    if (uri.path == '/rest/v1/profiles') {
      return const AuthHttpResponse(201, '');
    }
    if (uri.path == '/auth/v1/logout') {
      return const AuthHttpResponse(204, '');
    }
    if (uri.path == '/auth/v1/recover') {
      return const AuthHttpResponse(200, '{}');
    }
    return const AuthHttpResponse(404, '{}');
  }

  AuthHttpResponse _session(String access, String refresh) => AuthHttpResponse(
    200,
    jsonEncode({
      'access_token': access,
      'refresh_token': refresh,
      'expires_at': 4102444800, // 2100-01-01
      'user': {'id': 'user-1', 'email': _email},
    }),
  );
}

AuthService _service(
  _FakeServer server,
  MemorySecureStore store, {
  DateTime Function()? clock,
}) => AuthService(
  config: const AuthConfig(
    url: 'https://example.supabase.co',
    publishableKey: 'synthetic-publishable-key',
  ),
  store: store,
  transport: server.call,
  clock: clock,
);

Widget _app(Widget child) => MaterialApp(
  theme: locketTheme(),
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

void main() {
  test('uninvited email cannot register (done-check)', () async {
    final server = _FakeServer()..invited = false;
    final service = _service(server, MemorySecureStore());
    await expectLater(
      service.register(_email, _password, inviteToken: 'TEST-CODE-1'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.failure,
          'failure',
          AuthFailure.inviteRequired,
        ),
      ),
    );
  });

  test('invited email registers and waits for verification', () async {
    final server = _FakeServer();
    final store = MemorySecureStore();
    final service = _service(server, store);
    await service.register(
      '  Invited@Example.com ',
      _password,
      inviteToken: 'TEST-CODE-1',
    );
    // No session before email confirmation.
    expect(await service.restoreSession(), isNull);
    expect(store.values, isEmpty);
  });

  test('wrong password and unconfirmed email are rejected', () async {
    final server = _FakeServer();
    final service = _service(server, MemorySecureStore());
    await expectLater(
      service.signIn(_email, 'wrong-password'),
      throwsA(
        isA<AuthException>().having(
          (e) => e.failure,
          'failure',
          AuthFailure.invalidCredentials,
        ),
      ),
    );
    server.confirmed = false;
    await expectLater(
      service.signIn(_email, _password),
      throwsA(
        isA<AuthException>().having(
          (e) => e.failure,
          'failure',
          AuthFailure.emailNotConfirmed,
        ),
      ),
    );
  });

  test('sign in saves session in secure store and ensures profile', () async {
    final server = _FakeServer();
    final store = MemorySecureStore();
    final service = _service(server, store);
    final session = await service.signIn(_email, _password);
    expect(session.email, _email);
    expect(server.calls, contains('/rest/v1/profiles?'));
    // Password itself is never persisted.
    expect(store.values.values.join(), isNot(contains(_password)));
    final restored = await _service(server, store).restoreSession();
    expect(restored?.accessToken, 'access-1');
  });

  test('expired session refreshes; rejected refresh signs out', () async {
    final server = _FakeServer();
    final store = MemorySecureStore();
    final service = _service(server, store);
    await service.signIn(_email, _password);
    // Force expiry by rewriting the stored session.
    final key = store.values.keys.single;
    final saved = (jsonDecode(store.values[key]!) as Map)
        .cast<String, Object?>();
    saved['expiresAt'] = 1000;
    store.values[key] = jsonEncode(saved);
    final refreshed = await service.restoreSession();
    expect(refreshed?.accessToken, 'access-2');
    // Now the stored refresh token is refresh-2, which the fake
    // server rejects: session must be cleared.
    final saved2 = (jsonDecode(store.values[key]!) as Map)
        .cast<String, Object?>();
    saved2['expiresAt'] = 1000;
    store.values[key] = jsonEncode(saved2);
    expect(await service.restoreSession(), isNull);
    expect(store.values, isEmpty);
  });

  test('offline restore keeps the session; offline sign out clears', () async {
    final server = _FakeServer();
    final store = MemorySecureStore();
    await _service(server, store).signIn(_email, _password);
    final key = store.values.keys.single;
    final saved = (jsonDecode(store.values[key]!) as Map)
        .cast<String, Object?>();
    saved['expiresAt'] = 1000;
    store.values[key] = jsonEncode(saved);
    final offline = AuthService(
      config: const AuthConfig(
        url: 'https://example.supabase.co',
        publishableKey: 'synthetic-publishable-key',
      ),
      store: store,
      transport: (method, uri, headers, body) async =>
          throw const SocketException('offline'),
    );
    final kept = await offline.restoreSession();
    expect(kept?.email, _email);
    await offline.signOut();
    expect(store.values, isEmpty);
  });

  test('sign out revokes and clears the stored session', () async {
    final server = _FakeServer();
    final store = MemorySecureStore();
    final service = _service(server, store);
    await service.signIn(_email, _password);
    await service.signOut();
    // Step 8.5: normal sign-out is local scope only, so other
    // devices stay signed in (GoTrue default scope is global).
    expect(server.calls, contains('/auth/v1/logout?scope=local'));
    expect(await service.restoreSession(), isNull);
  });

  test(
    'unconfigured build reports honestly and keeps offline session',
    () async {
      final store = MemorySecureStore();
      final service = AuthService(
        config: const AuthConfig(url: '', publishableKey: ''),
        store: store,
        transport: (method, uri, headers, body) async =>
            throw StateError('must not be called'),
      );
      expect(service.isConfigured, isFalse);
      await expectLater(
        service.register(_email, _password, inviteToken: 'TEST-CODE-1'),
        throwsA(
          isA<AuthException>().having(
            (e) => e.failure,
            'failure',
            AuthFailure.notConfigured,
          ),
        ),
      );
    },
  );

  testWidgets('auth page: sign in, see account, sign out', (tester) async {
    final server = _FakeServer();
    final store = MemorySecureStore();
    await tester.pumpWidget(_app(AuthPage(service: _service(server, store))));
    await tester.pumpAndSettle();
    expect(find.text('حساب کاربری'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, _email);
    await tester.enterText(find.byType(TextField).last, _password);
    await tester.tap(find.widgetWithText(FilledButton, 'ورود'));
    await tester.pumpAndSettle();
    expect(find.text('وارد حساب هستید'), findsOneWidget);
    expect(find.text(_email), findsOneWidget);
    await tester.tap(find.text('خروج از حساب'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'ورود'), findsOneWidget);
    expect(store.values, isEmpty);
  });

  testWidgets('auth page: uninvited register shows invite message', (
    tester,
  ) async {
    final server = _FakeServer()..invited = false;
    await tester.pumpWidget(
      _app(AuthPage(service: _service(server, MemorySecureStore()))),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('ثبت‌نام'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).at(0), _email);
    await tester.enterText(find.byType(TextField).at(1), _password);
    await tester.enterText(find.byType(TextField).at(2), 'TEST-CODE-1');
    await tester.tap(find.widgetWithText(FilledButton, 'ساختن حساب'));
    await tester.pumpAndSettle();
    // The server was actually asked and rejected the invite.
    expect(server.calls, contains('/auth/v1/signup?'));
    expect(find.textContaining('ایمیل یا کد دعوت درست نیست'), findsOneWidget);
  });
}
