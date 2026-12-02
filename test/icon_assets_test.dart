import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// App icon assets (R-066): the launcher icons are generated from
// assets/brand/locket-logo.svg by tools/generate_icons.py. These tests
// only assert the expected files exist at the expected paths, so a
// missing or misplaced icon is caught before a release build.
void main() {
  const densities = ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi'];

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

  test('icon generator script exists', () {
    expect(File('tools/generate_icons.py').existsSync(), isTrue);
  });
}
