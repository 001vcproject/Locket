# R-145: daily rates card — vertical rows + Ocean Blue gradient

Before/after renders of the Dashboard (Persian, phone) from the
golden harness (`test/screenshots_test.dart`, `LOCKET_SCREENSHOTS=1`).

## What changed

- The rates went from a horizontal scrolling strip of chips to
  vertical rows, one per rate: label on one side, Toman value on the
  other, hairline between rows (gold, dollar, Emami coin, Bahar /
  half / quarter when priced, Bitcoin, Solana). The % change with its
  green/red arrow sits below the label; the USD price sits below the
  Toman value for crypto.
- The card got a soft Ocean Blue gradient: cardSurface fading into
  surfaceContainer, top-left to bottom-right, in both themes
  (light `#FFFFFF` -> `#EAF1FE`, dark `#152A44` -> `#1B3556`). The
  gradient effect follows the owner's sample from another project,
  not its dark-green colour; no palette value changed.

## What the goldens show — and what they do not

The harness renders the Dashboard with the offline rates service,
so the rates card shows its **empty state** in every golden: the
before/after pair below shows only the gradient change (flat card
surface -> subtle gradient). The vertical rows themselves are not
in any golden; they are pinned by widget tests in
`test/daily_rates_test.dart` (stacking order, no horizontal scroll,
coin-variant rows, gradient stops in light and dark).

18 goldens were regenerated in total (all dashboard / shell renders
that contain the rates card); the layout is identical in every one,
only the card background pixels differ. Baseline checked first:
the harness passes 2/2 on main (9d9fb91), so every mismatch on the
branch came from this change alone.

## Files

- `before_dashboard_fa_phone_light.png` — main, flat card surface.
- `after_dashboard_fa_phone_light.png` — branch, gradient card.
- `before_dashboard_fa_phone_dark.png` — main, flat card surface.
- `after_dashboard_fa_phone_dark.png` — branch, gradient card.
