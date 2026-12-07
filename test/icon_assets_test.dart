import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

// App icon assets (R-066, R-074): the launcher icons are generated from
// assets/brand/locket-logo.svg by tools/generate_icons.py. These tests
// only assert the expected files exist at the expected paths, plus the
// no-crop geometry of the generated PNGs, so a missing, misplaced or
// cropped icon is caught before a release build.
//
// No-crop geometry (R-074): the full artwork — the cream rounded
// square with the L mark and dot inside it — is scaled by 0.65237 so
// the square fits inside the central 66dp safe zone of the 108dp
// adaptive layer (61.11% of the canvas), with transparent padding
// around it. On the xxxhdpi foreground (432px) the cream square
// therefore spans x/y 84..347; on the xxxhdpi legacy icon (192px)
// it spans roughly x/y 37..154. The corners of the PNGs are
// transparent and the square's own rounded corners are visible,
// which is what proves no launcher mask can cut them off. The old
// (R-066) foreground had no cream pixels at all — only the L mark
// and dot on transparency — so the cream assertions below are also
// the regression guard for the old mark-only geometry.
void main() {
  const densities = ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi'];

  // Brand colours from the logo SVG, as (red, green, blue) triples.
  const cream = (254, 251, 237); // #FEFBED
  const dark = (52, 58, 64); // #343A40

  test('brand logo source SVG exists', () {
    expect(File('assets/brand/locket-logo.svg').existsSync(), isTrue);
  });

  test('legacy Android launcher icons exist for every density', () {
    for (final density in densities) {
      final file = File(
        'android/app/src/main/res/mipmap-$density/ic_launcher.png',
      );
      expect(file.existsSync(), isTrue, reason: file.path);
    }
  });

  test('adaptive icon foregrounds exist for every density', () {
    for (final density in densities) {
      final file = File(
        'android/app/src/main/res/mipmap-$density/ic_launcher_foreground.png',
      );
      expect(file.existsSync(), isTrue, reason: file.path);
    }
  });

  test('adaptive icon XML files and background colour exist', () {
    expect(
      File(
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        'android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        'android/app/src/main/res/values/ic_launcher_background.xml',
      ).existsSync(),
      isTrue,
    );
  });

  test('Windows app icon exists', () {
    expect(
      File('windows/runner/resources/app_icon.ico').existsSync(),
      isTrue,
    );
  });

  test('Windows app icon holds the four expected sizes', () {
    final bytes = File(
      'windows/runner/resources/app_icon.ico',
    ).readAsBytesSync();
    // ICO header: reserved 0, type 1 (icon), image count.
    expect(bytes.length, greaterThan(16));
    expect(bytes.sublist(0, 4), [0, 0, 1, 0]);
    expect(bytes[4], 4, reason: 'ICO must hold 16, 32, 48 and 256 px');
    expect(bytes[5], 0);
    // One 16-byte directory entry per image; byte 0 is the width,
    // with 0 meaning 256 px.
    final widths = <int>[
      for (var i = 0; i < 4; i++) bytes[6 + i * 16],
    ];
    expect(widths, [16, 32, 48, 0]);
  });

  test('notification small icon is a white-on-transparent drawable', () {
    // Owner request 2026-12-07: the notification icon must be the
    // app icon. Android renders the small icon from the alpha
    // channel only, so the full-colour launcher PNG would show as a
    // solid white box; the L mark + dot from the logo are therefore
    // kept as a white vector drawable with no cream square.
    final file = File(
      'android/app/src/main/res/drawable/ic_notification.xml',
    );
    expect(file.existsSync(), isTrue, reason: file.path);
    final xml = file.readAsStringSync();
    expect(xml.contains('android:width="24dp"'), isTrue);
    expect(xml.contains('android:viewportWidth="2000"'), isTrue);
    // Only white fills; no cream square, no dark mark.
    expect(xml.contains('#FFFFFF'), isTrue);
    expect(xml.toUpperCase().contains('#FEFBED'), isFalse);
    expect(xml.toUpperCase().contains('#343A40'), isFalse);
    // The L path from the logo SVG and the dot (as two arcs).
    expect(xml.contains('M1205.48,1319.45'), isTrue);
    expect(xml.contains('M1320.87,1292.07'), isTrue);
    // The service must use the drawable, not the launcher icon.
    final service = File(
      'lib/features/notifications/notification_service.dart',
    ).readAsStringSync();
    expect(service.contains('@drawable/ic_notification'), isTrue);
    expect(service.contains('@mipmap/ic_launcher'), isFalse);
  });

  test('icon generator script exists', () {
    expect(File('tools/generate_icons.py').existsSync(), isTrue);
  });

  test('icon generator uses the no-crop artwork, not the old mark-only one', () {
    final script = File('tools/generate_icons.py').readAsStringSync();
    expect(script.contains('nocrop_svg'), isTrue);
    expect(script.contains('SQUARE_SIZE'), isTrue);
    expect(script.contains('0.65237'), isTrue);
    // The old R-066 script scaled only the L mark + dot and stripped
    // the rounded-square rect out of the foreground.
    expect(script.contains('MARK_MIN_X'), isFalse);
    expect(script.contains('without_rect'), isFalse);
  });

  test('adaptive foreground shows the full rounded square, uncropped', () async {
    final image = await _loadPng(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png',
    );
    expect(image.width, 432);
    expect(image.height, 432);
    final pixels = _Pixels(await _rgba(image));

    // Transparent padding in every corner: the square never bleeds
    // to the edge of the layer.
    for (final corner in [(0, 0), (431, 0), (0, 431), (431, 431)]) {
      expect(pixels.alpha(corner.$1, corner.$2), 0, reason: '$corner');
    }
    // Just outside the square's rounded top-left corner: transparent.
    // A full-bleed cream field would be opaque here.
    expect(pixels.alpha(90, 90), 0);
    // Just outside the square's left edge, and on it: the square
    // starts at 84 px (61.11% of 432, centred).
    expect(pixels.alpha(80, 216), 0);
    expect(pixels.colour(84, 216), cream);
    // Inside the square near its top edge and near its top-left
    // corner: cream, so the rounded square itself is visible.
    expect(pixels.colour(216, 90), cream);
    expect(pixels.colour(150, 100), cream);
    // The dark L mark is present inside the square.
    expect(pixels.colour(146, 174), dark);
    // The old mark-only foreground had no cream pixels at all; the
    // new one is mostly the cream square.
    final bounds = pixels.creamBounds(cream);
    expect(bounds.$1, inInclusiveRange(82, 86), reason: 'cream min x');
    expect(bounds.$2, inInclusiveRange(345, 349), reason: 'cream max x');
    expect(bounds.$3, inInclusiveRange(82, 86), reason: 'cream min y');
    expect(bounds.$4, inInclusiveRange(345, 349), reason: 'cream max y');
  });

  test('legacy launcher icon shows the full rounded square, uncropped', () async {
    final image = await _loadPng(
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
    );
    expect(image.width, 192);
    expect(image.height, 192);
    final pixels = _Pixels(await _rgba(image));

    for (final corner in [(0, 0), (191, 0), (0, 191), (191, 191)]) {
      expect(pixels.alpha(corner.$1, corner.$2), 0, reason: '$corner');
    }
    expect(pixels.alpha(20, 20), 0);
    expect(pixels.alpha(35, 96), 0);
    expect(pixels.colour(40, 96), cream);
    expect(pixels.colour(96, 40), cream);
    expect(pixels.colour(96, 150), cream);
    expect(pixels.colour(64, 77), dark);
    expect(pixels.colour(96, 96), cream);
    final bounds = pixels.creamBounds(cream);
    expect(bounds.$1, inInclusiveRange(35, 41), reason: 'cream min x');
    expect(bounds.$2, inInclusiveRange(151, 157), reason: 'cream max x');
    expect(bounds.$3, inInclusiveRange(35, 41), reason: 'cream min y');
    expect(bounds.$4, inInclusiveRange(151, 157), reason: 'cream max y');
  });
}

Future<ui.Image> _loadPng(String path) async {
  final bytes = File(path).readAsBytesSync();
  final codec = await ui.instantiateImageCodec(bytes);
  return (await codec.getNextFrame()).image;
}

Future<Uint8List> _rgba(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return data!.buffer.asUint8List();
}

/// Raw RGBA pixel access for a decoded PNG.
class _Pixels {
  _Pixels(this.bytes);

  final Uint8List bytes;

  // The image is square; the side length follows from the byte count.
  int get _side {
    var side = 0;
    while ((side + 1) * (side + 1) * 4 <= bytes.length) {
      side++;
    }
    return side;
  }

  int _offset(int x, int y) => (y * _side + x) * 4;

  int alpha(int x, int y) => bytes[_offset(x, y) + 3];

  (int, int, int) colour(int x, int y) {
    final offset = _offset(x, y);
    return (bytes[offset], bytes[offset + 1], bytes[offset + 2]);
  }

  /// (min x, max x, min y, max y) of the opaque pixels of [colour].
  (int, int, int, int) creamBounds((int, int, int) colour) {
    var minX = _side;
    var maxX = -1;
    var minY = _side;
    var maxY = -1;
    for (var y = 0; y < _side; y++) {
      for (var x = 0; x < _side; x++) {
        final offset = _offset(x, y);
        if (bytes[offset + 3] == 255 &&
            bytes[offset] == colour.$1 &&
            bytes[offset + 1] == colour.$2 &&
            bytes[offset + 2] == colour.$3) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    return (minX, maxX, minY, maxY);
  }
}
