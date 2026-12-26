import 'lock_test_support.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/ui/components.dart';

void main() {
  testWidgets('prototype fidelity: ambient mesh, icon chips, glass cards', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(await testLockApp(seedAccounts: true));
    await t.pumpAndSettle();
    expect(
      find.byType(AmbientBackground),
      findsWidgets,
    ); // route paints its own (R-067)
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

  testWidgets('design skills pass: quiet chrome, no template tells (R-065)', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(await testLockApp());
    await t.pumpAndSettle();
    for (final d in ['۱', '۲', '۳', '۴']) {
      await t.tap(find.text(d));
      await t.pump();
    }
    await t.pumpAndSettle();
    // Hallmark gate 63: no middle-dot meta strings on Home.
    expect(find.textContaining(' • '), findsNothing);
    // Home money is real since step 5.6; no sample label remains.
    expect(find.textContaining('داده نمونه'), findsNothing);
    // R-090 prototype bento: chips use the calm prototype palette
    // (accent/teal/plum/amber), never random colors.
    for (final tab in ['دفترچه', 'گاوصندوق']) {
      await t.tap(find.text(tab).last);
      await t.pumpAndSettle();
      final chips = t.widgetList<LocketIconChip>(find.byType(LocketIconChip));
      if (tab == 'دفترچه') expect(chips, isNotEmpty);
      for (final chip in chips) {
        expect(
          chip.color,
          isIn([
            LocketColors.accent,
            LocketColors.teal,
            LocketColors.plum,
            LocketColors.warning,
            LocketColors.danger,
          ]),
        );
      }
      // No trailing period on short row subtitles.
      expect(find.textContaining('می‌آیند.'), findsNothing);
    }
  });
}
