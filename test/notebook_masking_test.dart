import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme/app_theme.dart';
import 'package:locket/features/daftarche/daftarche_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Verifies that Notebook passwords and tokens are masked by default
/// and only revealed on the explicit eye action (R-052 section G).
/// Masking is display only; stored data is untouched.
void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'daftarche_entries':
          '[{"service":"Gmail","username":"meelad@example.com","password":"secret-password","token":"tok_1234567890","notes":"main account"}]',
    });
  });

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const Scaffold(
          body: DaftarchePage(locale: 'en'),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('password and token are masked by default',
      (WidgetTester tester) async {
    await pumpPage(tester);

    // The service name and username are visible...
    expect(find.text('Gmail'), findsOneWidget);
    expect(find.text('meelad@example.com'), findsOneWidget);
    // ...but neither secret value is on screen.
    expect(find.text('secret-password'), findsNothing);
    expect(find.text('tok_1234567890'), findsNothing);
    // Masked values are bullets with a capped length, so the masked
    // form does not leak the value's length; both rows offer a reveal
    // action.
    expect(find.text('•' * 10), findsNWidgets(2));
    expect(find.byIcon(Icons.visibility_outlined), findsNWidgets(2));
  });

  testWidgets('the eye action reveals only the chosen secret',
      (WidgetTester tester) async {
    await pumpPage(tester);

    // Reveal the password (the first eye action).
    await tester.tap(find.byIcon(Icons.visibility_outlined).first);
    await tester.pumpAndSettle();

    expect(find.text('secret-password'), findsOneWidget);
    // The token stays masked.
    expect(find.text('tok_1234567890'), findsNothing);

    // Reveal the token as well.
    await tester.tap(find.byIcon(Icons.visibility_outlined));
    await tester.pumpAndSettle();
    expect(find.text('tok_1234567890'), findsOneWidget);

    // Hide again: the secret disappears from the screen.
    await tester.tap(find.byIcon(Icons.visibility_off_outlined).first);
    await tester.pumpAndSettle();
    expect(find.text('secret-password'), findsNothing);
  });
}
