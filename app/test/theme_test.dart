import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:locket/core/theme.dart';

void main() {
  test('theme is light-only with bundled Vazirmatn font (R-004, R-050)', () {
    final theme = locketTheme();
    expect(theme.brightness, Brightness.light);
    expect(theme.textTheme.bodyMedium?.fontFamily, 'Vazirmatn');
    expect(theme.scaffoldBackgroundColor, LocketColors.canvas);
  });

  test('audit: app bar on canvas, 48 icon targets, visible off switch', () {
    final theme = locketTheme();
    expect(theme.appBarTheme.backgroundColor, LocketColors.canvas);
    expect(theme.appBarTheme.centerTitle, isFalse);
    final minSize = theme.iconButtonTheme.style?.minimumSize?.resolve({});
    expect(minSize, const Size(48, 48));
    final offTrack = theme.switchTheme.trackColor?.resolve({});
    expect(offTrack, isNot(LocketColors.sunken));
    final selectedSegment = theme.segmentedButtonTheme.style?.backgroundColor
        ?.resolve({WidgetState.selected});
    expect(selectedSegment, LocketColors.surface);
  });

  test('audit: focus and hover overlays are visible accent tints', () {
    final theme = locketTheme();
    expect(theme.focusColor, isNot(Colors.transparent));
    expect(theme.focusColor.a, greaterThan(0.1));
    expect(theme.hoverColor.a, greaterThan(0.04));
    final iconOverlay = theme.iconButtonTheme.style?.overlayColor?.resolve({
      WidgetState.focused,
    });
    expect(iconOverlay, isNotNull);
    expect(iconOverlay!.a, greaterThan(0.1));
  });
}
