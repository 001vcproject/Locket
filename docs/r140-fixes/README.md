# R-140: before/after renders for the 20 audit fixes (D-157)

This folder records phase 3 of the UI/UX audit of 2026-12-07
(docs/audits/UI_UX_AUDIT_2026-12-07.md — the audit report is the
source of truth). All 20 findings (H-1, M-1..M-8, L-1..L-11) are
implemented on the same branch as the R-139 redo
(`redo-design-tokens-r139`, PR #6); the fixes are R-140 and D-157 in
REQUIREMENTS.md / DECISIONS.md.

Each PNG is one harness render pair: BEFORE (left) is the screen at
the audited commit b73054d7 (phase 1 + phase 2 of this branch), AFTER
(right) is the same screen with the phase-3 fixes. Both sides come
from `LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart
--update-goldens` (Flutter 3.50.1); the BEFORE set is the golden run
at b73054d7, the AFTER set is the regenerated run after the fixes.
87 of the 101 renders changed; the sixteen pairs a reviewer needs
most are kept here, mapped to the findings they show:

- dashboard-balance-banner — **H-1**: amber warning container with
  brown text (was pale info blue), "Accept" demoted from the filled
  primary to an outlined secondary with the same weight as "Ignore".
  The order-of-magnitude confirm dialog is tested in
  test/sms_balance_check_test.dart ("Use this balance?").
- monthly-report-chart — **M-1**: the spending chart now has a value
  scale (gridlines at the max and half with the max labelled in
  Toman), the value printed above the bar, and wider bars.
- history-rows — **M-2**: the row title is the transaction's
  description ("Test"), the date keeps the subtitle, the kind label
  ("Transaction") moved to the detail line.
- accounting-one-primary — **M-3** + **L-9**: one primary per screen
  (the Bank "Check SMS" is outlined now) and the new note "Bank
  accounts are added automatically from confirmed bank SMS — there
  is no manual add."
- qr-camera-error — **M-4**: "Try again" is the off-white dark-theme
  primary on the black camera surface (was black-on-black).
- other-assets-unvalued — **M-5**: every unvalued asset (USD, gold)
  carries the "No rate yet" hint and its copy action is disabled
  (greyed), not only the BTC row.
- pin-setup — **M-6**: the form starts directly under the header; the
  ~40% dead zone is gone (the spare space sits below Save).
- authenticator-cards — **M-7** + **L-7**: code, copy, edit and delete
  share one row (no empty band), and the search field shows no clear
  button while empty.
- dashboard-hero-overview — **M-8** + **L-11**: the hero keeps the
  D-156 deep flood with tighter vertical padding, and the Assets
  Count card drops the wrapping unit-list subtitle.
- lock-keypad — **L-3**: the light keypad keys are filled circles now
  (the same treatment as dark).
- reminders-summary — **L-4**: the totals carry the Toman unit and
  explicit signs ("− ۰ تومان"), so the Persian zero no longer reads
  as a lone dot.
- vault-bidi — **L-5**: "Personal email with 2FA." renders with its
  trailing punctuation on the right side inside the RTL row
  (first-strong bidi direction, lib/core/utils/bidi.dart).
- settings-textscale — **L-1**: at 1.3x text scale the
  "Notifications & background" row wraps to two lines instead of
  truncating.
- backup-buttons — **L-2**: "Restore backup" (shortened label) and
  "Full backup" sit at equal heights.
- sync-signin-link — **L-6**: the "Create one / Sign in" toggle is in
  the link colour and reads as tappable.
- sync-unconfigured — **L-8**: one line under the banner says the
  setting is decided when the app is built, not by anything the user
  can change here.

The full 101-render set lives in test/goldens/ (not committed).
Regenerate locally with Flutter 3.50.1 (see README.md, "How to run
it"). The R-139 redo pairs stay in docs/r139-redo/ as historical
evidence.
