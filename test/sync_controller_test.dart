import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/l10n/app_strings.dart';
import 'package:locket/core/sync/realtime_source.dart';
import 'package:locket/core/sync/sync_controller.dart';
import 'package:locket/core/sync/sync_models.dart';
import 'package:locket/core/sync/sync_transport.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/sync/sync_page.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';
import 'sync_engine_test.dart';

/// A transport whose session restore finishes only when the test
/// says so: [isSignedIn] answers false until [completeRestore]
/// runs, exactly like the real transport while its stored session is
/// still being read.
class DelayedRestoreTransport implements SyncTransport {
  DelayedRestoreTransport(this._restore);

  final Completer<void> _restore;
  bool restored = false;
  int fetchCalls = 0;

  @override
  Future<void> get ready => _restore.future;

  /// The restore finished and found a session.
  void completeRestore() {
    restored = true;
    _restore.complete();
  }

  @override
  RealtimeSyncSource? get realtimeSource => null;

  @override
  Future<bool> isSignedIn() async => restored;

  @override
  Future<String?> currentUserEmail() async =>
      restored ? 'owner@example.com' : null;

  @override
  Future<void> signIn(String email, String password) async {
    restored = true;
  }

  @override
  Future<void> signUp(String email, String password) async {
    restored = true;
  }

  @override
  Future<void> signOut() async {
    restored = false;
  }

  @override
  Future<List<SyncRow>> fetchAll() async {
    fetchCalls++;
    return [];
  }

  @override
  Future<void> upsert(List<SyncRow> rows) async {}
}

void main() {
  group('session restore', () {
    test('initialize waits for session restore before deciding '
        'signed-out', () async {
      final backend = MemoryBackend();
      final restore = Completer<void>();
      final transport = DelayedRestoreTransport(restore);
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);

      final initializing = controller.initialize();
      // Give initialize() a chance to run: it must still be waiting
      // on the restore, not already decided.
      await Future<void>.delayed(Duration.zero);
      expect(controller.initialized, isFalse);
      expect(controller.signedIn, isFalse);
      expect(transport.fetchCalls, 0);

      // The restore finishes and finds a session.
      transport.completeRestore();
      await initializing;
      expect(controller.initialized, isTrue);
      expect(controller.signedIn, isTrue);
      expect(controller.email, 'owner@example.com');
      // The initial sync ran once the session was known.
      expect(transport.fetchCalls, 1);
    });

    test('initialize reports signed-out when restore finds no session',
        () async {
      final backend = MemoryBackend();
      final restore = Completer<void>();
      final transport = DelayedRestoreTransport(restore);
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);

      final initializing = controller.initialize();
      await Future<void>.delayed(Duration.zero);
      // The restore finishes without a session.
      restore.complete();
      await initializing;
      expect(controller.initialized, isTrue);
      expect(controller.signedIn, isFalse);
      expect(transport.fetchCalls, 0);
    });
  });

  group('localized errors', () {
    test('a failed sync exposes a localized error key, not raw text',
        () async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      transport.failUpserts = true;
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.signedIn, isTrue);
      // The initial sync failed on the push.
      expect(controller.error, isNotNull);
      expect(controller.errorKey, 'syncErrorNetwork');
      expect(controller.status().errorKey, 'syncErrorNetwork');
      // The diagnostic detail (R-100) names the real failure and how
      // long the run took.
      expect(controller.diagnosticDetail, contains('failed after'));
      expect(controller.diagnosticDetail, contains(controller.error!));
      // A successful retry clears both.
      transport.failUpserts = false;
      await controller.synchronize();
      expect(controller.error, isNull);
      expect(controller.errorKey, isNull);
      expect(controller.diagnosticDetail, isNull);
    });

    testWidgets('the sync page shows the localized error plus a '
        'diagnostic detail line (R-100)', (tester) async {
      final backend = MemoryBackend();
      await seedList(backend, 'other_assets', [
        {
          'id': 'a1',
          'kind': 'cash',
          'name': 'Wallet',
          'amount': 1,
          'updatedAtMillis': 100,
        },
      ]);
      final transport = FakeTransport();
      transport.failUpserts = true;
      final controller = SyncController(
        transport: transport,
        backend: backend,
        connectivityEnabled: false,
      );
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.errorKey, 'syncErrorNetwork');
      final rawError = controller.error!;

      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Scaffold(
            body: SyncPage(controller: controller, locale: 'fa'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.text(AppStrings.t('syncErrorNetwork', 'fa')),
        findsOneWidget,
      );
      // The raw error is never the banner text itself, but the
      // diagnostic line below it shows the real failure (R-100).
      expect(find.text(rawError), findsNothing);
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is SelectableText &&
              (widget.data?.contains('failed after') ?? false),
        ),
        findsOneWidget,
      );
    });
  });
}
