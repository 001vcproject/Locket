/// WCAG 2.1 contrast helpers for the Locket Design System (R-075).
///
/// The token values in [LocketColors] were chosen so every text pair
/// this file can measure clears 4.5:1; the design-system tests assert
/// that property directly instead of trusting the choice by eye.
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// WCAG 2.1 relative luminance of an opaque colour, 0.0 (black) to
/// 1.0 (white).
double relativeLuminance(Color color) {
  double linear(double channel) {
    return channel <= 0.04045
        ? channel / 12.92
        : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  }

  return 0.2126 * linear(color.r) +
      0.7152 * linear(color.g) +
      0.0722 * linear(color.b);
}

/// WCAG 2.1 contrast ratio between two opaque colours, 1.0 (identical)
/// to 21.0 (black on white). Normal text needs 4.5:1; large text and
/// graphics need 3:1.
double contrastRatio(Color a, Color b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

/// True when [foreground] on [background] meets the WCAG AA bar for
/// normal text (4.5:1).
bool meetsTextContrast(Color foreground, Color background) {
  return contrastRatio(foreground, background) >= 4.5;
}

/// True when [foreground] on [background] meets the WCAG AA bar for
/// large text and graphics (3:1).
bool meetsLargeTextContrast(Color foreground, Color background) {
  return contrastRatio(foreground, background) >= 3.0;
}
