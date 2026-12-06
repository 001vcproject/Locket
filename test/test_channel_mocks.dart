import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Shared platform-channel mocks for widget tests (D-145, D-147).
///
/// The Windows flutter_tester never answers an unmocked platform
/// channel, while the Linux one answers with MissingPluginException —
/// the platform difference that made the same tests red only on
/// Windows CI twice (runs 47640306523 and 47650815360). Any widget
/// test that reaches the real [JsonStore] paths (page loads, the
/// Dashboard's net-worth snapshot write, preference saves) makes the
/// store ask the secure vault for its key; with the channel silent
/// the read hangs and the save's 2-second `Future.timeout` leaves a
/// pending fake timer at teardown. Call [mockSecureStorageChannel] in
/// the test's setUp so the vault read resolves everywhere.
void mockSecureStorageChannel() {
  // Safe in pure test() files too: ensureInitialized is idempotent
  // and the binding exists by the time any test body runs.
  TestWidgetsFlutterBinding.ensureInitialized();
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
    (MethodCall call) async => null,
  );
}
