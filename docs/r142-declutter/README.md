# R-142: before/after renders for the de-clutter round (Phase A)

This folder records Phase A of R-142 — all 15 recommendations
(R-D1..R-D15) of the UI/UX de-clutter audit of 2026-12-08
(docs/audits/UI_UX_DECLUTTER_AUDIT_2026-12-08.md). Phase B (the Ocean
Blue palette, D-159) is a separate step after Phase A; nothing here
changes a colour.

Each PNG is one harness render pair: BEFORE (left) is the screen at
main 3bc7c6da, AFTER (right) is the same screen with the Phase A
fixes. Both sides come from `LOCKET_SCREENSHOTS=1 flutter test
test/screenshots_test.dart --update-goldens` (Flutter 3.50.1). 45 of
the 113 renders changed (101 before + 8 notifications/permissions
renders from R-D2 + 4 data-backup renders from R-D8); the six pairs a
reviewer needs most are kept here:

- dashboard — **R-D6 + R-D7**: the hero refresh button is gone
  (pull-to-refresh is the page's one refresh), the Overview section
  is folded by default (chevron down; the summary cards and donut
  appear on expand), and the quick actions are three tiles — the
  Notebook and Monthly report tiles are gone. The hero "Check SMS"
  button keeps the documented on-hero outlined treatment (M-3,
  D-157), content-width, not full-width.
- dashboard-fa-dark — the same, in Persian dark mode (RTL): the
  folded Overview, the hero eye, the "Check SMS" button.
- settings — **R-D8 + R-D13**: the Export/Import/Full backup rows and
  the export warning paragraph are gone from the main page; one
  "Data & backup" row opens the sub-page.
- settings-data-backup — **R-D8 + R-D13**: BEFORE is the old Settings
  page that held the backup rows; AFTER is the new Data & backup
  sub-page — one short warning line at the top, shortened subtitles,
  the full warning kept only in the confirm dialog.
- bank — **R-D7 + R-D14**: the top scan button and the refresh button
  are gone; the bank card has no balance eye (the card-number reveal
  eye stays, D-143); the empty state names the Dashboard "Check SMS"
  tile in text.
- accounting — **R-D7 (M-3)**: the Bank sub-section "Check SMS"
  secondary is gone — the embedded BankAccountsPage is the same page
  as bank, above; the Monthly report primary stays.

## Phase B: the Ocean Blue palette (D-159)

This section records Phase B of R-142 — the palette change only
(colours, no layout or copy). BEFORE (left) is the screen with the
D-156 neutral tokens (Phase A); AFTER (right) is the same screen
with the Ocean Blue palette. Both sides come from
`LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart
--update-goldens` (Flutter 3.50.1). All 113 renders changed, as
expected — every surface colour moved — and 7 renders were read in
light/dark x fa/en (dashboard en light + fa dark, settings en light
+ fa dark, bank en light, lock en light, accounting fa dark): all
legible, no overflow, no blank screen, per-bank card gradients
unchanged. The six pairs a reviewer needs most are kept here:

- dashboard-palette — **D-159**: pale blue page, deep navy hero,
  blue "Try again" primary (white label). The hero keeps its shape;
  its fill moves from near-black `#141414` to deep navy `#0D1B2E`.
- dashboard-fa-dark-palette — the same, in Persian dark mode (RTL):
  the hero flood blends into the deep navy page (both `#0D1B2E`),
  so the hero reads through its content only; the "Try again"
  primary is blue with a navy label.
- settings-palette — **D-159**: pale blue page, white cards, pale
  blue icon tiles with navy icons, blue check on the Language row.
- bank-palette — **D-159 + D-143(1)**: the Mellat card keeps its red
  brand gradient with white text (per-bank gradients stay); the
  page is pale blue, the info banner is pale blue with blue text.
- lock-palette — **D-159**: navy hero with white title, white keypad
  panel, pale blue keypad circles with navy digits, and the muted
  disabled "Unlock" pill (it turns blue at 4 PIN digits).
- accounting-fa-dark-palette — **D-159**: the selected segment is the
  accent container with light blue text, the "Monthly report"
  primary is blue with a navy label, the info banner is the dark
  info container with sky blue text, the Mellat card keeps its
  gradient.

What the pairs do NOT show (covered by widget pins in
test/ui_audit_r142_test.dart instead):

- R-D1: copy buttons flip to a check instead of a snackbar;
  73 -> 62 snackbar sites (the audit's <=25 target is unreachable
  under its own keep-list — errors alone are ~45 sites).
- R-D3: dead weight — the Sync status pill folded into
  LocketStatusPill, the single LocketChip use inlined, dead tokens
  and 19 orphan l10n keys deleted; the dynamic-prefix key fix
  (dueKind/coin lookups built lowercase keys that never matched).
- R-D4: the Price-alerts toggle row is hidden; the security row is
  relabelled "Security" (its old label promised a low-balance alert
  that does not exist).
- R-D5: the corrupt-store snackbar is session-gated (six sites).
- R-D9: notification diet (D-160) — 2 reminders + a -3d per-due
  opt-in + one pure digest a day, no Paid/Snooze actions.
- R-D10: Lock and PIN setup render through LocketFloodScreen —
  pixel-identical by construction (the lock_*, pinsetup_* goldens
  did not change).
- R-D11: hairline + chartLabel tokens — same values, tokenized
  (no golden changes from this item).
- R-D12: the QR scanner reads the dark scheme — the same values
  (the r096_qrerror_* goldens did not change).
- R-D15: MorePage inlined — SettingsPage is the More destination
  directly (the shell_* goldens changed only because the Dashboard
  content changed, not the navigation).

Verified locally: `flutter analyze` clean, full test suite green
(1414 tests, up from 1370 on main), 113 harness renders regenerated
and inspected in light/dark x fa/en (the spread above plus
notifications, permissions, sync, accounting, lock, pinsetup,
r096_export and shell). Only the owner can set Verified, on his phone.
