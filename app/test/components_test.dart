import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:locket/core/sample_settings.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/ui/components.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void _ignore(int _) {}

Widget wrap(Widget child) => MaterialApp(
  locale: const Locale('fa', 'IR'),
  supportedLocales: const [Locale('fa', 'IR')],
  localizationsDelegates: GlobalMaterialLocalizations.delegates,
  home: Scaffold(body: child),
);

void main() {
  testWidgets('tab bar shows five tabs and reports selection', (t) async {
    var selected = -1;
    await t.pumpWidget(
      wrap(
        LocketTabBar(
          selectedIndex: 0,
          onSelected: (i) => selected = i,
          items: const [
            LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
            LocketTabItem(
              Icons.account_balance_wallet_outlined,
              Icons.account_balance_wallet,
              'حساب‌ها',
            ),
            LocketTabItem(Icons.note_alt_outlined, Icons.note_alt, 'دفترچه'),
            LocketTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
            LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
          ],
        ),
      ),
    );
    for (final label in ['خانه', 'حساب‌ها', 'دفترچه', 'گاوصندوق', 'بیشتر']) {
      expect(find.text(label), findsOneWidget);
    }
    await t.tap(find.text('گاوصندوق'));
    expect(selected, 3);
  });

  testWidgets('buttons: primary tap, loading blocks, disabled blocks', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(
      wrap(
        Column(
          children: [
            LocketButton(label: 'ذخیره', onPressed: () => taps++),
            LocketButton(
              label: 'در حال ثبت',
              loading: true,
              onPressed: () => taps++,
            ),
            const LocketButton(label: 'غیرفعال', onPressed: null),
          ],
        ),
      ),
    );
    await t.tap(find.text('ذخیره'));
    await t.tap(find.byType(CircularProgressIndicator));
    expect(taps, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('empty and error states with retry', (t) async {
    var retries = 0;
    await t.pumpWidget(
      wrap(
        Column(
          children: [
            const LocketEmptyState(
              icon: Icons.note_alt_outlined,
              message: 'هنوز یادداشتی نیست.',
            ),
            LocketErrorState(onRetry: () => retries++),
          ],
        ),
      ),
    );
    expect(find.text('هنوز یادداشتی نیست.'), findsOneWidget);
    await t.tap(find.text('دوباره تلاش کنید'));
    expect(retries, 1);
  });

  testWidgets('sheet opens with grabber and content', (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      wrap(
        Builder(
          builder: (context) => LocketButton(
            label: 'باز کردن',
            onPressed: () =>
                showLocketSheet(context, child: const Text('محتوای شیت')),
          ),
        ),
      ),
    );
    await t.tap(find.text('باز کردن'));
    await t.pumpAndSettle();
    expect(find.text('محتوای شیت'), findsOneWidget);
    // Sheet spans the full width, not a shrink-wrapped pill (audit).
    expect(t.getSize(find.byType(GlassSurface)).width, 390);
  });

  testWidgets('tab bar does not overflow at 200% text scale', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 2.0;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      wrap(
        const LocketTabBar(
          selectedIndex: 0,
          onSelected: _ignore,
          items: [
            LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
            LocketTabItem(
              Icons.account_balance_wallet_outlined,
              Icons.account_balance_wallet,
              'حساب‌ها',
            ),
            LocketTabItem(Icons.note_alt_outlined, Icons.note_alt, 'دفترچه'),
            LocketTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
            LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
          ],
        ),
      ),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('audit: icon buttons are 48 and long button grows at 200%', (
    t,
  ) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: locketTheme(),
        locale: const Locale('fa', 'IR'),
        supportedLocales: const [Locale('fa', 'IR')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              IconButton(
                tooltip: 'جست‌وجو',
                icon: const Icon(Icons.search),
                onPressed: () {},
              ),
              LocketButton(
                label: 'ثبت دسته‌بندی تراکنش بانکی',
                onPressed: () {},
              ),
              LocketErrorState(onRetry: () {}),
            ],
          ),
        ),
      ),
    );
    expect(t.takeException(), isNull);
    final iconSize = t.getSize(find.byTooltip('جست‌وجو'));
    expect(iconSize.width, greaterThanOrEqualTo(48));
    expect(iconSize.height, greaterThanOrEqualTo(48));
    // Label wraps instead of clipping: the button grows past 52.
    expect(t.getSize(find.byType(LocketButton).first).height, greaterThan(52));
    // Empty-state action is full width within its padding (358 - 48),
    // not shrink-wrapped to the label.
    expect(t.getSize(find.byType(LocketButton).last).width, 310);
  });

  testWidgets('audit: tappable card is a button, tab label not duplicated', (
    t,
  ) async {
    final handle = t.ensureSemantics();
    await t.pumpWidget(
      wrap(
        Column(
          children: [
            LocketCard(onTap: () {}, child: const Text('کارت نمونه')),
            const LocketTabBar(
              selectedIndex: 3,
              onSelected: _ignore,
              items: [
                LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
                LocketTabItem(
                  Icons.account_balance_wallet_outlined,
                  Icons.account_balance_wallet,
                  'حساب‌ها',
                ),
                LocketTabItem(
                  Icons.note_alt_outlined,
                  Icons.note_alt,
                  'دفترچه',
                ),
                LocketTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
                LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
              ],
            ),
          ],
        ),
      ),
    );
    final card = t.getSemantics(find.text('کارت نمونه'));
    expect(card.label, 'کارت نمونه');
    expect(card.getSemanticsData().flagsCollection.isButton, isTrue);
    final tab = t.getSemantics(find.text('گاوصندوق'));
    expect(tab.label, 'گاوصندوق');
    expect(tab.getSemanticsData().flagsCollection.isButton, isTrue);
    handle.dispose();
  });

  testWidgets('audit: tab labels fit a 320dp bar at 200% text', (t) async {
    t.view.physicalSize = const Size(320, 568);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(
      wrap(
        const LocketTabBar(
          selectedIndex: 0,
          onSelected: _ignore,
          items: [
            LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
            LocketTabItem(
              Icons.account_balance_wallet_outlined,
              Icons.account_balance_wallet,
              'حساب‌ها',
            ),
            LocketTabItem(Icons.note_alt_outlined, Icons.note_alt, 'دفترچه'),
            LocketTabItem(Icons.lock_outline, Icons.lock, 'گاوصندوق'),
            LocketTabItem(Icons.more_horiz, Icons.more_horiz, 'بیشتر'),
          ],
        ),
      ),
    );
    expect(t.takeException(), isNull);
    // Full word scaled down inside its cell, not clipped mid-word.
    expect(t.getRect(find.text('گاوصندوق')).width, lessThanOrEqualTo(52));
    expect(t.getRect(find.text('حساب‌ها')).width, lessThanOrEqualTo(52));
  });

  testWidgets('card renders child and handles tap', (t) async {
    var tapped = false;
    await t.pumpWidget(
      wrap(LocketCard(onTap: () => tapped = true, child: const Text('کارت'))),
    );
    await t.tap(find.text('کارت'));
    expect(tapped, isTrue);
  });

  testWidgets('audit: reduce transparency makes glass opaque', (t) async {
    sampleReduceTransparency.value = false;
    addTearDown(() => sampleReduceTransparency.value = false);
    await t.pumpWidget(wrap(const GlassSurface(child: Text('شیشه'))));
    expect(find.byType(BackdropFilter), findsOneWidget);
    sampleReduceTransparency.value = true;
    await t.pumpAndSettle();
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('audit: sheet caps at 560 on wide windows', (t) async {
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      wrap(
        Builder(
          builder: (context) => LocketButton(
            label: 'باز کردن',
            onPressed: () =>
                showLocketSheet(context, child: const Text('محتوای شیت')),
          ),
        ),
      ),
    );
    await t.tap(find.text('باز کردن'));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(GlassSurface)).width, lessThanOrEqualTo(560));
  });

  testWidgets('audit: system high contrast makes glass opaque', (t) async {
    sampleReduceTransparency.value = false;
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(highContrast: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await t.pumpWidget(wrap(const GlassSurface(child: Text('شیشه'))));
    // Design system 11.2: highContrast selects the solid tier.
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('audit: keyboard focus shows a visible ring', (t) async {
    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    await t.pumpWidget(
      wrap(LocketCard(onTap: () {}, child: const Text('کارت نمونه'))),
    );
    bool ringVisible() => t
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .any(
          (d) =>
              d.decoration is BoxDecoration &&
              (d.decoration as BoxDecoration).border?.top.color ==
                  LocketColors.accent,
        );
    expect(ringVisible(), isFalse);
    await t.sendKeyEvent(LogicalKeyboardKey.tab);
    await t.pump();
    // Tab frames were pixel-identical to rest before (audit).
    expect(ringVisible(), isTrue);
  });
}
