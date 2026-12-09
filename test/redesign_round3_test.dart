import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// Round 3 of R-077 (D-073): professional polish — one central
/// motion system, a clearer navigation active state, a smooth
/// countdown ring, PIN keypad feedback, and the Dashboard hero
/// count-up. The palette is untouched (D-052/D-053); these tests
/// pin the motion behaviour, not colours.
void main() {
  // Tests that need reduced motion build their own MediaQuery
  // wrapper (see the cases below).
  Future<void> pumpSimple(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  group('LocketMotion tokens', () {
    test('durations are short and ordered', () {
      expect(LocketMotion.short, const Duration(milliseconds: 150));
      expect(LocketMotion.medium, const Duration(milliseconds: 250));
      expect(LocketMotion.long, const Duration(milliseconds: 400));
      expect(
        LocketMotion.short < LocketMotion.medium &&
            LocketMotion.medium < LocketMotion.long,
        isTrue,
      );
    });

    test('R-147 tokens: micro 100 ms, slow 600 ms, ordered', () {
      expect(LocketMotion.micro, const Duration(milliseconds: 100));
      expect(LocketMotion.slow, const Duration(milliseconds: 600));
      expect(
        LocketMotion.micro < LocketMotion.short &&
            LocketMotion.long < LocketMotion.slow,
        isTrue,
      );
    });

    test('R-147 spring peaks at ~1.12x and settles at exactly 1.0', () {
      final spring = LocketMotion.spring;
      expect(spring.transform(0.0), 0.0);
      expect(spring.transform(1.0), 1.0);
      // The damped easeOutBack peaks near t=0.563 (measured
      // 1.121x); Flutter's plain easeOutBack peaks at 1.100x.
      final peak = spring.transform(0.563);
      expect(peak, greaterThan(1.10));
      expect(peak, lessThan(1.14));
      // The curve is past its peak and falling by t=0.8.
      expect(spring.transform(0.8), lessThan(peak));
      expect(spring.transform(0.8), greaterThan(1.0));
    });

    test('R-147 drawIn is the easeInOutCubic sweep', () {
      expect(LocketMotion.drawIn, Curves.easeInOutCubic);
      expect(LocketMotion.drawIn.transform(0.0), 0.0);
      // The cubic solver is approximate at the midpoint.
      expect(LocketMotion.drawIn.transform(0.5), closeTo(0.5, 0.02));
      expect(LocketMotion.drawIn.transform(1.0), 1.0);
    });

    test('R-147 wave delays step 70 ms and cap at 350 ms', () {
      expect(locketWaveDelay(0), Duration.zero);
      expect(locketWaveDelay(1), const Duration(milliseconds: 70));
      expect(locketWaveDelay(2), const Duration(milliseconds: 140));
      expect(locketWaveDelay(3), const Duration(milliseconds: 210));
      expect(locketWaveDelay(10), const Duration(milliseconds: 350));
    });

    test('stagger delays grow per item and cap at 180 ms', () {
      expect(locketStaggerDelay(0), Duration.zero);
      expect(locketStaggerDelay(2), const Duration(milliseconds: 120));
      expect(locketStaggerDelay(3), const Duration(milliseconds: 180));
      expect(locketStaggerDelay(10), const Duration(milliseconds: 180));
    });

    testWidgets('reduced motion is honoured', (tester) async {
      var reduced = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) {
                reduced = LocketMotion.reducedMotion(context);
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      expect(reduced, isTrue);
      expect(
        LocketMotion.durationFor(
          tester.element(find.byType(SizedBox)),
          LocketMotion.medium,
        ),
        Duration.zero,
      );
    });
  });

  group('navigation active state (D-073)', () {
    test('selected bar icon and label use the single accent', () {
      final bar = LocketTheme.lightTheme.navigationBarTheme;
      final selectedIcon = bar.iconTheme!.resolve({WidgetState.selected});
      expect(selectedIcon?.color, LocketColors.accent);
      final selectedLabel =
          bar.labelTextStyle!.resolve({WidgetState.selected});
      expect(selectedLabel?.color, LocketColors.accent);
      expect(selectedLabel?.fontWeight, FontWeight.w600);
      // The indicator stays the neutral surface tone (D-052).
      expect(
        bar.indicatorColor,
        LocketTheme.lightTheme.colorScheme.surfaceContainerHighest,
      );
      // Unselected destinations stay neutral.
      final idleIcon = bar.iconTheme!.resolve({});
      expect(
        idleIcon?.color,
        LocketTheme.lightTheme.colorScheme.onSurfaceVariant,
      );
    });

    test('rail matches the bar: primary selection, neutral indicator',
        () {
      final rail = LocketTheme.lightTheme.navigationRailTheme;
      expect(rail.selectedIconTheme?.color, LocketColors.accent);
      expect(rail.selectedLabelTextStyle?.color, LocketColors.accent);
      expect(
        rail.indicatorColor,
        LocketTheme.lightTheme.colorScheme.surfaceContainerHighest,
      );
    });
  });

  group('LocketEntrance', () {
    testWidgets('settles at full opacity', (tester) async {
      await pumpSimple(
        tester,
        const LocketEntrance(child: Text('hello')),
      );
      await tester.pumpAndSettle();
      final opacity = tester.widget<Opacity>(find.byType(Opacity).first);
      expect(opacity.opacity, 1.0);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('shows the child at once with reduced motion',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: LocketEntrance(child: Text('hello')),
            ),
          ),
        ),
      );
      await tester.pump();
      final opacity = tester.widget<Opacity>(find.byType(Opacity).first);
      expect(opacity.opacity, 1.0);
    });
  });

  group('LocketCountUp', () {
    testWidgets('counts up to the target value', (tester) async {
      await pumpSimple(
        tester,
        LocketCountUp(
          value: 1250000,
          format: (v) => '${v.round()}',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1250000'), findsOneWidget);
    });

    testWidgets('animates from the previous value on change',
        (tester) async {
      await pumpSimple(
        tester,
        LocketCountUp(
          value: 100,
          format: (v) => '${v.round()}',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('100'), findsOneWidget);
      await pumpSimple(
        tester,
        LocketCountUp(
          value: 200,
          format: (v) => '${v.round()}',
        ),
      );
      // Halfway through the count-up the value is between the two.
      await tester.pump(const Duration(milliseconds: 200));
      final text = tester.widget<Text>(find.byType(Text)).data!;
      expect(int.parse(text), greaterThan(100));
      expect(int.parse(text), lessThan(200));
      await tester.pumpAndSettle();
      expect(find.text('200'), findsOneWidget);
    });

    testWidgets('shows the final value at once with reduced motion',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: LocketCountUp(
                value: 500,
                format: plainFormat,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('500'), findsOneWidget);
    });
  });

  group('countdown ring smoothing (D-073)', () {
    testWidgets('starts at the given progress, no sweep-in from zero',
        (tester) async {
      await pumpSimple(
        tester,
        const LocketCountdownRing(progress: 0.5, label: '15'),
      );
      await tester.pump();
      final indicator = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(indicator.value, 0.5);
      expect(find.text('15'), findsOneWidget);
    });

    testWidgets('interpolates between ticks instead of jumping',
        (tester) async {
      await pumpSimple(
        tester,
        const LocketCountdownRing(progress: 0.5, label: '15'),
      );
      await tester.pumpAndSettle();
      await pumpSimple(
        tester,
        const LocketCountdownRing(progress: 0.25, label: '8'),
      );
      // Halfway through the 200 ms sweep the arc is between the
      // two tick values.
      await tester.pump(const Duration(milliseconds: 100));
      final mid = tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value!;
      expect(mid, greaterThan(0.25));
      expect(mid, lessThan(0.5));
      await tester.pumpAndSettle();
      final end = tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value!;
      expect(end, 0.25);
    });

    testWidgets('jumps straight to the tick with reduced motion',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(
              body: LocketCountdownRing(progress: 0.25, label: '8'),
            ),
          ),
        ),
      );
      await tester.pump();
      final indicator = tester.widget<CircularProgressIndicator>(
        find.byType(CircularProgressIndicator),
      );
      expect(indicator.value, 0.25);
    });
  });

  group('PIN keypad feedback (D-073)', () {
    testWidgets('a new error shakes without crashing and shows the text',
        (tester) async {
      await pumpSimple(
        tester,
        LocketPinKeypad(
          filledCount: 2,
          pinLength: 4,
          onDigit: (_) {},
          onBackspace: () {},
        ),
      );
      await tester.pumpAndSettle();
      await pumpSimple(
        tester,
        LocketPinKeypad(
          filledCount: 0,
          pinLength: 4,
          errorText: 'Wrong PIN',
          onDigit: (_) {},
          onBackspace: () {},
        ),
      );
      // The one-shot shake runs to completion.
      await tester.pumpAndSettle();
      expect(find.text('Wrong PIN'), findsOneWidget);
      // Dots animate their fill instead of snapping.
      expect(find.byType(AnimatedContainer), findsWidgets);
    });

    testWidgets('key presses still report the digit', (tester) async {
      var pressed = '';
      await pumpSimple(
        tester,
        LocketPinKeypad(
          filledCount: 0,
          pinLength: 4,
          onDigit: (d) => pressed = d,
          onBackspace: () {},
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('5'));
      expect(pressed, '5');
    });
  });

  group('press feedback does not swallow taps', () {
    testWidgets('a tappable card still calls onTap', (tester) async {
      var tapped = false;
      await pumpSimple(
        tester,
        LocketCard(
          onTap: () => tapped = true,
          child: const Text('tap me'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('tap me'));
      await tester.pumpAndSettle();
      expect(tapped, isTrue);
    });
  });
}

/// Plain integer formatting for count-up tests.
String plainFormat(double value) => '${value.round()}';
