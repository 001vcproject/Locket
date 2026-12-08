import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/accounting/bank_account_card.dart';
import 'package:locket/features/accounting/cvv_store.dart';
import 'package:material_ui/material_ui.dart';

import 'notebook_fakes.dart';

BankAccount _account() {
  return BankAccount(
    bankName: 'Mellat',
    cardNumber: '6037991123456789',
    accountNumber: '1234567890',
    iban: 'IR123456789012345678901234',
    balanceToman: 1200000,
    sender: 'Mellat',
  );
}

void main() {
  Future<void> pumpCard(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: _account(),
              locale: 'en',
              // In-memory vault: the real secure-storage channel never
              // answers in widget tests, so the card's CVV2 load would
              // spin its loading indicator forever.
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('shows bank name, masked number and balance', (tester) async {
    await pumpCard(tester);

    expect(find.text('Mellat'), findsWidgets);
    // D-143 (supersedes the R-063 full-number face): the card number
    // is masked by default and reveals on tap. The account number is
    // on the flip back, not the face. CVV2, expiry and IBAN live on
    // the back and in the details view behind the gear.
    expect(find.text('•••• •••• •••• 6789'), findsOneWidget);
    expect(find.text('6037 9911 2345 6789'), findsNothing);
    expect(find.text('1234 5678 90'), findsNothing);
    expect(find.text('1,200,000 Toman'), findsOneWidget);
    expect(find.textContaining('IR'), findsNothing);
    // One eye on the face: the number reveal eye (D-143). The
    // balance eye is gone (R-142 R-D14) — the Dashboard hero is the
    // only balance toggle.
    expect(find.byIcon(Icons.visibility_outlined), findsOneWidget);
    // The refresh pill is gone from the face (R-124 Phase 2
    // decision): the page keeps the one refresh per screen.
    expect(find.text('Refresh'), findsNothing);
  });

  testWidgets('card face has no chart graphic (owner request 2026-12-07)',
      (tester) async {
    await pumpCard(tester);

    // The balance sparkline (a CustomPaint polyline) was removed at
    // the owner's request and must not come back. The card face still
    // contains framework-internal CustomPaints, so the test targets
    // the sparkline painter by name rather than counting CustomPaints.
    expect(
      find.byWidgetPredicate(
        (widget) =>
            widget is CustomPaint &&
            widget.painter != null &&
            widget.painter.runtimeType.toString().contains('Sparkline'),
      ),
      findsNothing,
    );
    expect(find.text('1,200,000 Toman'), findsOneWidget);
  });

  testWidgets('tapping the number reveals it, then it hides itself',
      (tester) async {
    await pumpCard(tester);

    // Reveal on tap.
    await tester.tap(find.text('•••• •••• •••• 6789'));
    await tester.pumpAndSettle();
    expect(find.text('6037 9911 2345 6789'), findsOneWidget);
    expect(find.text('•••• •••• •••• 6789'), findsNothing);

    // Auto-hide after 5 seconds (D-143).
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('•••• •••• •••• 6789'), findsOneWidget);
    expect(find.text('6037 9911 2345 6789'), findsNothing);
  });

  testWidgets('the face copy button copies the Latin number while masked',
      (tester) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await pumpCard(tester);

    await tester.tap(find.byIcon(Icons.copy_outlined));
    await tester.pumpAndSettle();
    expect(copied, '6037 9911 2345 6789');
    // Let the clipboard auto-clear timer (S-S3) fire so the test
    // ends with no pending timer.
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('flipping shows CVV2, expiry, IBAN and account number',
      (tester) async {
    String? copied;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      SystemChannels.platform,
      (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null);
    });
    await pumpCard(tester);

    // Tap the bank name (a plain part of the face) to flip.
    await tester.tap(find.text('Mellat').first);
    await tester.pumpAndSettle();

    // The back face (D-143): CVV2, expiry, IBAN and account number,
    // each with a copy button.
    expect(find.textContaining('Not registered'), findsNWidgets(2));
    expect(find.text('IR 1234 5678 9012 3456 7890 1234'), findsOneWidget);
    expect(find.text('1234 5678 90'), findsOneWidget);
    // Two copy buttons for the two values that exist (IBAN and
    // account number); CVV2 and expiry are missing, so no copy.
    expect(find.byIcon(Icons.copy_outlined), findsNWidgets(2));

    // The account number copies as the Latin original.
    await tester.tap(find.byIcon(Icons.copy_outlined).last);
    await tester.pumpAndSettle();
    expect(copied, '1234 5678 90');
    await tester.pump(const Duration(seconds: 61));

    // Flipping again returns to the masked front.
    await tester.tap(find.text('Mellat').first);
    await tester.pumpAndSettle();
    expect(find.text('•••• •••• •••• 6789'), findsOneWidget);
  });

  testWidgets('gear icon opens the details view', (tester) async {
    await pumpCard(tester);

    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    expect(find.text('Account details'), findsOneWidget);
    expect(find.text('IR 1234 5678 9012 3456 7890 1234'), findsOneWidget);
    // The low-balance threshold field is in the details (D-143),
    // empty with the default as its hint.
    expect(find.text('Low-balance alert threshold, Toman (optional)'),
        findsOneWidget);
    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Account details'), findsNothing);
  });

  testWidgets('missing values show a dotted not-registered placeholder',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: SingleChildScrollView(
            child: BankAccountCard(
              account: BankAccount(
                bankName: 'Mellat',
                cardNumber: '',
                accountNumber: '',
                iban: '',
                balanceToman: 0,
              ),
              locale: 'en',
              cvvStore: CvvStore(vault: InMemorySecretVault()),
              onChanged: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The masked empty number shows the placeholder on the face.
    expect(find.textContaining('Not registered'), findsWidgets);
  });
}
