import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/sync/supabase_transport.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:supabase/supabase.dart';

/// Direct tests for the real Supabase transport (C-S08). No network is
/// touched: the client points at a closed local port, so any request
/// fails immediately with a refused connection, and the tests only
/// assert the local, non-network behaviour — config parsing, the
/// initial signed-out state, a sign-out that never throws, and the
/// ready future completing. Error mapping for live calls is exercised
/// only against a real project, never in this suite.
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
}
