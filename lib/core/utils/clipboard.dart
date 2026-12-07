import 'dart:async';

import 'package:flutter/services.dart';

/// Clipboard copies that clear themselves (docs/audits/AUDIT_R077.md S-S3).
///
/// A copied TOTP code stays valid 30 seconds but used to stay in the
/// clipboard for hours; a copied Notebook password, GitHub PAT, CVV2
/// or card number stayed until the user copied something else, and
/// any foreground app can read the clipboard (Windows clipboard
/// history even persists it to disk and across reboots). Every copy
/// in the app goes through [copyAndClear]: the value is written, and
/// a timer clears the clipboard after [clearAfter] — 30 seconds for
/// everything, passwords and codes alike (R-130 dropped the old
/// 60-second default and the old 35-second code delay to one
/// tighter value). The clear only happens when the clipboard still
/// holds the value this copy wrote: the timer reads the clipboard
/// first (R4-S2), so a value the user copied in another app
/// meanwhile is never wiped by this timer. A newer copy through this
/// helper is never wiped either — the generation guard below skips
/// the clear in that case.
class ClipboardHelper {
  /// The one clear delay (R-130): 30 seconds for every copy.
  static const Duration defaultClearAfter = Duration(seconds: 30);

  static int _generation = 0;

  /// Copies [text] and schedules a clipboard clear after [clearAfter].
  /// Returns after the write completes, so callers show "copied"
  /// feedback only once the value is really on the clipboard (C-N02).
  static Future<void> copyAndClear(
    String text, {
    Duration clearAfter = defaultClearAfter,
  }) async {
    final generation = ++_generation;
    await Clipboard.setData(ClipboardData(text: text));
    Timer(clearAfter, () async {
      // Only clear if no newer copy happened meanwhile: clearing
      // unconditionally could wipe a value the user copied after
      // this one. The generation guard covers copies made through
      // this helper; the read-back below covers copies made in any
      // other app (R4-S2) — if the clipboard no longer holds this
      // value, or cannot be read, leave it alone.
      if (generation != _generation) {
        return;
      }
      try {
        final current = await Clipboard.getData('text/plain');
        if (current?.text != text) {
          return;
        }
        await Clipboard.setData(const ClipboardData(text: ''));
      } catch (_) {
        // Best effort: a clipboard that cannot be cleared is no
        // worse than before this change.
      }
    });
  }

  /// A TOTP code is only valid for one period; clear it soon after.
  /// R-130: the same 30-second delay as every other copy — the code
  /// it copied is invalid 30 seconds later anyway.
  static Future<void> copyCode(String text) {
    return copyAndClear(text, clearAfter: defaultClearAfter);
  }
}
