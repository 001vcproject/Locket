import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A persisting fake for the flutter_secure_storage method channel:
/// reads return what writes stored, so an encryption key written by
/// one JsonStore instance is readable by the next — the way the real
/// platform vault behaves. A mock that answers every call with null
/// silently drops the key, so every store instance generates a fresh
/// key and nothing encrypted can ever be decrypted again (that is
/// what failed the Windows CI job). Clear [fakeVault] in setUp so
/// tests do not share a key.
final Map<String, String?> fakeVault = {};

void installPersistingVaultMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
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
}
