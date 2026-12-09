import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:locket/features/dashboard/dashboard_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_rates_service.dart';
import 'test_channel_mocks.dart';

/// The Overview fold animates (R-148): the chevron rotates smoothly
/// instead of swapping icons, and the expand/collapse animates the
/// height instead of showing/hiding instantly. The chevron is one
/// down-arrow icon inside an AnimatedRotation: 0 turns (down) when
/// collapsed, half a turn (up) when expanded. The fold itself is a
/// TweenAnimationBuilder keyed 'overviewFold' whose rendered height
/// animates between 0 and the full content height.
void main() {
  setUp(() {
    mockSecureStorageChannel();
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpDashboard(WidgetTester tester) async {
    tester.view.physicalSize = const Size(400, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(
          body: DashboardPage(
            locale: 'en',
            onNavigate: (_) {},
            ratesService: offlineRatesService(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  double foldHeight(WidgetTester tester) {
    return tester
        .getSize(find.byKey(const ValueKey('overviewFold')))
        .height;
  }

  double chevronTurns(WidgetTester tester) {
    final rotation = tester.widget<AnimatedRotation>(
      find.ancestor(
        of: find.byIcon(Icons.keyboard_arrow_down),
        matching: find.byType(AnimatedRotation),
      ),
    );
    return rotation.turns;
  }

  testWidgets('overview starts collapsed: chevron down, fold has no height',
      (tester) async {
    await pumpDashboard(tester);

    expect(find.text('Overview'), findsOneWidget);
    expect(chevronTurns(tester), 0.0);
    expect(foldHeight(tester), 0.0);
  });

  testWidgets('tapping overview rotates the chevron and animates the fold',
      (tester) async {
    await pumpDashboard(tester);

    await tester.tap(find.text('Overview'));
    await tester.pump();
    // Mid-animation the fold is part-way open: taller than zero but
    // the chevron has already turned to its expanded target.
    await tester.pump(const Duration(milliseconds: 100));
    expect(foldHeight(tester), greaterThan(0.0));
    expect(chevronTurns(tester), 0.5);

    await tester.pumpAndSettle();
    final expandedHeight = foldHeight(tester);
    expect(expandedHeight, greaterThan(100.0));
    expect(chevronTurns(tester), 0.5);
    // The content is inside the fold: the bank-total summary shows.
    expect(find.text('Bank total'), findsOneWidget);

    // Collapse again: the fold shrinks smoothly back to zero height
    // and the chevron rotates back down.
    await tester.tap(find.text('Overview'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final midCollapseHeight = foldHeight(tester);
    expect(midCollapseHeight, greaterThan(0.0));
    expect(midCollapseHeight, lessThan(expandedHeight));
    expect(chevronTurns(tester), 0.0);

    await tester.pumpAndSettle();
    expect(foldHeight(tester), 0.0);
    expect(chevronTurns(tester), 0.0);
  });
}
