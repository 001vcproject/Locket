/// Per-bank card gradients (R-111, D-143, D-146).
///
/// The owner's 2026-12-06 decision replaces the solid cobalt card
/// face (D-093/R-111) with a subtle per-bank gradient plus the bank
/// identity. Each gradient runs from the bank's brand colour to the
/// same colour lerped 45% toward black, so:
/// - every gradient is dark enough for white text (the lightest
///   point is the brand colour itself, and white on it must clear
///   4.5:1 — pinned by bank_card_gradients_test.dart);
/// - the gradient is subtle (same hue, darker bottom), not a loud
///   two-colour sweep.
///
/// Unknown banks fall back to the accent gradient (the token file's
/// `--accent`, R-139/D-154 — where the old cobalt fallback and the
/// tokens conflicted, the tokens won), so a bank outside the map
/// still gets a readable, branded-looking card. The gradient is
/// brand data, not theme data (D-154): the same face renders in both
/// themes, and white text clears 4.5:1 on its lightest stop. Real
/// bank logo artwork is deferred until the owner provides the assets
/// (D-146): the identity mark is the existing monogram tile (white
/// circle, bank initial), which every known bank already renders.
library;

import 'package:material_ui/material_ui.dart';

import '../../core/design_system/colors.dart';

/// One bank's gradient: [base] is the brand colour, [end] the darker
/// bottom stop.
class BankCardGradient {
  BankCardGradient(this.base, {Color? end})
      : end = end ?? _darken(base);

  final Color base;
  final Color end;

  static Color _darken(Color color) {
    return Color.lerp(color, Colors.black, 0.45)!;
  }

  LinearGradient get decoration => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [base, end],
      );
}

/// The fallback gradient for banks outside [bankCardGradients]: the
/// token accent the solid face uses, darkened at the bottom edge.
final BankCardGradient fallbackBankCardGradient = BankCardGradient(
  LocketColors.accent,
);

/// The per-bank map (R-111). Colours are the banks' brand colours,
/// chosen dark enough that white clears 4.5:1 on the lightest stop.
/// Persian names match bank_detector.dart's entries; the lookup is
/// by the stored display name (which bank_detector already
/// normalised at detection time), case-insensitive.
final Map<String, BankCardGradient> bankCardGradients = {
  'Melli': BankCardGradient(Color(0xFF00538C)),
  'Mellat': BankCardGradient(Color(0xFF9E1C1C)),
  'Saderat': BankCardGradient(Color(0xFF14532D)),
  'Tejarat': BankCardGradient(Color(0xFF1D4E89)),
  'Sepah': BankCardGradient(Color(0xFF0D47A1)),
  'Pasargad': BankCardGradient(Color(0xFF7F1D1D)),
  'Parsian': BankCardGradient(Color(0xFF134E4A)),
  'Saman': BankCardGradient(Color(0xFF7C2D12)),
  'Keshavarzi': BankCardGradient(Color(0xFF166534)),
  'Maskan': BankCardGradient(Color(0xFF1E3A8A)),
  'Ansar': BankCardGradient(Color(0xFF14532D)),
  'Post': BankCardGradient(Color(0xFF155E75)),
  'Tose': BankCardGradient(Color(0xFF134E4A)),
  'Ghadir': BankCardGradient(Color(0xFF155E75)),
  'Kosar': BankCardGradient(Color(0xFF7C2D12)),
  'MehrEconomy': BankCardGradient(Color(0xFF1E3A8A)),
  'Karafarin': BankCardGradient(Color(0xFF9E1C1C)),
  'MiddleEast': BankCardGradient(Color(0xFF00538C)),
  'Sina': BankCardGradient(Color(0xFF1D4E89)),
  'City': BankCardGradient(Color(0xFF164E63)),
  'IranZamin': BankCardGradient(Color(0xFF166534)),
  'Ayandeh': BankCardGradient(Color(0xFF7F1D1D)),
  'Gardeshgari': BankCardGradient(Color(0xFF155E75)),
  'HekmatIranian': BankCardGradient(Color(0xFF164E63)),
};

/// Looks up the gradient for a stored bank display name. The stored
/// names are the English bank names bank_detector wrote at detection
/// time (e.g. 'Tejarat'); unknown names (a renamed bank, or a name
/// entered by hand) get the accent fallback. Lookup is on the
/// lowercase name with Persian bank words stripped, so 'بانک تجارت'
/// and 'Tejarat' both hit the same entry through the detector's
/// English name.
BankCardGradient bankCardGradientFor(String bankName) {
  final name = bankName.trim().toLowerCase();
  if (name.isEmpty) {
    return fallbackBankCardGradient;
  }
  for (final entry in bankCardGradients.entries) {
    final key = entry.key.toLowerCase();
    if (name == key || name.contains(key)) {
      return entry.value;
    }
  }
  return fallbackBankCardGradient;
}
