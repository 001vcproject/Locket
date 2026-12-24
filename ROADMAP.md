# ROADMAP.md: Planned work, in priority order

This is the plan for the future: what gets built, in what order, and how we know each phase is complete. `STATUS.md` looks at the present and `REQUIREMENTS.md` records what the owner asked for, while this file looks ahead. Every item should trace back to a requirement. Written in English only.

Last updated: 2026-12-24 (R-069: carry steps one by one through phase 10, audit after each phase; R-070: iOS-style animations in final app)

---

## How we work (R-060)

- The whole project is split into 10 phases. Every phase is split into **small numbered steps**.
- **One step = one sitting.** Each step has a clear done-check.
- After each step: short report to the owner in simple Persian, update `STATUS.md`, commit, push. The owner can stop, change direction, or approve the next step at every checkpoint.
- **Current step is marked with `▶`**. Done steps are checked `[x]`.
- No step starts before the previous step's done-check passes (or is honestly reported as blocked).
- Owner rule R-069 (2026-12-24): carry steps one by one through the final phase (10), report after each step, pause only at owner checkpoints; after each phase completes, audit that phase and fix findings before the next phase.

## Planning gate flow

`Requirement (REQUIREMENTS.md) -> Optional PRD (docs/specs/) -> Plan (docs/plans/) -> Build with Tests (TDD) -> Review & Verify (VERIFICATION.md) -> Release`

Small, clear steps skip the PRD/plan files and go straight to test-first implementation.

---

## Phase 1: Planning and requirements — DONE
Goal: define what Locket is, its data, screens, sync and security rules.
Exit: core requirements + module PRDs recorded and reviewed (R-009 to R-050).

- [x] 1.1 Modules and core rules defined with owner (R-009 to R-017). Done-check: REQUIREMENTS.md filled.
- [x] 1.2 Accounting design + sanitized bank SMS templates from 21 samples (R-010 to R-032).
- [x] 1.3 Notebook and Vault design (R-033 to R-037); invite-only registration (R-039); device-side encryption (R-040).
- [x] 1.4 Three external AI reviews reconciled (R-041 to R-049); design system recorded (R-050).

## Phase 2: Prototype and approval — DONE
Goal: reviewable Persian RTL prototype of all main screens (R-003, R-004, R-051 to R-058).
Exit: owner approval to build (R-059, 2026-12-23).

- [x] 2.1 Prototype built and iterated screen by screen with owner.
- [x] 2.2 Full audit: 45 screens, 13 defects fixed, 75 flow checks passed; screenshots delivered.
- [x] 2.3 Owner approved starting the real build + initial GitHub push (R-059).
- Note: technical spikes (R-049) moved into Phase 5 steps 5.1-5.2, where they are needed.

## Phase 3: Foundation — IN PROGRESS
Goal: real Flutter app shell that looks like the prototype and runs on the owner's phone.
Exit: app installs and opens on owner's Android phone; five tabs, Persian RTL, light theme, Vazirmatn font; analyze + tests pass.
Depends on: Phase 2. Risks: Android SDK setup; font licensing (Vazirmatn is open-licensed).

- [x] 3.1 Flutter scaffold (Android + Windows, org ir.locket), five-tab Persian RTL shell, money formatting; analyze clean, 4/4 tests; initial push verified (R-007, R-031, R-055, R-059).
- [x] 3.2 Bundle Vazirmatn font; apply design tokens (colors, spacing, radius) as the app theme (R-050). Done-check: screenshots of shell with correct font; analyze/tests pass. Owner checkpoint: look and feel.
- [x] 3.3 Shared components: glass tab bar, cards, buttons, sheets, empty/loading/error states (R-050, R-051). Done-check: component gallery screen + widget tests. Done 2026-12-24: GlassSurface, floating glass tab bar (5 tabs, in shell), LocketCard, buttons (primary/secondary/destructive/loading/disabled), sheet, empty/error/loading states; gallery in More tab; 5 widget tests, analyze clean, 10/10 tests.
- [x] 3.4 Home screen with sample data: profile header, total balance, quick actions, monthly summary (R-053, R-054). Done-check: matches prototype screenshot; owner review. Done 2026-12-24: app/lib/features/home.dart (profile header, search/notifications, total balance, 4 quick actions wired to tabs, attention cards, monthly summary, recent transactions, sample data), 2 widget tests, analyze clean, 12/12 tests.
- [x] 3.5 More tab + Settings screens (grouped, sample values) and navigation between all screens (R-055). Done-check: every row opens its screen or a clear placeholder. Done 2026-12-24: app/lib/features/more.dart (profile header, grouped rows with badges, lock/sign-out; Settings groups account/security/accounting/notifications/sync/appearance/about with working sample toggles, PIN length 4/6, text scale); home search/notifications and notebook/vault rows navigate; 3 widget tests, analyze clean, 15/15 tests.
- [x] 3.6 Android SDK + first APK; install on owner's real phone. Done-check: owner opens the app on his phone and confirms. Owner checkpoint: real-device feel. Progress 2026-12-24: Android SDK 36 + JDK 21 installed locally (workspace/tools); GitHub Actions was billing-blocked on the private repo, so per R-062 the repo was made public after a clean secret scan and CI built the debug arm64 APK successfully (run 51455819809); screenshot audit (R-063) done and defects fixed, APK rebuilt. Owner installed the APK on his real phone and confirmed it opens on 2026-12-24 (checkpoint done); he reported it did not resemble the prototype, which became step 3.7 (R-064). Hourly audits stopped at his request 2026-12-24 13:20 Tehran. Hourly audit 2026-12-24 02:38: 8 screens at 390x844 re-audited, PIN keypad/sign/expense-color/dead-row/collapsed-balance/switch defects fixed, analyze clean, 17/17 tests; APK rebuild pending next CI dispatch. Hourly audit 03:38: 18 screens/states incl. sheet/placeholder/200% text, sheet width/tab-bar overflow/missing tab titles/email wrap/large-text reflow defects fixed, analyze clean, 18/18 tests. Hourly audit 05:38: 28 screens/states incl. 200% text for all tabs/gallery, RTL divider inset/PIN segmented/badge squeeze/summary amount touch/balance unit wrap/tab state reset/dead profile header/badge count/future backup date/backspace state defects fixed, analyze clean, 22/22 tests. Hourly audit 06:38: 23 screens/states incl. 130% text threshold and long-label button, 40dp icon targets/long-label clipping at 200%/shrink-wrapped error action/invisible off switches/segmented track/app-bar band/disabled backspace defects fixed, analyze clean, 24/24 tests. Hourly audit 09:38: 20 screens/states at 390x844 plus landscape lock and 320dp/200% text; hide-amounts leak on Home and unmasked card number (R-051), repeated tab titles (R-051), lock landscape overflow, narrow large-text wrapping/clipping, and card/tab button semantics defects fixed, analyze clean, 34/34 tests. Hourly audit 10:38: 13 screens at 390x844 plus wide 1280x800 and launcher icon; default Flutter icon/lowercase label, black dark-mode splash, Android auto-backup allowed, no keyboard PIN entry, system back leaving the app from tabs, and wide-window stretch defects fixed, analyze clean, 38/38 tests. Hourly audit 11:38: 20 screens/states plus wide placeholder/sheet and 320dp/200% text; dead reduce-transparency/motion toggles, pushed-page app bars outside the 720 cap, sheet width, creation quick actions only switching tabs, Persian-digit/numpad PIN keyboard, silent PIN progress, and lowercase Windows name defects fixed, analyze clean, 44/44 tests. Hourly audit 12:38: 28 screens/states plus Tab focus walk, hover/pressed, tablet/split/85% text, system high-contrast/accessible-navigation, and notch insets; Settings toggles/text size resetting on re-entry, Esc not going back, accessible navigation/high contrast ignored, invisible keyboard focus, ambiguous notification/copy/vault/account semantics, and PIN/vault screenshots/recents preview allowed defects fixed, analyze clean, 52/52 tests.

- [x] 3.7 Prototype design-fidelity overhaul (R-064). Done 2026-12-24: ambient indigo/violet/peach gradient mesh, visible glass cards, hero balance directly on the mesh (no card), colored gradient bank cards with glass logo/actions, tinted icon chips everywhere, gradient avatars/lock squircle, segmented cards/transactions control; before/after screenshots at 390x844 compared with prototype v3; analyze clean, 53/53 tests; debug arm64 APK rebuilt via CI and delivered for owner re-check. Remaining differences are sample-data sparsity (phases 5-7), Persian card digits, and no fingerprint button yet (step 4.3).

- [x] 3.8 Design-skills audit pass (R-065). Done 2026-12-24: Unslop signs + RTL reference and Hallmark gates over all screens; fixed rainbow icon chips (one accent), middle-dot meta strings (Hallmark gate 63), trailing periods on short subtitles, gradient avatar/lock tile + coloured glow (solid accent, neutral shadow), literal colours outside the token file (all colours now LocketColors tokens); kept per R-064/prototype: ambient mesh, glass, coloured bank cards, greeting, semantic badges. Astryx skipped (React-only); 21st not needed, no unlock spent (owner rule: ask before unlocking); Hairline not needed. Before/after screenshots 390x844 outside repo (locket-design-skills); analyze clean, 54/54 tests. Unslop signs + RTL reference and Hallmark gates over all screens; fix defensible tells without breaking prototype decisions (R-064); before/after screenshots 390x844; tests, secret scan, CI APK. Astryx (React-only) skipped; 21st inspiration only, no unlock spent without owner choice.

- [x] 3.9 First GitHub Release (R-066). Done 2026-12-24: release v1.0.1 with exactly Locket-v1.0.1-arm64-v8a.apk (16.4 MB, label Locket, versionCode 2, arm64-v8a only, stable release certificate CN=Locket) and Locket.exe (8.4 MB single-file portable, 7-Zip SFX; launch on real Windows unverified). Keystore in Actions secrets + private backup outside repo, never committed. Past debug APKs each had a different ephemeral certificate (verified), so one final uninstall of the debug build is unavoidable; future versions upgrade in place. stable signing via Actions secret (keystore never in repo), version bump, release workflow building arm64-v8a APK (version in file name) + single-file portable Windows Locket.exe (7-Zip SFX), release with exactly those two assets; one final uninstall of the debug build is unavoidable (ephemeral debug certificates), future upgrades in place.
- [x] 3.10 Video defect pass + Release v1.0.2 (R-067): fix every defect from the owner's v1.0.1 screen recording, replace main-UI wrench placeholders with prototype-like sample screens, publish v1.0.2 (arm64 APK + Locket.exe, same signing, upgrades over v1.0.1). Done 2026-12-24: 59/59 tests, analyze clean, before/after screenshots 390x844 outside repo (locket-v102-fix), Release v1.0.2 verified by API readback with exactly Locket-v1.0.2-arm64-v8a.apk (17,633,472 bytes, versionCode 3, label Locket, arm64-v8a only, same CN=Locket certificate as v1.0.1 so it upgrades in place) + Locket.exe (8,764,488 bytes).
- [x] 3.11 Full video audit + Release v1.0.3 (R-068): drove every reachable screen/state at 390x844 with animation frames (128 frames, 100 stills), assembled MP4 tour, audited frames, fixed UI/UX/animation defects (search missing transactions, notebook rows opening wrong/snack pages, icon-only sender approve/reject + stale pending badge, monthly expense danger-red bar, instant tab/accordion/segmented switches, static skeleton, dead gallery buttons, choice pages not sticking, tx category not persisting, card settings resetting, notification tap with no detail, sparse notebook/vault with no add action, PIN dots static), 65/65 tests, Release v1.0.3 same signing upgrades over v1.0.2. Rendered frames, not a real device.

## Phase 4: Local data and app lock — DONE (audited 2026-12-24, R-069)
Goal: data stored safely on the device, app locked with PIN/fingerprint. No server yet.
Exit: create/edit/delete works offline and survives restart; wrong PIN cannot enter; backup file restores data.
Depends on: Phase 3. Risks: SQLCipher on Windows (fallback noted in D-012); key handling mistakes = data loss, so backup step comes before real data.

- [x] 4.1 Drift + SQLCipher database skeleton: schema v1, migrations, sync-ready fields (UUID, timestamps, soft delete) (D-012, R-044, R-048). Done 2026-12-24: drift 2.36 + sqlite3 3.9 with sqlite3mc hook, SQLCipher-format pragmas (cipher=sqlcipher, legacy=4, injected passphrase, fail-closed if cipher missing), app_meta + sync_outbox tables, SyncColumns mixin; 5 new tests (encrypted open/write/close/reopen, plaintext absent from file, wrong passphrase rejected, empty passphrase rejected, v0->v1 migration, soft delete); 70/70 tests. No UI wiring yet (key arrives in 4.2).
- [x] 4.2 PIN setup and unlock (4 or 6 digits, owner-chosen) with secure storage of the device key (R-019). Done 2026-12-24: first-run setup (length choice + confirm), random 32-byte device key wrapped by Argon2id-derived KEK (19 MiB, 2 iterations) with AES-256-GCM, wrapped record only in platform secure storage (Android Keystore ciphers / Windows DPAPI via flutter_secure_storage), unlock unwraps and opens the encrypted DB, wrong PIN shakes dots with persisted backoff (1s growing to 5min cap, survives restart), locking closes the DB, Settings PIN-length row shows the real length read-only. 9 new tests (setup/unlock/restart/wrong+delay/backoff/invalid/DB opens with unwrapped key + widget setup/confirm-mismatch/wrong), 79/79 tests, analyze clean, screenshots 390x844 outside repo (locket-step42). Unverified: real-phone secure storage + Argon2id timing, Windows DPAPI run. Fingerprint remains 4.3, not faked.
- [x] 4.3 Fingerprint unlock + auto-lock timing setting (R-019). Done-check: owner unlocks with fingerprint on his phone. Implementation done 2026-12-24; owner verified on his Xiaomi 12T the same evening («خب کار کرد همه», PIN + fingerprint + cancel fallback all worked): local_auth 3.0.4 enrollment detection, biometric-bound Keystore slot (D-014, strong biometric only, per-operation), fingerprint button beside 0 with auto-prompt and Persian cancel/failure states, Settings toggle requiring PIN confirmation, auto-lock فوری/۱/۵/۱۵ دقیقه persisted and applied on background/resume (lock closes DB), Windows fingerprint unavailable (PIN only, not faked), FlutterFragmentActivity + USE_BIOMETRIC + AppCompat theme. 10 new tests, 89/89 total, screenshots 390x844 outside repo (locket-step43). Release v1.0.4 for the owner checkpoint.
- [x] 4.4 Local backup/export and restore (encrypted file) (R-048, D-015). Done 2026-12-24: versioned JSON envelope, Argon2id (64 MiB, 3 iterations) + AES-256-GCM with header as AAD, user-chosen backup passphrase separate from PIN (confirm + strength hint), table-level export of all user tables (auto-includes future module tables), restore validates then replaces contents in one transaction inside the current encrypted DB (device key/PIN/fingerprint slots untouched), wrong passphrase/tamper/corruption fail cleanly, platform save/pick dialogs (file_picker), real BackupPage replaces the sample screen in More + Settings. 6 new tests (export/wipe/restore identical, no plaintext in file, wrong passphrase leaves data, ciphertext+header tamper detected, corrupted/unsupported version, weak passphrase, widget flow), 95/95 tests, analyze clean, screenshots 390x844 outside repo (locket-step44). Per R-071 no release/checkpoint pause; real-device file dialogs untested until phase-end/final testing.
- [x] 4.5 Settings that persist: PIN length, silent notifications, reduce transparency/motion. Done-check: change, restart, values kept. Done 2026-12-24: schema v2 `app_settings` table (sync-ready, deterministic row ids) in the encrypted DB holds hide-amounts, reduce transparency/motion, text size, category suggestion, transfer detection, silent notifications, auto-sync, Wi-Fi only, offline simulation and clipboard-clear; appearance + hide-amounts also mirror to secure storage and load before the first frame so the lock page honors them; PIN length/fingerprint/auto-lock already persisted in secure storage (4.2-4.3) and are not duplicated; chosen text size now applies app-wide; settings reload after backup restore; invalid stored values are ignored. 4 new tests (encrypted restart round-trip, appearance mirror, invalid values, v1->v2 migration keeping data), 99/99 tests. Quiet-hours value remains a fixed sample display until the notifications work in phase 5. Next: phase-4 audit (R-069).
- [x] Phase-4 audit (R-069). Done 2026-12-24: 40 screens/states driven at 390x844 (lock setup/unlock/wrong/fingerprint-cancel, 5 tabs, notifications, search, profile, accounts/transactions/detail/card-settings, notebook, vault, more, all Settings groups, backup, monthly report, senders, discrepancies, reminders, debts, recovery, devices, gallery, sign-out dialog, animation frame) plus 200% text, 320dp narrow and wide window; no overflow exceptions; before/after screenshots outside repo (locket-phase4-audit). Security review of PIN/fingerprint/backup/settings/auto-lock paths; 3 defects fixed (PIN echoed in error; tampered lock record parse crash + unbounded Argon2 DoS; crafted backup payload mid-restore failure + createdAt parse leak; setup loop if DB open failed after PIN write). 102/102 tests, analyze clean, coverage 67.9%, secret scan clean. No release (R-071). Deferred to final testing: real-device backup dialogs, settings restart persistence, Windows run.

## Phase 5: Accounting core (bank SMS)
Goal: real transactions from bank SMS only, balances always reconciled (R-010 to R-032, R-041 to R-047, R-051, R-052).
Exit: owner's real bank SMS appear as transactions with correct balances; discrepancies and unknown senders go to review; monthly Jalali report correct.
Depends on: Phase 4. Risks: SMS permission/background limits on owner's phone; parser gaps for uncovered banks; logo rights (personal use only until checked, R-052).

- [x] 5.1 Spike: SMS parser against sanitized sample templates, unit-tested (R-049). Done-check: all sanitized templates parse to expected fields; failures listed. Done 2026-12-24: pure-Dart parser (app/lib/features/accounting/sms_parser.dart) covers Blu/Melli/Tejarat/Sepah/Refah/Mellat+Dima templates from PRD Appendix A with synthetic test values only; sender registry + brand/structure identification, exact Rial amounts, balance, masked tail only, Jalali in-text stamps (full/YY/Y/year-less), type/channel/description hints, OTP merchant+amount with code discarded (no field can hold it), promo/login classified non-transaction, unknown formats return structured unparsed with reasons, never throws. 30 new tests, 132/132 total, analyze clean, secret/long-number scan clean. Failures/limits listed in STATUS session log.
- [x] 5.2 Spike: background SMS reception + silent notification (R-028, R-043, R-049). Done 2026-12-24 (device check deferred per R-071): Android BroadcastReceiver (multipart assembly) encrypts raw SMS with a dedicated Keystore AES-256-GCM key into an on-device inbox while locked/killed (raw text never plaintext, never leaves phone, R-047), posts a silent amount-free notification respecting silent/quiet-hours (23-07) prefs; permission requested only from the Persian explanation page in Settings > Accounting, never cold start. After unlock Dart drains, parses (5.1) and queues pending-review rows in schema v3 `sms_inbox_items` (fingerprint dedupe R-043, masked tail only, OTP code nowhere); unknown senders never create transactions (approval is 5.3). 11 new tests, 143/143 total, analyze clean. Deferred to end (R-071): real-phone SMS arrival while killed, Xiaomi background limits, notification display.
- [x] 5.3 Sender approval flow: known/unknown/rejected senders, review section (R-010, R-021). Done 2026-12-24: schema v4 adds `sms_senders` registry (pending/approved/rejected, bank guess, first/last seen, counts) plus minimal sync-ready `bank_accounts`/`bank_transactions` (exact Rial, masked tail only, fingerprint-unique). Inbox processor routes by registry: approved sender records transactions at once, unknown queues pending and never creates a transaction, rejected is held in the separate rejected section silently, unparsed always waits in review. Real Persian senders page (pending preview amount Toman + tail only, approve/reject; approved with revoke; rejected with approve/restore) replaces the sample page in Home/More/Settings/card sheet; pending badge is real everywhere. Approving converts held items (tail-less Blu routes to a sender-scoped account); revoke stops tracking, history stays. 12 new tests, 155/155 total, analyze clean, screenshot 390x844 outside repo (locket-step53). No release (R-071). Next: 5.4 import last 3 months.
- [x] 5.4 Import last 3 months of approved-sender SMS (R-026). Done 2026-12-24 (bank-app comparison deferred per R-071): Android inbox content-provider query paged oldest-first (50/page, cancel + live progress counts), same routing as live capture (approved records, unknown discovered pending with no transaction, rejected skipped silently, unparsed in review), personal/advertising SMS never register a pending sender, fingerprint dedupe merges live capture and earlier imports (arrival time excluded from fingerprint so service-center vs received-time stamps merge), idempotent/resumable, Persian import page in Settings > Accounting. 10 new tests, 165/165 total, analyze clean, screenshot 390x844 outside repo (locket-step54). No release (R-071). Next: 5.5 reconciliation.
- [x] 5.5 Balance chain + reconciliation window + discrepancy review with owner-confirmed adjustment (R-022, R-041). Done 2026-12-24: pure reconciliation engine (chain > in-text stamp > arrival ordering, exact-Rial prev+signed-fee=balance check, variable window min last 5 expanding to last certain balance, gap/duplicate detection), schema v5 (in-text stamp instants on inbox items + transactions, chainSeq, balance_discrepancies), live drain reconciles window, import/approve reconcile full history, real Persian discrepancy page replacing sample (expected/actual/diff, confirm-dialog adjustment only on owner tap, reviewed/reject, undo, real More badge), late SMS auto-resolves open record, owner decisions never rewritten by re-reconciliation. 13 new tests, 178/178 total, analyze clean, screenshot 390x844 outside repo (locket-step55). No release (R-071). Next: 5.6 real accounts screen.
- [x] 5.6 Accounts screen for real: accordion bank cards, eye toggle, refresh, per-card settings; bundle bank logos/colors (R-051, R-052). Done 2026-12-24: Accounts tab + Home total/monthly summary/recent wired to the encrypted DB (sample cards removed from both surfaces, Persian empty state pointing at sender approval); bank registry of 31 Iranian banks/digital branches with brand-colour tokens and code-drawn logo marks (no scraped assets); accordion exactly one expanded (biggest balance first), expanded gradient card with masked-tail number in Latin digits (full number is never stored, R-047), balance with smaller تومان, last-update Jalali time, recent transactions on card, open-discrepancy chip; eye hides amounts + tail app-wide incl. Home; refresh re-runs reconciliation and reports open discrepancies in Persian; schema v6 per-card settings persisted (rename, hide account with unhide section, counted-in-total, notify, sender link recorded at account creation + backfilled); totals summed in exact Rial, converted once (R-045), monthly summary over Jalali month bounds in Tehran time with fees in expense and adjustments excluded. 14 new tests, 192/192 total, analyze clean, screenshots 390x844 outside repo (locket-step56; icon glyphs absent in harness font, layout + Persian reviewed). No release (R-071). Next: 5.7 transactions/categories.
- [ ] 5.7 Transaction list + detail; predefined reasons/categories with learning suggestions; internal-transfer detection (R-023, R-024, R-032). Done-check: suggestion improves after owner picks; transfer pair not double-counted.
- [ ] 5.8 Monthly Jalali report from exact Rial, integer Toman display (R-026, R-029, R-031). Done-check: report totals equal transaction sums for a sample month.
- [ ] 5.9 Merchant name from OTP SMS without storing the code (R-030); masked account tail only (R-047). Done-check: code never in DB/logs (test + scan).

## Phase 6: Notebook
Goal: notes, reminders, debts/installments/checks (R-014 to R-016, R-033 to R-036, R-045, R-046).
Exit: owner uses Notebook daily for one week without losing anything; reminders fire on time.
Depends on: Phase 4 (5.7 linking needs Phase 5). Risks: reminder reliability on Android battery savers.

- [ ] 6.1 Notes + checklists: create/edit/pin/archive/search/trash/restore, minimal (R-033). Done-check: full cycle in tests + owner tries it.
- [ ] 6.2 Reminders: birthdays with age, appointments, anniversaries, bills, expiry, subscriptions, medication, car service, travel, follow-ups (R-034). Done-check: test reminder fires at set time on owner's phone.
- [ ] 6.3 Debts, installments, checks: status, remaining, per-person totals (R-035). Done-check: sample installment schedule math verified by tests.
- [ ] 6.4 Transaction linking always with owner confirmation; near-amount suggestion (R-036). Done-check: suggestion appears, nothing links without tap.
- [ ] 6.5 Settle without bank link for cash payments (R-046). Done-check: cash-paid installment closes, bank balance untouched.

## Phase 7: Vault
Goal: passwords, TOTP codes, service tokens, no separate lock (R-017, R-037).
Exit: owner stores real entries; codes match authenticator apps; copy clears safely.
Depends on: Phase 4. Risks: clipboard leakage; TOTP clock drift.

- [ ] 7.1 Vault items CRUD: passwords, tokens, notes field, search (R-017). Done-check: create/edit/delete cycle + tests.
- [ ] 7.2 Password generator + strength hint; reveal with eye; copy with auto-clear. Done-check: generated password meets chosen rules; clipboard cleared after timeout.
- [ ] 7.3 TOTP: add by secret/QR text, live codes with countdown. Done-check: code matches a known test vector and owner's authenticator for one entry.

## Phase 8: Account and sync (Supabase)
Goal: invite-only account, encrypted sync across devices (R-006, R-018, R-020, R-039, R-040, R-048).
Exit: two devices converge after offline edits; server data unreadable; recovery key restores on a new device.
Depends on: Phases 4-7 data shapes stable. Risks: encryption/recovery mistakes = permanent data loss; free-tier limits; RLS holes. Security review gate before real data.

- [ ] 8.1 Supabase schema + row-level security with automated RLS tests (R-018). Done-check: user A cannot read user B rows in tests.
- [ ] 8.2 Invite-only email/password registration, verification, reset; profile creation (R-039, R-053). Done-check: uninvited email cannot register; invited can.
- [ ] 8.3 Device-side encryption for all modules + recovery key at setup (R-040). Done-check: server rows are ciphertext; wrong key cannot decrypt; recovery key restores.
- [ ] 8.4 Offline queue, retry, conflict rules; real-time sync while online (R-006, R-020, R-048). Done-check: offline edit on phone appears on second device after reconnect, no duplicates.
- [ ] 8.5 Multi-device management: device list, sign-out everywhere, per-device PIN stays local (R-019, R-020). Done-check: revoked device stops syncing.
- [ ] 8.6 Security review gate before real data syncs (SECURITY.md). Done-check: review recorded; critical/high findings fixed. Owner checkpoint: go/no-go for real data.

## Phase 9: Windows parity
Goal: same app on Windows, synced (R-001, R-002).
Exit: owner uses Locket on Windows with the same data; SMS features clearly phone-only.
Depends on: Phase 8. Risks: SQLCipher/DPAPI on Windows (D-012 fallback); building Windows needs a Windows machine or CI.

- [ ] 9.1 Windows build pipeline (CI or owner machine) + installer. Done-check: installable build produced.
- [ ] 9.2 Desktop layout: wider window, keyboard, mouse; same Persian RTL. Done-check: owner review on Windows.
- [ ] 9.3 Windows lock (PIN + Windows Hello if available) and sync sign-in. Done-check: data matches phone after sync.

## Phase 10: Hardening and release
Goal: safe daily use, then invite rollout (R-001, R-039, R-048).
Exit: VERIFICATION.md READY; owner and invited users run it daily; public release only by separate owner decision.
Depends on: Phases 5-9. Risks: Play SMS-permission policy and bank-logo rights if public (deferred decision).

- [ ] 10.1 Core-logic coverage to 80%+: SMS parsing, balance chain, Jalali dates, money conversion, sync conflicts. Done-check: coverage report.
- [ ] 10.2 Accessibility + performance pass: large text, contrast on glass, startup time, list scrolling. Done-check: measured results recorded.
- [ ] 10.2b iOS-style animation pass (R-070): special, chic iOS-character animations across navigation, cards, sheets, lock and lists; reduce-motion honored. Done-check: recorded frames/video audit + owner real-phone review.
- [ ] 10.3 Real-device beta with owner only, one week, bug-fix steps as needed. Done-check: owner confirms daily use OK.
- [ ] 10.4 Invite rollout to first users; support/backup routine documented. Done-check: first invited user onboarded with recovery key.
- [ ] 10.5 Android release toolchain: Android SDK + Java setup; release signing decision with owner (keystore created/stored only with owner approval, never committed) (R-061). Done-check: signed release build config ready, secrets absent from repo (scan).
- [ ] 10.6 Build Android arm64-v8a release APK (`flutter build apk --release --target-platform android-arm64`, split-per-abi) and verify it installs/opens on owner's phone (R-061). Done-check: APK verified on real device.
- [ ] 10.7 Publish GitHub Release in the private repo with the arm64-v8a APK attached (R-061). Done-check: release page + asset read back via API.
- [ ] 10.8 Public-release decision (deferred): SMS permission exception, logo rights, store listing. Done-check: owner decision recorded in DECISIONS.md.

---

## Ideas parking lot

Ideas not approved yet. Do not build these until the owner approves them and they are recorded in `REQUIREMENTS.md`.

- Lunar and Gregorian reminder calendars alongside Jalali (deferred by owner, 2026-12-23).
- Note attachments: image, voice, file (deferred, R-033).
- Accounting reports beyond the monthly Jalali report (open question).
- Public release / sharing beyond invite-only (undecided, R-001, R-039); would require SMS-permission and bank-logo rights review.
