import 'package:flutter_test/flutter_test.dart';
import 'package:locket/ui/components.dart';
import 'package:locket/ui/motion.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
  home: Builder(
    builder: (context) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: reduceMotion),
      child: Scaffold(body: Center(child: child)),
    ),
  ),
);

void main() {
  testWidgets('press scale dips under finger and springs back', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      _host(
        LocketPressScale(
          child: FilledButton(
            onPressed: () => taps++,
            child: const Text('بزن'),
          ),
        ),
      ),
    );
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('بزن')),
    );
    await tester.pump(const Duration(milliseconds: 130));
    final scale = tester.widget<AnimatedScale>(find.byType(AnimatedScale));
    expect(scale.scale, 0.97);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, 1);
    expect(tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
  });

  testWidgets('reduce motion: press scale and entrance are instant', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const LocketEntrance(index: 3, child: Text('ردیف')),
        reduceMotion: true,
      ),
    );
    // No TweenAnimationBuilder at all: the row is simply there.
    expect(find.byType(TweenAnimationBuilder<double>), findsNothing);
    expect(find.text('ردیف'), findsOneWidget);

    await tester.pumpWidget(
      _host(
        LocketPressScale(
          child: FilledButton(onPressed: () {}, child: const Text('بزن')),
        ),
        reduceMotion: true,
      ),
    );
    expect(find.byType(AnimatedScale), findsNothing);
  });

  testWidgets('entrance fades and rises to rest', (tester) async {
    await tester.pumpWidget(
      _host(const LocketEntrance(index: 1, child: Text('ردیف'))),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    final opacity = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(opacity.opacity, lessThan(1));
    await tester.pumpAndSettle();
    final settled = tester.widget<Opacity>(find.byType(Opacity).first);
    expect(settled.opacity, 1);
  });

  testWidgets('tab pill glides to the selected tab', (tester) async {
    Widget bar(int selected) => MaterialApp(
      home: Scaffold(
        bottomNavigationBar: LocketTabBar(
          items: const [
            LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
            LocketTabItem(Icons.wallet_outlined, Icons.wallet, 'حساب‌ها'),
            LocketTabItem(Icons.note_outlined, Icons.note, 'دفترچه'),
            LocketTabItem(Icons.lock_outlined, Icons.lock, 'گاوصندوق'),
            LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
          ],
          selectedIndex: selected,
          onSelected: (_) {},
        ),
      ),
    );
    await tester.pumpWidget(bar(0));
    final before = tester
        .widget<AnimatedPositionedDirectional>(
          find.byType(AnimatedPositionedDirectional),
        )
        .start;
    await tester.pumpWidget(bar(3));
    final after = tester
        .widget<AnimatedPositionedDirectional>(
          find.byType(AnimatedPositionedDirectional),
        )
        .start;
    expect(after, greaterThan(before!));
    await tester.pumpAndSettle();
  });

  testWidgets('balance counts to the new value, hidden never animates', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const TomanText(1000000)));
    await tester.pumpAndSettle();
    expect(find.textContaining('۱۰۰٬۰۰۰'), findsOneWidget);
    await tester.pumpWidget(_host(const TomanText(2000000)));
    await tester.pump(const Duration(milliseconds: 120));
    // Mid-count: not yet the final figure.
    expect(find.textContaining('۲۰۰٬۰۰۰'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.textContaining('۲۰۰٬۰۰۰'), findsOneWidget);

    await tester.pumpWidget(_host(const TomanText(2000000, hidden: true)));
    await tester.pump();
    expect(find.textContaining('••••••'), findsOneWidget);
    expect(find.byType(TweenAnimationBuilder<int>), findsNothing);
  });

  testWidgets('sheet rises with the spring animation style', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              onPressed: () =>
                  showLocketSheet<void>(context, child: const Text('برگه')),
              child: const Text('باز کن'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('باز کن'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('برگه'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('برگه'), findsOneWidget);
  });
}
