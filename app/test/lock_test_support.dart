import 'package:locket/core/app_lock.dart';
import 'package:locket/core/db/database.dart';
import 'package:locket/main.dart';

/// App wired to an in-memory secure store with PIN 1234 already set
/// (cheap test KDF) and an in-memory database, so shell tests enter
/// through the real unlock flow instead of the old any-PIN shell.
Future<LocketApp> testLockApp({String pin = '1234'}) async {
  final service = AppLockService(
    MemorySecureStore(),
    kdfParams: PinKdfParams.test,
  );
  await service.setupPin(pin);
  return LocketApp(
    lockService: service,
    openDatabase: (_) async => LocketDatabase.memory(),
  );
}

AppLockService testLockService(MemorySecureStore store) =>
    AppLockService(store, kdfParams: PinKdfParams.test);
