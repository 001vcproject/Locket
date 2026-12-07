# R-139 design-token alignment: before/after renders

The owner supplied `docs/design-tokens.css` (R-139, D-154) and this
folder records the alignment of the whole app to it.

Each PNG is one harness render pair: BEFORE (left) is the screen
rendered from the pre-alignment code (Electric Cobalt palette,
commit 93c276b3), AFTER (right) is the same screen with the
translated tokens (the mapping is recorded in DECISIONS.md, D-155).
Both sides come from
`LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart
--update-goldens`, run once per side; the full 101-render set lives
in `test/goldens/`, the ten pairs a reviewer needs most are kept here.

Pairs: dashboard (light and dark), accounting, bank card (light and
dark), history, vault (dark), settings, lock screen, sync.

Regenerate locally with Flutter 3.50.1 (see README.md, "How to run
it").
