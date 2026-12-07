// Bidirectional-text helpers (R-055, R-064).
//
// User content (profile descriptions, note titles, notes) can be in
// either language, and a LATIN sentence inside an RTL row used to
// render its trailing punctuation on the wrong side — the UI/UX audit
// 2026-12-07 L-5: "Personal email with 2FA." rendered as
// ".Personal email with 2FA" in Persian mode, because the paragraph
// direction was RTL while the sentence was Latin. The first-strong
// rule below (the Unicode default) returns the text direction the
// string itself starts with, so the caller can lay each value out in
// its own direction inside an RTL row without flipping the row.

import 'package:material_ui/material_ui.dart';

/// The direction the FIRST strong character of [text] carries, or
/// null when the string has no strong character (digits, punctuation,
/// empty) — null means "inherit the ambient direction".
///
/// The check is a first-strong scan, the same rule the Unicode
/// Bidirectional Algorithm's rule P2/P3 prescribes: the paragraph
/// direction comes from the first character with a strong LTR or RTL
/// bias. Hebrew letters are included so the helper is correct beyond
/// this app's two locales.
TextDirection? bidiTextDirection(String text) {
  for (final rune in text.runes) {
    if ((rune >= 0x0041 && rune <= 0x005A) || // A-Z
        (rune >= 0x0061 && rune <= 0x007A) || // a-z
        (rune >= 0x00C0 && rune <= 0x024F)) {
      // Latin letters and Latin-ext: strong LTR.
      return TextDirection.ltr;
    }
    // Arabic block, Arabic Supplement, Arabic Extended-A,
    // Hebrew block: strong RTL.
    if ((rune >= 0x0590 && rune <= 0x05FF) ||
        (rune >= 0x0600 && rune <= 0x06FF) ||
        (rune >= 0x0750 && rune <= 0x077F) ||
        (rune >= 0x08A0 && rune <= 0x08FF)) {
      return TextDirection.rtl;
    }
  }
  return null;
}
