# STATUS.md session history (archived 2026-12-07)

Moved out of STATUS.md by the Phase 4 doc trim (R-120 discipline:
STATUS stays short; the history stays readable). Entries older than the
two newest live here. Everything below was cut verbatim from STATUS.md.

---

- 2026-12-06: v0.11.0 train re-pointed (overnight agent): the first push went
  red on Windows only (1250/16; Linux 1266 green) — the Phase 2 snapshot write
  hit the same unmocked-channel pending-timer class as D-145, now from the
  Dashboard's net-worth fallback save. The D-145 mock became a shared helper
  (test/test_channel_mocks.dart) applied to the six affected files (D-147);
  the tag was deleted and re-pointed at the fix commit. Local: analyze clean,
  1266 tests green.

- 2026-12-06: Phase 2 done (overnight agent): valued assets + bank card + own
  transfers, one commit. R-112/R-132: PriceProvider interface with the TGJU
  provider behind it; symbol/unit/rateKey fields on OtherAsset with the lazy
  legacy migration (cash->toman, dollar->fiat/USD, gold->gram, crypto->symbol
  inferred from the name); valuation in Toman with the spec example unit-tested
  (10 SOL x 58.9 x 294,000 = 173,166,000); reactive revaluation through the
  shared RatesNotifier (one trigger: the rates load); stale badge with the
  cached timestamp; Bahar/half/quarter coin slugs verified live (sekeb/nim/rob)
  and fetched as OPTIONAL slugs (a failing variant degrades to a missing
  price, the five core rates stay all-or-nothing); net-worth snapshots store
  (daily, capped 365, local-only) with the app-open fallback recording on the
  Dashboard; the new-asset form is kind -> symbol -> amount with an optional
  purchase price and a live Toman preview; the Dashboard hero total is banks +
  valued assets and the chart shows the five Toman categories. R-111: the card
  is a true 1.586:1 face with per-bank gradients (24 banks + cobalt fallback,
  all pinned 4.5:1 with white by test), masked number with 5 s tap-reveal, flip
  back with CVV2/expiry/IBAN/account number + copy, peek carousel
  (viewportFraction 0.92), balance sparkline from stated balances, per-card
  low-balance threshold (default 1,000,000) in the details sheet, the refresh
  pill removed from the face (one refresh per screen), last transaction +
  History + New transaction below the card. R-118: isOwnTransfer on the
  document, normalized reason grouping, top-5 reason chips + Own-transfer chip
  in the reason sheet, a checkbox in the manual sheet, own transfers excluded
  from every report total/group/chart and summarized on their own line.
  Decisions D-146 recorded; R-111/R-112/R-118/R-132 marked Done.
  Local verification on Flutter 3.50.1: `flutter analyze` clean, full
  `flutter test` green (1266 tests incl. 55 new), 34 harness goldens
  regenerated and inspected before/after (masked numbers, gradients, Toman
  totals, no-rate hints). The Windows pending-timer class of failure was
  addressed at the root in Phase 1 (D-145); the new widget tests mock the
  secure-storage channel the same way.

- 2026-12-06: Phase 1 redo (overnight agent): the owner's overnight authorization
  (D-143) restarts the redesign run. The reverted Phase 1 commit 2fd92e1 was
  restored with a revert-of-the-revert (D-145) and the one defect CI proved is
  fixed: on Windows the balance-hide tests left a pending fake timer because the
  unmocked flutter_secure_storage channel never answers, so the save's 2-second
  Future.timeout stayed pending at teardown (the Linux flutter_tester answers
  MissingPluginException, which is why it passed there). The tests now answer the
  channel (locale_format mock pattern) and setHidden no longer throws into its
  caller. The Dashboard Notebook shortcut now targets tab 3 (Vault) — the open
  item the reverted commit listed. New requirement rows R-126 to R-132 recorded
  for the Phase 2-4 work before coding. Local verification on Flutter 3.50.1:
  `flutter analyze` clean, full `flutter test` green (1211 tests). One commit;
  CI runs once on the batched push together with the Phase 2 commit.

- 2026-12-06: Phase 1 foundation of the v0.11.0 redesign (Beny), one commit pushed straight to main (no version bump, no tag, no release): R-105 More rebuilt as a grouped premium list with the Appearance radio sheet, Sync warning dot and a Notifications & background row; R-117 Jalali via `jalali_date` 1.3.4 with a custom Jalali picker (storage and sync stay Gregorian epoch millis; dates show Jalali in Persian mode, Gregorian in English); R-121 five tabs Dashboard / Accounting / Reminders / Vault / More, Notebook + Authenticator inside Vault behind a segmented control, Reminders a placeholder until Phase 3; R-122 balance-hide eye on the Dashboard hero, bank cards, asset rows, totals card and chart value labels (hidden amounts render as •••, local-only, persisted); R-123 lighter cards (plain card surface, elevation 2, no border) with the design tokens audited and frozen; R-124 one refresh per page (the rates card lost its own refresh button); R-125 skeletons on the Dashboard total, rates card and Accounting list. Decisions D-141 to D-144 recorded (D-141: repo public again for CI, superseding D-135; D-142: Jalali package choice; D-143: the owner's 2026-12-06 decisions, answering all seven D-136 questions; D-144: Phase 1 implementation choices). Local verification before the push: `flutter analyze` clean, full `flutter test` green (1211 tests, incl. 20 new: Jalali, picker, Vault, balance-hide, refresh dedupe, More redesign). Harness goldens regenerated: 101 total, 74 changed (lighter cards touch every screen, Jalali dates, nav reshuffle) and 8 new (vault_*, reminders_*), all inspected visually — More, Vault, Reminders, shell nav, Dashboard, bank card, Persian Settings and History (Jalali dates ۱۴۰۵/۰۷/۱۵). The commit SHA and the CI run id on it are in the Phase 1 report to the owner; the next session entry records them. Known open items: the Dashboard Notebook shortcut still points at tab index 2, which is now Reminders — Phase 2 or a small follow-up should point it at Vault; the R-116 banner still has no saved golden (pre-existing since v0.10.5); the monthly report's Jalali month grouping is Phase 5 work. Only the owner can set Verified.

- 2026-12-06: v0.10.5 release (Beny): PR #1, #2 and #3 all merged to main (main 3aa6b3a5); version bumped to 0.10.5+1 with the owner's approval (R-049) and pushed to main (bump commit 588ec41b). Local verification on this tree before the push: `flutter analyze` clean, full `flutter test` green (1174 tests). CI run 47567175566 green on the bump commit; tag v0.10.5 (d19ff37f) triggered release run 47568071225 (success); release https://github.com/001vcproject/Locket/releases/tag/v0.10.5 with app-release.apk 72,999,825 bytes and locket-windows.zip 13,623,800 bytes; the APK fingerprint matches the permanent release key. The repo is public (owner's decision 2026-12-05, so Actions runs free after the GitHub Free compute was exhausted). Only the owner can set Verified.

- 2026-12-05: Doc trim (R-120, Beny): STATUS.md cut from 224 to 99 lines (18 KB; history moved to docs/archive/STATUS-history-2026-12-05.md); audit files moved to docs/audits/; REQUIREMENTS.md rows now in ID order (R-000 first) with R-120 Done; `docs/**` added to the CI paths-ignore plus a pull_request paths-ignore for doc-only changes, so moving docs costs no CI run. Note: the review's "reading list under about 40 KB" cannot be met literally — REQUIREMENTS.md (97 KB) and DECISIONS.md (208 KB) cannot be cut without deleting requirements or decisions, which the project rules forbid (D-140).

- 2026-12-05: v0.10.5 build done, PR open (Beny): R-106 (app name "Locket": Android label + Windows title/ProductName/FileDescription), R-107 (sender off the bank card face, still on Detected senders), R-108 (logo SVG rewritten with inline fills; pixel test renders it and checks tile/L/dot colours), R-109 (foregroundColor in the segmented-button theme, selected onPrimary / unselected onSurfaceVariant; 14-test guard over 12 pages x light+dark x en+fa at a 3:1 bar, negative control verified at 2.83:1), R-110 (blue rule under the page title deleted), R-116 ("Balance looks wrong" banner: suspicious balances held for Accept/Ignore, 19 tests; thresholds are a starting point, D-138). Harness gained the AccountingPage render and the balance-banner render — 93 goldens, 48 changed exactly as the fixes require, all inspected visually. One pre-existing test broke on R-107 (it expected the sender on the card face) and was updated to assert the sender is absent. Decisions D-137 to D-139 recorded; R-106 to R-110 and R-116 Done (R-104 stays In progress until the owner merges PR #2 and confirms on his phone). `flutter analyze` clean, full `flutter test` green (1174 tests). Branch `redesign-more-accounting-2026-12-05` from 6b1f751c, PR against `sms-balance-fix-2026-12-05`, not merged. R-120 doc trim follows as a separate docs-only commit on the same branch. Verified only in widget tests and harness renders, not on a real phone or Windows.

- 2026-12-05: Owner approved Claude's reviewed plan (Beny): the review was read and summarised in Persian; the owner approved it and said to continue. Recorded R-105 to R-115 as revised and new R-116 to R-120; release trains v0.10.5 to v0.13.0 in ROADMAP.md; decisions D-131 to D-136. The repository was made private again (P0-5, D-135). PR #2 CI is green on the follow-up commit 6b1f751c (match.end() fix) — the owner merges PR #2, then PR #1. The v0.10.5 build resumes now (R-106 to R-110 + R-116). Seven owner decisions stay open (see Waiting on the owner).


- 2026-12-07: Phase 4 done and v0.13.0 released (overnight agent): the Dashboard rebuild, the
  security polish, the restorable backup and the notification actions in
  one commit (R-113/R-119/R-130/R-131, D-151/D-152). Start-of-run found an
  abandoned, broken flutter_local_notifications 18→23 upgrade in the
  working tree — discarded (D-151); the committed v0.12.0 base verified
  green first (analyze clean, 1287 tests on Flutter 3.50.1). Donut + trend
  sparkline as CustomPainters (no fl_chart); rates chips with % arrows
  from the previous fetch; obligations card with the 7-day totals and the
  balance-after line (Jalali month in fa, Gregorian in en); Quick actions
  with the due sheet shared through saveDueFromSheet; clipboard 30 s; TOTP
  tap-to-reveal 10 s; FLAG_SECURE opt-in setting; export v2 + Import
  (merge by id, preview counts) + encrypted full backup incl. secrets
  (restore all-or-nothing at the secret layer); notification payloads +
  tap routing + Paid/Snooze actions with the dead-app paid-intent queue.
  The 320 px legend overflow the audit test caught was fixed with a
  Flexible+FittedBox legend and the centre total. Verified locally:
  analyze clean, 1315 tests green; 101 harness renders regenerated and the
  Dashboard/Settings/Reminders/Vault renders inspected. MANUAL_DEVICE_TESTING.md
  gained sections 4–7 (notifications + actions, FLAG_SECURE, backup
  restore, dashboard). Requirements R-113/R-119/R-130/R-131 marked Done;
  ROADMAP v0.11.0/v0.12.0/v0.13.0 rows closed. Release: phase commit
  92b609e + bump be9c4d5 in one batched push, CI run 47801138973 green,
  tag v0.13.0 → release run 47802600841 success, release
  https://github.com/001vcproject/Locket/releases/tag/v0.13.0
  (app-release.apk 77,038,379 bytes, locket-windows.zip 13,986,609
  bytes, APK fingerprint verified). OVERNIGHT_REPORT.md written at the
  repo root; session history archived to
  docs/archive/STATUS-history-2026-12-07.md. Device-only checks remain
  with the owner; only the owner can set Verified.

- 2026-12-06: Phase 3 done (overnight agent): the Dues tab is real (R-115/R-126/R-127/
  R-128/R-129, D-148/D-149). New module lib/features/reminders (model + store +
  series + schedules + mark-paid with the ledger's double-count dedupe, 21 new
  unit tests incl. SMS-before/after mark-paid, amount mismatch, undo, partials);
  sync entity `due` (collect + apply with tombstones); the Reminders tab UI with
  list + Jalali calendar + filters + Pay/Receive/Net header; Dashboard 7-day
  obligations card; notifications (flutter_local_notifications 18 + timezone
  Asia/Tehran + workmanager 12 h sweep + app-start reschedule, four channels,
  generic lock-screen text, low-balance fire-once re-arm, per-category toggles +
  quiet hours); Permissions Center with the locket/android/permissions channel
  (statuses + Fix + OEM deep links), manifest permissions added. Verified
  locally: analyze clean, 1287 tests green on Flutter 3.50.1. Device-only
  checks (notification delivery, exact alarms, autostart, reboot, SMS) go to
  MANUAL_DEVICE_TESTING.md.
