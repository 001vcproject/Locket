import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/core/widgets/jalali_date_picker.dart';
import 'package:material_ui/material_ui.dart';

/// The Jalali date picker sheet (R-117, D-142): a custom month-grid
/// sheet in Persian mode, Saturday-first weeks, day tap returns the
/// Gregorian date at local midnight.
void main() {
  Future<Future<DateTime?>> openPicker(
    WidgetTester tester, {
    DateTime? firstDate,
    DateTime? lastDate,
  }) async {
    late Future<DateTime?> picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                picked = showLocketDatePicker(
                  context: context,
                  locale: 'fa',
                  initialDate: DateTime(2026, 12, 6),
                  firstDate: firstDate,
                  lastDate: lastDate,
                );
              },
              child: const Text('Pick'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Pick'));
    await tester.pumpAndSettle();
    return picked;
  }

  testWidgets('shows the Jalali month title and Saturday-first headers',
      (WidgetTester tester) async {
    await openPicker(tester);

    // 2026-12-06 is 15 Azar 1405.
    expect(find.text('آذر ۱۴۰۵'), findsOneWidget);
    // Weekday headers, Saturday first: ش ی د س چ پ ج.
    for (final name in ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج']) {
      expect(find.text(name), findsOneWidget);
    }
    // The selected day (15) is in the grid.
    expect(find.text('۱۵'), findsOneWidget);
  });

  testWidgets('tapping a day returns that Gregorian date',
      (WidgetTester tester) async {
    final picked = await openPicker(tester);

    await tester.tap(find.text('۲۰'));
    await tester.pumpAndSettle();

    // 20 Azar 1405 is 2026-12-11, at local midnight.
    expect(await picked, DateTime(2026, 12, 11));
  });

  testWidgets('month navigation moves to the next and previous month',
      (WidgetTester tester) async {
    await openPicker(tester);

    await tester.tap(find.byTooltip('ماه بعد'));
    await tester.pumpAndSettle();
    expect(find.text('دی ۱۴۰۵'), findsOneWidget);

    await tester.tap(find.byTooltip('ماه قبل'));
    await tester.pumpAndSettle();
    expect(find.text('آذر ۱۴۰۵'), findsOneWidget);
  });

  testWidgets('Today returns to the current month',
      (WidgetTester tester) async {
    await openPicker(tester);

    await tester.tap(find.byTooltip('ماه بعد'));
    await tester.pumpAndSettle();
    expect(find.text('دی ۱۴۰۵'), findsOneWidget);

    await tester.tap(find.text('امروز'));
    await tester.pumpAndSettle();
    // Today is 15 Azar 1405 (2026-12-06).
    expect(find.text('آذر ۱۴۰۵'), findsOneWidget);
  });

  testWidgets('days outside the bounds are disabled',
      (WidgetTester tester) async {
    final picked = await openPicker(
      tester,
      firstDate: DateTime(2026, 12, 6),
      lastDate: DateTime(2026, 12, 6),
    );

    // Day 16 is out of range: tapping it leaves the sheet open.
    await tester.tap(find.text('۱۶'));
    await tester.pump();
    expect(find.text('آذر ۱۴۰۵'), findsOneWidget);

    // Day 15 is the only pickable day: tapping it closes the sheet.
    await tester.tap(find.text('۱۵'));
    await tester.pumpAndSettle();
    expect(find.text('آذر ۱۴۰۵'), findsNothing);
    expect(await picked, DateTime(2026, 12, 6));
  });
}
