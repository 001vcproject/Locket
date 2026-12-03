import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/security/pin_lock.dart';
import 'package:locket/core/security/lock_screen.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/utils/format.dart';
import 'package:locket/features/authenticator/authenticator_page.dart';
import 'package:locket/features/authenticator/authenticator_store.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';
import 'notebook_fakes.dart';

/// Global number rule (R-064): every number the owner enters is
/// stored as Latin digits, and in Persian mode every number on screen
/// is Persian digits. Authenticator TOTP codes stay Latin by
/// standard — the one exception, covered by the authenticator tests.
void main() {
  group('entered numbers are stored as Latin digits', () {
    test('parseLocalizedNumber normalizes Persian and Arabic digits',
        () {
      // Persian digits, with a Persian thousand separator.
      expect(parseLocalizedNumber('۱۲٬۵۰۰'), 12500);
      // Arabic-Indic digits.
      expect(parseLocalizedNumber('١٢٣'), 123);
      // Latin digits pass through unchanged.
      expect(parseLocalizedNumber('1234'), 1234);
      // A decimal amount keeps its value.
      expect(parseLocalizedNumber('۱٬۲۳۴٫۵'), 1234.5);
    });

    test('toLatinDigits strips Persian digits from raw input', () {
      expect(toLatinDigits('۰۹/۲۸'), '09/28');
      expect(toLatinDigits('۱۲۳'), '123');
      expect(toLatinDigits('6037 9911'), '6037 9911');
    });
  });

  group('PIN lockout message (R-064)', () {
    final Map<String, String?> fakeVault = {};

    setUp(() {
      fakeVault.clear();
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
            case 'readAll':
              return Map<String, String>.fromEntries(
                fakeVault.entries.where((e) => e.value != null).map(
                      (e) => MapEntry(e.key, e.value!),
                    ),
              );
            default:
              return null;
          }
        },
      );
    });

    testWidgets('lockout seconds are Persian digits in fa mode',
        (WidgetTester tester) async {
      await PinLock().setPin('123456');
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: LockScreen(locale: 'fa', onUnlocked: () {}),
        ),
      );
      await tester.pumpAndSettle();

      // Five wrong 6-digit PINs trigger the 30-second lockout.
      for (var attempt = 0; attempt < 5; attempt++) {
        for (var i = 0; i < 6; i++) {
          await tester.tap(find.text('۰'));
          await tester.pump();
        }
        await tester.pumpAndSettle();
      }

      final error = find.textContaining('ثانیه');
      expect(error, findsOneWidget);
      final text = tester.widget<Text>(error).data!;
      // The seconds are Persian digits, e.g. ۳۰ — never Latin.
      expect(text, contains(RegExp(r'[۰-۹]+ ثانیه')));
      expect(text, isNot(contains(RegExp(r'\d ثانیه'))));
    });
  });

  group('Authenticator digits dropdown (R-064)', () {
    testWidgets('digit counts are Persian digits in fa mode',
        (WidgetTester tester) async {
      final store = AuthenticatorStore(
        backend: MemoryBackend(),
        vault: InMemorySecretVault(),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: AuthenticatorPage(locale: 'fa', store: store),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();

      // The closed dropdown shows the current value: 6, in Persian.
      expect(find.text('۶'), findsOneWidget);
      expect(find.text('6'), findsNothing);

      // Open the dropdown: both options are Persian digits.
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      expect(find.text('۸'), findsOneWidget);
      expect(find.text('8'), findsNothing);
    });
  });
}
