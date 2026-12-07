# STATUS.md: Where the project is right now

This is a live snapshot of the project. Anyone who reads it, human or AI, should quickly understand what's been done, what's happening now and what comes next. It's the most useful file when I switch from one assistant to another, so it gets updated at the end of every work session. It's written in English only.

Last updated: 2026-12-07
Updated by: overnight agent (Phase 4 done)

---

## In one line

Phase 4 of the redesign is DONE and RELEASED as v0.13.0 (2026-12-07): the
Dashboard rebuild (R-131 donut + sparkline + rates chips +
balance-after-obligations + quick actions), the security polish (R-130 30 s
clipboard, TOTP tap-to-reveal, FLAG_SECURE as an opt-in Lock setting), the
restorable backup (R-119 standard import merge-by-id + the password-encrypted
full backup with the vault secrets), and the R-113 notification tap routing +
Paid/Snooze actions. Commit 92b609e (phase) + be9c4d5 (0.13.0+1 bump), one
batched push, CI run 47801138973 green, release run 47802600841 success,
release https://github.com/001vcproject/Locket/releases/tag/v0.13.0 with
app-release.apk (77,038,379 bytes) and locket-windows.zip (13,986,609 bytes);
the APK fingerprint matches the permanent release key, so it installs over
v0.12.0 with no uninstall. Verified locally: `flutter analyze` clean, 1315
tests green on Flutter 3.50.1. Nothing in this phase has been seen on a real
phone or Windows. The full run record is OVERNIGHT_REPORT.md.

## Current phase

The v0.11.0 redesign train is on its last car: Phases 1–4 are DONE and
shipped as v0.11.0, v0.12.0 and now v0.13.0 (Phase 4). v0.14.0 = Phase 5
extras (price alerts with dedupe, net-worth history chart, Jalali monthly
report), owner-approved in D-143 — that is the only redesign work left.
Everything shipped in this train is verified only in widget tests, CI and
harness renders; the device-level checks are queued in
MANUAL_DEVICE_TESTING.md sections 4–7.

## In progress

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

The owner installs v0.13.0 and works through MANUAL_DEVICE_TESTING.md
sections 4–7 (notifications + actions, FLAG_SECURE, backup restore,
dashboard), re-runs the T3/T4 sync tests, and sends UI screenshots where
something looks off. Then Phase 5 (v0.14.0) is the only redesign work left.

## Known problems and risks

| Problem | Impact | Related requirement |
|---|---|---|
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

- Install v0.13.0 when the release publishes, then work through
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
