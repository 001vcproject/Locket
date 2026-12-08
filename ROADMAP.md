# ROADMAP.md: Planned work, in priority order

This is the plan for the future: what gets built, and in what order. `STATUS.md` looks at the present and `REQUIREMENTS.md` records what I asked for, while this file looks ahead. Every item here should trace back to a requirement. It's written in English only.

Last updated: 2026-12-09 (v0.14.1 released — R-143 merged as PR #9)

---

## Phases

### Phase 1: Foundation
Goal: Set up the project, so the app can be built and run on Android and Windows.

- [ ] Confirm the project name "Locket" with the owner (R-001)
- [x] Create the GitHub repository and commit the documentation system in one commit, "Add project documentation system", on the main branch (R-008)
- [x] Create the Flutter project with Dart, for Android and Windows (R-004, R-005)
- [x] Set up the modular project structure in `lib/` (R-003)
- [x] Use Material Design 3 for the UI (R-010)
- [x] Bundle the Vazirmatn font locally and set up the central Typography System (R-040, R-041, R-042, R-043, R-044, R-047)
- [x] Apply the Persian writing rules from the persian-writing repository, for half-space, Persian digits, and RTL text (R-045, R-046)
- [x] Set up bilingual UI, Persian and English (R-011)
- [x] Set up dark theme and light theme (R-012)

### Phase 2: Core accounting
Goal: Build the first version of the personal accounting app, with the must-have features the owner defines.

- [ ] Owner defines the must-have features (R-006)
- [ ] Record the must-have features in `REQUIREMENTS.md` (R-006)
- [ ] Build the first must-have feature, using Material Design 3 components (R-001, R-006, R-010)
- [x] Publish the initial version as a GitHub Release, built by GitHub Actions (R-048)
- [x] Publish v0.2.0 as a GitHub Release, built by GitHub Actions (R-048, R-049): SMS reading plus the polished UI/UX, Android and Windows only
- [ ] Upgrade the version only with the owner's approval, after each series of changes (R-049)
- [x] Build SMS bank sender detection, admin confirmation, and balance from the latest SMS, Android only (R-013, R-014, R-015, R-016) — built and tested locally; not yet tested on a real phone
- [x] Build the Bank Accounts cards: masked numbers, eye and gear icons, swipe pager, no edit-balance button (R-027, R-028, R-029, R-030, R-031) — masking and the eye icon were later replaced by R-063 (full numbers, tap-to-copy, CVV2/expiry editable, bank name not editable), see Phase 3
- [x] Build bank account creation only through SMS detection, with ledger account, no duplicates, opening balance from the newest SMS balance, and bank-wins adjustment (R-032, R-033, R-034, R-035, R-036, R-037) — built and tested locally; not yet tested on a real phone
- [x] Validate IBAN as "IR" plus 24 digits (R-038)
- [x] Show each account history from its ledger documents (R-039)
- [x] Build the Dashboard (Home) section (R-017)
- [x] Build the Accounting section, starting with Bank Accounts (R-018, R-019)
- [x] Build the Other Assets sub-section, for cash, US dollar, gold, and cryptocurrency (R-020)
- [x] Show general overview items and shortcuts on the Dashboard (R-021)
- [x] Show charts on the Dashboard (R-022)
- [ ] Complete the full app-wide UI/UX redesign after the owner rejected the previous polish as insufficient (R-050, R-052; see UI_UX_REDESIGN_BRIEF.md)
- [x] Build the Notebook section (Persian: دفترچه), to manage emails, usernames, passwords, and tokens (R-023, R-051)
- [x] Add PIN lock (R-024)
- [ ] Add fingerprint lock (R-024)
- [ ] Store data offline, and sync it between Android and Windows with Supabase (R-025, R-026)

### Phase 2.1: Full UI/UX redesign
Goal: Turn the existing functional screens into a coherent, polished personal-finance app across Android and Windows, Persian and English, and light and dark themes.

- [x] Audit and redesign the shared app shell and navigation; provide clear page titles and responsive mobile/desktop navigation (R-050, R-052)
- [x] Redesign Dashboard, including clear financial scope, responsive layout, shortcuts, and meaningful charts with correct units (R-050, R-052)
- [x] Redesign Accounting navigation, Bank Accounts, bank SMS permission/detection states, and account history while preserving approved accounting rules and the swipe pager (R-027 to R-039, R-052)
- [x] Redesign Other Assets and its complete add/edit/search/delete flows (R-020, R-052)
- [x] Redesign Notebook and its complete add/edit/search/delete flows; display "Notebook" in English and "دفترچه" in Persian (R-023, R-051, R-052)
- [x] Redesign PIN lock/setup, forms, dialogs, loading, empty, error, permission, and success states (R-024, R-050, R-052)
- [x] Verify responsive layouts, RTL/LTR, accessibility, both themes, both languages, and widget tests (R-005, R-011, R-012, R-052); the Android release APK was built locally (arm64; sandbox-limited) and the Windows build stays verified by GitHub Actions
- [x] Update STATUS.md, REQUIREMENTS.md, DECISIONS.md, and this roadmap with honest test results; do not bump the version or publish a release without owner approval (R-049)
- [ ] Owner review of the redesign, then any owner-approved version bump (R-049)
- [x] Fix app-wide language direction, RTL/LTR, and number localization through a central locale-aware formatting layer (R-055, D-031) — Persian mode RTL with Persian digits, English mode LTR with English digits, identifiers kept Latin/LTR, Persian/Arabic/Latin digit input parsed correctly; 313 tests pass locally; owner review pending
- [x] Add a More section (Persian: بیشتر) as a fourth main destination holding Settings, and move the language toggle, lock settings, and synchronization out of the top app bar into it (R-056, D-032); 320 tests pass locally; owner review pending
- [x] Make Supabase synchronization real-time: a private channel with a user filter, debounced batch apply through the existing merge path, echo guard, offline fallback, and live status on the sync page (R-057, D-033); 334 tests pass locally; the Realtime publication SQL was applied to the live project on 2026-12-02 through the Management API and verified; two-device behaviour awaits the owner's device check
- [x] Audit the app before the next release and fix what the audit found (R-058, D-035): code audit (9 must-fix) and UI audit (10 must-fix) — sync tombstone last-write-wins, corrupt-JSON abort, session-restore wait, localized sync errors, SMS bank+clue routing, opening-document backfill, serialized SMS applies, Notebook save-failure throws, PIN fail-closed with salted iterated hash and lockout, biometric error handling, persisted locale, overflow protection; 396 tests pass locally
- [x] Sign the Android APK with one permanent release keystore (R-058, D-034): RSA 2048, 30-year validity, stored as GitHub Actions secrets; backup copy plus credentials in the owner's private workspace, never in the repo

### Phase 2.2: Notebook email profiles and secure Credentials
Goal: Replace the old generic Notebook list with the owner-approved email-profile model while protecting existing data and secrets.

- [x] Inspect the current Notebook data model and legacy entries before making changes (R-053, R-054)
- [x] Implement email-only profiles with required email, optional email password, and optional profile description (R-053)
- [x] Implement child Credentials with title and value only; allow duplicate titles and custom titles (R-053)
- [x] Add editable preset catalog with the approved GitHub, Supabase, Vercel, Netlify, OpenRouter, and generic AI-provider presets (R-053)
- [x] Ensure catalog edits never mutate already-saved Credential titles or values (R-053)
- [x] Implement secure at-rest secret encryption and platform-appropriate key protection for Android and Windows (R-054, D-027)
- [x] Implement safe legacy-data migration or backup/export; never silently discard existing entries (R-054)
- [x] Test profile validation, preset independence, secret masking, encryption boundaries, and migration (R-053, R-054)
- [x] Verify Persian/English, RTL/LTR, light/dark, Android, and Windows layouts and flows (R-005, R-011, R-012, R-053); the 96-render locale x theme x width matrix covers the new screens, and Android/Windows builds were produced by GitHub Actions
- [x] Update project status and test evidence. Version 0.3.0 was released with the owner's approval recorded in the implementation task (R-049)

### Phase 3: Expansion
Goal: Add new features, one at a time, without changing what already works.

- [x] Harden the SMS-to-ledger pipeline: save-first processed marking, stale-message guard, Rial-to-Toman conversion, deterministic ids (R-032, R-037)
- [x] Implement Android fingerprint unlock with PIN fallback and lifecycle re-lock (R-024, D-029)
- [x] Implement Supabase synchronization: schema + RLS on the live project, offline-first engine, auth and status UI, device-local secrets (R-026, D-030)
- [ ] Owner runs the manual device checklist (`MANUAL_DEVICE_TESTING.md`) on a real phone and Windows (R-013, R-015, R-024, R-026)
- [x] Publish v0.5.0 through GitHub Actions after CI platform builds pass (R-058, R-049): audit fixes, real-time sync, More section, localization fix — Android APK signed with the permanent release key, Windows zip
- [x] Build the Authenticator section as a fifth main navigation destination (R-059, D-037): RFC 6238 TOTP (SHA1/SHA256/SHA512, otpauth:// parsing, 6/8 digits, any period) verified against the RFC Appendix B vectors, QR scanning on Android (mobile_scanner 7.5.0) with manual entry on both platforms, secrets only in flutter_secure_storage and never synchronized; 455 tests pass locally, `flutter analyze` clean; QR scanning and the release builds are not verified on a real phone or Windows yet
- [x] Show Persian digits and the Persian bank name on bank cards in Persian mode, with Latin copy (R-060, D-038); add a theme switch in More → Settings, persisted across restarts (R-061); widen SMS bank detection from the owner's samples — Blu, Mellat 300033, خرید/نشست parsing, OTP precedence, two parser bugs fixed (R-062, D-039)
- [x] Bank card without masking: full numbers, tap-to-copy as Latin, CVV2 in secure storage, expiry editable, bank name not editable (R-063, D-040); audit the global number rule across the app and fix the two gaps found (R-064, D-040)
- [x] Daily rates card on the Dashboard from the TGJU site's own JSON endpoint, with a device-local cache and offline states (R-065, D-041); the endpoint was verified live from this machine, not from the app on a real device
- [x] App icon from the owner's L logo (R-066, D-042): Android launcher icons at all densities, adaptive icon with the L mark in the safe zone, Windows multi-size ICO, generated locally with cairosvg + Pillow; charcoal/cream theme (R-067, D-043): explicit light (#FEFBED) / dark (#343A40) schemes replacing the deep teal seed, rates card re-coloured to the theme primary, theme switch still works and persists; 560 tests pass locally, `flutter analyze` clean; the new icon and theme only take effect in the next release build and are not verified on a real phone or Windows yet
- [x] Publish v0.6.0 as a GitHub Release through GitHub Actions (R-068, R-049): Persian bank card, theme switch, wider SMS detection, bank card content, global number rule, TGJU daily rates card, new L logo icon, charcoal/cream theme — version 0.6.0+1, tag v0.6.0 on commit 2640ff3, Android APK 74,411,431 bytes and Windows zip 13,754,948 bytes, APK fingerprint verified against the permanent release key so it installs over v0.5.0 with no uninstall; 560 tests pass locally, `flutter analyze` clean; not checked on a real phone yet
- [x] Sync everything between Android and Windows through the existing Supabase sync (R-070, D-045): Authenticator accounts with their TOTP secrets and Notebook secret values (profile passwords, credential values) now sync as separate secret rows with per-secret timestamps, so a first sync after the upgrade uploads local-only secrets instead of losing them; secrets still live in flutter_secure_storage on each device and the sync page status keeps working; 580 tests pass locally (13 new sync tests), `flutter analyze` clean; two-device sync verified only in simulated tests, not on the owner's real phone and Windows yet
- [x] Daily rates card matches the other Dashboard cards (R-071, D-046): plain Material Card in the theme surface colour with onSurface text and the same padding as the sibling cards, instead of the inverted primary-colour container from D-043; layout, content, fetch logic, cache and refresh behaviour unchanged; 580 tests pass locally (3 new rates-card tests), `flutter analyze` clean; verified only in widget tests and CI, not on a real phone yet

### Phase 3.1: Fundamental UI/UX redesign (R-072) and v0.7.0 (R-073)
Goal: Rebuild the whole app UI/UX from scratch — Swiss Modern style, Playful brand personality, Premium positioning — on one unified Design System, keeping every feature, all business logic, data models, storage, and security.

- [x] Phase 0 — Audit: inventory the whole app (51 lib files, 13 routes/pages, 6 sheets/dialogs, shared and feature widgets, current tokens, "must not lose" list, test map) in `docs/audits/REDESIGN_AUDIT.md`; no code changed (R-072)
- [x] Phase 1 — Unified Design System under `lib/core/design_system/`: Electric Cobalt #536DFE primary, Charcoal/Ivory brand base, one purposeful accent per module, independent semantic success/warning/error colours, Vazirmatn-only typography scale, spacing, radii, elevation, icons, reusable components; light/dark × fa/en from the same tokens; built and tested but not wired into main.dart yet (D-048) so no screen changes in this phase (R-072, D-047, D-048); 641 tests pass locally, `flutter analyze` clean
- [x] Phase 2 — Rebuild all screens on the Design System (Dashboard, Accounting, Notebook, Authenticator, More/Settings, sync page, lock screens, sheets/dialogs/empty states), keeping every feature and flow working; fix the stale Sync page privacy note found in the audit (R-072, D-050); LocketTheme wired in, old theme deleted, 660 tests pass locally, `flutter analyze` clean; verified only in widget tests and CI, not on a real phone yet. The R-074 icon fix (full uncropped logo, D-049) rode in the same push.
- [x] Published v0.7.0 as a GitHub Release through GitHub Actions (R-073): version bump to 0.7.0+1 (commit 53aecf9, CI run 47006845829 success), tag v0.7.0, release run 47009109050 success; app-release.apk (74,528,887 bytes) and locket-windows.zip (13,762,392 bytes). APK fingerprint verified against the permanent release key, so it installs over v0.6.0 with no uninstall.
- [ ] Owner review of v0.6.0 on his phone (R-060 to R-068); only the owner can set Verified
- [ ] Add a new feature as a separate module, when the owner asks for it (R-003)
- [ ] Update `REQUIREMENTS.md`, `STATUS.md`, and `DECISIONS.md` after each feature (R-003)

### Phase 3.2: Redesign again — quiet luxury (R-075)
Goal: Redo the redesign from scratch with Muse's own judgment after the owner rejected the v0.7.0 (R-072) design — "quiet luxury / private banking": one warm Brass/Gold accent, no per-module colours, muted semantics, editorial Vazirmatn typography, hairline surfaces. Keep every feature, all business logic, data models, storage and security; keep the logo and the uncropped icon (R-074). No new version or release unless the owner asks (R-049).

- [x] Phase 0 — Audit: audit the v0.7.0 design against the code in `docs/audits/REDESIGN_AUDIT_R075.md` (cobalt dominance, five module accents, oversized hero, cobalt "Active" pill, loud semantics, w800 typography, cobalt nav indicator; Charcoal/Ivory, Vazirmatn, hairline structure, uncropped icon and all features to keep); spot-check the R-072 feature inventory — it still holds; record the new direction as D-051 (R-075). Docs only, no code changed.
- [x] Phase 1 — Rework the Design System (`lib/core/design_system/`) to the new direction: researched "Ledgerly" palette (D-052, superseding the D-051 brass/Charcoal palette at the owner's request — whole palette from the internet: warm Paper/Ink base, Deep Teal single accent, muted semantics), editorial typography, neutral navigation indicator. `flutter analyze` clean, 659 tests pass locally.
- [x] Phase 2 — Rebuild all screens on the reworked Design System, keeping every feature and flow working (D-054): quiet Dashboard hero, neutral history rows, Settings on Design System list rows, neutral lock screens, all snackbars on the Design System, nothing heavier than w600. `flutter analyze` clean, 665 tests pass locally.
- [x] Published v0.8.0 as a GitHub Release through GitHub Actions (R-076): version bump to 0.8.0+1 (commit f9dd5ec, CI run 47087825069 success), tag v0.8.0, release run 47090387825 success; app-release.apk (74,463,351 bytes) and locket-windows.zip (13,756,033 bytes). APK fingerprint verified against the permanent release key, so it installs over v0.7.0 with no uninstall.
- [ ] Owner review of the new design on his phone; only the owner can set Verified.

### Phase 3.3: R-077 Round 2 — fix all audit findings (R-077, R-078, R-079)
Goal: Fix every finding in docs/audits/AUDIT_R077.md (86 findings: 12 must-fix, 51 should-fix, 23 nice-to-have), except the items that need the owner's explicit decision.

- [x] Round 1 audit: three parallel passes (code, UI/UX, security) merged into docs/audits/AUDIT_R077.md; Strix used as an OWASP Top 10:2025 taxonomy reference, not a checklist (R-077, R-078, D-055)
- [x] Round 2 fix round done on main 2026-12-03: all 86 findings fixed except the 5 owner-decision blocks (S-M1, S-S8, S-S6, live two-account RLS probe, LLM-keyed Strix pentesting/CI scanning) and 3 deliberate deferrals (U-N7, S-S5 CryptoObject half, S-S7 DPAPI scope half) — see docs/audits/AUDIT_R077_FIXES.md and D-056 to D-071; `flutter analyze` clean, 890 tests pass (was 665); no version bump, no release; verified only in widget tests and CI, not on a real phone or Windows
- [x] Windows portrait window 432x864 (R-079, D-071); Strix reference use done (R-078, D-055)
- [ ] Owner decisions on the blocked items (S-M1, S-S8, S-S6, live RLS probe, LLM-keyed Strix) and the deferred items (U-N7, S-S5 CryptoObject, S-S7 DPAPI scope)

### Phase 3.4: R-077 Round 3+ — redesign, re-audit, v0.9.0 (R-077, R-080)
Goal: Redesign keeping the Ledgerly palette but changing everything else to be more professional (animations, navigation bar, layouts, components, interactions), then audit again repeatedly, then publish v0.9.0.

- [x] Redesign round (Round 3, 2026-12-03, on main): keep the Ledgerly palette (D-052/D-053), change everything else, more professional — one central motion system (D-073), navigation active state in the single accent with a neutral indicator (D-074), Dashboard hero count-up and staggered entrances, a continuously sweeping countdown ring, PIN keypad shake/press feedback and animated dots, press feedback on tappable cards (D-075); `flutter analyze` clean, full test suite green (see STATUS.md); no version bump, no release; verified only in widget tests and CI, not on a real phone or Windows
- [x] Re-audit the redesigned app and fix what the audit finds; repeat until the re-audit comes back with zero open findings (Round 4, 2026-12-03, on main): all 80 Round 2 fixes re-verified holding, 5 new findings (R4-S1 to R4-S3, R4-N1, R4-N2) fixed, second pass clean with zero open findings; `flutter analyze` clean, full test suite green; no version bump, no release; verified only in widget tests and CI, not on a real phone or Windows
- [x] Published v0.9.0 as a GitHub Release through GitHub Actions (R-080): version bump to 0.9.0+1 (commit 6132d3e0, CI run 47166470511 success), tag v0.9.0, release run 47168786503 success; app-release.apk (71,974,413 bytes) and locket-windows.zip (13,279,875 bytes). APK fingerprint verified against the permanent release key, so it installs over v0.8.0 with no uninstall. Final repeat before the release: `flutter analyze` clean, 913 tests pass.

### Phase 3.5: Owner-decision items from the R-077 audit (R-081, R-082, R-083)
Goal: Resolve the owner's decisions on the 6 items from D-062/D-063: E2E passphrase — not needed; CVV2 auto-hide — not needed; live two-account RLS probe — the owner does it himself; close Supabase self-registration (R-081); add a forgot-PIN path (R-082); run the Strix pentest (R-083).

- [x] Close Supabase self-registration (R-081, D-080, 2026-12-03): `disable_signup` false -> true via the Management API, verified by read-back; all other Auth settings unchanged; the owner's existing sign-in keeps working.
- [x] Forgot-PIN path (R-082, D-081, 2026-12-03, on main): "Forgot PIN?" link on the lock screen, ownership proved by a fresh Supabase password sign-in, new PIN replaces only the hash; `flutter analyze` clean, 928 tests pass (15 new); no version bump, no release; verified only in widget tests, not on a real phone.
- [x] Strix pentest (R-083, D-082, docs/audits/PENTEST_R083.md): Cancelled by the owner on 2026-12-03 ("skip Strix") — no LLM API key and no Docker on this machine, so no run took place and there are no findings.

### Phase 3.10: Sign-up option on the Synchronization page + v0.10.1 patch release (R-097)
Goal: Let the owner create his sync account from the app — the sync page offered sign-in only, so with no account he could not get his data on Windows — and publish it as patch release v0.10.1.

- [x] Add a "Create account" mode to the Synchronization page (R-097, D-112, 2026-12-04, on main): a toggle under the primary button switches the same Email + Password form between sign-in and sign-up (opens in sign-in mode, keeps typed values, clears a stale error on switch); sign-up calls the existing controller.signUp, which signs the user in directly (mailer_autoconfirm) and shows the signed-in status card; failures show a localized message (closed registration and already-registered mapped from the transport's messages); 6 new AppStrings keys (en + fa); sign-in flow unchanged. `flutter analyze` clean, 13 new tests (1121 total); 4 harness renders (sync_signup, light+dark x fa+en) inspected — toggle reads clearly, no overflow; verified only in widget tests, CI and harness renders, not on a real phone or Windows.
- [x] Publish v0.10.1 (R-097, Done, 2026-12-04): fix commit 4d613574 (CI run 47322006582 success), version bump to 0.10.1+1 (commit 0564cfcd, CI run 47325512623 success), tag v0.10.1 on 0564cfcd, release run 47328199026 success; app-release.apk (72,917,937 bytes) and locket-windows.zip (13,611,678 bytes); APK fingerprint verified against the permanent release key, so it installs over v0.10.0 with no uninstall.
- [ ] Owner installs v0.10.1, creates his sync account from the new button, and checks his data arrives on Windows; registration must be closed again (disable_signup → true) as soon as he has signed up; only the owner can set Verified.

### Phase 3.11: Sign-up and sync fixes (R-098 to R-103) + v0.10.2, v0.10.3 and v0.10.4 patch releases

Goal: Fix the sign-up failure and the phone sync failure, then fix the sync visibility and Live sync problems found by the owner's T3 test, and publish each fix as a patch release.

- [x] Diagnose and fix the sign-up failure (R-099, D-118, D-122, 2026-12-04, on main): cause proven — the Supabase client used the default PKCE flow with no PKCE storage, so signUp threw a null-check error before any request was sent; the client now uses the implicit flow; `flutter analyze` clean, 1122 tests pass; published as v0.10.2 (R-099, 2026-12-04): app-release.apk (72,901,557 bytes) and locket-windows.zip (13,610,771 bytes).
- [x] Diagnostic sync failure detail (R-100, D-123, 2026-12-04, on main): the sync page shows the real failure and how long the run took; the diagnostic build reported PostgREST 21000 on the owner's phone.
- [x] Fix the phone sync failure (R-101, D-124, 2026-12-04, on main): the sync table primary key is now (user_id, entity, id) and the upsert conflict target is 'user_id, entity, id'; published as v0.10.3 (R-101, 2026-12-04): app-release.apk (72,983,477 bytes) and locket-windows.zip (13,611,987 bytes). Phone sync fixed, confirmed by the owner on 2026-12-05.
- [x] Sync correctness and visibility round (R-102, D-126 to D-128, 2026-12-05, on main): Sync page shows the last run's sent/received counter, pages re-read after sync, stale-list guard on page saves, schema.sql carries the R-101 primary key; `flutter analyze` clean, 1132 tests pass.
- [x] Fix Live sync showing Offline (R-103, 2026-12-05): the `locket private channel join` policy on realtime.messages was applied to the live project and to schema.sql, so installed builds can go Live without an app update.
- [x] Publish v0.10.4 (R-102, R-103, Done, 2026-12-05): tag v0.10.4, CI run 47513181799 green, release run 47515961913 success; app-release.apk (72,999,861 bytes) and locket-windows.zip (13,617,953 bytes).
- [ ] Owner re-tests T3 and T4 with v0.10.4 and re-checks the Live sync pill on both devices after an app restart; only the owner can set Verified.

### Phase 3.12: Blu campaign SMS must not change the balance (R-104)

Goal: Stop Blu promo messages from being read as bank statements, so the account balance is never wiped by a campaign SMS again.

- [x] Record R-104 (2026-12-05, owner report with a screenshot of the Blu SMS messages): the Blu "2x" campaign SMS was read as a stated balance of 2 Toman, but the real balance was 21,775,398 Rial (2,177,539 Toman).
- [x] Fix the parser (D-130, 2026-12-05): a balance keyword must be a whole word, a bare count with no Toman/Rial unit is not money, and campaign words mark a message as an ad.
- [x] Regression tests (2026-12-05): the owner's exact campaign and withdrawal SMS texts; all 47 simulated cases (existing + new) pass with the new logic. Flutter is not installed on this VM, so `flutter test` could not run here — CI on the pull request must go green before merging.
- [ ] Owner reviews and merges the pull request, then installs the build with the fix; the wrong 2-Toman adjustment already on the phone self-corrects on the next real Blu balance SMS, and the owner checks the balance shows 2,177,539 Toman after it. Only the owner can set Verified.

### Phase 3.13: Release trains — owner-approved Claude review (R-105 to R-120)

Goal: Ship the owner-approved Claude review (D-131) as four small releases, each needing the owner's approval (R-049), one CI run plus one release run each (D-036). Nothing is added to v0.10.4.

- [x] v0.10.5 — P0-1 polish batch (R-106, R-107, R-108, R-109, R-110), P0-2 SMS parser safety (R-116), P0-3 docs truth (R-104 to R-120 recorded, README current, ROADMAP reflects R-098 onward, STATUS Known problems purged, PR #1 merged or closed with a note). Small, visible, low risk. Built 2026-12-05 on branch `redesign-more-accounting-2026-12-05`; PR #1, #2 and #3 all merged to main 2026-12-05 (main 3aa6b3a5): R-106 (Android label + Windows title/ProductName/FileDescription), R-107 (sender off the card face), R-108 (inline-fill SVG + pixel test), R-109 (foregroundColor + 14-test guard, negative control verified), R-110 (rule deleted), R-116 (held-balance banner + 19 tests) are built; harness adds the AccountingPage render (4 goldens) and the balance-banner render (4 goldens); 93 goldens inspected, 48 changed exactly as the fixes require. R-120 doc trim done as a separate docs-only commit on the same branch. Version bumped to 0.10.5+1 with the owner's approval (R-049); CI run, then tag v0.10.5 triggers the release run.
- [x] v0.11.0 — P0-4 Jalali calendar (R-117), P1-1 premium bank card (R-111), P1-2 More list (R-105), P1-3 valued assets and net worth (R-112), P1-4 own-transfer flag, reason chips, normalised reasons (R-118). Phase 1 foundation (tokens, Jalali, nav reshuffle to Vault/Reminders, More redesign, balance-hide, skeletons, refresh dedupe — R-121 to R-125) done 2026-12-06 after the stop-and-revert (D-145); Phase 2 (valued assets + bank card + own transfers, D-146) followed the same day; tagged v0.11.0 after the Windows pending-timer fix (D-147).
- [x] v0.12.0 — P1-5 Dues steps A to C (R-115) and P1-6 stage 1 (R-114 then R-113: permissions and Dues reminders). Done 2026-12-06 in Phase 3 (D-148, D-149); desugaring fix D-150 re-pointed the tag.
- [x] v0.13.0 — Phase 4 (dashboard rebuild R-131, security polish R-130, restorable backup R-119 incl. the standard import, and the R-113 notification tap routing + Paid/Snooze actions that Phase 3 deferred). Done 2026-12-07 on main (D-151, D-152); the first release that exercises the Xiaomi device checklist (MANUAL_DEVICE_TESTING.md sections 4–7).
- [x] UI/UX audit fixes from the owner's phone reports (R-133–R-138, D-153, 2026-12-07, branch fix-uiux-audit-2026-12-07, PR #4 merged 2026-12-07 (dd9e0916), CI green on main (run 47863797909); v0.13.1 release pending (version still 0.13.0+1)): per-number Rial/Toman parsing; Permissions Center buttons work (channel-name fix); Reminders layout rebuilt (toolbar + scrolling filters + one add action); bank-card sparkline removed; notification icon is the white vector L mark; one add action per page on Other Assets, Notebook, Authenticator and Profile detail; 101 harness renders regenerated and inspected (Reminders en/fa, bank card, assets, notebook, authenticator, dashboard, settings, vault); `flutter analyze` clean, 1333+ tests green. Device-only checks in MANUAL_DEVICE_TESTING.md section 8; only the owner can set Verified. No version bump or release yet — the owner decides the v0.13.1 release.
- [x] Design-tokens alignment (R-139, D-154, 2026-12-07): the owner's docs/design-tokens.css is translated 1:1 into Dart tokens (lib/core/design_system/colors.dart), ad-hoc hex values are replaced with tokens, surfaces/text/borders/primary/accent/status/elevation and the chart palettes are aligned (D-155 records the mapping); per-bank card gradients stayed (D-143(1)) with a pinned white onBrandGradient; verified with flutter analyze clean + 1340 tests green + 101 inspected harness renders; released as v0.13.1 (R-049).
- [x] Design-tokens REDO (R-139, D-156, 2026-12-07, branch redo-design-tokens-r139): the owner did not like the first alignment, so it is redone to his sample mockups — literal --primary as the main-action fill only, accent blue reserved for icons/active/selected states, deep neutral hero (light #141414, dark #1F1F1D), five distinct container tones, secondary button on the strong border, stale cobalt mentions renamed; no version bump; verified with flutter analyze clean + 1348 tests green + 101 regenerated harness renders (99 changed) + before/after renders in docs/r139-redo/; merged as PR #6 2026-12-07 (merge commit 01f39331), CI green on main (run 47924072864).
- [x] UI/UX audit fixes, all 20 findings (R-140, D-157, 2026-12-08, same branch redo-design-tokens-r139, PR #6 merged 2026-12-07 (01f39331), CI green on main (run 47924072864); post-merge verification builds from main in release run 47924181185, APK fingerprint matches the permanent release key and versionName stays 0.13.1 — no version bump, no tag, the owner decides the release): the audit docs/audits/UI_UX_AUDIT_2026-12-07.md and phase 3 of its roadmap is implemented in severity order — H-1 the balance banner in the warning tokens with a demoted Accept (outlined, equal weight with Ignore) and an order-of-magnitude confirm dialog (the R-104 guard); M-1 the spending chart's value scale (labelled max/half gridlines, per-bar value labels, wider bars); M-2 history rows titled by their description; M-3 one primary on Accounting with the Bank "Check SMS" outlined and the hero variant documented; M-4 the QR "Try again" in the dark-theme primary on the black camera surface; M-5 the "No rate yet" hint on every unvalued asset with copy disabled; M-6 the PIN setup form under the header; M-7 the authenticator card's code + copy/edit/delete on one row; M-8 the hero keeping the D-156 flood with tighter vertical padding; L-1..L-11 the polish list (title wrap, shorter restore label, keypad fill token, signed Toman totals with the unit, first-strong bidi, link-coloured sync toggle, text-gated clear, build-time sync hint, the verified no-manual-add Bank note, wrapped rate chips on wide windows, dropped unit-list subtitle); plus the side fix that makes the Dashboard scroll container non-lazy (the lazy ListView's extent estimation was a real instability); no version bump, no new dependencies; verified with flutter analyze clean + 1361 tests green + 101 regenerated harness renders (87 changed) + before/after pairs in docs/r140-fixes/.
- [x] v0.14.0 — De-clutter round Phase A + Ocean Blue palette (R-142, D-159/D-160, 2026-12-08, branch declutter-r142-ocean, PR #8 merged 093f54a3, CI green on head 02941c5 after the R-D9 vault-mock fix): all 15 audit recommendations implemented — R-D1 copy swaps, 73 -> 62 snackbar sites; R-D2 bare AppBar on the two pushed settings pages; R-D3 dead weight + the dynamic-prefix key fix; R-D4 price-alerts row hidden, security row relabelled; R-D5 session-gated store error (six sites); R-D6 collapsible Overview (default collapsed) + 3 tiles; R-D7 one door per room; R-D8 Data & backup sub-page; R-D9 notification diet (2 reminders + -3d opt-in + once-a-day pure digest); R-D10 one flood-hero (LocketFloodScreen, pixel-identical); R-D11 hairline + chartLabel tokens; R-D12 scanner reads the dark scheme; R-D13 copy diet + a Persian typo fix; R-D14 hero-only balance-hide eye; R-D15 MorePage inlined. Phase B (Ocean Blue palette, D-159): palette in colors.dart, all 113 harness renders regenerated and inspected, six palette before/after pairs in docs/r142-declutter/. Verified: flutter analyze clean, 1443 tests green, CI green on the PR head; version bump 0.14.0+1 (424a8201), tag v0.14.0, release run 48121059882 success; v0.14.0 published with app-release.apk (76,939,951 bytes, fingerprint = the permanent release key) and locket-windows.zip (13,984,229 bytes). The owner decided R-142 ships as v0.14.0 (not v0.13.3) and told the agent to merge.
- [x] v0.14.1 — R-143 black screen fix (D-161, 2026-12-09, branch fix-r143-startup-black-screen, PR #9 merged fe187db, CI green on head 209f9db): nothing awaited before runApp() may block the first frame; first-frame reads bounded and guarded, notification start-up deferred until after the first frame; regression test test/startup_resilience_r143_test.dart (1449 tests green). Verified: flutter analyze clean, CI green on the PR head; version bump 0.14.1+1 (f0791a7), tag v0.14.1, release run 48151967879 success; v0.14.1 published with app-release.apk (77,038,255 bytes, fingerprint = the permanent release key) and locket-windows.zip (13,985,349 bytes). The owner decided to merge and release 0.14.1. Device check (black screen gone, logcat for the failing step) is still the owner's.
- [ ] Phase 5 extras (version TBD) — price alerts with dedupe, net-worth history chart, Jalali monthly report (plan-redesign-v011.md §7). Owner-approved 2026-12-06 (D-143). Release version to be decided — v0.14.0 was taken by R-142 at the owner's instruction 2026-12-08.
- [x] P1-8 trim the shared memory (R-120, Done 2026-12-05, D-140): STATUS.md 224 → 99 lines with history in docs/archive/, audit files in docs/audits/, REQUIREMENTS.md rows in ID order (R-000 first), docs/** in the CI paths-ignore (push + pull_request). The review's "reading list under about 40 KB" cannot be met literally — REQUIREMENTS.md (97 KB) and DECISIONS.md (208 KB) cannot be cut without deleting requirements or decisions, which the project rules forbid.
- [x] Startup crash fix + v0.13.2 release (R-141, D-158, 2026-12-08, branch fix-sms-crash-r141, PR #7 merged (6f4b0a3), CI run 47953937005 green): the owner's phone found the crash — another_telephony re-replied a stale channel on any permission result with request code 1 (the POST_NOTIFICATIONS code), so granting the notification dialog killed the app. The plugin is removed and replaced by the in-app `locket/android/sms` channel (bounded inbox query, guarded live receiver, SmsService surface unchanged, foreground re-scan unchanged); flutter analyze clean, 1370 tests green (9 new); version bump 0.13.2+1 (699da3b), CI green (run 47955976384), tag v0.13.2, release run 47957825552 success; v0.13.2 published with app-release.apk (76,972,699 bytes, fingerprint = the permanent release key) and locket-windows.zip (13,982,879 bytes).
- [ ] Before/after screenshots from the harness (test/screenshots_test.dart), inspected and fixed until clean; then owner review on his phone. Only the owner can set Verified. The R-140 sets live in docs/r140-fixes/ (16 pairs), the R-139 redo sets in docs/r139-redo/.

### Phase 3.9: Electric Cobalt redesign of all pages + screenshot audit (R-093, R-095)
Goal: Rebuild every page in the owner-picked BOLD direction (Direction A, Electric Cobalt, Revolut-style), then screenshot all pages and audit the UI/UX before the v0.10.0 release.

- [x] Redesign all pages (R-093, D-091, 2026-12-04, on main): Design System reworked on Electric Cobalt (white/cobalt light, near-black/cobalt dark, cobalt-to-pink gradient for hero and bank cards, bold w800 display numerals, 20 px card corners, new gradient hero/card components, thicker countdown ring; all contrast pairs re-verified with the WCAG formula); all screens rebuilt (Dashboard gradient hero, gradient bank cards keeping the R-085 layout, Notebook cobalt tiles, Authenticator big cobalt codes, Settings/Sync gradient heroes, gradient-flood lock/PIN screens); no new dependency, no version bump, no release; `flutter analyze` clean, 1030 tests pass; verified only in widget tests and CI at this point, not on a real phone.
- [x] Screenshot audit (R-095, D-092, docs/audits/UI_UX_AUDIT_R095.md, 2026-12-04, on main): harness extended with Authenticator, Settings, Sync, History, Monthly Report and PIN Setup; 49 renders inspected (all pages, light+dark x fa+en, phone + desktop); 5 findings fixed in production code and confirmed by re-render (lock/PIN panels fill to the bottom, Settings theme labels at 12 px, chart labels under their bars with the 29/31 collision dropped, bank card content centred); one open item — the L logo renders as a black square in the harness (SVG `<style>` block flutter_svg skips), needs the owner to check his phone; `flutter analyze` clean, 1030 tests pass; verified only in widget tests, CI and harness renders, not on a real phone.
- [x] Deep audit before building the version (R-096, Done, 2026-12-04, on main): Round 1 found 47 findings (5 must-fix, 24 should-fix, 18 nice-to-have) across code, security and UI/UX (docs/audits/AUDIT_R096.md); Round 2 fixed all of them except C-S10 (documented deferral, D-109) and U-N05 (owner decision); Round 3 re-audit verified every fix holds and found 3 new should-fix findings (R3-C01, R3-S01, R3-S02), all fixed with 17 new tests; decisions D-094 to D-110; `flutter analyze` clean, 1108 tests pass, CI green on both jobs; verified only in widget tests, CI and harness renders, not on a real phone or Windows.
- [x] Publish v0.10.0 (R-094, Done, 2026-12-04): GitHub Release (Android APK + Windows zip) containing R-081 to R-091 and the R-093 redesign; pubspec already says 0.10.0+1, so no new version number was needed. Tag v0.10.0 on commit 87fa9f2d, release run 47269534281 success, APK 72,901,557 bytes and Windows zip 13,610,612 bytes, APK fingerprint verified against the permanent release key; `flutter analyze` clean, 1108 tests pass.

### Phase 3.8: Monthly report, transaction reasons + SMS banner, manual entry, data export, Authenticator backup (R-087, R-088, R-089, R-090, R-091)
Goal: Build all four suggestions the owner chose on 2026-12-04 plus the SMS detail: a monthly spending report (R-087), transaction reasons with an SMS notification banner (R-088), manual transaction entry (R-089), data export (R-090), and an encrypted Authenticator backup (R-091).

- [x] Monthly spending report (R-087, 2026-12-04, on main): pure report logic + report page (month navigator, in/out cards, daily-spending bar chart, reason groups), entry points on Dashboard and Accounting; reads the R-088 reason field; opening/adjustment docs excluded; `flutter analyze` clean, 16 new tests; verified only in widget tests, not on a real phone.
- [x] Transaction reasons + SMS banner (R-088, D-086, 2026-12-04, on main): LedgerDocument reason/source fields, setDocumentReason, device-local pending list (never synced) enqueued in applyBankSms, Dashboard banner one transaction at a time (Add reason / No reason), reason shown in history; `flutter analyze` clean, 24 new tests; verified only in widget tests, not on a real phone.
- [x] Manual transaction entry (R-089, D-087, 2026-12-04, on main): addManualTransaction (signed amount, source manual, no adjustment doc), entry form sheet, button on the Bank Accounts page, "Manual" marker in history; moves the balance at once, a later SMS balance still wins via adjustment; `flutter analyze` clean, 13 new tests; verified only in widget tests, not on a real phone.
- [x] Data export (R-090, D-088, 2026-12-04, on main): JSON export (formatVersion 1) from More → Settings with warning + confirmation, shared via share_plus 13.3.1; contains accounts (no CVV2), ledger documents, other assets, Notebook/Authenticator structure — no secret values; `flutter analyze` clean, 12 new tests; verified only in widget tests, not on a real phone.
- [x] Authenticator backup (R-091, D-089, 2026-12-04, on main): password-encrypted backup (PBKDF2-HMAC-SHA256 100k + AES-256-GCM), Back up / Restore on the Authenticator page, password minimum 8 and never stored, wrong password imports nothing, merge by account id, file picking via file_picker ^13.4.1; `flutter analyze` clean, 20 new tests; verified only in widget tests, not on a real phone.

### Phase 3.7: Bank card like the Tejarat sample + text colours/sizes fixed (R-085, R-086)
Goal: Redesign the bank card to the owner's Tejarat Bank app sample in the Ledgerly palette, and audit/fix text colours and sizes app-wide — visually, with rendered screenshots.

- [x] Bank card redesign (R-085, D-084, 2026-12-03, on main): face shows avatar + bank name, large grouped card number, account number, display-only balance with last-update time and an outlined refresh pill wired to the inbox re-scan; CVV2/expiry/IBAN only in the details view behind the gear, each with a copy button; no eye icon anywhere; account-type line omitted (no such field, no type invented); `flutter analyze` clean, 936 tests pass (8 new); verified in widget tests and test-harness renders (face + details, light/dark x fa/en, inspected visually), not on a real phone.
- [x] Text colour/size audit and fix (R-086, D-085, docs/audits/TYPOGRAPHY_AUDIT_R086.md, 2026-12-03, on main): 30 findings; systematic cause F-01 (DS styles carried no colour) fixed at the theme level; snackbar Undo and QR error button contrast fixed; F-08/F-30 kept intentional; visual pass over 24 harness renders, one truncation fixed (V-01); `flutter analyze` clean, 943 tests pass (7 new); verified in widget tests and test-harness renders, not on a real phone.

### Phase 3.6: Screenshots allowed again (R-084)
Goal: Let the owner take screenshots and screen recordings of Locket again, after FLAG_SECURE (added in the v0.9.0 audit) blocked them.

- [x] Remove FLAG_SECURE (R-084, D-083, D-057 replaced, 2026-12-03, on main): `FLAG_SECURE` call and import removed from `MainActivity.onCreate`, the only place it was set; all other R-077 security measures unchanged; `flutter analyze` clean, 928 tests pass; no version bump, no release — screenshots work again only with the next release build, verified only in tests and CI, not on a real phone.

## Ideas parking lot

Ideas I haven't approved yet. Please don't build these until I say yes and they're written into `REQUIREMENTS.md`.

- [none yet]
