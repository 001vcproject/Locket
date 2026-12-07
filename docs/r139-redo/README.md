# R-139 redo: before/after renders (D-156)

The owner did not like the first token alignment (ZCode, PR #5,
v0.13.1) and sent two sample dashboard mockups showing the look he
wants. This folder records the REDO of that alignment (branch
`redo-design-tokens-r139`, D-156).

Each PNG is one harness render pair: BEFORE (left) is the screen as
shipped in v0.13.1 (the first alignment: the accent flood hero, the
near-black/off-white primary on every selection), AFTER (right) is
the same screen with the redo (D-156). Both sides come from
`LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart
--update-goldens`; the BEFORE side is main's golden at 3b688516,
the AFTER side is the redo's regenerated golden. The full 101-render
set lives in `test/goldens/`; the ten pairs a reviewer needs most
are kept here.

What changed, visible in the pairs:

- Hero: BEFORE is the bright accent flood (blue in light, pale
  glowing blue in dark). AFTER is deep and neutral — near-black
  `--primary` in light, the deep `--surface-variant` step in dark.
- Primary button: BEFORE and AFTER are both the literal `--primary`
  (black in light, off-white in dark) — that part stays. AFTER
  reserves it for the main action only.
- Selections: BEFORE the selected segment/tab is a black/white fill.
  AFTER it is the accent container with accent text (see the
  Reminders toggle and the Notebook/Authenticator switch).
- Icon tiles: AFTER restores the blue-tint tile (accent container +
  accent icon) for identifiers and the blue countdown ring.
- Secondary buttons: AFTER carries the strong `--border-strong`
  edge, so the outline is visible (see bank View history / Add
  transaction).

Pairs: dashboard (light and dark), accounting, bank card (light and
dark), history, vault (dark), settings, lock screen, sync.

Regenerate locally with Flutter 3.50.1 (see README.md, "How to run
it"). The first alignment's pairs stay in docs/r139-design-tokens/
as historical evidence.
