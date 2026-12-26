// Frame-sequence audit harness (R-087). Inert unless
// LOCKET_CAPTURE_DIR is set; renders motion at 390x844 and
// writes PNG frames there. Widget rendering, not a real phone.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme.dart';
import 'package:locket/ui/components.dart';
import 'package:locket/ui/motion.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  final dir = Platform.environment['LOCKET_CAPTURE_DIR'];
  testWidgets('motion frame capture', (tester) async {
    if (dir == null || dir.isEmpty) return;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final out = Directory(dir)..createSync(recursive: true);
    final boundaryKey = GlobalKey();
    var frame = 0;
    var checked = false;
    var tab = 0;

    Future<void> snap() async {
      await expectLater(
        find.byKey(boundaryKey),
        matchesGoldenFile(
          '${out.absolute.path}/${(frame++).toString().padLeft(3, '0')}.png',
        ),
      );
    }

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: locketTheme(),
        home: RepaintBoundary(
          key: boundaryKey,
          child: AmbientBackground(
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: StatefulBuilder(
                builder: (context, setState) => Scaffold(
                  backgroundColor: Colors.transparent,
                  body: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 40),
                        const Text(
                          'انیمیشن‌های لاکت',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 24),
                        LocketCard(
                          child: Row(
                            children: [
                              LocketAnimatedCheck(
                                value: checked,
                                onChanged: (v) =>
                                    setState(() => checked = v),
                              ),
                              const Text('مورد چک‌لیست'),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
                        LocketSwipeAction(
                          dismissKey: const ValueKey('capture-note'),
                          startAction: (
                            icon: Icons.push_pin,
                            label: 'سنجاق',
                            color: LocketColors.accent,
                            run: () {},
                          ),
                          endAction: (
                            icon: Icons.archive_outlined,
                            label: 'بایگانی',
                            color: LocketColors.warning,
                            run: () {},
                          ),
                          child: const LocketCard(
                            child: ListTile(title: Text('یادداشت نمونه')),
                          ),
                        ),
                        const SizedBox(height: 16),
                        const LocketCard(
                          child: TomanText(
                            123456780,
                            style: TextStyle(
                              fontSize: 28,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  bottomNavigationBar: LocketTabBar(
                    items: const [
                      LocketTabItem(Icons.home_outlined, Icons.home, 'خانه'),
                      LocketTabItem(Icons.account_balance_wallet_outlined, Icons.account_balance_wallet, 'حساب‌ها'),
                      LocketTabItem(Icons.note_alt_outlined, Icons.note_alt, 'دفترچه'),
                    ],
                    selectedIndex: tab,
                    onSelected: (i) => setState(() => tab = i),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await snap();
    // Check draw sequence.
    await tester.tap(find.byType(LocketAnimatedCheck));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await snap();
    }
    // Swipe reveal sequence (RTL: drag left reveals start action).
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('یادداشت نمونه')),
    );
    for (var i = 0; i < 6; i++) {
      await gesture.moveBy(const Offset(-28, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await snap();
    }
    await gesture.up();
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 80));
      await snap();
    }
    // Tab pill glide.
    await tester.tap(find.text('دفترچه'));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await snap();
    }
  });
}
