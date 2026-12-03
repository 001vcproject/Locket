import 'dart:async';

import 'package:flutter/services.dart';

/// Clipboard copies that clear themselves (AUDIT_R077.md S-S3).
///
/// A copied TOTP code stays valid 30 seconds but used to stay in the
/// clipboard for hours; a copied Notebook password, GitHub PAT, CVV2
/// or card number stayed until the user copied something else, and
/// any foreground app can read the clipboard (Windows clipboard
/// history even persists it to disk and across reboots). Every copy
/// in the app goes through [copyAndClear]: the value is written, and
/// a timer clears the clipboard after [clearAfter] — 35 seconds for
/// live TOTP codes, 60 seconds for everything else. The timer only
/// clears when nothing else was copied meanwhile is not knowable
/// from the clipboard API, so the clear is best-effort: it runs once
/// per copy and never clears a value copied after this one by
/// checking the write generation — see [copyAndClear].
class ClipboardHelper {
  static int _generation = 0;

  /// Copies [text] and schedules a clipboard clear after [clearAfter].
  /// Returns after the write completes, so callers show "copied"
  /// feedback only once the value is really on the clipboard (C-N02).
  static Future<void> copyAndClear(
    String text, {
    Duration clearAfter = const Duration(seconds: 60),
  }) async {
    final generation = ++_generation;
    await Clipboard.setData(ClipboardData(text: text));
    Timer(clearAfter, () async {
      // Only clear if no newer copy happened meanwhile: clearing
      // unconditionally could wipe a value the user copied after
      // this one.
      if (generation != _generation) {
        return;
      }
      try {
        await Clipboard.setData(const ClipboardData(text: ''));
      } catch (_) {
        // Best effort: a clipboard that cannot be cleared is no
        // worse than before this change.
      }
    });
  }

  /// A TOTP code is only valid for one period; clear it soon after.
  static Future<void> copyCode(String text) {
    return copyAndClear(text, clearAfter: const Duration(seconds: 35));
  }
}
