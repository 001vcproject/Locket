import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:locket/core/sync/supabase_transport.dart';

/// Regression test for R-099: sign-up failed instantly in v0.10.1 because
/// the app built its Supabase client with the default PKCE flow and no
/// PKCE async storage, so gotrue's signUp threw a null-check error before
/// any network request was made. The transport then mapped it to the
/// generic "Could not create the account" message, and the sync page
/// showed only "Sign-up failed".
///
/// The test builds the transport exactly the way the app does — through
/// its real constructor, with a fake HTTP client standing in for the
/// network — and asserts that sign-up completes, signs the user in, and
/// sends a request with a null PKCE code_challenge (implicit flow: no
/// challenge is actually sent). With the pre-fix client (PKCE + null
/// storage) this test fails: signUp throws before the fake sees any
/// request.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const storageChannel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storageChannel, (MethodCall call) async {
      return null;
    });
  });

  test('signUp through the app-built transport succeeds without PKCE',
      () async {
    final requests = <http.Request>[];
    final fake = MockClient((http.BaseRequest request) async {
      requests.add(request as http.Request);
      if (request.url.path.endsWith('/auth/v1/signup')) {
        return http.Response(
          jsonEncode({
            'access_token': 'test-access-token',
            'token_type': 'bearer',
            'expires_in': 3600,
            'refresh_token': 'test-refresh-token',
            'user': {
              'id': 'test-user-id',
              'email': 'owner@example.com',
              'aud': 'authenticated',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('not found', 404);
    });

    final transport = SupabaseSyncTransport(
      config: const SyncConfig(
        url: 'https://example.supabase.co',
        anonKey: 'test-anon-key',
      ),
      httpClient: fake,
    );
    await transport.ready;

    await transport.signUp('owner@example.com', 'secret123');

    expect(await transport.isSignedIn(), isTrue);
    expect(await transport.currentUserEmail(), 'owner@example.com');
    expect(requests.length, 1);
    final signup = requests.single;
    expect(signup.url.path, endsWith('/auth/v1/signup'));
    final body = jsonDecode(signup.body) as Map<String, dynamic>;
    // Implicit flow: gotrue still writes the keys, but with null
    // values — no challenge is actually sent, so the server returns
    // the session directly instead of withholding it for a PKCE
    // code exchange.
    expect(body['code_challenge'], isNull);
    expect(body['code_challenge_method'], isNull);
    expect(body['email'], 'owner@example.com');
  });
}
