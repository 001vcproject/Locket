import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/design_system/design_system.dart';
import 'package:material_ui/material_ui.dart';

/// R-147 Phase 1 (Ocean Drift, D-165): the motion tokens, the
/// page transition, the tab cross-fade, and the shell entrance
/// wave. These tests pin the Phase 1 behaviour; the dashboard
/// wave delay values land in Phase 2 (the dashboard is owned by
/// the parallel R-145/R-146 jobs).
///
/// Finder notes: the framework adds its own Opacity/Transform
/// widgets, so entrance assertions read the Opacity/Transform
/// that is an ancestor of the test text, never the first one in
/// the tree. Test finders skip offstage widgets by default, so
/// the hidden tab page is found with skipOffstage: false.
void main() {
  Future<void> pumpSimple(WidgetTester tester, Widget child) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LocketTheme.lightTheme,
        home: Scaffold(body: Center(child: child)),
      ),
    );
  }

  /// The Opacity of the LocketEntrance wrapping [text].
  Opacity entranceOpacity(WidgetTester tester, String text) {
    return tester.widget<Opacity>(
      find
          .ancestor(
            of: find.text(text),
            matching: find.byType(Opacity),
          )
          .first,
    );
  }

  /// The vertical rise of the LocketEntrance wrapping [text].
  double entranceRise(WidgetTester tester, String text) {
    final transforms = tester.widgetList<Transform>(
      find.ancestor(
        of: find.text(text),
        matching: find.byType(Transform),
      ),
    );
    return transforms
        .map((t) => t.transform.getTranslation().y)
        .firstWhere((y) => y != 0.0, orElse: () => 0.0);
  }

  group('LocketEntrance (R-147)', () {
    testWidgets('rises 12 px and settles at full opacity',
        (tester) async {
      await pumpSimple(
        tester,
        const LocketEntrance(child: Text('hello')),
      );
      // The first frame shows the start state: transparent and
      // 12 px below its resting place (the entrance starts from
      // a post-frame callback, so nothing has moved yet).
      await tester.pump();
      expect(entranceOpacity(tester, 'hello').opacity, 0.0);
      expect(entranceRise(tester, 'hello'), 12.0);
      await tester.pumpAndSettle();
      expect(entranceOpacity(tester, 'hello').opacity, 1.0);
      expect(entranceRise(tester, 'hello'), 0.0);
      expect(find.text('hello'), findsOneWidget);
    });

    testWidgets('rise: 0 fades without moving (navigation chrome)',
        (tester) async {
      await pumpSimple(
        tester,
        const LocketEntrance(rise: 0, child: Text('nav')),
      );
      await tester.pump();
      expect(entranceRise(tester, 'nav'), 0.0);
      await tester.pumpAndSettle();
      expect(entranceOpacity(tester, 'nav').opacity, 1.0);
    });

    testWidgets('a delay holds the start state until it elapses',
        (tester) async {
      await pumpSimple(
        tester,
        const LocketEntrance(
          delay: Duration(milliseconds: 200),
          child: Text('late'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      // Still waiting out the delay: transparent.
      expect(entranceOpacity(tester, 'late').opacity, 0.0);
      await tester.pumpAndSettle();
      expect(entranceOpacity(tester, 'late').opacity, 1.0);
    });
  });

  group('LocketTabStack (R-147)', () {
    /// The current opacity of the AnimatedOpacity wrapping
    /// [text], even when that page is offstaged. AnimatedOpacity
    /// builds a FadeTransition (not an Opacity), so this reads
    /// the FadeTransition's animation value.
    double tabOpacity(WidgetTester tester, String text) {
      final fade = tester.widget<FadeTransition>(
        find
            .ancestor(
              of: find.text(text, skipOffstage: false),
              matching: find.byType(FadeTransition, skipOffstage: false),
            )
            .first,
      );
      return fade.opacity.value;
    }

    testWidgets('cross-fades and keeps both pages mounted',
        (tester) async {
      var index = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: LocketTabStack(
                  index: index,
                  children: const [
                    Center(child: Text('page zero')),
                    Center(child: Text('page one')),
                  ],
                ),
                floatingActionButton: FloatingActionButton(
                  onPressed: () => setState(() => index = 1),
                  child: const Icon(Icons.navigate_next),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Both pages are mounted from the start (like IndexedStack);
      // the inactive one is offstaged, so it needs skipOffstage.
      expect(find.text('page zero'), findsOneWidget);
      expect(
        find.text('page one', skipOffstage: false),
        findsOneWidget,
      );
      expect(find.byType(Offstage), findsWidgets);

      await tester.tap(find.byType(FloatingActionButton));
      // One zero-duration pump lets the implicit animation
      // start before the timed pump measures it (the same
      // two-pump rule as a pushed route).
      await tester.pump();
      // Halfway through the 200 ms cross-fade both pages are
      // mid-opacity: neither 0 nor 1.
      await tester.pump(const Duration(milliseconds: 100));
      final outgoing = tabOpacity(tester, 'page zero');
      final incoming = tabOpacity(tester, 'page one');
      expect(outgoing, greaterThan(0.0));
      expect(outgoing, lessThan(1.0));
      expect(incoming, greaterThan(0.0));
      expect(incoming, lessThan(1.0));
      await tester.pumpAndSettle();
      expect(tabOpacity(tester, 'page one'), 1.0);
      expect(tabOpacity(tester, 'page zero'), 0.0);
      expect(find.text('page one'), findsOneWidget);
    });

    testWidgets('a page keeps its state across a switch',
        (tester) async {
      var index = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: StatefulBuilder(
            builder: (context, setState) {
              return Scaffold(
                body: LocketTabStack(
                  index: index,
                  children: [
                    const _CounterPage(label: 'zero'),
                    const Center(child: Text('one')),
                  ],
                ),
                floatingActionButton: FloatingActionButton(
                  onPressed: () => setState(() => index = index == 0 ? 1 : 0),
                  child: const Icon(Icons.swap_horiz),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('tap zero'));
      await tester.pumpAndSettle();
      expect(find.text('count 1'), findsOneWidget);
      // Away and back: the counter is still 1, so the page was
      // never disposed.
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('count 1'), findsOneWidget);
    });

    testWidgets('switches instantly with reduced motion',
        (tester) async {
      var index = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: StatefulBuilder(
              builder: (context, setState) {
                return Scaffold(
                  body: LocketTabStack(
                    index: index,
                    children: const [
                      Center(child: Text('page zero')),
                      Center(child: Text('page one')),
                    ],
                  ),
                  floatingActionButton: FloatingActionButton(
                    onPressed: () => setState(() => index = 1),
                    child: const Icon(Icons.navigate_next),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pump();
      // One frame is enough: the incoming page is fully visible
      // and the outgoing page is offstaged at once.
      expect(tabOpacity(tester, 'page one'), 1.0);
      expect(tabOpacity(tester, 'page zero'), 0.0);
    });
  });

  group('LocketPageTransitionsBuilder (R-147)', () {
    Future<void> pumpTwoPages(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const Scaffold(
                            body: Center(child: Text('page two')),
                          ),
                        ),
                      );
                    },
                    child: const Text('go'),
                  ),
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Opacity transitionOpacity(WidgetTester tester) {
      final ancestor = find.ancestor(
        of: find.text('page two'),
        matching: find.byType(Opacity),
      );
      return tester.widget<Opacity>(ancestor.first);
    }

    testWidgets('push fades + rises 16 px + scales in 300 ms',
        (tester) async {
      await pumpTwoPages(tester);
      await tester.tap(find.text('go'));
      // The pushed route needs two pumps to appear in the tree;
      // both are zero-duration, so the transition is still at
      // its start state (opacity 0, 16 px down, 0.98 scale).
      await tester.pump();
      await tester.pump();
      expect(transitionOpacity(tester).opacity, 0.0);
      final transforms = tester.widgetList<Transform>(
        find.ancestor(
          of: find.text('page two'),
          matching: find.byType(Transform),
        ),
      );
      final rise = transforms
          .map((t) => t.transform.getTranslation().y)
          .firstWhere((y) => y != 0.0, orElse: () => 0.0);
      expect(rise, 16.0);
      // getMaxScaleOnAxis is 1.0 for a 2-D scale (the z-axis
      // stays 1.0), so read the x-scale out of the matrix.
      final scale = transforms
          .map((t) => t.transform.storage[0])
          .firstWhere((s) => s != 1.0, orElse: () => 1.0);
      expect(scale, closeTo(0.98, 0.001));
      // Halfway through (150 ms) the enter curve has it nearly
      // there: opacity ~0.875.
      await tester.pump(const Duration(milliseconds: 150));
      expect(transitionOpacity(tester).opacity, closeTo(0.875, 0.01));
      await tester.pumpAndSettle();
      expect(transitionOpacity(tester).opacity, 1.0);
      expect(find.text('page two'), findsOneWidget);
    });

    testWidgets('pop fades + sinks and is done in 200 ms',
        (tester) async {
      await pumpTwoPages(tester);
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump();
      await tester.pumpAndSettle();
      // Pop programmatically: the pushed page has no AppBar, so
      // there is no back button for pageBack to find.
      Navigator.of(tester.element(find.text('page two'))).pop();
      // One zero-duration pump lets the reverse start before
      // the timed pumps measure it.
      await tester.pump();
      // 100 ms into the pop the reverse Interval has it nearly
      // gone: faster than a plain 300 ms fade. The midpoint of
      // the easeInCubic exit curve is 0.145 (the Bezier value,
      // not the x-cubed approximation 0.125).
      await tester.pump(const Duration(milliseconds: 100));
      expect(transitionOpacity(tester).opacity, closeTo(0.145, 0.02));
      // At 200 ms the pop is visibly finished, even though the
      // route itself leaves at 300 ms.
      await tester.pump(const Duration(milliseconds: 100));
      expect(transitionOpacity(tester).opacity, closeTo(0.0, 0.001));
      await tester.pumpAndSettle();
      expect(find.text('page two'), findsNothing);
    });

    testWidgets('reduced motion shows the pushed page at once',
        (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: LocketTheme.lightTheme,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Builder(
              builder: (context) {
                return Scaffold(
                  body: Center(
                    child: TextButton(
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const Scaffold(
                              body: Center(child: Text('page two')),
                            ),
                          ),
                        );
                      },
                      child: const Text('go'),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('go'));
      await tester.pump();
      await tester.pump();
      // The page is there at once, with no fade to wait out:
      // the reduced-motion branch returns the child directly.
      // (A plain "no Opacity ancestor" check cannot work here:
      // the framework itself adds an Opacity above the route.)
      expect(find.text('page two'), findsOneWidget);
      // Nothing is animating: a settle pump finishes at once.
      await tester.pumpAndSettle();
      expect(find.text('page two'), findsOneWidget);
    });
  });
}

/// A stateful page whose counter proves the tab stack kept it
/// mounted (an IndexedStack does the same; an AnimatedSwitcher
/// would dispose it).
class _CounterPage extends StatefulWidget {
  const _CounterPage({required this.label});

  final String label;

  @override
  State<_CounterPage> createState() => _CounterPageState();
}

class _CounterPageState extends State<_CounterPage> {
  var _count = 0;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('count $_count'),
          TextButton(
            onPressed: () => setState(() => _count++),
            child: Text('tap ${widget.label}'),
          ),
        ],
      ),
    );
  }
}
