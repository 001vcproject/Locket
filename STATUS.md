# STATUS.md: Where the project is right now

This is a live snapshot of the project. Anyone who reads it, human or AI, should quickly understand what's been done, what's happening now and what comes next. It's the most useful file when I switch from one assistant to another, so it gets updated at the end of every work session. It's written in English only.

Last updated: 2026-12-09
Updated by: NØX (v0.15.0 released — PR #10 merged, R-144..R-150, release run 48365747611 success)

---

## In one line

The owner's design-tokens.css is the DESIGN SYSTEM SOURCE OF
TRUTH, and R-139 is being REDONE (D-156) because the owner did not
like the first alignment (ZCode, PR #5, v0.13.1): the redo keeps the
1:1 token translation but applies it the way his sample mockups
show — the literal `--primary` as the main-action fill only, the
accent blue reserved for icons and active/selected states, and a
deep neutral hero (near-black in light, deep surface-variant in
dark) instead of the bright accent flood. Phase 2's UI/UX audit
findings (all 20, H-1 to L-11) are FIXED (R-140, D-157), and the
startup crash the owner's phone found in the verification build is
FIXED (R-141, D-158): the another_telephony plugin re-replied a stale
channel whenever any permission result with request code 1 arrived
(the notifications plugin uses the same code), so granting the
notification dialog killed the app — the plugin is replaced by the
in-app `locket/android/sms` channel. Everything is RELEASED as
v0.13.2 (2026-12-08T01:02:26Z, release run 47957825552): tag v0.13.2
on the bump commit 699da3b, app-release.apk (76,972,699 bytes,
fingerprint matches the permanent release key, versionName 0.13.2)
and locket-windows.zip (13,982,879 bytes). PR #6 and PR #7 merged;
CI green on main (runs 47924072864, 47955976384). R-142 Phase A (all
15 de-clutter recommendations) and Phase B (Ocean Blue palette,
D-159) are DONE, MERGED as PR #8 (merge commit 093f54a3) and
RELEASED as v0.14.0 (2026-12-08T17:48:41Z, release run 48121059882):
tag v0.14.0 on the bump commit 424a8201, app-release.apk (76,939,951
bytes, fingerprint matches the permanent release key, versionName
0.14.0) and locket-windows.zip (13,984,229 bytes); 1443 tests green,
113 harness renders inspected, before/after pairs in
docs/r142-declutter/. The owner decided R-142 ships as v0.14.0 (not
v0.13.3). Phase 5 extras (price alerts with dedupe, net-worth
history chart, Jalali monthly report) are the redesign work after
that — their release version is to be decided.

## Current phase

The v0.11.0 redesign train is on its last car: Phases 1–4 are DONE and
shipped as v0.11.0, v0.12.0 and v0.13.0 (Phase 4), and the design-tokens
alignment (R-139) is implemented and shipped in v0.13.1 — but the owner
did not like that first alignment, so it was redone on branch
`redo-design-tokens-r139` (D-156) and MERGED to main with the R-140
audit fixes as PR #6 on 2026-12-07 (merge commit 01f39331), CI green
(run 47924072864).
R-142 is merged and shipped as v0.14.0 (PR #8, merge commit
093f54a3, tag v0.14.0 on bump commit 424a8201, release run
48121059882). Phase 5 extras (price alerts with dedupe, net-worth
history chart, Jalali monthly report), owner-approved in D-143, are
the only redesign work left — their release version is to be decided
(v0.14.0 was taken by R-142 at the owner's instruction). Everything shipped in this train is
verified only in widget tests, CI and harness renders; the device-level
checks are queued in MANUAL_DEVICE_TESTING.md sections 4–7. The UI/UX
audit fixes (R-133–R-138) are merged to main; their device checks are
section 8.

## In progress

- R-144 in progress (2026-12-09, branch `fix-rial-toman-r144`):
  the Dashboard Total Balance showed 23,223,814,512 Toman while the
  real total was about 2,322,381,451 Toman — the stored bank balances
  were 10x too large (Rial values stored undivided as Toman before
  the R-133 parser fix). The R-133 parser is correct for new SMS,
  but the stored balances never self-corrected because no new
  balance SMS arrived for the affected accounts. Fix: a re-scan
  (Check SMS) now reconciles each account's stored balance from its
  newest balance-stating SMS, re-parsed with the current parser,
  through a new `LedgerStore.reconcileBalanceToStated` that applies
  the bank-wins adjustment — it reuses the deterministic adjustment
  id, so a stale 10x adjustment is replaced, not doubled (the new
  amount is computed against the sum of the other documents); a
  suspicious balance is still held as a pending check (R-116). No
  blind divide-by-10 migration: the bank's latest statement is the
  source of truth. Tests: 5 new tests in
  `test/rial_toman_reconcile_r144_test.dart` (owner's numbers:
  23,223,814,512 Rial -> 2,322,381,451 Toman). Verified: flutter
  analyze clean; focused ledger/SMS tests green (92/92); full suite
  1454/1454 passed (including the 5 new R-144 tests; the
  pre-existing pin_lock_test timing flake did not fire this run).
  Only the owner can set Verified, on his phone.

- R-145 IN PROGRESS (2026-12-09, D-163, branch
  `redesign-rates-card-vertical`, unmerged, no build, no version
  bump): the daily rates card shows its prices stacked vertically,
  one row per rate, instead of the horizontal scrolling chips, and
  carries a soft Ocean Blue gradient (cardSurface fading into
  surfaceContainer, top-left to bottom-right, both themes; the
  gradient effect of the owner's sample, not its dark-green colour).
  Same rates and information per rate, same header, same
  could-not-update note, skeleton rows and empty state; fetching,
  parsing and valuation untouched. The gradient is the one exception
  to the flat-card rule (D-159) and supersedes the R-071
  flat-surface expectation for this card only. Verified: flutter
  analyze clean; focused rates/dashboard tests pass (22 tests in
  daily_rates + rates_response_cap + refresh_dedupe + dashboard
  widget + phase4 dashboard, including 3 new R-145 tests); golden
  harness passes after regenerating 18 dashboard/shell goldens
  (baseline: harness green 2/2 on main 9d9fb91, so every mismatch
  came from this change; the harness renders the empty state, so
  the goldens pin only the gradient, not the rows). Before/after in
  docs/r145-rates-card/. Full suite on the branch: everything passes
  except one pre-existing failure — the PIN unlock timing test
  (100,000 iterations under 2 s) fails the same way on main 9d9fb91,
  a slow-shared-VM timing issue unrelated to this change; the two
  R-071 surface tests it first surfaced were re-pinned and pass
  30/30 in theme_colours. No merge, no build, no version bump.

- R-146 + R-148 DONE (2026-12-09, D-164, branch
  `hero-card-bigger-smooth-chart`): the Total Balance hero is bigger
  (padding 24 px, balance figure 56 px via the `balanceHero` token,
  sparkline 64 px as a Catmull-Rom spline with a gradient fill, deep
  navy hero gradient), the dashboard cards carry subtle Ocean Blue
  gradients (opt-in `LocketCard(gradient:)`; rates card untouched —
  R-145), and the Overview is a smooth accordion with a rotating
  chevron (the only collapsible of its kind in the app). Verified:
  flutter analyze clean; 14 new tests green plus 123
  dashboard/design-system regression tests green; full suite re-run
  1462 passed, 1 failed (the pre-existing pin_lock_test timing
  flake). Before/after pairs in docs/r146-hero/. Only the owner can
  set Verified, on his phone.

- R-147 animation plan DONE, Phase 1 DONE (2026-12-09, D-165,
  branches `animations-plan-r147` and `animations-phase1-tokens-shell`):
  the owner said the app's animations are really bad and wants
  special, unique animations for all parts, from scratch. The plan
  (`docs/animations/ANIMATION_PLAN.md`) audits the motion system
  (one move everywhere: fade + rise 8–12 px, 250 ms, at only 7
  entrance sites; instant tab switches, stock Material
  dialogs/sheets/snackbars, static charts) and proposes the
  "Ocean Drift" signature style (wave stagger, soft spring
  overshoot, chart draw-in, counting numbers), which the owner
  chose 2026-12-09. Phase 1 (tokens + shell) is implemented:
  `LocketMotion` gains micro/slow/spring/drawIn tokens, pushed
  pages fade + rise 16 px + scale, tabs cross-fade via
  `LocketTabStack`, shell entrance wave; reduced-motion support
  kept, nothing before the first frame (R-143/D-161). Verified:
  flutter analyze clean; 35/35 focused tests green; full suite
  1461 passed, 1 failed (the pre-existing pin_lock_test timing
  flake). Phases 2–5 (dashboard, feedback, lock/PIN/settings,
  polish) remain. Only the owner can set Verified, on his phone.

- R-150 IN PROGRESS (2026-12-09, D-167, branch `appbar-profile-r150`):
  the top app header no longer shows the Locket icon/name on any tab;
  instead it holds search, notifications and a profile avatar. Search
  covers the owner's own data (ledger transactions, bank accounts,
  Notebook entries — credential titles only, never secret values;
  amounts match exactly, text by substring, Persian digits match
  Latin). The Profile page edits the owner's basic info (display
  name, email, phone), stored locally only as one JSON string under
  `user_profile` (not synced — a future owner sets their own).
  Verified: flutter analyze clean, 29 new tests green
  (user_profile_store, search, app_shell_header), the two shell
  harness renders regenerated and inspected (only
  shell_en/fa_phone_light changed; the other 111 renders are
  byte-identical). Full suite: 1474 passed, 4 failed — three were
  old tests pinning the removed brand (U-N8, more_page_test,
  navigation_labels_test), re-pinned to the new header and now
  green (58/58 in the six files); the fourth is the pre-existing
  pin_lock_test timing failure (2504 ms vs the 2000 ms limit) that
  also fails on main and is unrelated to this change. No
  version bump, no merge, no release — the build comes after all of
  today's tasks are done.

- R-149 IN PROGRESS (2026-12-09, D-166, branch
  `redesign-bank-accounts-blu`, local only, no merge, no build):
  the Bank Accounts section redesigned on the Blu bank app model
  (owner screenshot 2026-12-09), adapted to Locket. The swipe
  pager of bank cards stays on top; below it, one unified
  transaction list for ALL accounts, newest first, in the Blu row
  shape (direction icon, description, date, signed amount). Each
  row names its bank and account (bank display name + masked card
  number) and shows the direction by an explicit +/- sign, never
  by colour alone. A recorded reason shows small under the title;
  a transaction with no reason shows a 'waiting for reason' line
  in the row detail, and tapping the row opens the existing reason
  sheet (top-five reason chips + own-transfer chip). The list
  replaces the one-line last-transaction card; only kind ==
  'transaction' documents appear, sorted by smsDateMillis ??
  createdAtMillis. The Monthly Report button moved from the
  Accounting tab into this section (above the transactions list,
  same SpendingReportPage, not duplicated); the View history and
  Record transaction buttons are removed (the unified list is the
  history; no record-transaction button here). Two fixes found by
  the tests: the waiting affordance is a detail line, not a pill
  under the amount (the pill overflowed the 92–110 px amount slot
  by 167 px), and the R-149 tests scroll the lazy ListView with
  an explicit outer Scrollable (the pager is a second Scrollable).
  Verified so far: flutter analyze clean; the 4 new
  `test/bank_accounts_redesign_r149_test.dart` tests green; the
  r140 M-3 audit test still green (the Monthly Report primary now
  lives inside the Bank sub-section). Full suite green: 1453/1453
  (the first run caught 2 owner-directed changes — the R-089 Bank
  page entry point and the spending-report Accounting button — both
  updated to the new behaviour, plus the pre-existing pin_lock
  timing failure, which passed on the re-run). Harness renders for
  the changed Accounting/Bank pages not regenerated (the render
  harness is not in this branch). No merge, no build.

- R-143 DONE (2026-12-09, D-161, branch `fix-r143-startup-black-screen`,
  PR #9 merged fe187db, CI green on head 209f9db; version bump
  0.14.1+1 f0791a7, tag v0.14.1, release run 48151967879 success):
  the v0.14.0 black screen on launch. `main()` awaited ten
  unbounded, unguarded platform steps before `runApp()` (store
  reads, notification plugin, app-start reschedule + overdue sweep
  — changed by R-142 R-D9 — Paid-action drain, workmanager); one
  throw or hang = a native black window forever. Now only the
  first-frame state is read before `runApp()`, bounded (3 s) and
  guarded; the notification start-up runs after the first frame in
  the same order, each step guarded. Regression test
  `test/startup_resilience_r143_test.dart`. Verified: flutter
  analyze clean, full suite green (1449 tests, including the 6 new
  startup_resilience_r143 ones; one test-harness fix — the shell's
  entrance motion schedules a delayed animation start on mount, so
  pumpUntilShell needed one settle pump). v0.14.1 published with
  app-release.apk (77,038,255 bytes, fingerprint = the permanent
  release key) and locket-windows.zip (13,985,349 bytes, zip
  integrity checked). No screen changed, so no harness renders were
  regenerated. Only the owner can set Verified, on his phone.

- R-142 Phase A + Phase B DONE (2026-12-08, D-159/D-160, branch
  `declutter-r142-ocean`, no merge, no release yet): all 15
  de-clutter recommendations implemented, one commit per
  recommendation. R-D1 copy swaps (73 -> 62 snackbar sites; the
  audit's <=25 target is unreachable under its own keep-list);
  R-D2 bare AppBar on the two pushed settings pages + 8 harness
  renders; R-D3 dead weight + the dynamic-prefix key fix
  (dueKind/coin lookups built lowercase keys that never matched);
  R-D4 price-alerts row hidden, security row relabelled
  "Security"; R-D5 session-gated store error (six sites); R-D6
  collapsible Overview (default collapsed) + 3 tiles; R-D7 one
  door per room (Bank scan button gone, no-accounts dead-end routes
  to detected senders); R-D8 Data & backup sub-page; R-D13 copy
  diet + a Persian typo fix; R-D9 notification diet (2 reminders +
  -3d opt-in + once-a-day pure digest, D-160); R-D10 one
  flood-hero (LocketFloodScreen, pixel-identical); R-D11 hairline
  + chartLabel tokens; R-D12 scanner reads the dark scheme
  (surface stays dark); R-D14 hero-only balance-hide eye (the
  audit's "hero + Settings" does not exist); R-D15 MorePage
  inlined. Phase B: Ocean Blue palette (D-159) translated into
  `lib/core/design_system/colors.dart` — pale blue page with navy
  text in light, deep navy page with pale blue text in dark, blue
  primary fill (white label light, navy label dark), deep navy hero
  in both themes; the 12 raw-palette WCAG failures carry
  mitigations (darker text variants, navy on-colours, derived
  border-strong, dark text-accent `#38BDF8`), the remaining
  below-bar pairs are pinned as documented D-159 floors, and
  `docs/design-tokens.css` stays frozen at D-156, superseded for
  colours by the palette. The full suite caught 12 tests the
  round's own re-pins missed (bank-card eye counts, dashboard
  summary cards inside the folded Overview, deleted save snackbars,
  the Settings row count, the dead FAB theme pin, the shortened
  sync hint) — all re-pinned in the same round. Verified locally:
  flutter analyze clean, 1443 tests green (73 new over main's
  1370: 44 in Phase A, 29 in Phase B), 113 harness renders
  regenerated and inspected in light/dark x fa/en (all 113 changed
  in Phase B, as expected — every surface colour moved),
  before/after pairs in docs/r142-declutter/ (Phase A pairs + six
  palette pairs).   PR #8 merged by the owner's agent (merge commit 093f54a3) after
  CI went green on the fixed head 02941c5 (both jobs success). The
  Windows failure on the earlier head d9b1450 was exactly one test —
  the R-D9 "second rescheduleAll on the same day posts nothing"
  test (run 48089524500, 1442 passed / 1 failed). Root cause: the
  test armed the null-answering secure-storage mock, so on Windows
  (S-S7 encryption) every JsonStore instance generated a fresh
  vault key and the sweep's once-a-day gate never saw its own
  stored key — the exact failure mode D-072 documents. Fixed by
  arming the persisting fake vault (vault_mock.dart) in the test's
  armPlugin (commit 02941c5); verified locally (analyze clean,
  full suite 1443/1443 green, the R-D9 file green under both
  TZ=UTC and TZ=Asia/Tehran). Version bumped to 0.14.0+1 (bump
  commit 424a8201), tag v0.14.0, release run 48121059882 success;
  v0.14.0 published with app-release.apk (76,939,951 bytes,
  fingerprint matches the permanent release key, versionName
  0.14.0) and locket-windows.zip (13,984,229 bytes). Only the
  owner can set Verified, on his phone.
- R-141 DONE and RELEASED (2026-12-08, D-158, PR #7 merged 6f4b0a3,
  CI run 47953937005 green; v0.13.2 published, release run
  47957825552): the owner's phone crashed with
  IllegalStateException: Reply already submitted when the
  notification dialog was granted — another_telephony kept its last
  channel reply forever and re-executed it on ANY permission result
  with request code 1, the same code flutter_local_notifications uses
  for POST_NOTIFICATIONS. The plugin is REMOVED and replaced by the
  in-app `locket/android/sms` channel: a bounded inbox query and a
  guarded live receiver in MainActivity, SmsService keeping its exact
  public surface, the foreground inbox re-scan unchanged as the
  reliable path, the background-isolate machinery and pending_sms
  gone with the plugin. Verified locally: flutter analyze clean,
  1370 tests green (9 new in test/sms_native_channel_test.dart).
  Version bumped to 0.13.2+1 (bump commit 699da3b, CI run
  47955976384 green), tag v0.13.2, release run 47957825552 success;
  the published APK's fingerprint matches the permanent release key
  (so it installs over v0.13.1 with no uninstall) and its
  versionName is 0.13.2; the Windows bundle is complete. Only the
  owner can set Verified, on his phone.
- R-140 DONE (2026-12-08, D-157, same branch `redo-design-tokens-r139`,
  PR #6 MERGED to main 2026-12-07T21:32:34Z, merge commit 01f39331;
  CI green on main run 47924072864): all 20 findings of the phase-2
  UI/UX audit
  (docs/audits/UI_UX_AUDIT_2026-12-07.md) are fixed in severity
  order. H-1: the balance-check banner uses the warning tokens,
  Accept is demoted to an outlined secondary with Ignore at equal
  weight, and a confirm dialog guards any order-of-magnitude jump
  (the R-104 collapse); M-1: the spending chart gained a labelled
  max/half y-axis, per-bar value labels and wider bars; M-2: history
  rows title themselves with the transaction description (date keeps
  the subtitle, the kind label fills an empty detail slot); M-3: one
  primary on Accounting (Bank "Check SMS" outlined, the hero variant
  documented as the on-hero form); M-4: the QR "Try again" uses the
  dark-theme primary on the black camera surface; M-5: every
  unvalued asset shows the "No rate yet" hint with copy disabled; M-6:
  the PIN setup form starts under the header; M-7: the authenticator
  card packs code + copy/edit/delete on one row (delete keeps its
  account-naming confirm); M-8: the hero keeps the D-156 flood with
  tighter vertical padding; L-1..L-11: title wrap, shorter restore
  label, keypad fill on the highest container tone, signed Toman
  totals with the unit, first-strong bidi for user content, the
  link-coloured sync toggle, the text-gated clear button, the
  build-time sync hint, the verified no-manual-add Bank note, the
  wrapped rate chips on wide windows, and the dropped unit-list
  subtitle. Side fix: the Dashboard scroll container is a non-lazy
  SingleChildScrollView â the fixed, short child set made the lazy
  ListView's extent estimation unstable (maxScrollExtent flipped 41 px
  and ballistics never settled). Verified locally: flutter analyze
  clean, 1361 tests green (new pin file test/ui_audit_r140_test.dart;
  affected expectations re-pinned), 101 harness renders regenerated
  (87 changed) and inspected, before/after pairs in docs/r140-fixes/.
  No version bump; no new dependencies. Only the owner can set
  Verified. Post-merge verification builds from main (release run
  47924181185, no tag) were downloaded and checked: the APK is
  signed with the permanent release key (APK Signature Scheme v2,
  certificate SHA-256 matches the fingerprint recorded in D-079/D-111
  C3:C6:7A:B0:B7:12:6A:E6:E5:D5:DF:CE:29:E3:36:0C:32:A3:43:EE:8C:
  9C:EB:A6:A5:7E:F6:97:B9:3D:E8:10, so it installs over v0.13.1
  with no uninstall), its versionName is 0.13.1 (pubspec
  0.13.1+1 unchanged), and the Windows bundle carries locket.exe
  (PE32+ x86-64) with flutter_windows.dll, the plugin DLLs and the
  data/ directory. No GitHub Release was published.
- R-139 REDO DONE (D-156, branch `redo-design-tokens-r139`, PR #6
  merged): the owner did not like the
  first alignment (PR #5, v0.13.1) and sent two sample dashboard
  mockups showing the look he wants. The redo keeps the 1:1 token
  translation (D-154/D-155) and corrects its application — the
  literal `--primary` is the main-action fill only (black button in
  light, off-white in dark); the accent blue is reserved for icons
  and active/selected states (segments, tabs, switches, checkboxes,
  progress, icon tiles, PIN dots, countdown ring); the hero is deep
  and neutral (light `#141414`, dark `#1F1F1D`), never the bright
  `#7AA7FF` flood; the five container tones are five distinct steps
  of the token ramp; the secondary button carries the strong
  `--border-strong` edge; all stale "cobalt" mentions are renamed
  to "accent". No version bump. Verified locally: flutter analyze
  clean, 1348 tests green, 101 harness renders regenerated (99
  changed) and inspected (12 renders read in light/dark x fa/en),
  before/after renders in docs/r139-redo/. Only the owner can set
  Verified.
- Owner review of the first design-tokens alignment (R-139): the
  mapping is recorded in D-155 and the before/after renders live in
  docs/r139-design-tokens/; superseded by the D-156 redo above.
- v0.13.1 release PUBLISHED (2026-12-07T18:01:06Z):
  https://github.com/001vcproject/Locket/releases/tag/v0.13.1 with
  app-release.apk (76,890,979 bytes) and locket-windows.zip
  (13,983,082 bytes); release run 47883454954 success, CI green on
  main (run 47883426630).
- UI/UX audit fixes (done 2026-12-07, D-153, PR #4 merged 2026-12-07
  dd9e0916, CI green on main run 47863797909; v0.13.1 release pending): per-number
  Rial/Toman parsing (R-133, the 10x Total Balance bug); Permissions
  Center buttons work — the channel name was 'locket.android/permissions'
  (dots) vs MainActivity's 'locket/android/permissions' (slashes) — plus
  a read-only status check and a visible message on a failed open
  (R-134); Reminders layout rebuilt with a toolbar row, one scrolling
  filter row and one "New due" action (R-135); bank-card sparkline
  removed (R-136); notification icon is the white vector L mark
  (R-137); one add action per page on Other Assets, Notebook,
  Authenticator and Profile detail, with a keyboard-open overflow fix
  on the Notebook/Other Assets empty states (R-138). Verified locally:
  analyze clean, 1335 tests green; 101 harness renders regenerated and
  inspected. Device-only checks in MANUAL_DEVICE_TESTING.md section 8.
- Phase 4 (done 2026-12-07, D-151/D-152): Dashboard rebuilt — hand-painted
  donut (bank + five valued categories, no fl_chart), net-worth trend
  sparkline on the hero, rates as horizontal chips with % arrows (no
  previous fetch = no change line), obligations card with 7-day pay/receive
  totals and the balance-after-this-month's-obligations line (Jalali month
  in Persian, Gregorian in English), Quick actions row (new transaction /
  new reminder / check SMS, the due sheet shared with the Reminders tab
  through one save path). Security polish — clipboard 30 s, TOTP codes
  masked until tapped (10 s auto-hide), FLAG_SECURE opt-in Lock setting
  (default OFF, applied before the first frame). Restorable backup — export
  v2 with dues, Import with preview counts + merge-by-id, encrypted full
  backup (R-091 scheme) including Authenticator/Notebook secrets and CVV2s,
  restore all-or-nothing at the secret layer. Notifications — payload tap
  routing to the owning tab, Paid/Snooze action buttons reusing markPaid,
  the dead-app Paid intent queued and drained on the next start. The
  abandoned flutter_local_notifications 18→23 upgrade found in the working
  tree was discarded (D-151).
- Owner review of everything shipped in the v0.11.0 train (v0.11.0–v0.13.0);
  only the owner can set Verified.
- R-104 Blu campaign SMS fix self-correction on the owner's phone (next real
  Blu balance SMS).

## Next step (one clear action)

v0.14.1 is PUBLISHED:
https://github.com/001vcproject/Locket/releases/tag/v0.14.1 with the
signed APK and the Windows zip. The owner installs v0.14.1 over
v0.14.0 (the signature is unchanged, no uninstall needed) and
checks the black screen is gone. If convenient, capture
`adb logcat | grep -i "locket startup"` on first launch to name the
step that failed in v0.14.0. Then work through
MANUAL_DEVICE_TESTING.md (sections 1–9): SMS pipeline,
notifications + Paid/Snooze, exact alarms, autostart/reboot,
FLAG_SECURE, full-backup restore round-trip, T3/T4 sync + Live pill,
rebuilt Dashboard, Permissions Center, Reminders layout, bank card,
notification icon, Total Balance after the next real balance SMS,
and the R-142/Ocean Blue checks. Phase 5 extras are the only
redesign work left after that — still waiting for his go-ahead
(their release version is to be decided).

## Known problems and risks

- v0.14.0 black screen fixed in v0.14.1 (R-143, released 2026-12-09).
  The exact failing step on the device is still unconfirmed without
  a logcat, and the fix has not been seen on the owner's phone yet
  (device check is the next step).

| Problem | Impact | Related requirement |
|---|---|---|
| D-159 floors: six palette pairs sit below the WCAG bar and are disclosed, not fixed by darkening an owner-chosen hue | Light muted on surface-2 4.42:1, light/dark muted on the High step 4.06 / 4.41, light accent text on the High step 4.18, light warning on its container 4.51 (marginal pass), dark control border on the nav-bar fill 2.98; in dark the hero flood is indistinguishable from the page (both `#0D1B2E`); the lock screen's disabled Unlock is a muted pill (WCAG-exempt as a disabled control). All pinned in the contrast suite and recorded in D-159 | R-142, D-159 |
| R-139 redo, R-140 audit fixes and the R-141 crash fix verified only in widget tests, harness renders, CI and the v0.13.2 artifact checks | `flutter analyze` clean and 1370 tests pass, 101 harness renders inspected, before/after renders recorded, PR #6 and PR #7 merged with CI green, and the published v0.13.2 passes the artifact checks (APK signature = the permanent release key, versionName 0.13.2, complete Windows bundle) — but the redo, the fixes and the crash fix have not been seen on the owner's real phone or Windows since v0.13.2, including the deep dark hero, the warning balance banner, and the Bank page after the SMS-channel replacement | R-139, R-140, R-141, D-156, D-157, D-158 |
| UI/UX audit fixes verified only in widget tests, harness renders and CI | `flutter analyze` clean and 1335 tests pass, 101 harness renders inspected, but nothing in this round has been seen on a real phone — including the Permissions Center buttons opening the right screens, the notification icon in the status bar, the Total Balance after the next real balance SMS, and the Reminders layout at real data sizes | R-133, R-134, R-135, R-136, R-137, R-138 |
| Stored balances may already hold 10x adjustments from mixed-unit SMS | A Rial balance stored undivided before the R-133 fix stays wrong until the next correctly parsed real balance SMS self-corrects it through the bank-wins adjustment (as with R-104); no data migration is applied without the owner's say-so | R-133, R-032 |
| Phase 4 verified only in widget tests, harness renders and CI | `flutter analyze` clean and 1315 tests pass (28 new), the donut/sparkline/chips render in the harness, but nothing in this phase has been seen on a real phone or Windows — including the FLAG_SECURE screenshot behaviour, the notification Paid/Snooze buttons, the full-backup restore round-trip, and the donut at real data sizes | R-113, R-119, R-130, R-131 |
| The PBKDF2 key-derivation is duplicated | full_backup.dart copies the R-091 derivation verbatim instead of sharing one helper — a deliberate D-152 choice to not touch shipped crypto mid-phase; consolidation is maintenance work for a later release | R-091, R-119 |
| v0.3.0 awaits the owner's review | The implementation is tested, but only the owner can confirm the result feels right and mark requirements Verified | R-053, R-054 |
| SMS reading has not been tested on a real phone | Inbox reading, live listening, and the background handler are unproven on a real device | R-013, R-015 |
| Fingerprint unlock is Android-only | Implemented natively through Android's BiometricPrompt (D-029), which avoids the broken local_auth Windows plugin; Windows stays PIN-only and the UI never offers fingerprint there | R-024 |
| Sync end-to-end device verification is pending | The sync engine, schema, and RLS are implemented and unit-tested against a fake transport (D-030), and the schema is live on the project; real Android-to-Windows verification against the same project is a manual step for the owner (`MANUAL_DEVICE_TESTING.md`) | R-026 |
| v0.5.0 cannot install over the currently installed app | v0.1.0–v0.4.0 were signed with a fresh per-run debug key, so their signatures differ from the permanent release key used from v0.5.0 onward; the owner must uninstall once and install v0.5.0 fresh. Uninstalling wipes local data: synced data comes back after sign-in, but Notebook secrets must be copied out first because they are device-local and never synced. Authenticator accounts are wiped too and have no export: each one must be added again from the service's own QR code or secret after the fresh install | R-058, R-059 |
| QR scanning and the release builds are not verified on a real phone or Windows | The Authenticator QR scanner (mobile_scanner), the Android release APK and the Windows release build are verified only by `flutter analyze`, the test suite, and the CI run on the combined push; a real-phone scan and a real-device check of the codes are still manual steps for the owner | R-059, R-048 |
| Real-time sync is live on the project but not yet verified on real devices | The Realtime publication SQL was applied to the live project on 2026-12-02 and verified; two-device realtime behaviour has not been verified on real devices yet | R-057 |
| Migration failure state is minimal | If secure storage is unavailable on first start, the Notebook shows a retry banner and keeps the legacy data untouched until the migration succeeds | R-054 |
| The Android release "vital lint" pass is disabled | `lintVital` on release builds died twice on CI with OutOfMemoryError: Metaspace on runner memory variance (third-party plugin sources and the app module); the quality gate stays `flutter analyze` + `flutter test`, and explicit lint runs remain possible | R-048 |
| A token-shaped string exists in the git history | Investigated (2026-12-02): the string is `ghp_` + 25 characters, while real classic PATs are `ghp_` + 36; it is synthetic screenshot seed data (dummy card numbers, sample emails), so revocation is not required. No history rewrite was done (owner approval required for that) | R-048 |
| Round 2 fixes verified only in widget tests and CI | `flutter analyze` clean and 890 tests pass, but nothing in this round was checked on a real phone or Windows — including FLAG_SECURE, the Windows JSON encryption, the portrait window, and the measured bank pager | R-077 |
| Round 4 fixes verified only in widget tests and CI | `flutter analyze` clean and 913 tests pass, but nothing in this round was checked on a real phone or Windows — including the strict mirror read, the clipboard read-back, and the SMS scan guards | R-077 |
| R-096 deep audit verified only in widget tests and CI | `flutter analyze` clean, 1108 tests pass, CI green on both jobs, but nothing in this round was checked on a real phone or Windows — including the strict sync reads, the TOTP trust-boundary validation, the empty-id guards, the hero contrast fixes, and the solid-cobalt screens | R-096 |
| v0.9.0 verified only in widget tests and CI | `flutter analyze` clean and 913 tests pass, the release builds are green in CI and the APK fingerprint is verified, but v0.9.0 was not checked on a real phone or Windows — including the redesigned screens, the motion polish, and the Windows portrait window | R-077, R-080 |
| Round 3 polish verified only in widget tests and CI | `flutter analyze` clean and 907 tests pass, but animation smoothness, the count-up, the ring sweep, the keypad shake and the new navigation state were not seen on a real phone or Windows | R-077 |
| "Forgot PIN" path exists but is untested on a real phone (U-N7, R-082) | The lock screen now has a "Forgot PIN?" path (D-081): ownership proved by a fresh Supabase password sign-in, new PIN replaces only the hash, no offline recovery by design. It was verified only in widget tests with a fake transport — the owner still needs to try a real forgotten-PIN reset on his phone | R-082, R-077 |
| Synced secrets have no end-to-end encryption (S-M1) | Secrets sync through Supabase as-is by the owner's explicit R-070 choice; only RLS protects them | R-070, R-077 |
| The Electric Cobalt redesign is verified only in widget tests, CI and harness renders | `flutter analyze` clean and 1030 tests pass, and 49 harness renders were inspected, but the new bold look has not been seen on a real phone or Windows | R-093, R-095 |
| v0.10.0 verified only in widget tests and CI | `flutter analyze` clean, 1108 tests pass, CI green on both jobs, release run green, and the APK fingerprint is verified, but v0.10.0 was not checked on a real phone or Windows — including the solid-cobalt screens, the R-087 to R-091 features, and the R-096 fixes | R-094 |
| v0.10.1 verified only in widget tests and CI | `flutter analyze` clean, 1121 tests pass, CI green on both jobs for the fix and the bump commits, release run green, and the APK fingerprint is verified, but v0.10.1 was not checked on a real phone or Windows — including the new sign-up mode, and whether creating the account from the app and the first sync to Windows actually work on his devices | R-097 |
| R-102 fixes are verified only in widget tests and harness renders | `flutter analyze` clean, 1132 tests pass (1124 + 8 new), but the page re-read and the stale-list guard have not been exercised on a real phone or Windows yet; the T3/T4 re-test is the device-level proof | R-102 |
| R-103 realtime policy is applied on the server but not yet proven from the devices | The realtime.messages join policy is on the live project (verified by read-back) and in schema.sql; whether the Live pill actually turns green on both devices after an app restart is still an owner check — if it stays Offline, the next suspect is the WebSocket path (network/VPN), not the database | R-103 |
| v0.10.5 fixes verified only in widget tests and harness renders | `flutter analyze` clean and the full test suite green, 93 harness renders inspected (Accounting switcher white-on-cobalt, logo cream tile, no sender on the card face, no rule under any page title, balance banner), but the fixes have not been seen on a real phone or Windows — including the "Locket" launcher label, the logo in the app bar, and the "Balance looks wrong" banner | R-106, R-107, R-108, R-109, R-110, R-116 |
| Phase 1 verified only in widget tests and harness renders | `flutter analyze` clean and the full test suite green, harness renders inspected (More, Vault, nav, Dashboard, Accounting), but nothing in this phase has been seen on a real phone or Windows — including the Jalali dates, the Vault tab, the balance-hide eye, and the lighter cards | R-105, R-117, R-121, R-122, R-123, R-124, R-125 |

## Waiting on the owner

- Install v0.13.1 when the release publishes, then work through
  `MANUAL_DEVICE_TESTING.md` — now sections 1–7: the SMS pipeline,
  fingerprint, sync between the two devices, the notification behaviours
  and the Paid/Snooze actions, FLAG_SECURE, the full-backup restore
  round-trip, and the rebuilt Dashboard. Only the owner can set Verified.
- Re-test T3 and T4 (sync both ways) and re-check the Live sync pill on
  both devices after an app restart (R-103).
- Send UI screenshots for anything that looks off after the rebuild —
  especially the Dashboard donut with his real data.
- Confirm the project name "Locket" when convenient.

## How to run / test right now

1. Install Flutter 3.50.1.
2. Run `flutter pub get` in the project root.
3. Run `flutter run` with an Android or Windows target.
4. Run `flutter analyze` and `flutter test` to check the code.

## Session log

Newest first, one short entry per session. Older entries live in
docs/archive/STATUS-history-2026-12-05.md and
docs/archive/STATUS-history-2026-12-07.md.

- 2026-12-09: v0.15.0 RELEASED (PR #10 merged, tag v0.15.0). The
  2026-12-09 fix batch (R-144..R-150) shipped: R-144 Rial/Toman
  stored-balance reconciliation on re-scan (D-162); R-145 daily
  rates card vertical rows + Ocean Blue gradient (D-163); R-146
  bigger hero, smooth Catmull-Rom chart, card gradients (D-164);
  R-147 Ocean Drift plan + Phase 1 tokens/shell (D-165, Phases 2-5
  remain); R-148 Overview accordion with animated chevron (D-164);
  R-149 Bank Accounts redesign on the Blu model, Monthly Report
  moved here (D-166); R-150 header search/notifications/profile +
  local-only Profile page (D-167). Integration: all seven day
  branches merged locally (integrate-day-fixes-2026-12-09), D-162
  collisions renumbered D-162..D-167, duplicate 'transactions' l10n
  key fixed; flutter analyze clean, full suite 1517/1517 passed,
  26 goldens regenerated and inspected. Pushed via the Git Data API
  (local git push has no credentials) as one commit on branch
  integrate-day-fixes-2026-12-09, PR #10, CI green (run
  48362012248). Merged as 77fa7bd3; version bump to 0.15.0+1
  (commit 7b94c585); annotated tag v0.15.0 (ed39d73b). Release run
  48365747611 success after a re-run: the first Windows build failed
  because the GitHub runner lacked `unzip` for the Flutter setup
  (not a code problem — the CI Windows job had passed earlier that
  day); the re-run landed on a working runner. Release published
  2026-12-09T18:09:52Z: app-release.apk (77,136,607 bytes,
  versionName 0.15.0, certificate SHA-256 fingerprint matches the
  permanent release key exactly) and locket-windows.zip
  (14,004,451 bytes, integrity test passed). Full-page screenshots
  of every changed section sent to the owner in one zip
  (locket-v0.15.0-screenshots.zip). R-144, R-145, R-147, R-149,
  R-150 now Done; only the owner can set Verified, on his phone.

- 2026-12-09: Integration of the day's fix batch (R-144..R-150),
  local branch `integrate-day-fixes-2026-12-09`, base main 9d9fb91.
  All seven day branches merged locally in order (R-144, R-145,
  R-146+R-148, R-147 plan, R-147 Phase 1, R-150, R-149). Decision
  IDs renumbered so each is unique: D-162 R-144, D-163 R-145,
  D-164 R-146/R-148, D-165 R-147 Ocean Drift, D-166 R-149,
  D-167 R-150. Conflicts resolved: app_shell keeps R-150's header
  (search/notifications/profile, no brand) with R-147's LocketTabStack
  cross-fade; bank_accounts_page keeps both R-144's reconcile hook
  and R-149's unified list; app_strings had a duplicate
  'transactions' key (R-149 added one that already existed) — the
  duplicate was removed in commit 1706b38. Verified on the
  integrated tree: flutter analyze clean; full suite 1517/1517
  passed (the pre-existing pin_lock_test timing flake did not fire);
  screenshot harness regenerated 26 goldens from the combined UI
  and they were inspected (dashboard hero/rates/Overview, Bank
  cards + Monthly Report + Transactions, shell header without
  brand). NOT yet on GitHub main, no version bump, tag, build or
  release. Next: push the tree via the Git Data API (local git push
  has no credentials), open a PR, wait for green CI, then confirm
  the release version with the owner (R-049) before bumping.

- 2026-12-09: R-144 in progress (branch `fix-rial-toman-r144`,
  recorded in REQUIREMENTS.md first): the owner's Total Balance was
  10x too large (23,223,814,512 Toman shown, ~2,322,381,451 real).
  Root cause confirmed: stored balances held pre-R-133 Rial values
  stored undivided; the R-133 parser is correct for new SMS, so no
  new balance SMS meant no self-correction. Implemented
  `LedgerStore.reconcileBalanceToStated` + a re-scan hook in
  `bank_accounts_page.dart` that reconciles each account from its
  newest balance SMS (re-parsed with the current parser); the
  adjustment reuses its deterministic id, so the stale 10x
  adjustment is replaced, not doubled. A test-driven fix: the first
  version computed the adjustment against the full ledger sum and
  the test caught the replaced adjustment being subtracted twice
  (balance came out -20,901,433,061); the amount is now computed
  against the sum of the other documents. Verified: flutter analyze
  clean, 5 new R-144 tests green, focused ledger/SMS set 92/92
  green; full suite 1454/1454 passed.

- 2026-12-09: R-145 daily rates card redesign (branch
  redesign-rates-card-vertical, D-163): vertical rows of rates
  instead of the horizontal chip strip, plus a subtle Ocean Blue
  gradient on the card (cardSurface -> surfaceContainer, both
  themes). `flutter analyze` clean; focused tests pass (22 tests:
  daily_rates, rates_response_cap, refresh_dedupe, dashboard
  widget, phase4 dashboard); golden harness green after
  regenerating 18 dashboard/shell goldens (baseline green on main,
  before/after in docs/r145-rates-card/). Full suite on the branch:
  everything passes except the pre-existing PIN unlock timing test,
  which fails identically on main. No merge, no build, no version bump.

- 2026-12-09: R-146 + R-148 DONE on branch `hero-card-bigger-smooth-chart`
  (D-164, no merge, no release — owner decides; the owner later said
  to build after all of the day's fixes are done, which the parent
  agent coordinates): the owner said the Total Balance hero feels
  small, its sparkline looks like a straight diagonal, and he wants
  gradients on the cards (green gradient rates card from another
  project as the effect reference, not the colour), and that the
  Overview chevron swaps instantly instead of rotating with an
  instant expand/collapse. R-146: hero padding 24 px, balance figure
  56 px, sparkline 64 px as a Catmull-Rom spline with a gradient
  fill, hero gradient (deep navy easing 8% toward on-hero ink, both
  stops deep navy, D-159 contrast holds), subtle Ocean Blue card
  gradients on the summary/donut/dues cards (opt-in LocketCard
  gradient, no palette change; rates card untouched — R-145, separate
  agent). R-148: Overview is a smooth accordion (TweenAnimationBuilder
  + Align heightFactor, AnimatedRotation chevron, motion tokens,
  reduced-motion aware); content mounts on expand and unmounts when
  the collapse finishes, so a settled collapsed fold keeps the
  summary values and the donut out of the widget tree. Sweep: no
  other collapsible/accordion section of the same kind exists in the
  app. Verified locally: flutter analyze clean, 14 new tests green
  (test/dashboard_hero_r146_test.dart, test/overview_collapse_r148_test.dart)
  plus 123 dashboard/design-system regression tests green; dashboard
  harness renders regenerated and inspected, before/after pairs in
  docs/r146-hero/. Correction after the first full-suite run: the
  56 px figure is now the `balanceHero` token itself (was a call-site
  override) — the token is hero-only, and the override broke the
  D-052 test that pins the figure to the token. Full suite re-run:
  1462 passed, 1 failed — the `pin_lock_test` 100k-iteration timing
  test only, a known pre-existing timing flake under the loaded VM
  (it passes 19/19 standalone and the R-145 agent recorded the same
  failure on main). Only the owner can set Verified, on his phone.

- 2026-12-09: R-147 Phase 1 DONE (branch
  animations-phase1-tokens-shell, D-165): the owner chose the
  "Ocean Drift" style. Tokens added (micro 100 ms, slow 600 ms,
  spring ~1.12x overshoot, drawIn), page transition upgraded
  (push: fade + rise 16 px + scale 0.98→1 in 300 ms; pop: fade +
  sink 8 px in 200 ms), tab switching cross-fades (LocketTabStack
  keeps every page mounted), navigation chrome fades in with the
  hero, LocketEntrance rises 12 px and starts from a post-frame
  callback with a Timer-owned stagger delay. The dashboard wave
  delay values (0/70/140/210 ms) are NOT applied here: they are
  hardcoded in dashboard_page.dart, owned by the parallel
  R-145/R-146 jobs; Phase 2 applies them once those land.

- 2026-12-09: R-147 animation plan written (branch
  animations-plan-r147, plan only): audited the current motion
  system (see docs/animations/ANIMATION_PLAN.md) and proposed the
  "Ocean Drift" signature style with Calm Fade and Playful Pop as
  alternatives. No app code changed; `flutter analyze` clean.
  Owner chose "Ocean Drift" 2026-12-09; Phase 1 (tokens + shell)
  implemented on branch animations-phase1-tokens-shell (D-165).

- 2026-12-09: R-150 implemented (D-167, branch `appbar-profile-r150`):
  header actions + Profile + search. The AppBar brand mark is deleted
  (the flutter_svg import drops from the shell; the package is still
  used by the lock screen); the header now holds a search button
  (SearchPage over ledger/accounts/Notebook), a notifications button
  (the existing Notifications & background page) and a profile avatar
  (initial letter, person icon when empty) that opens the Profile
  page. The profile is stored locally only (D-167 — the R-145 branch
  also used D-162, so this decision is D-167; confirm the number at
  merge). TDD: the two pure-logic test files failed first (missing
  implementation files), then green. Verified: flutter analyze clean,
  29 new tests green, 2 shell goldens regenerated and inspected.
  Full suite: 1474 passed, 4 failed — three were old tests pinning
  the removed brand (U-N8, more_page_test, navigation_labels_test),
  re-pinned to the new header and now green (58/58 in the six
  files); the fourth is the pre-existing pin_lock_test timing
  failure (2504 ms vs the 2000 ms limit) that also fails on main
  and is unrelated to this change. No version bump, no merge,
  no release.

- 2026-12-09: R-149 Bank Accounts redesign in progress (D-166,
  branch `redesign-bank-accounts-blu`, local only): the Blu-model
  redesign implemented — swipe pager of bank cards on top, then a
  unified transaction list for all accounts (newest first, Blu row
  shape, bank + account on every row, explicit +/- amount, reason
  small under the title, 'waiting for reason' line in the row
  detail, tap opens the existing reason sheet). The Monthly Report
  button moved from the Accounting tab into this section (above
  the transactions list, same SpendingReportPage); the View history
  and Record transaction buttons are removed. Verified: flutter
  analyze clean; full suite 1453/1453 green (the first run caught
  the 2 owner-directed changes in the R-089 and spending-report
  tests, both updated; the pre-existing pin_lock timing failure
  passed on the re-run). Harness renders for the changed pages not
  regenerated (the render harness is not in this branch). No merge,
  no build.

- 2026-12-09: R-143 merged and v0.14.1 released (PR #9, D-161):
  the owner told the agent to merge and release 0.14.1. CI went
  green on the PR head 209f9db (run 48146180148); PR #9 merged
  fe187db. Version bump 0.14.1+1 (f0791a7), tag v0.14.1, release run
  48151967879 success; v0.14.1 published with app-release.apk
  (77,038,255 bytes, fingerprint = the permanent release key,
  verified from the v2 signature block) and locket-windows.zip
  (13,985,349 bytes, zip integrity checked). The bump commit was
  created through the GitHub API because the local clone cannot
  push over HTTPS (no credential helper, gh not logged in). Docs
  record the merge and release.

- 2026-12-09: R-143 verification (ZCode): the MOYU patch applied to
  main (3b49df1) as commit 324700c, docs state corrected (the PR did
  not exist yet), then verified with the project SDK (Flutter
  3.50.2 / Dart 3.14.2): flutter analyze clean; full suite
  1447 -> two startup_resilience failures (pending entrance-motion
  timer) -> harness settle-pump fix in pumpUntilShell -> 1449 green.
  Status lines updated to the verified state; PR opened with the
  branch push; CI is the remaining gate. No bump, no tag, no
  release.

- 2026-12-09: R-143 / D-161 — v0.14.0 black screen on launch.
  lib/main.dart is identical in v0.13.2 and v0.14.0; the only
  pre-runApp() code that changed is sweepForOverdues (R-D9), but all
  ten awaited startup steps were unbounded and unguarded. Launch
  path rebuilt as startLocket(): guarded first-frame reads, deferred
  notification start-up. New test file startup_resilience_r143_test
  (throw / hang / locale+theme / guard / order / source guard).
  Analyze and tests not run in-session (no Flutter SDK available);
  CI must confirm. No version bump, no merge, no release.

- 2026-12-08: R-142 merged and v0.14.0 released (PR #8, D-159/D-160):
  the owner told the agent to merge (he does not merge himself) and
  ship R-142 as v0.14.0. CI went green on the fixed head 02941c5
  (both jobs success) after the Windows failure on d9b1450 — one
  R-D9 test, fixed by arming the persisting fake vault per D-072
  (commit 02941c5). Merged as 093f54a3; version bump 0.14.0+1
  (424a8201); tag v0.14.0; release run 48121059882 success; v0.14.0
  published with app-release.apk (76,939,951 bytes, fingerprint =
  the permanent release key, versionName 0.14.0) and
  locket-windows.zip (13,984,229 bytes). Only the owner can set
  Verified, on his phone.

- 2026-12-08: R-142 Phase B — Ocean Blue palette (D-159, branch
  declutter-r142-ocean, RED + GREEN commits): the owner-supplied
  palette translated into `lib/core/design_system/colors.dart`
  (TDD red first — 36 re-pinned tests failed against the D-156
  tokens for the intended reason, then green). Light: pale blue
  `#F4F8FF` page, navy `#12263F` text, blue primary `#2563EB`
  (white label); dark: deep navy `#0D1B2E` page, pale blue
  `#EAF2FC` text, blue primary `#3B82F6` (navy label); hero deep
  navy `#0D1B2E` in both themes (17.31:1). The 12 raw-palette WCAG
  failures carry mitigations (light text-accent `#2563EB`, success
  `#047857`, warning `#B45309`, danger `#B91C1C`, derived
  border-strong, navy on-colours, dark text-accent `#38BDF8`); the
  remaining below-bar pairs are pinned as D-159 floors. Two
  plan deviations, both recorded in D-159: the dark container ramp
  is not monotonic (Low is the `--sidebar` token, one step below
  the card) and the plan's chart-axis values fail 3:1, so they were
  replaced with `#6E8CB5` / `#5B7FA6`. The text-colour guard now
  exempts disabled controls per WCAG 1.4.3 (lock screen's disabled
  Unlock). `theme.dart` needed no wiring change; `design-tokens.css`
  stays frozen at D-156, superseded for colours. Verified locally:
  flutter analyze clean, full suite green (1442 tests, 28 new),
  all 113 harness renders regenerated and inspected in light/dark
  x fa/en (7 renders read: dashboard en light + fa dark, settings
  en light + fa dark, bank en light, lock en light, accounting fa
  dark — all legible, no overflow, per-bank gradients unchanged),
  six palette before/after pairs in docs/r142-declutter/. No
  version bump, no merge, no release. The PR opens next.

- 2026-12-08: R-142 Phase A — all 15 de-clutter recommendations
  implemented (D-160, branch declutter-r142-ocean, one commit per
  recommendation + a re-pin commit for the 12 tests the full suite
  caught afterwards): R-D1 copy swaps (73 -> 62 snackbar sites);
  R-D2 bare AppBar + 8 renders; R-D3 dead weight + the
  dynamic-prefix key fix; R-D4 price-alerts hidden, security row
  relabelled; R-D5 session-gated store error (six sites); R-D6
  folded Overview + 3 tiles; R-D7 one door per room; R-D8 Data &
  backup sub-page; R-D13 copy diet + the 'لاست' typo fix; R-D9
  notification diet (D-160); R-D10 LocketFloodScreen; R-D11
  hairline + chartLabel; R-D12 dark-scheme scanner; R-D14 hero-only
  balance eye; R-D15 MorePage inlined. Harness: the r096_export
  render follows Export to the sub-page; the permissions renders
  mock the native channel so the rows show instead of skeletons.
  Verified locally: flutter analyze clean, 1414 tests green (44
  new), 113 harness renders regenerated and inspected in
  light/dark x fa/en, before/after pairs in docs/r142-declutter/.
  No version bump, no merge, no release. Phase B (Ocean Blue,
  D-159) followed — see the entry above; the PR opens after it.

- 2026-12-08: UI/UX de-clutter audit (docs only, no code, no
  release): the owner felt the app has grown cluttered; a whole-app
  read-only sweep (every screen, overlay, banner, snackbar and flow,
  headline numbers re-verified by grep on main @ ce692a3) produced
  22 findings and 15 prioritized recommendations. The clutter is
  behavioral, not visual: 73 snackbar sites (mostly self-evident
  confirmations), one bank SMS chaining up to 4 surfaces, 3
  reminders + a daily sweep per overdue due re-armed at every app
  start, five doors to Check SMS, a 10-section dashboard, a
  five-concern settings page, plus dead components/tokens and 16
  orphan l10n keys. Full report:
  docs/audits/UI_UX_DECLUTTER_AUDIT_2026-12-08.md. Awaiting owner
  selection (P0/P1/P2) before any round opens.

- 2026-12-08: R-141 crash fix and the v0.13.2 release (D-158, PR #7
  merged 6f4b0a3): the owner's phone went black on the R-140
  verification build — another_telephony re-replied a stale channel
  on any permission result with code 1 (the POST_NOTIFICATIONS code),
  crashing with IllegalStateException: Reply already submitted. The
  plugin is replaced by the in-app `locket/android/sms` channel
  (bounded inbox query + guarded live receiver in MainActivity;
  SmsService surface unchanged; the foreground re-scan stays the
  reliable path; the background isolate and pending_sms dropped with
  the plugin). Verified locally: analyze clean, 1370 tests green
  (9 new). Version bump 0.13.2+1 (699da3b), CI green (run
  47955976384), tag v0.13.2, release run 47957825552 success;
  v0.13.2 published with app-release.apk (76,972,699 bytes,
  fingerprint = the permanent release key) and locket-windows.zip
  (13,982,879 bytes).

- 2026-12-08: R-140 close-out — PR #6 (the R-139 redo plus the
  R-140 audit fixes) merged to main by the owner 2026-12-07T21:32:34Z
  (merge commit 01f39331); CI green on main (run 47924072864, both
  jobs flutter analyze + flutter test + release build). Post-merge
  verification builds ran without a tag (release run 47924181185):
  the artifacts locket-android-apk (app-release.apk, 77,038,435
  bytes) and locket-windows (Release bundle, locket.exe PE32+
  x86-64 + flutter_windows.dll + plugin DLLs + data/) were
  downloaded and verified — the APK signs with the permanent
  release key (v2 scheme, cert SHA-256 matches the fingerprint
  recorded in D-062) and carries versionName 0.13.1 (pubspec
  0.13.1+1 unchanged, no bump). No tag, no GitHub Release — the
  release version is the owner's call.

- 2026-12-08: R-140 — the 20 phase-2 audit findings fixed (D-157,
  branch redo-design-tokens-r139, PR #6): the balance banner is a
  warning with a demoted Accept and an order-of-magnitude confirm
  (H-1, D-137's styling superseded); the spending chart has a value
  scale with per-bar labels (M-1); history rows carry the
  description as the title (M-2); Accounting has one primary and the
  Bank "Check SMS" is outlined (M-3); the QR "Try again" uses the
  dark-theme primary on the black camera surface (M-4); the
  "No rate yet" hint covers every unvalued asset with copy disabled
  (M-5); the PIN setup form starts under the header (M-6); the
  authenticator card packs code and copy/edit/delete on one row
  (M-7); the hero keeps the D-156 flood with tighter vertical
  padding (M-8); and the eleven Low items (L-1..L-11) — title wrap,
  shorter restore label, keypad fill token, signed Toman totals with
  the unit, first-strong bidi, link-coloured sync toggle, text-gated
  clear, build-time sync hint, the verified no-manual-add Bank note,
  wrapped rate chips on wide windows, dropped unit-list subtitle.
  Side fix: the Dashboard scroll container is a non-lazy
  SingleChildScrollView (the lazy ListView's extent estimation
  flipped maxScrollExtent by 41 px and ballistics never settled when
  the resting position crossed the build boundary). Verified
  locally: flutter analyze clean, 1361 tests green (12 new pins in
  test/ui_audit_r140_test.dart plus re-pinned expectations), 101
  harness renders regenerated (87 changed) and inspected in
  light/dark x fa/en, before/after pairs in docs/r140-fixes/. No
  version bump, no new dependencies; docs recorded as R-140/D-157.

- 2026-12-07: R-139 REDO (D-156, branch redo-design-tokens-r139):
  the owner did not like the first alignment and sent two sample
  dashboard mockups (dark + light) showing the look he wants. The
  first alignment's lib/test changes were reverted to the 93c276b3
  content and re-implemented per R-139 + D-154 + D-156: the literal
  `--primary` is the main-action fill only; the accent blue is
  reserved for icons/active/selected states (segments, tabs,
  switches, checkboxes, radios, progress, icon tiles, PIN dots,
  countdown ring, selected date day, active page dots, check marks);
  the hero is deep and neutral (light `#141414` with white content
  18.42:1, dark `#1F1F1D` with off-white content 14.85:1, pills
  12.27:1 / 9.49:1); the five container tones are five distinct
  steps of the token ramp; the secondary button carries the strong
  `--border-strong` edge; identity tiles use the accent container;
  the spending bars use `--chart-1`; all stale "cobalt" mentions
  renamed to "accent". No version bump. Verified locally: flutter
  analyze clean, 1348 tests green (one guard test re-pinned to the
  accent-container selection, then the full suite re-run green), 101
  harness renders regenerated (99 changed) and inspected in
  light/dark x fa/en, before/after renders in docs/r139-redo/. PR
  for the owner to merge himself; no merge, no release.

- 2026-12-08: Design-tokens alignment (R-139, D-154, branch
  design-tokens-r139): docs/design-tokens.css translated 1:1 into
  Dart tokens in lib/core/design_system/colors.dart
  (LocketColorScheme.light/dark + LocketChartPalette; raw hex lives
  only there); theme re-wired (scrim/selection/focus = accent,
  sheets/dialogs/popovers = --surface-raised, control borders =
  --border-strong, shadow tint per theme); hero flood = the accent
  (tokens win over cobalt) with onHero/heroChipFill/onBrandGradient
  tokens; donut slices = --chart-1..--chart-6 (dashboardBarColors
  removed); info banner = --info; QR scanner chrome re-pointed to the
  token constants; bank monogram initial pairs with its white circle.
  Verified locally: flutter analyze clean, 1340 tests green, 101
  harness renders regenerated and inspected, before/after renders in
  docs/r139-design-tokens/. Merged as PR #5 (merge commit 82fe5c3);
  CI green on main (run 47883426630); the tag v0.13.1 pointed at the
  merge commit and the release run 47883454954 succeeded — v0.13.1
  published with the signed APK and the Windows zip (the APK keeps
  the permanent release key, so it installs over v0.13.0 with no
  uninstall).

- 2026-12-07: Docs updated for the ZCode handoff (R-139, D-154):
  the owner's design-tokens.css is stored at docs/design-tokens.css
  and recorded as the design-system source of truth; STATUS, ROADMAP
  and the audit-fixes entries now record that PR #4 is merged
  (dd9e0916) and CI is green on main (run 47863797909). No code
  changed; v0.13.1 release still pending.

- 2026-12-07: UI/UX audit fixes from the owner's phone reports (R-133–
  R-138, D-153, branch fix-uiux-audit-2026-12-07, PR pending the owner's
  merge): per-number Rial/Toman parsing (the 10x Total Balance bug);
  Permissions Center buttons work (channel-name dots vs slashes);
  Reminders layout rebuilt (toolbar + scrolling filters + one add
  action; 320 px overflow test); bank-card sparkline removed;
  notification icon is the white vector L mark; one add action per page
  on Other Assets, Notebook, Authenticator and Profile detail.
  Verified locally: analyze clean, 1335 tests green; 101 harness renders
  regenerated and inspected. Follow-up the same day: the full suite
  caught 8 overflows at 320 px (Notebook header, Profile Detail AppBar)
  — fixed by stacking PageHeader actions below 480 px and an icon-only
  add action below 420 px; suite green again. No merge, no release —
  the owner merges the PR himself; Phase 5 (v0.14.0) still waits for his
  go-ahead.

- 2026-12-07: Phase 4 done and v0.13.0 released — full entry in
  docs/archive/STATUS-history-2026-12-07.md.
