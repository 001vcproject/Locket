import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:locket/core/sync/supabase_transport.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:supabase/supabase.dart';

/// Direct tests for the real Supabase transport (C-S08). No network is
/// touched: the client points at a closed local port, so any request
/// fails immediately with a refused connection, and the tests only
/// assert the local, non-network behaviour — config parsing, the
/// initial signed-out state, a sign-out that never throws, and the
/// ready future completing. Error mapping for live calls is exercised
/// with a fake HTTP client standing in for the network (same approach
/// as the R-099 sign-up test), never against a real project.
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

  SupabaseSyncTransport makeTransport() {
    final client = SupabaseClient(
      'http://127.0.0.1:1',
      'test-anon-key',
    );
    return SupabaseSyncTransport(
      config: const SyncConfig(
        url: 'http://127.0.0.1:1',
        anonKey: 'test-anon-key',
      ),
      client: client,
    );
  }

  test('SyncConfig reports configured only with both values', () {
    expect(
      const SyncConfig(url: 'http://127.0.0.1:1', anonKey: 'k').isConfigured,
      isTrue,
    );
    expect(const SyncConfig(url: '', anonKey: 'k').isConfigured, isFalse);
    expect(
      const SyncConfig(url: 'http://127.0.0.1:1', anonKey: '').isConfigured,
      isFalse,
    );
    expect(
      SyncConfig.fromEnvironment().isConfigured,
      isFalse,
    );
  });

  test('transport starts signed out with no session to restore', () async {
    final transport = makeTransport();
    await transport.ready;
    expect(await transport.isSignedIn(), isFalse);
    expect(await transport.currentUserEmail(), isNull);
  });

  test('signOut clears the session without throwing', () async {
    final transport = makeTransport();
    await transport.ready;
    await transport.signOut();
    expect(await transport.isSignedIn(), isFalse);
  });

  test('signIn against an unreachable project maps to SyncAuthException',
      () async {
    final transport = makeTransport();
    await transport.ready;
    await expectLater(
      transport.signIn('owner@example.com', 'secret123'),
      throwsA(isA<SyncAuthException>()),
    );
  });

  test('fetchAll keeps the PostgREST rejection code in the error (R-100)',
      () async {
    final fake = MockClient((http.BaseRequest request) async {
      if (request.url.path.contains('rest/v1/locket_sync_items')) {
        // postgrest-dart reads response.request, so the fake must
        // attach the request — otherwise the client throws a
        // null-check error before it ever sees the 401.
        return http.Response(
          jsonEncode({'code': 'PGRST301', 'message': 'JWT expired'}),
          401,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }
      return http.Response('not found', 404, request: request);
    });
    final transport = SupabaseSyncTransport(
      config: const SyncConfig(
        url: 'https://example.supabase.co',
        anonKey: 'test-anon-key',
      ),
      httpClient: fake,
    );
    await transport.ready;
    await expectLater(
      transport.fetchAll(),
      throwsA(
        isA<SyncTransportException>().having(
          (error) => error.message,
          'message',
          allOf(contains('PGRST301'), contains('JWT expired')),
        ),
      ),
    );
  });
}
