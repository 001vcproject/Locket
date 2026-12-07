// Reminders page layout (owner request 2026-12-07): the filter chips
// wrapped onto uneven rows next to a mid-page List/Calendar toggle,
// and the empty state offered "New due" while a floating "+ Add"
// button offered the same action again. The redesign puts the view
// toggle and one primary "New due" action on a toolbar row under the
// header, the filters on a single horizontally scrolling row, and an
// empty state that explains itself instead of duplicating the action.
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/reminders/dues.dart';
import 'package:locket/features/reminders/reminders_page.dart';
import 'package:material_ui/material_ui.dart';

import 'memory_backend.dart';

void main() {
  Future<void> pumpPage(WidgetTester tester, {DuesStore? store}) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: RemindersPage(
            locale: 'en',
            duesStore: store ?? DuesStore(backend: MemoryBackend()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  final horizontalScroll = find.byWidgetPredicate(
    (widget) =>
        widget is SingleChildScrollView &&
        widget.scrollDirection == Axis.horizontal,
  );

  testWidgets('empty list: one add action, no floating button', (tester) async {
    await pumpPage(tester);

    // Exactly one "New due" action — the toolbar button. The empty
    // state no longer offers it, and the floating button is gone.
    expect(find.text('New due'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    // The empty state explains itself with the hint instead.
    expect(
      find.text(
        'Add a cheque, installment or bill and Locket will remind you.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('filters sit on one scrolling row, toggle stays on top', (
    tester,
  ) async {
    await pumpPage(tester);

    // The four chips never wrap onto uneven rows: they sit on one
    // horizontally scrolling row.
    expect(horizontalScroll, findsOneWidget);
    expect(find.byType(FilterChip), findsNWidgets(4));
    // The List/Calendar toggle is on the toolbar row, above the
    // filters — not squeezed beside them mid-page.
    expect(find.byType(SegmentedButton<bool>), findsOneWidget);
  });

  testWidgets('with dues: same single add action, no floating button', (
    tester,
  ) async {
    final store = DuesStore(backend: MemoryBackend());
    await store.add(
      Due(
        id: 'due-1',
        kind: 'cheque',
        direction: 'pay',
        title: 'Car payment',
        amountToman: 5000000,
        dueDateMillis: DateTime(2026, 12, 20).millisecondsSinceEpoch,
        linkedAccountId: '',
      ),
    );
    await pumpPage(tester, store: store);

    expect(find.text('Car payment'), findsOneWidget);
    expect(find.text('New due'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(horizontalScroll, findsOneWidget);
  });

  testWidgets('no overflow on a narrow 320 px phone', (tester) async {
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await pumpPage(tester);

    expect(tester.takeException(), isNull);
  });
}
