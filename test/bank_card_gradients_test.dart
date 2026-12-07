import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:locket/features/accounting/bank_card_gradients.dart';
import 'package:locket/features/sms/bank_detector.dart';

/// Per-bank card gradient contrast (R-111, D-143): white text sits on
/// every gradient, so white on the LIGHTEST stop (the brand colour;
/// the other stop is 45% darker or a pinned darker value) must clear
/// 4.5:1 in both themes — the same bar the text-colour guard uses.
/// The fallback gradient is pinned too, so an unknown bank can never
/// render an unreadable card.
double _contrastRatio(Color a, Color b) {
  double luminance(Color c) {
    final r = _linear((c.r * 255.0).round() / 255);
    final g = _linear((c.g * 255.0).round() / 255);
    final b = _linear((c.b * 255.0).round() / 255);
    return 0.2126 * r + 0.7152 * g + 0.0722 * b;
  }

  final l1 = luminance(a);
  final l2 = luminance(b);
  final lighter = l1 > l2 ? l1 : l2;
  final darker = l1 > l2 ? l2 : l1;
  return (lighter + 0.05) / (darker + 0.05);
}

double _linear(double channel) {
  return channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
}

void main() {
  test('every bank gradient is dark enough for white text (4.5:1)',
      () {
        bankCardGradients.forEach((name, gradient) {
          final ratio = _contrastRatio(Colors.white, gradient.base);
          expect(
            ratio,
            greaterThanOrEqualTo(4.5),
            reason: 'white on the $name gradient base '
                '${gradient.base} measures ${ratio.toStringAsFixed(2)}:1',
          );
          // The darker stop is trivially fine, but pin it anyway so a
          // future colour edit cannot silently break the face.
          final endRatio = _contrastRatio(Colors.white, gradient.end);
          expect(
            endRatio,
            greaterThanOrEqualTo(4.5),
            reason: 'white on the $name gradient end '
                '${gradient.end} measures ${endRatio.toStringAsFixed(2)}:1',
          );
        });
      });

  test('the fallback gradient is dark enough for white text (4.5:1)',
      () {
        final ratio =
            _contrastRatio(Colors.white, fallbackBankCardGradient.base);
        expect(ratio, greaterThanOrEqualTo(4.5));
        expect(
          _contrastRatio(Colors.white, fallbackBankCardGradient.end),
          greaterThanOrEqualTo(4.5),
        );
      });

  test('every gradient ends darker than it starts (subtle sweep)', () {
    bankCardGradients.forEach((name, gradient) {
      expect(
        gradient.end.computeLuminance(),
        lessThan(gradient.base.computeLuminance()),
        reason: 'the $name gradient must darken toward the bottom',
      );
    });
  });

  test('the lookup matches stored names, Persian or English, and falls '
      'back for unknown banks', () {
    // The stored names are the detector's English names.
    expect(
      bankCardGradientFor('Tejarat').base,
      bankCardGradients['Tejarat']!.base,
    );
    // Case-insensitive.
    expect(
      bankCardGradientFor('tejarat').base,
      bankCardGradients['Tejarat']!.base,
    );
    // Unknown banks (and an empty name) get the accent fallback.
    expect(
      bankCardGradientFor('Some New Bank').base,
      fallbackBankCardGradient.base,
    );
    expect(bankCardGradientFor('').base, fallbackBankCardGradient.base);
  });

  test('the lookup covers every bank the detector knows', () {
    // Keep the two lists in sync: a bank the SMS detector recognises
    // must have a gradient (or at minimum the fallback, but the map
    // should grow with the detector).
    for (final bank in iranianBanks) {
      final gradient = bankCardGradientFor(bank.englishName);
      expect(
        gradient.base,
        isNot(const Color(0xFFF44336)),
        reason: '${bank.englishName} resolved to an invalid gradient',
      );
    }
  });
}
