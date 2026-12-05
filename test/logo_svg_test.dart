import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The L logo must render as the cream tile with the dark "L." mark
/// (R-108, O-01). The old file drew its fills through a CSS <style>
/// block, which flutter_svg skips, so the whole tile rendered as a
/// solid black square on the owner's phone and in the harness. The
/// fix inlines the fills; this test renders the file and checks the
/// actual pixels, so the black square can never come back silently.
///
/// The test surface is sized to exactly 200x200 so the logo fills
/// the frame and image pixel (x, y) maps to viewBox (x*10, y*10).
/// Sample points are well inside their shapes: (30, 100) is inside
/// the cream tile and far from the L mark (the tile is a rounded
/// rect inset by 63 units, so the corners are transparent); (50,
/// 100) is inside the vertical bar of the L; (144, 129) is the
/// centre of the dot. A small tolerance absorbs anti-aliasing.
void main() {
  testWidgets('logo renders cream tile with dark L mark', (tester) async {
    tester.view.physicalSize = const Size(200, 200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: RepaintBoundary(
          key: const ValueKey('logo-capture'),
          child: SvgPicture.asset('assets/brand/locket-logo.svg'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // The SVG picture loads through real async work, which
    // pumpAndSettle can outrun: without this delay the capture
    // below sees the frame before the picture painted.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();

    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('logo-capture')),
    );
    // toImage() waits on the real engine rasterizer, so it must run
    // outside the test's fake-async zone or it never returns.
    final capture = await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 1.0);
      final bytes = await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      return (width: image.width, data: bytes!.buffer.asUint8List());
    });
    expect(capture, isNotNull);
    final data = capture!.data;

    Color pixel(int x, int y) {
      final offset = (y * capture.width + x) * 4;
      return Color.fromARGB(
        data[offset + 3],
        data[offset],
        data[offset + 1],
        data[offset + 2],
      );
    }

    void expectNear(Color actual, Color expected, String what) {
      const tolerance = 12;
      expect(
        (actual.r - expected.r).abs() <= tolerance / 255 &&
            (actual.g - expected.g).abs() <= tolerance / 255 &&
            (actual.b - expected.b).abs() <= tolerance / 255,
        isTrue,
        reason: '$what: got $actual, expected $expected',
      );
    }

    const cream = Color(0xFFFEFBED);
    const dark = Color(0xFF343A40);
    expectNear(pixel(30, 100), cream, 'tile');
    expectNear(pixel(50, 100), dark, 'L mark');
    expectNear(pixel(144, 129), dark, 'dot');
  });
}
