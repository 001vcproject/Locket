import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_engine.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_repository.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/core/utils/clipboard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'memory_backend.dart';

/// Pinning tests for the AUDIT_R077_ROUND4.md findings. Each test pins
/// one Round 4 fix so a regression fails here first.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('R4-S1 unreadable sync mirror fails the run', () {
    const secureStorageChannel =
        MethodChannel('plugins.it_nomads.com/flutter_secure_storage');
    final Map<String, String?> fakeVault = {};

    setUp(() {
      fakeVault.clear();
      SharedPreferences.setMockInitialValues({});
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        secureStorageChannel,
        (MethodCall call) async {
          switch (call.method) {
            case 'read':
              return fakeVault[call.arguments['key'] as String];
            case 'write':
              final args = call.arguments as Map;
              fakeVault[args['key'] as String] = args['value'] as String?;
              return null;
            case 'delete':
              fakeVault.remove(call.arguments['key'] as String);
              return null;
            default:
              return null;
          }
        },
      );
    });

    test('loadStringStrict throws when the key is lost, loadString reads null',
        () async {
      final first = JsonStore(encryptValues: true);
      await first.saveString(SyncRepository.mirrorKey, '{"a|b":{"u":1}}');
      // The vault loses the encryption key (locked Credential
      // Manager, key reset): the stored value is still there, but
      // no store instance can decrypt it any more.
      fakeVault.clear();
      final second = JsonStore(encryptValues: true);
      expect(await second.loadString(SyncRepository.mirrorKey), isNull);
      expect(
        () => second.loadStringStrict(SyncRepository.mirrorKey),
        throwsA(isA<CorruptStoreException>()),
      );
    });

    test('the engine fails closed instead of resurrecting server rows',
        () async {
      final backend = _UnreadableMirrorBackend();
      final transport = _FakeTransport();
      final engine = SyncEngine(transport: transport, backend: backend);
      final result = await engine.synchronize();
      expect(result.outcome, SyncRunOutcome.failed);
      expect(result.errorKey, 'syncErrorLocalRead');
      // The server row was fetched but never applied: nothing was
      // resurrected into the local store.
      expect(transport.upsertCalls, 0);
      expect(backend.lists, isEmpty);
      expect(backend.strings, isEmpty);
    });
  });

  group('R4-S2 clipboard clear reads back first', () {
    Future<void> installClipboardMock(String? Function() current) async {
      String? clipboard;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform,
              (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard = (call.arguments as Map)['text'] as String?;
          return null;
        }
        if (call.method == 'Clipboard.getData') {
          return {'text': current()};
        }
        return null;
      });
      // Expose the written value through the closure the test owns.
      _clipboardValue = () => clipboard;
    }

    test('a value copied in another app is never wiped', () async {
      var external = 'copied elsewhere';
      await installClipboardMock(() => external);
      await ClipboardHelper.copyAndClear(
        'secret-value',
        clearAfter: const Duration(milliseconds: 50),
      );
      // The user copies something else before the timer fires.
      external = 'something else';
      await Future<void>.delayed(const Duration(milliseconds: 120));
      // The timer must not have cleared: the clipboard still holds
      // the other app's value, so setData('') was never called.
      expect(_clipboardValue!(), 'secret-value');
    });

    test('an unchanged value is still cleared', () async {
      await installClipboardMock(() => _clipboardValue!());
      await ClipboardHelper.copyAndClear(
        'secret-value',
        clearAfter: const Duration(milliseconds: 50),
      );
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(_clipboardValue!(), '');
    });
  });
}

/// The clipboard value written by the helper in the R4-S2 tests,
/// exposed so the mock's getData can answer with the test's own
/// current value. Set by [installClipboardMock] in each test.
String? Function()? _clipboardValue;

/// A backend whose mirror is stored but unreadable: the strict load
/// throws, the way JsonStore does when the Windows vault lost the
/// encryption key (R4-S1).
class _UnreadableMirrorBackend extends MemoryBackend {
  @override
  Future<String?> loadStringStrict(String key) async {
    throw CorruptStoreException(key);
  }
}

/// Minimal fake of [SyncTransport]: one live server row, signed in.
class _FakeTransport implements SyncTransport {
  int upsertCalls = 0;

  @override
  RealtimeSyncSource? get realtimeSource => null;

  @override
  Future<void> get ready => Future<void>.value();

  @override
  Future<bool> isSignedIn() async => true;

  @override
  Future<String?> currentUserEmail() async => 'owner@example.com';

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signUp(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<List<SyncRow>> fetchAll() async {
    return [
      const SyncRow(
        entity: 'other_asset',
        id: 'gone',
        payload: {'kind': 'cash', 'amount': 1000},
        updatedAtMs: 1,
      ),
    ];
  }

  @override
  Future<void> upsert(List<SyncRow> newRows) async {
    upsertCalls++;
  }
}
