import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// R-096 (S-S07): a picked restore file over 1 MB is refused before
/// it is read, and the owner is told so instead of seeing nothing
/// happen.
void main() {
  test('the restore size cap is one megabyte', () {
    expect(maxPickedBackupFileBytes, 1024 * 1024);
  });

  testWidgets('an oversized picked file shows the too-large message',
      (tester) async {
    final store = AuthenticatorStore(
      backend: MemoryBackend(),
      vault: InMemorySecretVault(),
    );

    Future<PickedBackupFile?> throwingPick() async {
      throw const PickedBackupFileTooLargeException();
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: AuthenticatorPage(
          locale: 'en',
          store: store,
          isActive: false,
          pickBackupFileFn: throwingPick,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The Restore button sits below the fold; scroll it into view
    // before tapping, as the backup-flow tests do.
    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(find.text('The backup file is too large.'), findsOneWidget);
    // No password sheet opens for a file that was never read.
    expect(find.text('Restore authenticator'), findsNothing);
  });

  testWidgets('oversized picked bytes are refused before decoding',
      (tester) async {
    final store = AuthenticatorStore(
      backend: MemoryBackend(),
      vault: InMemorySecretVault(),
    );

    // A picker that did not report a size up front: the bytes
    // arrive, and the restore flow must refuse them before the
    // password sheet and the decode, not after.
    Future<PickedBackupFile?> oversizedPick() async => PickedBackupFile(
      name: 'big.json',
      bytes: List.filled(maxPickedBackupFileBytes + 1, 0),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: AuthenticatorPage(
          locale: 'en',
          store: store,
          isActive: false,
          pickBackupFileFn: oversizedPick,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Restore'));
    await tester.tap(find.text('Restore'));
    await tester.pumpAndSettle();

    expect(find.text('The backup file is too large.'), findsOneWidget);
    expect(find.text('Restore authenticator'), findsNothing);
  });
}
