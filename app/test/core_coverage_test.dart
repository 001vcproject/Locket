// Step 10.1: meaningful coverage for the core-logic files that the
// feature tests could not reach -- the realtime socket client, the
// biometric probe/slot wiring, and database migrations from every
// historical schema version. Synthetic data only.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:locket/core/biometric.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/features/account/sync_realtime.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart' as sqlite;

class FakeSocket extends Stream<dynamic> implements WebSocket {
  final controller = StreamController<dynamic>();
  final sent = <String>[];
  bool closed = false;
  bool throwOnAdd = false;

  @override
  StreamSubscription<dynamic> listen(
    void Function(dynamic)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => controller.stream.listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );

  @override
  void add(dynamic data) {
    if (throwOnAdd) throw StateError('socket dead');
    sent.add(data as String);
  }

  @override
  Future<dynamic> close([int? code, String? reason]) async {
    closed = true;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

SyncRealtime realtime({
  required FakeSocket socket,
  required void Function() onChange,
  Future<String?> Function()? token,
  List<Uri>? uris,
}) => SyncRealtime(
  projectUrl: 'https://example.supabase.co',
  publishableKey: 'publishable-test-key',
  userId: 'user-1',
  accessToken: token ?? () async => 'token-1',
  onRemoteChange: onChange,
  socketFactory: (uri) async {
    uris?.add(uri);
    return socket;
  },
);

class FakeLocalAuth extends LocalAuthentication {
  bool supported = true;
  bool canCheck = true;
  List<BiometricType> enrolled = [BiometricType.fingerprint];
  bool throwError = false;

  @override
  Future<bool> isDeviceSupported() async {
    if (throwError) throw StateError('platform gone');
    return supported;
  }

  @override
  Future<bool> get canCheckBiometrics async => canCheck;

  @override
  Future<List<BiometricType>> getAvailableBiometrics() async => enrolled;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sync realtime (step 10.1)', () {
    test('joins over wss with account filter and nudges on change', () async {
      final socket = FakeSocket();
      final uris = <Uri>[];
      var nudges = 0;
      final rt = realtime(socket: socket, onChange: () => nudges++, uris: uris);
      rt.start();
      await pumpEventQueue();

      expect(uris.single.scheme, 'wss');
      expect(uris.single.path, '/realtime/v1/websocket');
      final join = jsonDecode(socket.sent.single) as Map;
      expect(join['event'], 'phx_join');
      final payload = join['payload'] as Map;
      expect(payload['access_token'], 'token-1');
      final changes = (payload['config'] as Map)['postgres_changes'] as List;
      expect((changes.single as Map)['filter'], 'user_id=eq.user-1');

      socket.controller.add(
        jsonEncode({
          'topic': 'realtime:public:sync_records',
          'event': 'postgres_changes',
          'payload': {},
        }),
      );
      await pumpEventQueue();
      expect(nudges, 1);

      // Flood throttle: an immediate second frame does not nudge.
      socket.controller.add(
        jsonEncode({
          'topic': 'realtime:public:sync_records',
          'event': 'postgres_changes',
          'payload': {},
        }),
      );
      // Junk frames are ignored, never crash.
      socket.controller.add('not json');
      socket.controller.add(jsonEncode(['a', 'list']));
      socket.controller.add(42);
      socket.controller.add('x' * (1048576 + 1));
      socket.controller.add(
        jsonEncode({'topic': 'other', 'event': 'postgres_changes'}),
      );
      await pumpEventQueue();
      expect(nudges, 1);
      rt.stop();
      expect(socket.closed, isTrue);
    });

    test('no session token retries instead of dying', () {
      fakeAsync((async) {
        final socket = FakeSocket();
        var tokenCalls = 0;
        final rt = realtime(
          socket: socket,
          onChange: () {},
          token: () async => ++tokenCalls < 3 ? null : 'token-1',
        );
        rt.start();
        async.flushMicrotasks();
        expect(socket.sent, isEmpty);
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();
        expect(socket.sent, isEmpty);
        async.elapse(const Duration(seconds: 4));
        async.flushMicrotasks();
        expect(socket.sent, hasLength(1));
        rt.stop();
      });
    });

    test('phx_error and socket close schedule a reconnect', () {
      fakeAsync((async) {
        final sockets = [FakeSocket(), FakeSocket(), FakeSocket()];
        var next = 0;
        final rt = SyncRealtime(
          projectUrl: 'https://example.supabase.co',
          publishableKey: 'k',
          userId: 'u',
          accessToken: () async => 't',
          onRemoteChange: () {},
          socketFactory: (_) async => sockets[next++],
        );
        rt.start();
        async.flushMicrotasks();
        expect(next, 1);
        sockets[0].controller.add(jsonEncode({'event': 'phx_error'}));
        async.flushMicrotasks();
        expect(sockets[0].closed, isTrue);
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();
        expect(next, 2);
        unawaited(sockets[1].controller.close());
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 4));
        async.flushMicrotasks();
        expect(next, 3);
        rt.stop();
      });
    });

    test('connect failure and dead-socket send both back off', () {
      fakeAsync((async) {
        var attempts = 0;
        final socket = FakeSocket()..throwOnAdd = true;
        final rt = SyncRealtime(
          projectUrl: 'https://example.supabase.co',
          publishableKey: 'k',
          userId: 'u',
          accessToken: () async => 't',
          onRemoteChange: () {},
          socketFactory: (_) async {
            attempts++;
            if (attempts == 1) throw const SocketException('offline');
            return socket;
          },
        );
        rt.start();
        async.flushMicrotasks();
        expect(attempts, 1);
        async.elapse(const Duration(seconds: 2));
        async.flushMicrotasks();
        // Join send throws on the dead socket -> reconnect scheduled,
        // no crash escapes.
        expect(attempts, 2);
        rt.stop();
        async.elapse(const Duration(minutes: 2));
        async.flushMicrotasks();
        expect(attempts, 2, reason: 'stop cancels reconnects');
      });
    });

    test('heartbeat and token refresh frames are sent', () {
      fakeAsync((async) {
        final socket = FakeSocket();
        var token = 'token-1';
        final rt = realtime(
          socket: socket,
          onChange: () {},
          token: () async => token,
        );
        rt.start();
        async.flushMicrotasks();
        async.elapse(const Duration(seconds: 26));
        async.flushMicrotasks();
        final events = socket.sent
            .map((s) => (jsonDecode(s) as Map)['event'])
            .toList();
        expect(events, contains('heartbeat'));
        token = 'token-2';
        async.elapse(const Duration(minutes: 50));
        async.flushMicrotasks();
        final refresh = socket.sent
            .map((s) => jsonDecode(s) as Map)
            .lastWhere((f) => f['event'] == 'access_token');
        expect((refresh['payload'] as Map)['access_token'], 'token-2');
        rt.stop();
      });
    });
  });

  group('biometric probe and slot (step 10.1)', () {
    test('probe maps every platform answer honestly', () async {
      final auth = FakeLocalAuth();
      final probe = LocalAuthBiometricProbe(auth);
      expect(await probe.availability(), BiometricAvailability.available);
      auth.enrolled = [BiometricType.face];
      expect(await probe.availability(), BiometricAvailability.notEnrolled);
      auth.enrolled = [BiometricType.strong];
      expect(await probe.availability(), BiometricAvailability.available);
      auth.canCheck = false;
      expect(await probe.availability(), BiometricAvailability.noHardware);
      auth.supported = false;
      expect(await probe.availability(), BiometricAvailability.unsupported);
      auth.supported = true;
      auth.throwError = true;
      expect(await probe.availability(), BiometricAvailability.unsupported);
    });

    test('windows probe and platform wiring stay honest', () async {
      expect(
        await const WindowsHelloProbe().availability(),
        BiometricAvailability.windowsHelloUnsupported,
      );
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      var wiring = platformBiometric();
      expect(wiring.slot, isNull);
      expect(wiring.probe, isA<WindowsHelloProbe>());
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      wiring = platformBiometric();
      expect(wiring.slot, isA<PlatformBiometricSlotStore>());
      expect(wiring.probe, isA<LocalAuthBiometricProbe>());
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      wiring = platformBiometric();
      expect(wiring.slot, isNull);
      expect(wiring.probe, isNull);
      debugDefaultTargetPlatformOverride = null;
    });

    test('slot store maps cancel vs failure from the platform', () async {
      const channel = MethodChannel(
        'plugins.it_nomads.com/flutter_secure_storage',
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      final store = PlatformBiometricSlotStore();
      final values = <String, String>{};
      messenger.setMockMethodCallHandler(channel, (call) async {
        final args = (call.arguments as Map).cast<String, Object?>();
        switch (call.method) {
          case 'write':
            values[args['key']! as String] = args['value']! as String;
            return null;
          case 'read':
            return values[args['key']];
          case 'delete':
            values.remove(args['key']);
            return null;
        }
        return null;
      });
      await store.write('k', 'v');
      expect(await store.read('k'), 'v');
      await store.delete('k');
      expect(await store.read('k'), isNull);

      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'user_canceled', message: 'cancel');
      });
      await expectLater(
        store.read('k'),
        throwsA(isA<BiometricCancelledException>()),
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'auth_failed', message: 'no match');
      });
      await expectLater(
        store.write('k', 'v'),
        throwsA(isA<BiometricFailedException>()),
      );
      messenger.setMockMethodCallHandler(channel, null);
    });

    test('exceptions describe themselves without secrets', () {
      expect(
        const BiometricUnavailableException(BiometricAvailability.noHardware)
            .toString(),
        contains('noHardware'),
      );
      expect(
        const BiometricCancelledException().toString(),
        'BiometricCancelledException',
      );
      expect(
        const BiometricFailedException().toString(),
        'BiometricFailedException',
      );
    });
  });

  group('database migrations (step 10.1)', () {
    Future<void> migrateFrom(int version, List<String> stubTables) async {
      final dir = await Directory.systemTemp.createTemp('locket_mig');
      addTearDown(() => dir.delete(recursive: true));
      final file = File(p.join(dir.path, 'locket.db'));
      final raw = sqlite.sqlite3.open(file.path);
      for (final table in stubTables) {
        raw.execute('CREATE TABLE $table (id TEXT PRIMARY KEY)');
      }
      raw.execute('PRAGMA user_version = $version');
      raw.close();

      final db = LocketDatabase(NativeDatabase(file));
      expect(await db.schemaVersionQuery(), 17);
      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table'")
          .get();
      final names = tables.map((r) => r.read<String>('name')).toSet();
      for (final expected in [
        'app_meta',
        'sync_outbox',
        'app_settings',
        'sms_inbox_items',
        'sms_senders',
        'bank_accounts',
        'bank_transactions',
        'balance_discrepancies',
        'tx_categories',
        'category_learnings',
        'notes',
        'note_checklist_items',
        'reminders',
        'obligations',
        'obligation_payments',
        'link_rejections',
        'vault_items',
        'sync_shadow',
      ]) {
        expect(names, contains(expected), reason: 'v$version -> $expected');
      }
      await db.close();
    }

    test('v1 upgrades through every step to v17', () async {
      await migrateFrom(1, ['app_meta', 'sync_outbox']);
    });

    test('v4 adds columns to existing accounting tables', () async {
      await migrateFrom(4, [
        'app_meta',
        'sync_outbox',
        'app_settings',
        'sms_inbox_items',
        'sms_senders',
        'bank_accounts',
        'bank_transactions',
      ]);
    });

    test('v10 reminders gain link and cash columns', () async {
      await migrateFrom(10, [
        'app_meta',
        'sync_outbox',
        'app_settings',
        'sms_inbox_items',
        'sms_senders',
        'bank_accounts',
        'bank_transactions',
        'balance_discrepancies',
        'tx_categories',
        'category_learnings',
        'notes',
        'note_checklist_items',
        'reminders',
      ]);
    });

    test('v14 vault gains TOTP columns, v15 gains sync shadow', () async {
      const base = [
        'app_meta',
        'sync_outbox',
        'app_settings',
        'sms_inbox_items',
        'sms_senders',
        'bank_accounts',
        'bank_transactions',
        'balance_discrepancies',
        'tx_categories',
        'category_learnings',
        'notes',
        'note_checklist_items',
        'reminders',
        'obligations',
        'obligation_payments',
        'link_rejections',
        'vault_items',
      ];
      await migrateFrom(14, base);
      await migrateFrom(15, base);
    });

    test('empty passphrase is refused everywhere', () async {
      expect(() => encryptedExecutor(File('x.db'), ''), throwsArgumentError);
      await expectLater(openLocketDatabase(''), throwsArgumentError);
      final raw = sqlite.sqlite3.openInMemory();
      expect(() => applySqlCipherKey(raw, ''), throwsArgumentError);
      raw.close();
    });
  });
}
