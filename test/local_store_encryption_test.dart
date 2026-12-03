import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/storage/local_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _secureStorageChannel =
    MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

/// In-memory secure storage fake behind the real plugin method channel,
/// so JsonStore runs its real key handling. The encryption key lives
/// here, the way it lives in the platform vault on Windows.
final Map<String, String?> fakeVault = {};

void _installVaultMock() {
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(_secureStorageChannel, (MethodCall call) async {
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
  });
}

Future<String?> _rawValue(String key) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getString(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  _installVaultMock();

  setUp(() {
    fakeVault.clear();
    SharedPreferences.setMockInitialValues({});
  });

  group('JsonStore encryption (S-S7, Windows)', () {
    test('saves encrypted: no plaintext on disk', () async {
      final store = JsonStore(encryptValues: true);
      await store.saveList('bank_accounts', [
        {'bankName': 'Tejarat', 'balanceToman': 1234},
      ]);
      final raw = await _rawValue('bank_accounts');
      expect(raw, isNotNull);
      expect(raw, startsWith('enc1:'));
      expect(raw, isNot(contains('Tejarat')));
      expect(raw, isNot(contains('1234')));
    });

    test('round-trips a list through encryption', () async {
      final store = JsonStore(encryptValues: true);
      const accounts = [
        {'bankName': 'Tejarat', 'balanceToman': 1234},
        {'bankName': 'Mellat', 'balanceToman': 5678},
      ];
      expect(await store.saveList('bank_accounts', accounts), isTrue);
      expect(await store.loadList('bank_accounts'), accounts);
    });

    test('a second store instance decrypts the first one\'s values', () async {
      final first = JsonStore(encryptValues: true);
      await first.saveString('theme', 'dark');
      // The key is in the vault, not in the instance: a fresh store
      // with an empty cache reads the same key and decrypts.
      expect(fakeVault['locket_local_enc_key'], isNotNull);
      final second = JsonStore(encryptValues: true);
      expect(await second.loadString('theme'), 'dark');
    });

    test('legacy plaintext still loads and upgrades on save', () async {
      SharedPreferences.setMockInitialValues({
        'bank_accounts': '[{"bankName":"Tejarat","balanceToman":1234}]',
      });
      final store = JsonStore(encryptValues: true);
      expect(
        await store.loadList('bank_accounts'),
        [
          {'bankName': 'Tejarat', 'balanceToman': 1234},
        ],
      );
      // The next save encrypts the legacy value.
      await store.saveList('bank_accounts', [
        {'bankName': 'Tejarat', 'balanceToman': 1234},
      ]);
      expect(await _rawValue('bank_accounts'), startsWith('enc1:'));
    });

    test('a tampered encrypted value is corruption, not empty data',
        () async {
      SharedPreferences.setMockInitialValues({
        'bank_accounts': 'enc1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
        'theme': 'enc1:garbage',
      });
      final store = JsonStore(encryptValues: true);
      expect(
        () => store.loadList('bank_accounts'),
        throwsA(isA<CorruptStoreException>()),
      );
      expect(await store.loadString('theme'), isNull);
    });

    test('falls back to plaintext when the vault is unavailable', () async {
      // Uninstall the vault mock: no plugin answers, so the key read
      // throws. The write must still land (as plaintext) instead of
      // silently losing the data — the failure CI found on Windows.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_secureStorageChannel, null);
      addTearDown(_installVaultMock);
      final store = JsonStore(encryptValues: true);
      expect(await store.saveString('theme', 'dark'), isTrue);
      expect(await _rawValue('theme'), 'dark');
      expect(await store.loadString('theme'), 'dark');
    });

    test('string lists round-trip encrypted', () async {
      final store = JsonStore(encryptValues: true);
      const senders = ['300033', '300012345'];
      expect(await store.saveStringList('senders', senders), isTrue);
      final raw = (await SharedPreferences.getInstance())
          .getStringList('senders');
      expect(raw, isNotNull);
      expect(raw!.every((v) => v.startsWith('enc1:')), isTrue);
      expect(raw.join(), isNot(contains('300033')));
      expect(await store.loadStringList('senders'), senders);
    });
  });

  group('JsonStore plaintext mode (Android / Linux)', () {
    test('saves plaintext when encryption is off', () async {
      final store = JsonStore(encryptValues: false);
      await store.saveList('bank_accounts', [
        {'bankName': 'Tejarat', 'balanceToman': 1234},
      ]);
      expect(
        await _rawValue('bank_accounts'),
        '[{"bankName":"Tejarat","balanceToman":1234}]',
      );
      expect(fakeVault, isEmpty);
    });
  });
}
