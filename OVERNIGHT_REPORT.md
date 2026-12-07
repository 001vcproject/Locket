# OVERNIGHT_REPORT.md — the redesign run, start to finish

Date of this report: 2026-12-07. Author: the overnight agent.
This is the honest, complete record of the overnight redesign run
(owner authorization D-143): what changed in each phase, what was
migrated, what was decided, what failed, what was skipped, and what
still needs a real device.

## 0. Where the run started and where it ended

- Start state: `main` at `e3c545a` (v0.12.0 + desugaring fix D-150),
  pushed and released. Phases 1–3 of the redesign were already done by
  earlier sessions of this run (v0.11.0 and v0.12.0 tagged and released
  on 2026-12-06). Per the instruction "never redo finished work", the
  run continued from the current state.
- End state: Phase 4 done in one commit (`92b609e`), version bumped to
  0.13.0+1 (`be9c4d5`), both pushed in one batched push, CI run
  47801138973 green, tag v0.13.0 → release run 47802600841 success,
  release https://github.com/001vcproject/Locket/releases/tag/v0.13.0
  with app-release.apk (77,038,379 bytes) and locket-windows.zip
  (13,986,609 bytes). The APK fingerprint matches the permanent release
  key (the release workflow verifies it), so it installs over v0.12.0
  with no uninstall.
- Requirement ledger: R-113, R-119, R-130 and R-131 are Done (only the
  owner can mark anything Verified). The whole redesign train now has
  exactly one phase left: Phase 5 / v0.14.0 (price alerts with dedupe,
  net-worth history chart, Jalali monthly report — owner-approved in
  D-143).

## 1. What each phase changed (the whole run, for one-place reading)

### Phase 1 — foundation (v0.11.0, done earlier in this run; D-141–D-145)
Design tokens audited and frozen; Jalali calendar via `jalali_date` with
a custom picker (storage/sync stay Gregorian; Jalali in Persian mode,
Gregorian in English); five tabs Dashboard / Accounting / Reminders /
Vault / More with Notebook + Authenticator inside Vault behind a
segmented control; More rebuilt as a grouped premium list with an
Appearance radio sheet; balance-hide eye (local-only, persisted); lighter
cards (plain surface, elevation 2, no border — reversing part of R-093);
one refresh per page; skeletons. One Windows-only "pending timer" failure
class was root-caused (unmocked secure-storage channel + the 2 s timeout)
and fixed at the source (D-145), then generalized into a shared test
helper (D-147) after the second Windows-only red run.

### Phase 2 — assets + bank card (v0.11.0, done earlier in this run; D-146)
Valued assets with live Toman pricing behind the `PriceProvider`
interface (TGJU behind it; crypto = USD price × dollar rate — the spec
example 10 SOL × 58.9 × 294,000 = 173,166,000 Toman is unit-tested);
reactive revaluation with exactly one trigger (the rates load); stale
badge with the cached timestamp; Bahar/half/quarter coin slugs verified
live and fetched as OPTIONAL (a failing variant degrades, never blinds
the five core rates); nightly net-worth snapshots (cap 365, local-only)
with the app-open fallback; the new-asset form (kind → symbol → amount
with a live Toman preview); the bank card redesigned to a true 1.586:1
face with per-bank gradients (24 banks, all pinned 4.5:1 with white),
masked number with 5 s tap-reveal, flip back with CVV2/expiry/IBAN/
account number each with copy, peek carousel, balance sparkline, per-card
low-balance threshold (default 1,000,000 Toman), one refresh per screen;
own-account transfers with normalised reason chips excluded from every
report (R-118).

### Phase 3 — Dues + notifications + permissions (v0.12.0, done earlier in this run; D-148, D-149, D-150)
The Reminders tab is real: the unified Due model (kind + direction;
debt/credit are directions, D-132), list + Jalali calendar + filters,
Pay/Receive/Net header, installment series (cap 60, day-clamping monthly
step), monthly tasks (cap 24), mark-as-paid that posts a `source: 'due'`
document with `dueId` and the MANDATORY double-count protection (an
SMS before or after mark-paid is LINKED, never booked twice — both
orders tested; undo removes a posted document, unclaims a bank-recorded
one; partial payments accumulate). Sync entity `due`. Notifications:
flutter_local_notifications 18 + timezone (Asia/Tehran) + workmanager
12 h sweep + app-start reschedule as the reboot/update fallback; four
channels; generic lock-screen text; low-balance fire-once with re-arm;
per-category toggles + quiet hours (device-local, never synced). The
Permissions Center with the `locket/android/permissions` channel, live
statuses + Fix buttons + OEM deep links (MIUI/Huawei/Oppo/OnePlus) and
the honest "Can't be checked" autostart row. The v0.12.0 CI run failed
once on Android with a desugaring error — fixed by enabling core library
desugaring in the app module (D-150, the plugin's documented step); the
tag was re-pointed.

### Phase 4 — dashboard + security + backup + notification actions (v0.13.0, done this session; D-151, D-152)
- **Dashboard rebuild (R-131)**: the bar chart became a hand-painted
  DONUT — one slice per non-zero category, bank first, fractions summing
  to exactly 1.0 (the last live slice absorbs the remainder), reusing the
  pinned C-S04 colour ramp; a Flexible+FittedBox legend and centre total
  that cannot overflow at 320 px (the existing overflow test caught the
  first version and now pins the fix). The hero gained the net-worth
  TREND SPARKLINE (newest 30 daily snapshots, white on cobalt, invisible
  under two points). Rates became horizontal CHIPS with the % change from
  the previous fetch (green/red arrows; no previous set = no change line,
  never a fake 0%; crypto shows the USD price secondary). The obligations
  card shows the 7-day pay/receive totals plus "after this month's
  obligations" = total − `monthRemainingPayablesToman`, the month being
  the JALALI month in Persian and the Gregorian month in English
  (D-143(2)). The Shortcuts section became "Quick actions": new
  transaction (manual sheet; without accounts, the honest R-033 note),
  new reminder (the SAME add sheet as the Reminders tab through one
  public save path `saveDueFromSheet`, monthly recurrence and R-128
  reminders included), check SMS — with the Notebook and monthly-report
  tiles kept below so no entry point was lost.
- **Security polish (R-130)**: clipboard auto-clear is now ONE 30-second
  delay for every copy including TOTP codes (the S-S3 mechanism — read
  back before clearing, generation guard — is unchanged and still
  tested). Authenticator codes are MASKED (`••••••`) until tapped,
  revealing for 10 seconds with a per-account auto-hide timer (tapping
  again restarts the window; the copy button copies the real code
  WITHOUT revealing it). FLAG_SECURE is back as an OPT-IN setting in
  Lock settings, default OFF (D-143(3) supersedes the D-083 removal): the
  choice is a device-local preference applied BEFORE the first frame on
  every start, through one `setFlagSecure` method on the existing
  `locket/android` channel in MainActivity.kt (window flags set/cleared
  on the UI thread; best-effort no-op on Windows and in test hosts).
  The countdown ring keeps its last-5-seconds red sweep (unchanged).
- **Restorable backup (R-119)**: the export format is now v2 with DUES
  included (v1 files still import and read as zero dues). New Import:
  the whole file is parsed and validated BEFORE anything is written
  (format marker, version 1–2, every row through its model, an empty id
  = corruption fails everything), preview counts are shown, and after
  the confirm tap rows MERGE BY ID — existing ids replaced, new ids
  added, NOTHING deleted — through the same store paths the app itself
  uses. New full backup: ONE password-encrypted file with the SAME
  scheme as the R-091 Authenticator backup (PBKDF2-HMAC-SHA256 100k,
  16-byte salt, AES-256-GCM) containing the v2 export document PLUS the
  vault secrets — Authenticator TOTP secrets, Notebook passwords and
  credential values, card CVV2s. Restore is all-or-nothing at the secret
  layer: every secret is written to the vault and VERIFIED BY READ-BACK
  before any structure row changes (the migration's pendingSecrets
  pattern), then structure merges by id through the standard importer.
  A wrong password fails the GCM tag before any plaintext exists. The
  Settings data section is "Data & backup" now (Export, Import, Full
  backup, Restore full backup).
- **Notification actions (R-113 finish — the deferral D-149 named)**:
  every notification carries a JSON payload. A plain tap lands on the
  tab that owns the content (transaction → the Dashboard, whose reason
  banner offers the reason sheet per R-088; due → the Reminders tab)
  through a static `AppShell.tabSwitchHook`. Due reminders carry the
  "Paid" and "Snooze 1 hour" action buttons: with the app alive, Paid
  runs the SAME markPaid store path (R-126) and cancels the reminders;
  Snooze schedules one extra zoned notification an hour out. With the
  app dead, the top-level background handler ONLY enqueues the intent
  into a device-local `paid_action_queue` — the background isolate still
  never writes the ledger (the R-113 rule) — and the next app start
  drains the queue through the same markPaid path. A foreground Paid tap
  that fails to persist falls into the same queue, so the intent is
  never lost.

## 2. Migrations

- No SQL migrations; the storage stays JSON through the same
  `LedgerBackend` (C-01 fail-closed everywhere). New device-local keys:
  `net_worth_snapshots`, `daily_rates` + `daily_rates_prev`,
  `notification_settings`, `low_balance_fired`, `paid_action_queue`,
  `flag_secure`, `balance_hidden`. New sync entity: `due`. The asset
  rows gained symbol/unit/rateKey with a lazy legacy migration (Phase 2).
- Export format version 1 → 2 (dues added). Importers accept BOTH
  versions, so an old export file still imports.
- No data is ever deleted by any of this: import/restore merge by id and
  nothing else. Encrypted data stays encrypted.

## 3. New packages

NONE in the whole run. Everything was built with the existing dependency
set (`jalali_date`, `flutter_local_notifications`, `timezone`,
`workmanager`, `crypto`, `encrypt`, `file_picker`, `share_plus`, ...).
The donut/sparkline are hand-painted CustomPainters instead of adding
`fl_chart` (the plan left that choice to build time; recorded in D-152).

## 4. Decisions recorded this run

- D-141..D-150 (Phases 1–3): repo public again for CI; Jalali package;
  the owner's seven answers; Phase 1 implementation choices; the redo +
  Windows pending-timer fix; Phase 2 implementation choices; the shared
  secure-storage channel mock; Dues implementation; notifications +
  Permissions Center; desugaring.
- **D-151**: an abandoned, broken `flutter_local_notifications` 18→23
  upgrade was found in the working tree at Phase 4 start (never
  committed, never documented, half-migrated call sites). It was
  DISCARDED and the phase built on the verified green v0.12.0 base. A
  plugin upgrade of that size (it would add Windows notification
  support) is a dedicated maintenance release with its own CI cycle.
- **D-152**: the Phase 4 implementation choices — CustomPainters over
  fl_chart; non-zero slices only with exact-sum fractions; locale-aware
  month windows for the obligations line; one clipboard delay of 30 s;
  10 s OTP reveal; the FLAG_SECURE channel method; export v2 + the
  importer design; the full-backup crypto (PBKDF2 derivation duplicated
  verbatim rather than refactoring shipped R-091 crypto mid-phase —
  recorded as deliberate); restore all-or-nothing at the secret layer;
  the Paid-intent queue for the dead-app case.

## 5. Deviations from the task book (and why)

- The task book's phase→version mapping said "Phase 3 = v0.13.0 =
  Dashboard + security polish". The repo's own ROADMAP and the recorded
  requirements (which the task book says win on conflicts) put the Dues
  module in v0.12.0 and Phase 4 in v0.13.0 with R-119 kept in it
  (D-143). The run followed the repo records.
- The task book's quick action "new reminder" and the one-save-path
  requirement made `_DueEditSheet` public (`DueEditSheet` +
  `saveDueFromSheet`) — a small API change inside the Reminders feature,
  no behaviour change for existing flows.
- The old always-present chart labels are gone where the donut replaced
  them: a category with no rate shows NO slice instead of a zero bar
  (a missing price is never displayed as zero — the same honesty rule
  the coins already follow).
- The old `balanceAfterObligations` string (added speculatively in
  Phase 3 but unused) gained a `{value}` placeholder and is now really
  displayed.

## 6. Failures, skips and unverified items — the honest list

Failed during the run (all fixed, none hidden):
- Two Windows-only "pending timer" CI failures early in the run
  (D-145, D-147) — root-caused to the unmocked secure-storage channel
  and fixed at the source; the shared mock helper now prevents a
  recurrence.
- The v0.12.0 release run failed once on Android desugaring (D-150) —
  fixed with the documented app-module change; the tag was re-pointed.
- Phase 4's first donut legend overflowed at 320 px with huge balances —
  caught by the existing overflow test, fixed with
  Flexible+FittedBox, and the test now pins the fix.
- One CI budget rule was kept: exactly one CI run + one release run for
  v0.13.0 (run 47801138973 + run 47802600841), no speculative pushes.

Skipped / deferred:
- The `flutter_local_notifications` 23 upgrade (Windows notifications)
  — discarded, D-151; revisit as its own maintenance release.
- USDT/ETH price rows — Phase 5, only if the TGJU slugs verify (D-143).
- The Jalali month grouping of the monthly report — Phase 5.
- The PBKDF2 helper consolidation (duplicated derivation, D-152) —
  maintenance.

NOT verified (needs a real device — nothing in this run can claim
these): every item in MANUAL_DEVICE_TESTING.md, now sections 1–7 —
the SMS pipeline, fingerprint, two-device sync + realtime pill, the
notification delivery/exact-alarm/autostart/reboot behaviours, the
notification Paid/Snooze buttons on a real lock screen, FLAG_SECURE's
screenshot blocking, the full-backup restore round-trip on the phone,
and the rebuilt Dashboard with real data sizes. Only the owner can set
Verified on any requirement.

## 7. Release

- **v0.13.0** — released 2026-12-07T10:50:35Z:
  https://github.com/001vcproject/Locket/releases/tag/v0.13.0
  - app-release.apk — 77,038,379 bytes
  - locket-windows.zip — 13,986,609 bytes
  - CI run 47801138973 green (both jobs), release run 47802600841
    success, APK fingerprint verified by the release workflow against
    the permanent release key (installs over v0.12.0, no uninstall).
  - Previous releases in this run: v0.11.0 and v0.12.0 (2026-12-06).

## 8. What the owner should do next

1. Install v0.13.0 on the phone (over v0.12.0 — no uninstall needed)
   and work through MANUAL_DEVICE_TESTING.md sections 4–7: the
   notification behaviours and the Paid/Snooze buttons, FLAG_SECURE,
   the full backup → wipe → restore round-trip, and the rebuilt
   Dashboard (donut, sparkline, chips, quick actions).
2. Re-run the T3/T4 sync tests both ways and check the Live pill.
3. Report anything that looks wrong with a screenshot; then the only
   remaining redesign work is Phase 5 / v0.14.0 (price alerts with
   dedupe, net-worth history chart, Jalali monthly report).
