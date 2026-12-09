# R-146 / R-148 before/after renders

Dashboard harness renders before and after the R-146 hero + card
gradient work and the R-148 Overview accordion fix, regenerated with
`LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart
--update-goldens` on branch `hero-card-bigger-smooth-chart`.

- `before_dashboard_fa_phone_light.png` / `after_...` — Persian phone,
  light theme: the hero is bigger (24 px padding, 56 px figure), the
  deep-navy gradient is visible as a gentle diagonal lightening, and
  the rates card below is unchanged (R-145 owns it).
- `before_dashboard_fa_phone_dark.png` / `after_...` — Persian phone,
  dark theme: the same hero growth and gradient; the dark rates card
  is unchanged.
- `before_dashboard_fa_desktop_light.png` / `after_...` — Persian
  desktop (the owner's Windows view): the hero is bigger with the
  same subtle gradient; no overflow or layout breakage.

Changed goldens in this round (26 files, all expected): the five
`dashboard_*` renders, the `r096_dashboard_*` renders, the two
`shell_*` renders (the Dashboard is the shell's first tab), and the
eight `sync_*` renders (the sync page reuses `LocketGradientHero`,
so it gets the same subtle ramp). The lock screens are unchanged
(`LocketFloodScreen` stays a flat fill).
