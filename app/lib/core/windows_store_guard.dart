import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Phase-9 audit: the pinned flutter_secure_storage Windows
/// backend deletes its DPAPI file on any decrypt/parse failure
/// and truncates in place on save, so one torn write would wipe
/// the PIN record and orphan the encrypted database (the
/// Android resetOnError:false guard has no Windows equivalent).
///
/// Mitigation until the backend is replaced: before the first
/// secure-storage read of a run, keep a byte copy of the store
/// file beside it, and restore that copy if the store file has
/// vanished (deleted as "corrupt" by a previous run). The copy
/// is the same DPAPI ciphertext, no plaintext is added.
Future<void> guardWindowsSecureStore({Directory? supportDir}) async {
  if (supportDir == null && defaultTargetPlatform != TargetPlatform.windows) {
    return;
  }
  try {
    final dir = supportDir ?? await getApplicationSupportDirectory();
    final store = File('${dir.path}/flutter_secure_storage.dat');
    final backup = File('${dir.path}/flutter_secure_storage.dat.bak');
    if (await store.exists()) {
      await store.copy(backup.path);
    } else if (await backup.exists()) {
      await backup.copy(store.path);
    }
  } catch (_) {
    // Best effort: never block startup on the guard itself.
  }
}
