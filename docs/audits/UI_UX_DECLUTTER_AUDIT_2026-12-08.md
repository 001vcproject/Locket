# UI/UX De-clutter Audit — Locket (2026-12-08)

- **Date:** 2026-12-08
- **Baseline:** `main` @ `ce692a3` (v0.13.2+1 — the R-141 crash fix, released)
- **Trigger:** the owner feels the app has grown cluttered and asked for a whole-project
  review with concrete ways to reduce the noise and optimize the experience
- **Scope:** the whole app — 106 Dart files in `lib/` (~37,750 lines), 5 navigation
  tabs, ~15 screens, 12+ sheet/dialog flows, one design system (16 component files,
  ~3,850 lines)
- **Method (read-only, no code changed):** two independent passes — (1) a static
  surface inventory: every screen, overlay, banner, snackbar, popup menu, badge and
  empty state with `file:line`; (2) a runtime UX timeline: the launch sequence, every
  flow's step count and every interruption chain. Headline numbers were re-verified
  with grep on the baseline tree (`rg` battery + a key-usage script), and the visual
  judgment was cross-checked against the r139/r140 harness renders in `docs/`.
- **Status:** PROPOSAL. Findings are numbered `F-*`; recommendations `R-D*` in three
  priority bands (P0/P1/P2). Nothing is a requirement yet — the owner selects items,
  and the selected set becomes the next round (proposed: **R-142**, shipped as
  v0.13.3, or folded into Phase 5 / v0.14.0).

## Verdict

The app is **not visually messy**. The D-156 token system, the pinned contrast
tests, the RTL/Jalali discipline and the 320 px / 1.3× text-scale guards keep every
individual screen clean, and the r139/r140 before/after renders prove it. The
clutter the owner feels is **compositional and behavioral**, and it compounds from
four directions:

1. **The feedback layer is the loudest thing in the app.** 73 snackbar call sites —
   mostly self-evident confirmations ("Copied", "Saved"). One bank SMS can chain up
   to four surfaces. One overdue due fires three scheduled reminders plus daily
   sweep notices, re-armed at every app start.
2. **Too many doors to the same room.** "Check SMS" has five UI doors plus the
   notification deep link; "Monthly report" has two; "New transaction" and
   "New reminder" have two each; Dashboard has three refresh affordances; the
   balance-hide eye appears on ~6 surfaces controlling one flag.
3. **Everything is on the first screen.** Dashboard stacks ~10 sections (banner +
   hero + Daily Rates + obligations + two summary cards + five shortcut tiles +
   donut chart); Settings mixes preferences, security, sync, notifications and a
   four-action data-safety block that carries a full-sentence warning — repeated
   again in its confirm dialog.
4. **Dead weight and small inconsistencies.** One unused component, dead tokens,
   16 orphan l10n keys (+10 dynamic candidates), one raw `fontSize: 10`, 16 ad-hoc
   2 px gaps, two flood-hero implementations, two pushed pages without a back
   affordance.

**Counts:** findings 22 (F-A1..F-D6) · P0 quick wins 5 · P1 structural 4 ·
P2 polish 6 · Critical 0 · High 0 — no safety or correctness issues found in this
pass; the H-1-class items were already fixed in R-140.

## 1. Findings

### F-A — Interruptions: the loudest layer

| ID | Finding | Evidence |
|---|---|---|
| F-A1 | **73 snackbar call sites**, dominated by trivial confirmations — "Copied" on every card row, "Saved" after every form. Per file: Authenticator 18, Settings 13, Reminders 8, Dashboard 8, Profile detail 5, Notebook 5, Bank 3, Detected senders 3, Other assets 3, bank card 2, one or two each in 7 more files. The single biggest raw-interrupt count in the app. | `rg 'showLocketSnackBar\(' lib` = 73 sites (definition excluded); helper `core/design_system/components/banners.dart:99-130` (3 s floating) |
| F-A2 | **One bank SMS can chain up to 4 interruptions**: tray notification → Dashboard `TransactionReasonBanner` → reason sheet + "reason saved" snackbar → `BalanceCheckBanner` (+ the 10× order-of-magnitude confirm dialog) + "balance updated" snackbar. | `bank_accounts_page.dart:352-360`; `notification_service.dart:477-515`; `dashboard_page.dart:698-707, 301-332, 358-408, 423-427` |
| F-A3 | **One overdue due can become a notification storm**: 3 zoned reminders per due (−3 d, −1 d, 08:00 morning-of; R-128) **plus** a daily urgent sweep notice per overdue due (workmanager 12 h) **plus** both paths re-run at every app start. A week-late rent can produce 3 scheduled + up to 7 sweep notices — and the same data echoes a third time in the Dashboard obligations card. | `notification_service.dart:370-421` (3 per due), `:549-587` (sweep), `:592-602` (rescheduleAll→sweep); `main.dart:87`; `background.dart:32`; echo `dashboard_page.dart:928-931` |
| F-A4 | **Duplicate corrupt-store snackbars**: the same `syncErrorLocalRead` fires independently per tab and can stack when several tabs load in one session. | `dashboard_page.dart:247`, `reminders_page.dart:73`, `bank_accounts_page.dart:208`, `account_history_page.dart:54`, `spending_report_page.dart:78` |
| F-A5 | **Dead notification promises**: the Price-alerts channel + its toggle exist with no producer, and `notifyLowBalance` is defined but never called. The settings imply interruptions that never arrive. | `notification_service.dart:116-123` (channel only), `:519-540` (0 callers); toggle `notifications_settings_page.dart:90-96` |
| F-A6 | **The auto biometric prompt is the literal first interaction** on every cold start with fingerprint enabled — one OS dialog before anything else. Deliberate, but part of how "busy" the app feels. | `lock_screen.dart:72-75` |

### F-B — Redundant doors

| ID | Finding | Evidence |
|---|---|---|
| F-B1 | **"Check SMS" has 5 UI doors + the deep link**: Dashboard hero button, Dashboard shortcut tile, Bank page scan button, Bank page permission-banner action, Bank page empty-state action, plus the notification tap route. Five reminders that one flow exists. | `dashboard_page.dart:876-883, 1019-1025`; `bank_accounts_page.dart:605, 647, 674` → `:398-402`; deep link `app_shell.dart:233` |
| F-B2 | **"Monthly report" ×2** (Dashboard tile + Accounting primary), **"New transaction" ×2** (Dashboard tile + Bank page), **"New reminder" ×2** (Dashboard tile + Reminders primary). Each duplicate is defensible alone; together they make every surface feel like a launcher. | `accounting_page.dart:102` + `dashboard_page.dart:1263`; `dashboard_page.dart:1272-1282` + `bank_accounts_page.dart:426`; `dashboard_page.dart:1012-1017` + `reminders_page.dart:230, 850-859` |
| F-B3 | **Dashboard has 3 refresh affordances** — pull-to-refresh + hero refresh IconButton + the rates card's refresh signal (R-124 deliberately merges the *work*, but the affordances still multiply). The Bank page repeats the trio. | `dashboard_page.dart:644, 898, 125`; `bank_accounts_page.dart` (pull + button + progress bar) |
| F-B4 | **The export warning ships twice on one flow**: the full warning sentence renders on the page AND again in the confirm dialog. | `settings_page.dart:917, 294` (the duplication is documented at `:887-897`) |

### F-C — Composition & information architecture

| ID | Finding | Evidence |
|---|---|---|
| F-C1 | **Dashboard is the densest screen**: ~460-line build, ~10 stacked sections — optional banner(s) + hero (balance, eye, 2 pills, 2 buttons) + Daily Rates card (7-8 chips) + obligations card (2 totals + rows + note) + 2 summary cards + **5 shortcut tiles** + donut chart — with staggered entrances 0-240 ms. | `dashboard_page.dart:636-1094`; tiles `:1005-1041` (New transaction, New reminder, Check SMS, Notebook, Monthly report) |
| F-C2 | **Settings mixes five concerns in one page** (preferences, lock, sync, notifications, data safety — 1,105 lines, 13 snackbar paths). The data-safety block alone is 4 stacked cards, each carrying row + subtitle + full-sentence warning + progress spinner. | `settings_page.dart:719-1104`; data block `:886-1084` |
| F-C3 | **Reminders packs three paradigms into one screen**: totals card + toolbar + 4 filter chips + due cards AND a full 42-cell Jalali calendar in the same scroll; the DueEditSheet has 9 fields. | `reminders_page.dart` (1,170 lines); sheet `:850-899` |
| F-C4 | **Per-row density**: bank card front = 8+ elements with three 32 px compact buttons (1,046 lines for two faces + a 7-field details sheet); Other-assets row = 10+ visible elements (tile, name, kind, menu, value, quantity, stale hint, no-rate hint, P/L, copy); authenticator card = tile + ring + code + 3 icon buttons. | `bank_account_card.dart`; `other_assets_page.dart:361-560`; `authenticator_page.dart` |
| F-C5 | **Top densest components** (lines / visible units): Dashboard 1,348 · Reminders 1,170 · Other assets 1,180 · Settings 1,105 · Bank card 1,046 · Authenticator 940 · Profile detail 881 · Spending report 787 · Detected senders 701 (6 full-page states) · Sync 650 (4 banner sites + diagnostic text + status card + full auth form). | `wc -l` + builds |
| F-C6 | **Broken chrome**: the Settings tab renders a bare `AppBar()` with no title, while the pushed `NotificationsSettingsPage` and `PermissionsCenterPage` have **no AppBar at all** — no visible back affordance; two header systems coexist (PageHeader on tabs vs plain AppBar on pushed pages). | `settings_page.dart:723`; `notifications_settings_page.dart:56-57`; `permissions_center_page.dart:116-117` |

### F-D — Dead weight & polish

| ID | Finding | Evidence |
|---|---|---|
| F-D1 | **Dead component + dead tokens**: `LocketStatusPill` has 0 call sites (Sync hand-rolls its own `_SyncStatusPill`), `LocketChip` exactly 1, `LocketSpacing.fabClearance` unused, a FAB theme with no FAB anywhere, `displayLarge/Medium` type roles unused. | `status_pill.dart:17` (0 uses) vs `sync_page.dart:599-650`; `chips.dart:17` + `detected_senders_page.dart:584` (only use); `spacing.dart:46`; `theme.dart:328` |
| F-D2 | **16 orphan l10n keys** (of 487) with no static reference, + 10 more reachable only via dynamic prefixes (`dueKind*`, `dueStatus*`, `coin*`) worth an audit. Orphans: `totalBalanceScope, chartUnitsNote, shortcuts, add, theme, importPickFailed, refreshBalance, balancesHidden, dataSection, pickDate, upcomingDuesEmpty, duesTab, dueUndoPaid, duesEmpty, categoryBank, notificationsComingSoon`. | `lib/core/l10n/app_strings.dart`; detector: `scripts/l10n_orphans.py` (key → `'key'` grep across `lib/`) |
| F-D3 | **One raw `fontSize: 10`** outside the type system (chart labels) and **16 ad-hoc `SizedBox(height: 2)`** gaps that should be a `LocketSpacing.hairline` token. | `spending_report_page.dart:659`; 16 sites across 8 files |
| F-D4 | **Two flood-hero implementations**: `LocketGradientHero` (Dashboard, Sync) vs a hand-rolled `heroFill` flood (Lock screen, PIN setup) with a duplicated on-hero ink pattern. | `gradient_hero.dart`; `lock_screen.dart:303-308`; `pin_setup_screen.dart:189-196` |
| F-D5 | **QR scanner bypasses the resolved scheme** and pins night colors directly. | `qr_scanner_page.dart:230-240, 278, 315+` |
| F-D6 | **`MorePage` is a 43-line pass-through** to Settings — documented as deliberate (U-S12: "the destination IS the settings page"), so it is code hygiene, not UX clutter. | `more_page.dart:30-42` |

## 2. What the launch actually feels like

Nothing requests an OS permission at launch (R-129 enforced — the three real asks
are all behind user taps: SMS `sms_service.dart:64`, Camera
`authenticator_page.dart:342`, POST_NOTIFICATIONS `notification_service.dart:148`
from the Permissions Center). The sequence is: native splash → store reads →
notification plugin init (4 channels) → **rescheduleAll + overdue sweep (can post
tray notifications before the first frame)** → paid-action drain → workmanager
registration → sync init (silent) → "Checking PIN" skeleton → **LockScreen + the
one-shot biometric OS prompt** → Dashboard paints (optional banner, rates fetch).
The gate-y part is fine; the F-A3 re-arming is the only noisy step.

## 3. Flow lengths (steps per action)

| Flow | Steps | Note |
|---|---|---|
| Check SMS scan | 2 taps + OS dialog + 1 confirm per sender | 5 doors lead here (F-B1) |
| QR scan (Authenticator) | 4 taps + OS camera dialog | auto-detect pops back |
| New reminder | 5–8 interactions | 9-field sheet + Jalali picker; then 3 notifications armed (F-A3) |
| Manual transaction | 1 tap → sheet | dead-end snackbar when no accounts (`dashboard_page.dart:1273-1279`) |
| Export data | 3 taps + OS share | warning dialog repeats the page sentence (F-B4) |
| Full restore | 5–6 + password sheet | preview dialog incl. secrets |
| Mark paid / snooze | 1 tap | good as is |

## 4. Recommendations

### P0 — quick wins (≈ 1 day total, no layout redesign, no visible style change)

- **R-D1 — Feedback policy: kill self-evident snackbars.** Copy actions get a
  transient checkmark/icon swap on the control (or nothing); "Saved" after a visible
  form close goes; keep errors, undo and destructive results. Sweep the 73 sites;
  target ≤ 25. The biggest single noise cut available. (`banners.dart` helper + ~20 files)
- **R-D2 — Chrome consistency.** Give `NotificationsSettingsPage` and
  `PermissionsCenterPage` a back affordance (AppBar with back, or a PageHeader back
  variant); decide the Settings tab AppBar (title or none). (`F-C6`)
- **R-D3 — Dead weight out.** One pill (fold `_SyncStatusPill` into `LocketStatusPill`
  or vice-versa), inline `LocketChip`'s single use, delete `fabClearance`, the FAB
  theme, unused type roles and the 16 orphan l10n keys; audit the 10 dynamic-prefix
  candidates. Zero visible change, smaller surface. (`F-D1, F-D2`)
- **R-D4 — Honest notification settings.** The Price-alerts toggle and the
  low-balance plumbing promise interruptions that never happen. Hide both until
  Phase 5 (D-143) ships a real producer — or ship the producer. Keeps D-131's
  no-master-switch stance intact. (`F-A5`)
- **R-D5 — Session-gate the corrupt-store snackbar** so it fires once per app run,
  not once per tab. (`F-A4`, 5 sites)

### P1 — structural de-cluttering (≈ 2–4 days, visible, needs golden re-pins)

- **R-D6 — Dashboard restructure.** Keep hero + Daily Rates + obligations. Fold the
  2 summary cards + donut into one collapsible "Overview" section (their numbers
  already live in the hero pills and Accounting). Cut the 5 shortcut tiles to 3
  (New transaction, New reminder, Check SMS) — Notebook and Monthly report already
  have homes in the Vault and Accounting tabs. The first screen then reads
  hero → rates → dues → (optional overview) instead of a launcher. (`F-C1`)
- **R-D7 — One door per room.** "Check SMS": the Dashboard tile is the only
  dashboard door; the Bank page keeps context actions only where they matter
  (the permission banner), dropping the scan-button/empty-state duplicates.
  "Monthly report": only Accounting's primary. Drop the hero refresh IconButton
  (pull-to-refresh + the rates auto-refresh remain). Route the no-accounts
  "New transaction" dead-end to the Check SMS flow instead of a snackbar. (`F-B1..B3`)
- **R-D8 — Settings → "Data & backup" sub-page.** Move Export / Import / Full
  backup / Restore onto one sub-page with ONE warning line; the main Settings keeps
  Preferences + Lock + Sync + Notifications rows. Removes ~300 lines from the main
  page and the duplicated warning. (`F-C2, F-B4`)
- **R-D9 — Notification diet (needs a D-record; touches R-128's documented
  3-reminder design).** 3 reminders per due → 2 (day-before + morning-of; −3 d
  becomes a per-due opt-in). Overdue sweep → one digest per day instead of
  per-due-per-day, and never re-post at app start when a due was already swept
  today. Stable ids already allow in-place rescheduling, so the migration is a
  `rescheduleAll` on first run after upgrade. (`F-A3`; `main.dart:87`,
  `notification_service.dart:549-602`)

### P2 — polish (optional, rides with anything)

- **R-D10 — One flood-hero** implementation for Lock / PIN setup / Sync / Dashboard. (`F-D4`)
- **R-D11 —** `LocketSpacing.hairline` for the 16 two-px gaps; a `chartLabel` type
  role for `spending_report_page.dart:659`. (`F-D3`)
- **R-D12 —** QR scanner reads the resolved scheme instead of pinned night colors. (`F-D5`)
- **R-D13 — Copy diet:** shorten the Settings data-safety paragraphs and the Sync
  page banner sentences; details move to the sub-page/dialog where the action happens. (`F-C2`)
- **R-D14 — Balance-hide eye:** keep the toggle in hero + Settings; the other 4
  surfaces show the masked state passively. Owner's call — today it is one setting
  with 6 affordances.
- **R-D15 —** Inline the `MorePage` wrapper in `app_shell.dart`. (`F-D6`, code hygiene only)

## 5. Proposed packaging (needs owner selection)

- **Option A (recommended):** the selected P0+P1 items become **R-142** on its own
  branch/PR, verified the standard way (analyze clean, full suite with re-pinned
  goldens for the changed screens, the 101-render harness sweep, before/after pairs
  under `docs/r142-declutter/`), released as **v0.13.3** after the owner's device
  check of v0.13.2.
- **Option B:** the P0 items ride with Phase 5 (v0.14.0, D-143) so there is one
  release; the P1 items follow separately.
- **Effort:** P0 ≈ 1 day · P1 ≈ 2–4 days (R-D9 ≈ half a day incl. migration test) ·
  P2 ≈ 1 day total.
- **Expected effect:** interruption count −60-70 % (R-D1 + R-D5 + R-D9); Dashboard
  first paint ~2 sections shorter (R-D6); Settings main page ~−60 % (R-D8); five
  doors → one per room (R-D7).

## 6. What is already good — do not touch

- Launch asks nothing (R-129 enforced); the Permissions Center is read-only with
  honest OEM guidance; the biometric prompt fires once per appearance.
- One accent + tokenized charts + contrast pinned by tests; RTL/Jalali/Persian-digit
  discipline; 17 empty states; no FAB; 320 px and 1.3× text-scale guards everywhere;
  zero hardcoded user-facing strings outside `AppStrings`.
- The three OS permission asks are all contextual (SMS / Camera / Notifications) —
  nothing to fix there.
