# VERIFICATION.md: Quality Gate and Verification Report

Use this checklist before marking meaningful work `Done`, opening a pull request, or handing off to another assistant. Every result must be backed by real command output or direct inspection. Written in English only.

> **Scope note:** Run these checks **only** against files inside this project repository and local/dedicated test resources. Never scan or inspect the assistant's runtime, system folders, home directory, or unrelated projects.
>
> **Honesty rule:** A blocked or failed required check means **NOT READY**. Never report an unrun check as `PASS`. Never print real secrets when running scans.

---

## Verification phases

Select the phases that apply to this project's stack (record exact commands in `AGENTS.md`, section 10). Never run automated tests against a live production database or API.

### Phase 1: Build verification
- Run the project's build command (if it has a build step).
- Check the real exit code before summarizing output.
- If the build fails, stop dependent checks and fix or report the failure first.

### Phase 2: Type check
- Run the project's configured type checker (for example TypeScript `tsc`, Python `mypy`/`pyright`), if applicable.
- Do not silently download unpinned external tools as a fallback.

### Phase 3: Lint and format check
- Run the configured linter and formatter check (for example ESLint/Biome/Prettier, Ruff, `gofmt`).
- Report exit status, errors, and warnings honestly.

### Phase 4: Test suite and coverage
- Run unit, integration, and critical end-to-end tests against local test resources.
- Aim for **80%+ coverage** where applicable.
- Record counts: executed, passed, failed, skipped, and measured coverage.
- Note any check that was blocked, cached, or found zero tests.

### Phase 5: Security and secret check (project repo only)
- Review changed files inside this project repository for hardcoded credentials, unsafe logging, and risky permission changes.
- Run a local secret scanner if installed (for example `gitleaks` or `trufflehog`) in redacted/summary mode.
- **If checking manually, report only filenames and line numbers -- never copy matching secret text into chat or logs.**
- Check for leftover debug statements (`console.log`, temporary `print`, commented-out credentials).
- Also review `SECURITY.md` checklist items affected by the change.

### Phase 6: Diff review
- Review `git diff` (staged and unstaged) against the intended goal.
- Confirm no unintended files, stray edits, missing error handling, or unapproved changes crept in.
- Confirm every edited project file is in **English only** (except owner-approved user-facing text recorded in `REQUIREMENTS.md`).
- If the change includes Persian (`fa-IR`) or RTL user-facing text, UI, localization, or documents, also complete the pre-delivery checklist in `docs/templates/PERSIAN_RTL.md` (section 9).

---

## Target acceptance (separate from local checks)

Passing local tests does NOT prove a deployed or live environment works. When a task involves deployment, staging, or a user device:
- Report target acceptance separately as `VERIFIED`, `FAILED`, `NOT PERFORMED`, or `NOT APPLICABLE`.
- Do not touch production or external services without owner approval.

---

## Anti-rationalization check

Before concluding, pause and check that you did NOT rely on shortcuts such as:
- "Skip tests for now, add them later"
- "That failure is probably pre-existing" (record it honestly in `STATUS.md` instead)
- "It looks right, no need to run it"
- "Small change, security check not needed"

---

## Standard verification report template

Copy and fill this report into your handoff notes or pull request:

```text
VERIFICATION REPORT
===================

Date / scope: [YYYY-MM-DD / feature or commit]

Build:     [PASS / FAIL / BLOCKED / NOT APPLICABLE]
Types:     [PASS / FAIL / BLOCKED / NOT APPLICABLE] (X errors)
Lint:      [PASS / FAIL / BLOCKED / NOT APPLICABLE] (X warnings)
Tests:     [PASS / FAIL / BLOCKED / NOT APPLICABLE] (X/Y passed, Z skipped, N% coverage)
Security:  [PASS / FAIL / BLOCKED / NOT APPLICABLE] (X issues; redacted check)
Diff:      [X files changed; English-only verified: YES / NO]

Overall:   [READY / NOT READY]
Target:    [VERIFIED / FAILED / NOT PERFORMED / NOT APPLICABLE] (env/version, evidence)
Next permitted step: [exact action or owner approval needed]

Issues to fix:
1. [none]
```


## Latest run (2026-12-25, step 10.3 owner beta v1.1.0)

- Analyze: clean. Tests: 451/451 passed locally.
- Secret scan: clean (only deliberate guard strings); diff checked.
- CI publish run 51741706083: android + windows + release success.
- Release v1.1.0 read back via API: exactly two assets
  (Locket-v1.1.0-arm64-v8a.apk 23,957,935 bytes; Locket.exe
  10,777,292 bytes), not draft/prerelease.
- APK verified: ir.locket.locket, 1.1.0 (6), label Locket,
  arm64-v8a only, signer SHA-256 identical to v1.0.4.
- Owner device testing + real-data gate: NOT PERFORMED yet
  (owner beta week, step 10.3 done-check pending).

## Latest run (2026-12-25, step 10.2b iOS-style animations, R-070)

- Analyze: clean. Format: clean.
- Tests: 451/451 passed (6 new in test/motion_test.dart: press dip
  and spring back, reduce-motion instant press/entrance, entrance
  fade/rise to rest, tab pill glide, balance count with hidden
  amounts never animating, sheet spring).
- Frame audit: 86 frames at 390x844 + 6.9s tour video + contact
  sheet outside repo (locket-step102b), reviewed; no overflow or
  transition ghosting. Owner real-phone feel deferred (R-071).
- Secret scan: clean (only deliberate guard strings).
- No release (R-071); no real account/data.

## Latest run (2026-12-25, step 10.2 accessibility + performance)

- Tests: PASS (445/445, incl. 11 new accessibility_performance tests: bank-card contrast >=4.5:1 all banks, tab badge/hidden-amount/skeleton semantics, sheet close, 200% no-overflow, schema v17 indexes, reconcile updatedAt untouched, SQL paging/count, transfer pairing incl. fee, category seed no-write)
- Measured (harness only, in-memory SQLite, no device claim): count + 2 pages over 300 rows 32-33ms; worst bank-card small-text contrast 4.74:1 (Post)
- Screenshots: 390x844 lock/home/accounts/notebook/vault/more + home/accounts 200% outside repo (locket-step102), layout reviewed, no overflow; harness font glyphs absent as before
- Analyze/format: PASS (no issues); secret scan: PASS (changed files only, synthetic values)
- Build/release: NOT RUN (R-071, no release); real-device a11y/perf deferred to 10.3; real-data gate still pending owner go/no-go

## Latest run (2026-12-25, step 10.1 core-logic coverage)

- Tests: PASS (434/434, incl. 14 new core_coverage tests: realtime join/nudge/throttle/reconnect/heartbeat/token-refresh, biometric probe/slot/wiring, DB migrations v1/v4/v10/v14/v15 -> v16, empty-passphrase refusal)
- Coverage: core logic 89.8% (5119/5699, 34 files; before 87.8%); overall 60.6% incl. generated database.g.dart, 82.4% excl. generated. Per-file core >=80% except database.dart 35.2% (declarative column getters) and windows_store_guard 77.8% (7/9)
- Analyze/format: PASS (no issues); secret scan: PASS (changed files only, synthetic values)
- Build/release: NOT RUN (R-071, no release); real-data gate still pending owner go/no-go

## Latest run (2026-12-25, phase-9 audit, R-069)

- Build: PASS (CI build-only run 51730606485 success: windows + android jobs, runner native compile, 420/420 in CI, release job skipped, no artifacts uploaded by design)
- Types: PASS (flutter analyze, no issues)
- Lint: PASS (dart format applied)
- Tests: PASS (420/420, incl. 8 new phase9_audit tests: Ctrl+L/Ctrl+2 from pushed page, typing guard, home new-note saves, sidebar badge, resize state retention, DPAPI store guard, clipboard race, runner guards); coverage 60.0% overall
- Screenshots: PASS (13 before + 13 after outside repo in locket-phase9-audit: lock/tabs/settings 1280x800, home 1024/800, accounts 390, 200% text; reviewed, no overflow; icon glyphs absent in harness font)
- Security: PASS (secret scan clean, only pre-existing guard strings; single-instance, capture fail-closed, DPAPI guard, no build-only artifact upload)
- Target: NOT PERFORMED (real Windows launch/mouse/keyboard/DPI/capture untested; final testing per R-071)

## Latest run (2026-12-25, step 9.2 desktop layout)

- Build: NOT RUN (no release per R-071; Windows runner C++ change compiles in the next CI build)
- Types: PASS (flutter analyze, no issues)
- Lint: PASS (dart format applied to changed Dart files)
- Tests: PASS (405/405, incl. 6 new desktop_layout tests: sidebar 264 at 1280, rail 80 at 800, phone tab bar at 390, Ctrl+3/Ctrl+F, Ctrl+L lock, wide sheet centred dialog capped 560)
- Screenshots: PASS (five tabs 1280x800, home 1024x768, phone 390x844 outside repo in locket-step92, reviewed; no overflow, scrollbar visible at left edge; icon glyphs absent in harness font)
- Security: PASS (secret scan over changed files clean; only the pre-existing service_role guard string matches)
- Target: NOT PERFORMED (real Windows mouse/keyboard/window behaviour untested; final testing per R-071)

## Latest run (2026-12-25, step 9.1 Windows build pipeline)

- Build: PASS (CI build-only run 51722659669: windows + android jobs success, release job skipped; single-file Locket.exe artifact verified in CI — exactly one file, PE header, SFX RunProgram config, 7z integrity, required payload files; inner exe ProductName Locket and FileVersion matches pubspec; downloaded artifact re-checked locally: PE32 GUI, 10,737,764 bytes in the prior run)
- Types: PASS (flutter analyze locally and in both CI jobs, no issues)
- Lint: PASS (no Dart changes; workflow YAML parsed)
- Tests: PASS (399/399 locally and in CI android job)
- Security: PASS (secret scan over diff clean — only guard patterns; signing key restored only when publishing; publishable-key guard now also on the Windows job)
- Target: NOT PERFORMED (actually launching Locket.exe on Windows still untested; no Windows machine here, owner/final testing per R-071)

## Latest run (2026-12-25, phase-8 audit, R-069)

- Build: NOT RUN (no release per R-071; CI compile at next release)
- Types: PASS (flutter analyze, no issues)
- Lint: PASS (dart format applied)
- Tests: PASS (399/399; coverage 59.7% overall)
- Security: PASS (secret scan over diff clean; synthetic data only, no real account/invite)
- Target: NOT PERFORMED (owner phone/Windows at final testing, R-071)

## Latest run (2026-12-24)

- Build: BLOCKED (no Android SDK/Java; Windows build impossible on Linux)
- Types: PASS (flutter analyze, no issues)
- Lint: PASS (dart format applied)
- Tests: PASS (4/4; coverage not measured)
- Security: PASS (pattern scan over tracked files, no secrets; excluded dirs verified)

## Latest run (2026-12-24, step 3.7 design fidelity, R-064)
- Analyze: PASS (flutter analyze, no issues)
- Tests: PASS (53/53, including new design-fidelity test; 320dp/200% text and compact lock covered)
- Screenshots: PASS (before/after at 390x844 for lock/home/accounts/notebook/vault/more/settings, compared visually with prototype v3; kept outside repo with owner files)
- Security: PASS (pattern scan over diff, no secrets; private SMS samples/redesign/zips not tracked)
- Build: PASS via CI (GitHub Actions run 51563122923, debug APK arm64-v8a only, 86,886,076 bytes, SHA-256 89a77bd6f49915fd2fdeb0eff15caae42c5d0e608d0195f1d3153b57d5d9c398); local Gradle build remains BLOCKED in sandbox (do not retry)
- Owner re-check of the new look on his phone: NOT RUN yet

## Latest run (2026-12-24, step 4.2 PIN setup/unlock, R-019)
- Analyze: PASS (flutter analyze, no issues)
- Tests: PASS (79/79, including 9 new app-lock tests; coverage not measured this step)
- Screenshots: PASS (setup/unlock/wrong-PIN at 390x844 rendered and reviewed; kept outside repo in locket-step42)
- Security: PASS (pattern scan over diff, no secrets; wrapped-key record test proves neither PIN nor raw device key is stored)
- Build: CI debug APK dispatch after push verifies Android native libs (flutter_secure_storage + sqlite3mc); local Gradle remains BLOCKED in sandbox
- Target acceptance: NOT PERFORMED (real-phone PIN setup/unlock and Windows DPAPI still need owner device)

## Latest run (2026-12-24, step 4.3 fingerprint + auto-lock, R-019, D-014)
- Analyze: PASS (flutter analyze, no issues)
- Tests: PASS (89/89, including 10 new biometric/auto-lock tests with fakes: enable/disable, PIN confirmation required, unavailable states, cancel/failure, missing slot, auto-lock persistence, lock-screen auto-prompt/cancel/PIN fallback, settings enable flow, immediate auto-lock lifecycle)
- Screenshots: PASS (lock with fingerprint button + cancel state and Settings toggle at 390x844 rendered and reviewed; kept outside repo in locket-step43; icon glyphs do not render in the test harness font, layout verified)
- Security: PASS (pattern scan over diff, no secrets; biometric slot is auth-bound Keystore storage, no raw key/PIN stored outside it)
- Build: Release v1.0.4 via CI (Android arm64 + Windows portable, same signing); local Gradle remains BLOCKED in sandbox
- Target acceptance: NOT PERFORMED (owner must install v1.0.4 on Xiaomi 12T, enable fingerprint in Settings with PIN, lock, and unlock with finger)

## Latest run (2026-12-24, step 4.4 local backup/export + restore, R-048, D-015)
- Owner verification recorded: v1.0.4 PIN + fingerprint checkpoint passed on owner's Xiaomi 12T (2026-12-24 22:19 Tehran, «خب کار کرد همه»).
- Analyze: PASS (flutter analyze, no issues)
- Tests: PASS (95/95, including 6 new backup tests: export/wipe/restore identical with no plaintext in file, wrong passphrase leaves data untouched, ciphertext and header tamper detected, corrupted/unsupported-version files fail cleanly, weak passphrase refused + strength hint, backup page widget flow)
- Screenshots: PASS (backup page + passphrase sheet at 390x844 rendered and layout-reviewed; kept outside repo in locket-step44; Persian glyphs do not render in the test-harness font, layout verified)
- Security: PASS (pattern scan over diff, no secrets; backup file holds no PIN/device key/plaintext rows, KDF parameters from file are bounds-checked)
- Build: NOT RUN this step (per R-071 no per-step release; file_picker native code first builds in the phase-end/final CI build)
- Target acceptance: DEFERRED per R-071 (real-device save/pick dialogs and restore on owner's phone tested at phase end / final testing)

## Latest run (2026-12-24, step 4.5 settings that persist)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (99/99, including 4 new settings tests: every persisted setting survives an encrypted database close/reopen, appearance mirror loads pre-unlock and follows changes including text-size reset, invalid stored values ignored, schema v1->v2 migration keeps existing data)
- Security: PASS (pattern scan over diff, no secrets; settings live in the encrypted DB, appearance mirror holds no sensitive values)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (real-device restart persistence at phase-end/final testing)

## Latest run (2026-12-24, phase-4 audit, R-069)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (102/102, including 3 new audit regression tests: invalid-PIN error never echoes the PIN, corrupted/tampered lock record fails closed incl. Argon2 DoS guard, crafted backup payload with bad cell type/createdAt fails cleanly before writing)
- Coverage: 67.9% overall line coverage (2523/3715; sample-data pages included)
- Screenshots: PASS (40 frames at 390x844 with real fonts: every reachable screen/state incl. lock setup/unlock/wrong/fingerprint-cancel, sheets/dialogs/gallery, animation frame; plus 200% text, 320dp narrow, 1280 wide; no overflow exceptions; before/after outside repo in locket-phase4-audit)
- Security: PASS (pattern scan over tracked files, no secrets, no keystore/private samples tracked; PIN/fingerprint/backup/settings/auto-lock code paths reviewed, 3 defects fixed above)
- Build: NOT RUN (per R-071 no release at phase audit)
- Target acceptance: DEFERRED per R-071 (real-device backup dialogs, settings restart persistence, Windows DPAPI/SQLCipher run at final testing)

## Latest run (2026-12-25, phase-5 audit, R-069)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (232/232, including 9 new phase-5 audit regression tests: personal/ad SMS never register or store, OTP hint kept without registering gateway sender, catch-up scan records missed approved SMS exactly once, notify-sender mirror follows approval + per-card mute, undo then re-accept adjustment resurrects it, balanceless tail moves balance, internet-purchase hint beats bills keyword, learned custom category keeps direction kind, بلوغ does not identify Blu; historical sample-notification tests updated to the real notifications center/badge)
- Coverage: 59.6% overall (6524/10943 lines, flutter test --coverage)
- Screenshots: PASS (20 screens/states before + 20 after at 390x844 with real Vazirmatn/MaterialIcons fonts, synthetic seeded DB, plus 200% text, 320dp narrow, wide window; outside repo in locket-phase5-audit/{before,after}; defects found from screenshots fixed and re-captured)
- Security: PASS (secret pattern scan over diff clean; long digit strings are synthetic test fixtures only; OTP code absent from DB/backup/logs by existing tests; raw SMS never stored plaintext or synced; masked tail only; native notification now approved-sender-only)
- Build: NOT RUN this step (per R-071 no per-step release); Kotlin receiver/MainActivity changes compile via CI at next release
- Target acceptance: DEFERRED per R-071 (real SMS arrival while killed, notification display, catch-up scan, sender IDs and balances vs bank app on owner's phone at final testing)

## Latest run (2026-12-25, step 5.9 OTP merchant name, R-030/R-047)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (223/223, including 8 new OTP-merchant tests: OTP before purchase attaches merchant + merchantSource=otp + hint enriched/linked, OTP after purchase in same batch attaches, ambiguous two same-amount purchases attach nothing, outside-window purchase not enriched and stale hint expires with merchant/amount wiped, existing merchant never overwritten, synthetic code absent from every DB table row and from encrypted backup bytes + restored DB, enriched merchant seeds online-purchase suggestion and learned rule overrides it, schema v7->v8 migration keeping transactions; older migration tests roll back the v8 columns too)
- Screenshots: PASS (transaction detail at 390x844 with real Vazirmatn font: merchant title + seller row + online-purchase suggestion chip reviewed; outside repo in locket-step59)
- Security: PASS (pattern scan over changed files, no secrets, no 13-19 digit numbers, no print/log of SMS bodies in accounting paths; OTP code has no column anywhere, hint merchant/amount wiped on expiry, masked tail only)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (real OTP + purchase SMS pairing on owner's phone at phase-end/final testing)

## Latest run (2026-12-25, step 5.8 monthly Jalali report, R-029/R-031/R-045)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (215/215, including 9 new monthly-report tests: hand-computed Dey 1404 fixture income 600,000,018 / expense 280,007,000 / net 319,993,018 exact Rial with R-045 total converted once differing by one Toman from summed displayed rows, category slices summing exactly to income/expense with shares, internal-transfer pair + adjustment excluded from totals and shown separately with transfer fee bucketed, per-account breakdown with hidden account absent, top merchants, daily slices on Jalali days summing to totals, previous-month percent comparison and null percent when previous month empty, Jalali month boundary instants in Tehran time inclusive/exclusive, month navigation year wrap, widget totals + category share + eye hiding + prev-month + empty-month flow)
- Screenshots: PASS (report top with summary bars, comparison chips and daily chart, and scrolled categories/accounts/merchants at 390x844 with real Vazirmatn + MaterialIcons fonts reviewed; outside repo in locket-step58; comparison-chip triangle glyphs absent from Vazirmatn replaced with arrow icons, chip/amount rows made scale-down so no overflow in harness font)
- Security: PASS (pattern scan over changed files, no secrets, no 13-19 digit numbers; report reads only masked tails, no raw SMS)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (report against owner's real transactions at final testing)

## Latest run (2026-12-24, step 5.7 transactions/categories, R-023/R-024/R-032)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (206/206, including 14 new transactions tests: Appendix B seed counts/kinds + idempotent reseed keeping owner rename, owner add/hide keeping history, seed suggestions from keyword/type/channel never written without owner, owner pick persists and teaches so learned suggestion overrides the seed, suggestions-off setting, direction/account/category/uncategorized filters, search by merchant text and Persian Toman amount digits, paging + Jalali day groups, internal-transfer pair marked and excluded from month totals with unmark restoring and never re-marking, ambiguous/same-account/owner-categorized legs never auto-marked, fee-split pair with fee still expense + detection setting off, schema v6->v7 migration keeping transactions, widget suggestion-chip accept + detail category/reason persistence, widget filter/search; schema expectations updated to v7)
- Screenshots: PASS (transaction list with suggestion chips + internal-transfer rows and detail sheet with category picker at 390x844 with real Vazirmatn font reviewed; icon glyphs absent in harness font; outside repo in locket-step57)
- Security: PASS (pattern scan over changed files, no secrets, no 13-19 digit numbers; learning tokens are normalized words only, no raw SMS stored, masked tail only)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (real transactions, categories and transfer pairs on owner's phone at final testing)

## Latest run (2026-12-24, step 5.6 real accounts screen, R-051/R-052)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (192/192, including 14 new accounts tests: bank registry covers parsed + major banks with distinct brand colours and unknown fallback, logo marks render offline, exact-Rial total converted once vs summed displayed Toman rows, hidden/uncounted cards leave total, Jalali-month summary bounds with fees in expense and adjustments excluded, per-card settings persist + rename fallback, refresh reconciles, masked-tail card line, Persian empty state with no sample cards, accordion exactly one expanded, eye hides amounts + tail on Accounts and Home, rename + sender link widget flow, refresh Persian confirmation, schema v5->v6 migration keeping balance; shell/Home/design tests now seed synthetic real accounts)
- Screenshots: PASS (accounts expanded/collapsed, Home real totals, empty state at 390x844 with real Vazirmatn font reviewed; icon glyphs absent in harness font, layout verified; outside repo in locket-step56)
- Security: PASS (pattern scan over changed files, no secrets, no 13-19 digit numbers; only masked tail stored/shown, no scraped logo assets)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner's real cards and balances vs bank app at final testing)

## Latest run (2026-12-24, step 5.5 balance chain + reconciliation, R-022/R-041/R-042)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (178/178, including 13 new reconciliation tests: clean chain, missing-SMS gap produces discrepancy with exact expected/actual/diff and no silent fix or adjustment, separate fee in chain arithmetic, out-of-order arrival reordered by balance chain, in-text time tiebreak before arrival, variable window minimum 5 expanding to last certain balance, duplicate-looking transaction flagged, Jalali stamp resolution incl. year-less fill, service records open discrepancy with account balance = last certain, owner-confirmed adjustment closes chain and undo reopens, reject/reviewed dismiss without adjustment and survive re-reconciliation, late SMS resolves open record, widget confirm-dialog flow; schema expectations updated to v5)
- Screenshots: PASS (discrepancy page open state at 390x844 with real Vazirmatn font, expected/actual/diff Toman rows reviewed; outside repo in locket-step55)
- Security: PASS (pattern scan over changed files, no secrets, no 13-19 digit numbers; adjustment only from owner confirm tap, owner never types an amount, masked tail only)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (real-chain reconciliation against owner's bank balances at final testing)

## Latest run (2026-12-24, step 5.4 import last 3 months, R-026)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (165/165, including 10 new import tests with a fake inbox provider: 3-calendar-month window clamp, approved-sender import with counts and latest balance, boundary inclusive at window start and older excluded even from a sloppy provider, duplicate merge with live capture minutes apart, unknown sender discovered pending with no transaction then approve converts history, rejected sender skipped silently, unparsed counted in review, personal/advertising SMS never register a pending sender, cancel between chunks + resume + idempotent rerun, widget progress/result counts)
- Screenshots: PASS (import page result state at 390x844 with real Vazirmatn/MaterialIcons fonts, counts reviewed; outside repo in locket-step54)
- Security: PASS (pattern scan over changed files, no secrets, no 13-19 digit numbers; raw SMS in memory only during scan, OTP code nowhere stored, masked tail only)
- Build: NOT RUN this step (per R-071 no per-step release); Kotlin inbox query compiles via CI at next release
- Target acceptance: DEFERRED per R-071 (real inbox scan and bank-app count/balance comparison on owner's phone at final testing)

## Latest run (2026-12-24, step 5.3 sender approval, R-010/R-021)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (155/155, including 12 new sender-approval tests: unknown sender queues pending with no transaction/account, approve converts held items to exact-Rial transactions with latest balance, approved sender auto-records and fingerprint dedupe prevents doubles, rejected sender held in separate section and never records, approve-from-rejected converts, restore returns to pending, revoke stops tracking with history untouched, tail-less Blu sender-scoped account, unparsed from approved sender waits in review, preview amount/tail only, widget approve/revoke flow, hide-amounts hides preview amount; schema expectations updated to v4)
- Screenshots: PASS (senders page at 390x844 with real Vazirmatn/MaterialIcons fonts, pending/approved/rejected sections reviewed; outside repo in locket-step53)
- Security: PASS (pattern scan over diff, no secrets, no 13-19 digit numbers in new files; preview shows masked tail only, raw SMS/OTP nowhere stored)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (real sender IDs and approval on owner's phone at phase-end/final testing)

## Latest run (2026-12-25, step 6.1 notes + checklists, R-014/R-033/R-036)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (242/242, including 10 new notes tests: create/edit/pin/archive/trash/restore/delete-forever cycle with pinned-first ordering, checklist check/add/edit/reorder/delete with progress and row cleanup on delete-forever, normalized Persian search over title/body/items incl. Arabic-letter and digit variants, empty note/checklist discard vs kept, persistence across file-database reopen, schema v8->v9 migration keeping existing rows, Jalali Tehran updated label, widget create/edit/search/pin/trash/restore flow, widget checklist add/check/progress, empty new note leaves no trace; schema expectations updated to v9, historical notebook sample tests updated to real notes, biometric lifecycle test uses valid lifecycle transitions)
- Screenshots: PASS (notebook list with pinned/checklist/text notes, checklist editor, note editor at 390x844 with real Vazirmatn font reviewed; icon glyphs absent in harness font, layout verified; outside repo in locket-step61)
- Security: PASS (pattern scan over changed files, no secrets, no long digit strings; notes live only in the encrypted database and its encrypted backups)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner using notes/checklists on his phone at final testing)

## Latest run (2026-12-25, step 6.2 reminders, R-034, D-017)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (255/255, including 13 new reminders tests: Jalali occurrence math daily/weekly across month end, monthly clamp 31->30 and back, yearly Esfand 30->29 common years and back in leap 1408, pending occurrence keeps overdue and advances on done, create/edit/delete with overdue/today/upcoming grouping, birthday turning age + Toman amount subtitle, one-time done closes + snooze moves fire time only, advance notice + quiet-hours deferral of advance only (night medication fires as set), scheduler receives next occurrences future-only, persistence across reopen, schema v9->v10 migration keeping data, widget groups/done flow, widget editor create; schema expectations updated to v10, historical reminders sample test updated to real page)
- Screenshots: PASS (reminders list grouped overdue/today/upcoming with age and amount, editor with kind chips at 390x844 with real Vazirmatn/MaterialIcons fonts reviewed; bidi amount/date order fixed from screenshot review; outside repo in locket-step62)
- Security: PASS (pattern scan over diff, no secrets, no 13+ digit numbers; reminder titles mirrored to native storage only encrypted under a Keystore key, D-017)
- Build: NOT RUN this step (per R-071 no per-step release); Kotlin reminder bridge compiles via CI at next release
- Target acceptance: DEFERRED per R-071 (reminder firing at set Jalali time on owner's phone, exact-alarm grant, Xiaomi battery-saver behavior at final testing)

## Latest run (2026-12-25, step 6.3 debts/installments/checks)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (264/264, including 9 new obligations tests: Jalali installment schedule clamping 31->30/Esfand 29 and back with exact-Rial split and last-installment remainder, partial payments with exact remaining + overpay/non-positive rejection + settle + payment undo, FIFO allocation across installments with next-due amount, per-person net totals across debt/claim/check with returned excluded and bounced counted, overdue-first ordering + filters + due badge, auto due-date reminder follows next due after payment and clears on settle, persistence across reopen, schema v10->v11 migration keeping data, widget list/person-net/detail record-payment, widget editor installment plan; schema expectations updated to v11)
- Screenshots: PASS (obligations list with summary/filters/cards/per-person totals and installment detail with schedule at 390x844, real Vazirmatn/MaterialIcons fonts reviewed; duplicate تومان unit, bidi slot dates and redundant overdue label fixed from screenshot review; outside repo in locket-step63)
- Security: PASS (pattern scan over changed files, no secrets, no 13+ digit numbers; check serial tail only, obligations live only in the encrypted database and its encrypted backups, nothing links to transactions automatically)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner using debts/installments/checks on his phone at final testing)

## Latest run (2026-12-25, step 6.4 transaction linking with owner confirmation)
- Analyze: PASS (flutter analyze, no issues; dart format applied, format check clean)
- Tests: PASS (276/276, including 12 new transaction-linking tests: close-amount suggestion appears with nothing linked before confirm and confirm records exact-Rial bank payment with category/reason stamped, amount-plus-fee exact match with fee excluded from payment, direction mismatch/far amount/far date/internal-transfer/adjustment exclusions, claim matches credit only, reject remembered per pair while other targets still suggest, manual different-amount link with double-link and direction refusal and unlink restoring remaining + category/reason, over-remaining transaction capped and settles, bill reminder confirm marks done and unlink reopens, repeating reminder advances one occurrence and unlink rewinds, obligation auto-reminder not suggested separately, schema v11->v12 migration keeping data, widget notifications-center confirm flow, widget transaction-detail manual picker with effect dialog; schema expectations updated to v12)
- Screenshots: PASS (notifications center suggestion card and obligation detail with suggestion above the installment schedule at 390x844, real Vazirmatn/MaterialIcons fonts reviewed; suggestion section moved above the schedule after screenshot review; outside repo in locket-step64)
- Security: PASS (pattern scan over diff, no secrets, no 13+ digit numbers; linking only ever writes after owner confirmation, rejected pairs and links live only in the encrypted database and its encrypted backups)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner confirming real transaction links on his phone at final testing)

## Latest run (2026-12-25, step 6.5 cash settlement without bank link)
- Analyze: PASS (flutter analyze, no issues; dart format applied, format check clean)
- Tests: PASS (285/285, including 9 new cash-settlement tests: full cash settle closes a debt with zero bank transactions and clears its due-date reminder, partial cash keeps exact remaining + per-person net with overpay/non-positive rejected and undo restoring, cash installment closes its slot while the plan stays open, cash absent from the monthly bank report, no link suggestion after cash-settling the suggested amount, amount-reminder cash settle stamps and reopen clears, schema v12->v13 migration keeping reminders, widget detail cash sheet with نقدی history label + note, widget reminders row-menu cash settle; schema expectations updated to v13)
- Screenshots: PASS (obligation detail with partial cash payment and the cash-settlement sheet at 390x844, real Vazirmatn font reviewed, icon glyphs absent in harness font; outside repo in locket-step65)
- Security: PASS (pattern scan over diff, no secrets, no 13+ digit numbers; cash payments live only in the encrypted database and its encrypted backups, no Accounting entry created)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner cash-settling on his phone at final testing)

## Latest run (2026-12-25, phase-6 audit, R-069)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (297/297, including 12 new phase-6 audit regression tests in test/phase6_audit_test.dart: missed advance notice still fires at due time, editing a done reminder to a new date re-arms it, obligation auto due-reminder re-arms after done + partial payment, deleted auto reminder recreated on next change, reopen undoes only the last repeating occurrence, per-person totals merge Arabic/Persian spellings, returned-check mark cleared when edited into a debt, owed installment link stamps an income category, note search ignores ZWNJ and alef variants, badge does not double-count a due item with a link suggestion, cash-settled daily reminder never re-suggested, global search finds notebook body/person with no sample transactions; historical linking-badge and global-search tests updated to the audited behavior)
- Coverage: 57.7% overall line coverage (flutter test --coverage; sample/vault surfaces lower it, core-logic target is step 10.1)
- Screenshots: PASS (15 screens/states driven at 390x844 with a synthetic seeded DB: notebook list/filters, checklist editor, reminders list/editor, obligations list/detail/editor, debt detail, home attention, notifications, global search, plus 200% text notebook/obligations, 320dp reminders and wide-window obligations; no overflow exceptions; before/after outside repo in locket-phase6-audit; real Vazirmatn font, icon glyphs absent in harness font)
- Security: PASS (pattern + long-number scan over diff clean, synthetic values only; notebook data stays in the encrypted database and its encrypted backups, linking still writes only after owner confirmation)
- Build: NOT RUN (per R-071 no release at phase audit)
- Target acceptance: DEFERRED per R-071 (reminder firing/exact-alarm/Xiaomi battery behavior, notes/debts/linking/cash on owner's phone, Kotlin compile via CI at next release)

## Latest run (2026-12-25, step 7.1 vault items CRUD)
- Analyze: PASS (flutter analyze, no issues; dart format clean)
- Tests: PASS (307/307, including 10 new vault tests: password/token CRUD with favorite ordering and trash/restore/delete-forever, search matches title/username/url and Arabic variants but never the secret or notes, empty title/secret rejected without echoing the secret, duplicate detection by kind/title/username with trashed excluded, fixed-length mask leaks neither secret nor length, TOTP kind stored ready for 7.3, persistence across encrypted reopen with plaintext secret absent from the DB file, schema v13->v14 migration keeping data, widget list/search/detail-masked/delete-to-trash flow with no reveal/copy yet, widget editor duplicate warning; schema expectations updated to v14, historical sample-vault tests updated to the real empty vault)
- Screenshots: PASS (vault list with masked items, masked detail, editor at 390x844 with real Vazirmatn/MaterialIcons fonts reviewed; outside repo in locket-step71)
- Security: PASS (pattern + long-number scan over diff and new files clean, synthetic fake secrets only; vault secrets live only in the encrypted database and its encrypted backups, never logged, never in notifications, never searchable; global search shows titles only; no separate vault lock per R-037)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner storing real entries on his phone at final testing)

## Latest run (2026-12-25, step 7.2 generator/reveal/copy)
- Analyze: PASS (flutter analyze, no issues; dart format clean)
- Tests: PASS (319/319, including 12 new vault-tools tests: generator length/classes/one-per-class guarantee, digits-only and exclude-ambiguous honored, secure default non-constant and impossible options rejected, strength weak<medium<strong with common-password and sequence punishment, repeats/digits-only weak, clipboard setting parse with fallback, clipboard clears after timeout when unchanged, keeps a value copied afterwards, newer copy replaces older schedule, widget list copy with setting-delay clear and secret-free feedback, detail eye reveal with 30s auto re-hide and username copy, backgrounding hides a revealed secret at once, editor strength label and generator sheet filling a 16-character password; historical detail test updated to masked-first with reveal/copy present)
- Screenshots: PASS (vault list with copy buttons, masked detail, revealed detail with auto-hide note, editor with strength meter, generator sheet at 390x844, real Vazirmatn font reviewed, icon glyphs absent in harness font; outside repo in locket-step72)
- Security: PASS (pattern + long-number scan over diff clean, synthetic fake secrets only; secrets never in feedback text, logs or notifications; reveal auto-hides and hides on background; clipboard clears only its own value)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (clipboard/reveal behavior on owner's phone at final testing; clear timer cannot run if the app is killed first)

## Latest run (2026-12-25, step 7.3 TOTP live codes)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (332/332, including 13 new TOTP tests: RFC 4226 HOTP counters 0-9, full RFC 6238 vector table for SHA1/SHA256/SHA512 at 8 digits, countdown boundary rollover, Base32 lowercase/space/hyphen/padding variants, invalid and too-short seeds rejected without echoing them, otpauth link full parameters + defaults + label issuer, bad links rejected by reason (non-otpauth, HOTP, missing/invalid secret, unsupported algorithm/digits, invalid period), service stores seed normalized and seed is unsearchable, schema v14->v15 migration keeping rows with defaults, widget list shows live code and copy copies the code not the seed, detail shows code + device-clock note with seed absent, editor reads an otpauth link and saves the filled item; historical totp-kind test updated to a valid Base32 seed, schema expectations updated to v15)
- Screenshots: PASS (vault list with live code + countdown ring, TOTP detail, TOTP editor with otpauth paste field and parameter chips at 390x844, real Vazirmatn font reviewed, icon glyphs absent in harness font; outside repo in locket-step73)
- Security: PASS (pattern + long-number scan over diff clean, RFC test seeds only; TOTP seed lives only in the encrypted database and its encrypted backups, never logged, never searchable, never shown or copied in list/detail — copy takes the live code; parse errors never echo the seed or link)
- Build: NOT RUN this step (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (comparing a live code with the owner's authenticator app on his phone at final testing)

## Latest run (2026-12-25, phase-7 audit, R-069)
- Analyze: PASS (flutter analyze, no issues; dart format applied)
- Tests: PASS (344/344, including 12 new phase-7 audit regression tests in test/phase7_audit_test.dart: auto-lock with a pushed revealed vault detail cannot be bypassed by system back, detail/editor hold the secure window, revealed secret and generator candidate are not selectable, editor secret hides and generator candidate rotates on background, invalid TOTP row warns with copy disabled instead of crashing, totpAt survives zero period and pre-epoch clock, otpauth label decoded once with empty-issuer fallback, decorated common passwords stay weak, vault search matches issuer/kind label but never the secret, TOTP editor preview ticks, list copy uses the fresh clock, failed save/copy report in Persian without echoing secrets)
- Coverage: 58.2% overall line coverage (flutter test --coverage; core-logic target is step 10.1)
- Screenshots: PASS (16 screens/states driven at 390x844 with a synthetic seeded DB: vault list/filters/search, detail masked/revealed, editor, generator sheet, TOTP filter/detail/editor, trash, global search, plus 200% text vault list/detail/generator, 320dp narrow vault and wide-window vault; no overflow exceptions; before/after outside repo in locket-phase7-audit; real Vazirmatn + MaterialIcons fonts)
- Security: PASS (pattern + long-number scan over diff and new files clean, synthetic fake secrets only; vault secrets live only in the encrypted database and its encrypted backups, never in logs, notifications or search; reveal auto-hides and hides on background; clipboard only via copy buttons with auto-clear; detail/editor hold FLAG_SECURE from every entry point; auto-lock clears the route stack and the PIN page refuses system back; no separate vault lock per R-037)
- Build: NOT RUN (per R-071 no release at phase audit)
- Target acceptance: DEFERRED per R-071 (clipboard auto-clear, reveal behavior and FLAG_SECURE on owner's phone, live TOTP code vs owner's authenticator, Kotlin compile via CI at next release)

## Latest run (2026-12-25, step 8.1 Supabase schema + RLS)
- Migration: PASS (supabase/migrations/20261225000001_sync_schema_rls.sql applied to live project ocnkmgpdicnhcrbuakbc via Management API database/query, HTTP 201; idempotent DDL; policies + relrowsecurity read back from pg_policies/pg_class: 4 owner policies, RLS on all 5 tables, invites policy-less)
- RLS test: PASS (supabase/tests/rls_test.py live, 15/15: B inserts/reads own sync_records/key_wraps/devices/profiles; A cannot read/update/delete B sync_records and cannot insert into B account; anonymous sees nothing; invites invisible to signed-in client; B row unchanged after A attempts; two transient connection drops during earlier attempts were retried, not counted)
- Cleanup: PASS (both synthetic users deleted by the test; leftover test users from interrupted attempts deleted; read back 0 auth users, 0 sync_records, 0 invites)
- App code: NOT TOUCHED this step (no analyze/test run needed; last full run 344/344 at phase-7 audit)
- Security: PASS (secret scan over new files clean; no anon/service-role key, token or password in repo; test reads keys from environment only and never prints them; synthetic payloads only)
- Build: NOT RUN (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (real account/data sync is steps 8.2-8.6 with owner go/no-go at 8.6)

## Latest run (2026-12-25, step 8.2 invite-only auth)
- Migration: PASS (supabase/migrations/20261225000002_invite_only_auth.sql applied live via Management API, HTTP 201; auth config patched and read back: hook_before_user_created_enabled=true with pg-functions URI, disable_signup=false, mailer_autoconfirm=false, password_min_length=8)
- Live invite gate: PASS (public sign-up with uninvited email rejected 403 invite_required — done-check; expired invite also rejected; admin-API creation of uninvited email also rejected by trigger backstop)
- Live invited path: PASS via admin creation (public invited sign-up blocked by built-in mailer cap 2 emails/hour, 429 email rate limit exceeded on repeated attempts; raising rate_limit_email_sent via Management API returned 401 without custom SMTP): invited user created unconfirmed, sign-in before confirmation rejected, invite marked used by that user, profile row created and owner-readable, wrong password rejected, confirmed sign-in works, refresh works, sign-out works and refresh token is dead after; cleanup read back 0 invites / 0 synthetic users. Committed public-path test supabase/tests/invite_auth_test.py to re-run when SMTP/rate allows
- App tests: PASS (354/354, 10 new in test/auth_test.dart: uninvited register failure mapping, invited register leaves no session, wrong password + unconfirmed mapping, sign-in saves session in secure store + profile upsert + password never persisted, expired refresh + rejected-refresh clears, offline restore keeps session + offline sign-out clears, sign-out revokes, unconfigured build honest, widget sign-in/account/sign-out and uninvited-register Persian message)
- Analyze/format: PASS (flutter analyze no issues; dart format applied)
- Screenshots: PASS (390x844 sign-in/register/signed-in outside repo locket-step82, real Vazirmatn; icon glyphs absent in harness font, layout + Persian reviewed)
- Security: PASS (secret scan clean; publishable key only via --dart-define CI secrets SUPABASE_URL/SUPABASE_PUBLISHABLE_KEY set in GitHub Actions, never in repo; service-role never in app/repo; session only in secure storage; server error text never shown raw)
- Build: NOT RUN (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner registration needs his email inserted into invites first; custom SMTP before inviting non-team users)

## Latest run (2026-12-25, step 8.3 device-side encryption + recovery key)

- Done-check: PASS (server payload is ciphertext only — Dart tests encrypt accounting/notebook/vault/reminder/obligation payloads and scan envelopes for plaintext markers; wrong account password cannot unwrap the password wrap; recovery key unwraps and restores after a simulated email password reset, then a fresh password wrap opens with the new password)
- Crypto tests: PASS (12 new in app/test/sync_crypto_test.dart: all-module round-trip, phone-only collections refused, tamper/row-swap/owner-swap/version-swap/wrong-key fail, recovery format parse + checksum typo + short key rejected, crafted KDF parameters rejected before deriving, setup uploads both wraps + recovery shown once + server rows hold no clear key, second-device unlock, password change re-wrap + old password dead + recovery still opens, offline status + cache clear, widget recovery-once confirm gate; 366/366 total)
- Live key-wrap test: PASS (supabase/tests/key_wrap_test.py against live project, 12/12: owner uploads password+recovery wraps via the app's exact PostgREST upsert shape, reads back, rotates password wrap in place, other user cannot read or write owner's wraps and owner row unchanged, anonymous denied; cleanup read back 0 key_wraps / 0 invites / 0 synthetic users)
- Analyze/format: PASS (flutter analyze no issues; dart format applied)
- Screenshots: PASS (390x844 encryption setup / recovery key once / ready+change-password outside repo locket-step83, real Vazirmatn, synthetic recovery key; icon glyphs absent in harness font, layout + Persian reviewed)
- Security: PASS (secret scan clean; recovery key never stored/logged, shown once behind confirm-saved + screenshot block, copy auto-clears, plain text not selectable; data key cached only inside PIN-protected DB, cleared on sign-out; no keys in repo)
- Build: NOT RUN (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (owner first sign-in setup + saving the real recovery key at final testing; Argon2id 64 MiB unlock timing on his phone)

## Latest run (2026-12-25, step 8.4 offline queue + retry + conflict + realtime)

- Done-check: PASS (offline edits queue persistently in sync_outbox and push on reconnect; second device pulls initial upload and deltas with no duplicates and no echo; conflict resolves by the documented D-021 rule in both directions; delete-vs-older-edit tombstone wins and never resurrects)
- Engine tests: PASS (8 new in app/test/sync_engine_test.dart against a fake Supabase with two in-memory devices: initial upload + pull with ciphertext marker scan, offline queue + reconnect, LWW both directions, tombstone, failed push keeps queue/attempts then retries, offline-simulation/Wi-Fi-only/auto-sync gates, raw SMS inbox never queued or uploaded, signed-out queues but uploads nothing; 374/374 total)
- Live sync test: PASS (supabase/tests/sync_records_test.py against live project, 12/12: two sessions of one synthetic account batch-upload, delta pull with edit + tombstone, watermark re-pull empty, sms_inbox_items collection refused by server allow-list, other user cannot read/write, anonymous denied; cleanup read back 0 sync_records / 0 invites / 0 synthetic users)
- Analyze/format: PASS (flutter analyze no issues; dart format applied)
- Screenshots: PASS (390x844 sync status idle + offline queue outside repo locket-step84, real Vazirmatn, Jalali last-sync line; icon glyphs absent in harness font, layout + Persian reviewed)
- Security: PASS (secret scan clean; server rows ciphertext only with derived-UUID ids; raw SMS/device-only tables have no collection and cannot queue; realtime subscription RLS-filtered to the account; no keys in repo)
- Build: NOT RUN (per R-071 no per-step release; connectivity_plus native plugin compile awaits next CI release)
- Target acceptance: DEFERRED per R-071 (real two-device sync after owner registration at final testing; realtime promptness on his phone)

## Latest run (2026-12-25, step 8.5 multi-device management)

- Done-check: PASS (revoked device stops syncing server-side: live pull empty, push refused, key wraps unreadable; Dart engine learns revocation on next sync — including after being offline — stops realtime, drops cached key, signs out locally, pushes nothing)
- Device tests: PASS (5 new in app/test/devices_test.dart against a fake Supabase mirroring D-022: register/list/rename with encrypted label + rename survives re-register, revoke blocks push/pull + current device cannot self-revoke, offline-revoked stops on reconnect, sign-out-everywhere revokes all rows + global logout + refresh dead + normal sign-out local-scope, widget devices page list/current-marked/revoke flow; 379/379 total)
- Live device test: PASS (supabase/tests/device_revocation_test.py against live project, 20/20: two sessions register, B pushes, A pulls, A revokes B, B pull empty/push refused/key-wraps empty, B cannot un-revoke/delete/re-register same session, A unaffected, sign-out-everywhere revokes all rows + access token alone reads nothing + both refresh tokens dead; cleanup read back 0 sync_records/devices/invites/users). Migration 20261225000003 applied live (201), policies read back. Prior live tests re-run green after registering devices like the app (rls, sync_records, key_wrap; transient disconnect retries and one leaked synthetic user from a crashed run cleaned up, verified 0 users/invites)
- Analyze/format: PASS (flutter analyze no issues; dart format applied)
- Screenshots: PASS (390x844 devices page outside repo locket-step85; layout reviewed, Persian/icon glyphs absent in harness font — widget test asserts the Persian strings and revoke flow)
- Security: PASS (secret scan clean; revocation enforced by RLS + guard trigger, not client-only; labels encrypted, platform only plaintext; local data/PIN untouched by revocation; no keys in repo)
- Build: NOT RUN (per R-071 no per-step release)
- Target acceptance: DEFERRED per R-071 (real second-device revoke after owner registration at final testing)

## Latest run (2026-12-25, step 8.6 security review gate)

- Done-check: PASS (review recorded in SECURITY.md with findings by severity, residual risks and owner go/no-go checklist; every critical/high finding fixed — none critical found; medium findings fixed too)
- Dart tests: PASS (389/389 total, 10 new in app/test/phase8_security_test.dart: https/secret-key config rejection, invite token metadata, backup excludes sync key + raw SMS and restore strips them, poison-record quarantine, 501-row same-stamp pagination, future-stamp clamp, account-switch block + wipe, setup password verification + recovery-wrap repair, setup refuses over existing records, refresh single-flight)
- Live tests: PASS (synthetic users only, cleanup read back 0 users/invites/records/wraps/devices/history/profiles: hardening_test.py 18/18, rls_test.py 15/15, invite_auth_test.py 15/15 incl. squat + wrong-token rejection, key_wrap_test.py 12/12, sync_records_test.py 12/12, device_revocation_test.py 20/20; catalog_assertions.sql 10/10; auth config snapshot verified live — hook enabled, autoconfirm off, magic link off, password minimum 10, anonymous/OAuth/phone off, site_url fixed). Note: flaky network caused truncated responses during runs; test helpers now recover from email-exists/incomplete-read retries, and leaked synthetic users from crashed runs were deleted and verified 0.
- Analyze/format: PASS (flutter analyze no issues; dart format applied)
- Security scan: PASS (pattern scan over repo: only the deliberate sb_secret_/service_role rejection strings and synthetic test values; no keys, tokens or invite codes in repo)
- Build: NOT RUN (per R-071 no per-step release; 8.6 CI/manifest/Kotlin changes await next CI release to compile-verify)
- Target acceptance: STOPPED AT GATE (no owner registration, no invite issued, no real data; owner go/no-go required before real-data sync, then final device testing per R-071)

## Latest run (2026-12-25, step 9.3 Windows lock + sync sign-in)

- Done-check: PASS in tests (Windows PIN setup/unlock works; Windows Hello honestly unavailable and enable refused; sync sign-in/encryption/device flows platform-neutral with platform `windows` — data-matches-phone acceptance deferred R-071 behind the owner gate)
- Windows tests: PASS (7 new in app/test/windows_lock_test.dart: windowsHelloUnsupported availability + PIN unlock, Settings label + disabled toggle, SMS tracking/import phone-only with no dead buttons, focus-loss immediate auto-lock returns to PIN page, due reminder surfaces in-app within a minute, runner secure-window channel source; 412/412 total)
- Platform verification: PASS by source inspection of pinned plugins (flutter_secure_storage_windows 4.2.2 DPAPI CryptProtectData user-scope; local_auth_windows 2.0.2 UserConsentVerifier boolean only; windows_file_picker 2.2.0 genuine save/open dialogs writing bytes)
- Analyze/format: PASS (flutter analyze no issues; dart format applied)
- Screenshots: PASS (1280x800 lock/account/settings-windows-labels/SMS phone-only outside repo locket-step93; layout reviewed, no overflow; icon/Persian glyphs absent in harness font)
- Security: PASS (secret scan clean — only deliberate sb_secret_/service_role rejection strings; no fake Hello gate; capture exclusion WDA_EXCLUDEFROMCAPTURE in runner; clipboard-history limit labelled)
- Build: PASS (CI build-only run 51726341179 success: windows + android jobs incl. runner C++ capture-exclusion channel compile and 412/412 tests in CI, release job skipped, artifacts release-windows 10,659,147 bytes + release-android 11,586,717 bytes); no GitHub Release (R-071)
- Target acceptance: DEFERRED per R-071 (real Windows launch, DPAPI/portable behaviour, capture exclusion, sync data match after owner registration)

## Beta-1 fix round (2026-12-25, v1.1.1)

- `flutter analyze lib test`: clean.
- `flutter test`: 456/456 passed (451 at v1.1.0 + 4 beta1 onboarding/
  double-back/bootstrap/invite + 1 inert capture harness).
- Live Supabase synthetic: admin_bootstrap 16/16, invite_auth 15/15,
  catalog assertions 13/13; cleanup verified 0 users / 0 profiles /
  0 invites (owner registers first as admin).
- Screenshot audit: 18 screens before/after at 390x844 outside repo
  (locket-beta1-audit; harness font glyphs absent, layout reviewed;
  owner phone screenshots are the real-font before).
- Performance/battery: harness-only evidence (lazy tabs, cheaper
  blur, background pause of sync/realtime/badge timers; timer audit:
  no wakelocks, no polling loops, realtime only while app open).
  Device lag/battery feel pending owner retest — not claimed.

## Beta-2 fix round (2026-12-25, v1.1.2, R-080..R-082)

- Root cause step-3 blank: onboarding resumed at step 3 never called the import; regression widget test starts at step 3 with a fake inbox and asserts progress/result, last balance shown, enter button reachable.
- Parser: synthetic any-bank tests (brand identification with sender removed, compact glued keyword format, card BIN with tail-only, unknown bank-like to review, balance-only, promo rejection, OTP code absence, dot separators/Toman). Owner sample images stayed in private storage outside the repo; no real values in code/tests/docs.
- Sender review details tested incl. hide-amounts masking balance and tail.
- Screenshots: 18 screens before/after at 390x844 outside repo (locket-beta2-audit, widget rendering, test font).
