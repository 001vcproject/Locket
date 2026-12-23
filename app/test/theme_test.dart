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
}
