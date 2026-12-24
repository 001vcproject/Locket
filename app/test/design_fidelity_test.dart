import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/main.dart';
import 'package:locket/ui/components.dart';

void main() {
  testWidgets('prototype fidelity: ambient mesh, icon chips, glass cards', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const LocketApp());
    await t.pumpAndSettle();
    expect(find.byType(AmbientBackground), findsOneWidget);
    for (final d in ['۱', '۲', '۳', '۴']) {
      await t.tap(find.text(d));
      await t.pump();
    }
    await t.pumpAndSettle();
    // Hero balance is not inside a card; quick actions use icon chips.
    expect(find.byType(LocketIconChip), findsWidgets);
    expect(
      find.ancestor(
        of: find.textContaining('تومان').first,
        matching: find.byType(LocketCard),
      ),
      findsNothing,
    );
    await t.tap(find.text('حساب‌ها').last);
    await t.pumpAndSettle();
    // Expanded bank card is a colored gradient, not a white card.
    final gradients = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration! as BoxDecoration).gradient is LinearGradient,
    );
    expect(gradients, findsWidgets);
    expect(find.text('کارت‌ها'), findsOneWidget);
  });
}
