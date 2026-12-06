// Balance-hide state (R-122, D-144).
//
// One eye icon (Dashboard total, bank cards) hides every amount in
// the app behind `•••`. The choice is local-only: it lives in
// SharedPreferences under `balance_hidden` ('1'/'0', through
// `JsonStore`, the same pattern as the saved locale and theme), and
// the sync engine never sees preferences — only entity rows — so it
// can never travel to the other device.
//
// The state is a static [ValueNotifier] so the Dashboard and the
// bank cards stay in agreement while both pages stay mounted in
// the shell's IndexedStack; a per-page load would leave the other
// tab showing the old state until it rebuilt. It is loaded once in
// `main()` before the first frame, like the locale and the theme.

import 'dart:async';

import 'package:flutter/foundation.dart';

import '../storage/local_store.dart';

class BalanceVisibility {
  /// SharedPreferences key for the hidden choice.
  static const String storageKey = 'balance_hidden';

  /// True when amounts are hidden. Pages listen to this (via
  /// `ValueListenableBuilder`) and render [maskedText] instead of
  /// the amount.
  static final ValueNotifier<bool> hidden = ValueNotifier<bool>(false);

  /// The masked rendering for a hidden amount: three dots in the
  /// same text style as the amount, so the layout does not jump
  /// when the eye is tapped.
  static const String maskedText = '•••';

  /// Reads the saved choice. Called once in `main()`; tests pass
  /// their own backend.
  static Future<void> load([LedgerBackend? backend]) async {
    final store = backend ?? JsonStore();
    hidden.value = await store.loadString(storageKey) == '1';
  }

  /// Saves the choice and updates [hidden] at once, so every
  /// listening page updates without a reload.
  ///
  /// The notifier is updated first and the write never throws into
  /// the caller: a failed preference write (no vault, full disk)
  /// must not break the eye toggle — the in-memory state is already
  /// correct, and the next successful save persists it. This also
  /// keeps a widget test from dying on an unhandled async error when
  /// the platform channel is dead.
  static Future<void> setHidden(
    bool value, [
    LedgerBackend? backend,
  ]) async {
    hidden.value = value;
    final store = backend ?? JsonStore();
    try {
      await store.saveString(storageKey, value ? '1' : '0');
    } catch (_) {
      // The write is best-effort; see the comment above.
    }
  }
}
