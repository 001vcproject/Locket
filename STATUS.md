# STATUS.md: Where the project is right now

This is a live snapshot of the project. Anyone who reads it, human or AI, should quickly understand what's been done, what's happening now and what comes next. It's the most useful file when I switch from one assistant to another, so it gets updated at the end of every work session. It's written in English only.

Last updated: 2026-12-02
Updated by: Muse

---

## In one line

v0.5.0 is released. It contains everything implemented on main since v0.4.0 — Supabase synchronization (R-026, D-030), Android fingerprint unlock plus lifecycle re-lock (R-024, D-029), the SMS-to-ledger hardening (save-first processed marking, stale-message guard, Rial-to-Toman conversion, deterministic ids), the app-wide language direction and number localization fix (R-055, D-031), the More section with Settings (R-056, D-032), and real-time Supabase synchronization (R-057, D-033, live on the project) — plus the fixes from the pre-release audit (R-058, D-034, D-035): `flutter analyze` is clean and all 396 tests pass locally. The Android APK is signed with the permanent release key from v0.5.0 onward, so future versions install over each other; v0.5.0 itself cannot install over the currently installed app (v0.4.0 and earlier were signed with per-run debug keys whose signatures differ), so the owner must uninstall once and install fresh — after copying out Notebook secrets, which are device-local and never synced.

## Current phase

v0.5.0 released and published as a GitHub Release (Android APK and Windows zip, built by GitHub Actions, 396 tests pass, analyze clean); the owner's manual device checklist is pending — first copy out Notebook secrets, uninstall the old app once, then install v0.5.0 fresh

## Done

- Read the project starter kit.
- Collected the owner's answers about the project.
- Prepared the project documentation system: `AGENTS.md`, `CLAUDE.md`, `README.md`, `REQUIREMENTS.md`, `STATUS.md`, `DECISIONS.md`, `ROADMAP.md`, `.gitignore`, and `.env.example`.
- At the owner's request, deleted all old GitHub repositories (Paradise, Paradise-Android, and the old Locket repository with its Kotlin Android app).
- Created a fresh private GitHub repository, 001vcproject/Locket, on the main branch.
- Committed the documentation system in one commit, "Add project documentation system".
- Recorded R-010 (Material Design 3) and D-007.
- Recorded R-011 to R-016 (bilingual app, dark/light themes, SMS bank detection).
- Recorded R-017 to R-019 (Dashboard, Accounting, Bank Accounts).
- Recorded R-020 and R-021 (Other Assets, Dashboard overview and shortcuts).
- Recorded R-022 (Dashboard charts).
- Recorded R-023 (Daftarche section for accounts, passwords, and tokens).
- Recorded R-024 to R-026 (PIN and fingerprint lock, offline data, sync service for Android and Windows).
- Chose Supabase as the sync service (R-026, D-015).
- Created the Supabase project "Locket" in region eu-central-1 (R-026).
- Recorded R-027 to R-039 (bank account card logic, appearance and ledger balance).
- Recorded R-040 to R-047 (Vazirmatn font only, central Typography System, Persian writing rules).
- Created the Flutter project scaffold (Flutter 3.50.1, Dart 3.14.0) at ~/workspace/goals/locket/app/locket, with Android and Windows platforms, Material Design 3, bilingual setup, and local Vazirmatn fonts. `flutter analyze` passes. No features built yet, and the code is not in GitHub yet.
- Recorded R-048 and R-049 (initial release through GitHub Actions, version upgrades only on owner approval).
- Implemented v0.4.0 work on main (2026-12-02): Supabase synchronization (R-026, D-030) with schema + RLS applied to the live project and a unit-tested offline-first engine; Android fingerprint unlock + lifecycle re-lock (R-024, D-029); SMS-to-ledger hardening (save-first processed marking, stale-message guard, Rial conversion, deterministic ids). `flutter analyze` clean, 294 tests pass locally. Commits 817c899, 4070106, 0caacc4.
- Built v0.1.0: Flutter app with Dashboard, Accounting (Bank Accounts and Other Assets), Daftarche, PIN lock only, local-first storage, and a GitHub Actions release (Android APK and Windows zip). `flutter analyze` passes and all 12 tests pass. SMS reading, Supabase sync, and Daftarche encryption are not in v0.1.0.
- The first v0.1.0 release run failed on the Windows build: the local_auth Windows plugin does not compile with MSVC 14.52 (error C2338, STL1011). Fingerprint unlock was removed from v0.1.0, leaving PIN only, and the tag was moved to the fixed commit for a new run.
- The first v0.2.0 release run failed on the Android build: another_telephony compiles Kotlin at JVM target 1.8 while its Java target is 11, so Gradle's JVM-target validation failed (`:another_telephony:compileReleaseKotlin`). The Windows build succeeded. The first fix used the deprecated `kotlinOptions` API, which the Kotlin 2.4 script compiler rejects as an error; it was replaced with the `compilerOptions` DSL (D-022). The tag was moved to the fixed commit for a new run.
- Built SMS reading on top of v0.1.0: another_telephony 0.4.1 for inbox reading and incoming-SMS listening on Android, permission_handler for the SMS permission, Persian/Arabic digit parsing, balance and transaction parsing, bank detection for 23 Iranian banks, detected-senders screen with Confirm/Ignore, automatic account creation with ledger account and opening balance from the newest stated balance, no duplicates, bank-wins adjustment, OTP/ad filtering, and a per-account history page from ledger documents. `flutter analyze` passes and all 56 tests pass. SMS is not available on Windows. Background listening is best-effort only: the background handler only records sender and date, and the reliable path is the inbox re-scan when the Bank Accounts page opens. No real-device test has been done yet, and no new version was released.
- Built v0.2.0: SMS reading (another_telephony, 23 Iranian banks, sender confirmation, ledger balance with bank-wins adjustment) plus the polished UI/UX (deep teal Material Design 3 system, redesigned Dashboard and bank cards, bottom-sheet forms, finished PIN keypad), published as a GitHub Release built by GitHub Actions (Android APK and Windows zip). `flutter analyze` passes and all 85 tests pass. SMS reading has not been tested on a real phone yet, background SMS listening is best-effort only, Daftarche entries are not encrypted, the lock is PIN only, and Supabase sync is not in v0.2.0.
- Polished the UI/UX (R-050, D-021): deep teal seed colour with central spacing, radii, elevation and typography systems (AppTheme/AppSpacing/AppTypography); redesigned Dashboard with a total-balance header, overview cards, shortcut tiles and a labelled RTL-aware bar chart with an empty state; richer bank account cards (bank avatar, large balance, LTR numbers, IBAN keeps its "IR" prefix when masked, tonal history button) with a clearer pager indicator (active pill dot plus page count); pull-to-refresh and a loading state on the Bank Accounts page, plus a permission-needed notice; Daftarche and Other Assets with search, copy buttons, and add/edit as validated Material 3 bottom sheets; a numeric PIN keypad with PIN dots and a clear wrong-PIN error state; shared empty/error states everywhere; selected navigation icons, state-preserving tabs, and fade page transitions. `flutter analyze` passes and all 85 tests pass. No release made. Also fixed two real bugs found while testing: edit-sheet/dialog controllers were disposed while the pop animation still used them, and the chart used a Persian thousands separator in English.
- Fixed app-wide language direction, RTL/LTR, and number localization (R-055, D-031): the root causes were `formatToman` always emitting Persian digits and 'تومان' in every locale, unconditional `toPersianDigits` for counts and the pager label, duplicated per-screen date/number formatting, and `double.tryParse` rejecting Persian-digit form input. All user-facing numbers now go through the central formatter in `lib/core/utils/format.dart`; identifiers stay Latin/LTR; language switching updates direction and digits immediately (verified by a test that mirrors main.dart). `flutter analyze` clean, 313 tests pass locally (19 new). Known limits: the bank-account swipe pager stays always reversed per R-030; dates stay Gregorian in both locales with only the digits localized; no real-device check of the fix has been done yet.
- Added a More section (Persian: بیشتر) as a fourth main navigation destination, holding Settings; the language toggle, lock settings, and synchronization moved out of the top app bar into More/Settings, and the top app bar now carries only the brand (R-056, D-032). The move also exposed and fixed a pre-existing bug: three FloatingActionButtons shared the default hero tag, which broke route pushes in debug builds; each now has a unique hero tag. `flutter analyze` clean, 320 tests pass locally (7 new). No version bump, no release.
- Implemented real-time Supabase synchronization (R-057, D-033): a private `locket-sync` Realtime channel filtered to the signed-in user, debounced batch apply through the same offline-first merge path, mirror echo/duplicate guard, full-sync fallback for unknown deletions and storage failures, live status on the sync page, and the idempotent Realtime publication SQL plus `REPLICA IDENTITY FULL` in `supabase/schema.sql`, applied to the live Supabase project on 2026-12-02 through the Management API and verified (the table is in the supabase_realtime publication and replica identity is full). `flutter analyze` clean, 334 tests pass locally (14 new). No version bump, no release, no new dependency.
- Audited the app before the next release and fixed what the audit found (R-058, D-035): code audit of all 43 Dart files found 9 must-fix items, UI audit of 24 files/screens found 10 must-fix items. Fixed: sync tombstones now respect last-write-wins (strictly newer wins, tie keeps the local edit) and a pending local deletion yields to a newer remote edit; profile/sender tombstones that were silently dropped now propagate; corrupt local JSON aborts the sync run instead of tombstoning everything; the session restore is awaited before the first sync decision; sync errors are shown localized; SMS routing matches by bank+clue and a second account can be created for an already-monitored sender; a failed opening-document save is backfilled on retry; SMS applies are serialized through one queue; Notebook structure saves throw on failure and clean up orphaned vault secrets; the PIN lock fails closed on storage errors, stores a salted iterated hash (legacy hashes verify once and upgrade), and locks out after 5 wrong PINs; the biometric error path cannot throw on the lock screen; the locale choice is persisted; large balances, history amounts, and revealed secrets are overflow-protected; the Accounting header respects the wide-screen cap; chart labels allow two lines. One audit claim was refuted: `Icons.chevron_right` already mirrors in RTL. `flutter analyze` clean, 396 tests pass locally (62 new).
- Created one permanent release keystore for the Android APK (R-058, D-034): RSA 2048, self-signed, 30-year validity, stored as GitHub Actions secrets; the release workflow decodes it and writes `android/app/key.properties` before the build, and the build uses it when present (debug keys otherwise). A backup copy plus credentials is in the owner's private workspace (`~/workspace/goals/locket/`), never in the repo. Past releases used a fresh per-run debug key, so v0.5.0 cannot install over the currently installed app — the owner must uninstall once and install fresh, after copying out Notebook secrets.
- Published v0.5.0 as a GitHub Release built by GitHub Actions (Android APK and Windows zip), signed with the permanent release key; the published APK's certificate fingerprint was verified against the new release key.
- Implemented the owner-approved Notebook model (R-053, R-054, D-026, D-027) and released v0.3.0 through GitHub Actions: the old flat entry list was replaced by the hierarchy Notebook -> Email Profiles -> Credentials. Profiles hold a required email address, an optional email password (secret), and an optional description; each profile contains any number of Credentials with exactly a title and a value, duplicate titles allowed. An editable preset catalog is seeded with the approved GitHub, Supabase, Vercel, Netlify, OpenRouter, and AI-provider titles (deduplicated across groups) and supports add/rename/remove; catalog edits never touch saved Credentials. Duplicate normalized email profiles are prevented with a clear message. Secrets (email passwords and Credential values) are stored only in flutter_secure_storage — Android Keystore-backed encryption and Windows Credential Manager/DPAPI-protected storage — never in the JSON structure store, never logged, and masked by default in the UI with one-at-a-time reveal, copy-without-reveal, and re-masking on app lock, background, and navigation. Legacy `daftarche_entries` are migrated on first start through a verified pipeline (verbatim backup, secret write plus read-back, structure save plus reload check, flag, cleanup, legacy removal) that aborts with the legacy data untouched on any failure. New pages: profile list with search across email/description/titles, profile detail with email password and credential rows, profile sheet with email validation and duplicate check, credential sheet with preset picker and custom titles, and a preset manager sheet with confirmations. `flutter analyze` and all 242 tests pass on the GitHub Actions CI run for the release commit (25ffea0), including the extended store/migration unit tests, masking and copy-without-reveal tests, preset-independence tests, and the 96-render locale x theme x width matrix. Android and Windows release builds were produced by GitHub Actions in the v0.3.0 release run (tag v0.3.0, release https://github.com/001vcproject/Locket/releases/tag/v0.3.0).

## In progress

- Owner review of the v0.3.0 Notebook redesign; only the owner can set Verified.
- Owner review of the R-055 language direction and number localization fix; only the owner can set Verified.
- Owner review of the More section and the Settings move (R-056); only the owner can set Verified.
- Owner review of real-time synchronization (R-057); only the owner can set Verified.
- Owner review of the v0.5.0 audit fixes and release (R-058); only the owner can set Verified.

## Next step (one clear action)

Copy out Notebook secrets (passwords/tokens) somewhere safe, uninstall the old app from the phone once, then install v0.5.0 fresh from the GitHub Release and check that a change saved on one device appears on the other shortly after. From v0.5.0 onward, updates install over each other.

## Known problems and risks

| Problem | Impact | Related requirement |
|---|---|---|
| v0.3.0 awaits the owner's review | The implementation is tested, but only the owner can confirm the result feels right and mark requirements Verified | R-053, R-054 |
| SMS reading has not been tested on a real phone | Inbox reading, live listening, and the background handler are unproven on a real device | R-013, R-015 |
| Fingerprint unlock is Android-only | Implemented natively through Android's BiometricPrompt (D-029), which avoids the broken local_auth Windows plugin; Windows stays PIN-only and the UI never offers fingerprint there | R-024 |
| Sync end-to-end device verification is pending | The sync engine, schema, and RLS are implemented and unit-tested against a fake transport (D-030), and the schema is live on the project; real Android-to-Windows verification against the same project is a manual step for the owner (`MANUAL_DEVICE_TESTING.md`) | R-026 |
| v0.5.0 cannot install over the currently installed app | v0.1.0–v0.4.0 were signed with a fresh per-run debug key, so their signatures differ from the permanent release key used from v0.5.0 onward; the owner must uninstall once and install v0.5.0 fresh. Uninstalling wipes local data: synced data comes back after sign-in, but Notebook secrets must be copied out first because they are device-local and never synced | R-058 |
| Real-time sync is live on the project but not yet verified on real devices | The Realtime publication SQL was applied to the live project on 2026-12-02 and verified; two-device realtime behaviour has not been verified on real devices yet | R-057 |
| Migration failure state is minimal | If secure storage is unavailable on first start, the Notebook shows a retry banner and keeps the legacy data untouched until the migration succeeds | R-054 |
| The Android release "vital lint" pass is disabled | `lintVital` on release builds died twice on CI with OutOfMemoryError: Metaspace on runner memory variance (third-party plugin sources and the app module); the quality gate stays `flutter analyze` + `flutter test`, and explicit lint runs remain possible | R-048 |
| A token-shaped string exists in the git history | Investigated (2026-12-02): the string is `ghp_` + 25 characters, while real classic PATs are `ghp_` + 36; it is synthetic screenshot seed data (dummy card numbers, sample emails), so revocation is not required. No history rewrite was done (owner approval required for that) | R-048 |
| Project name "Locket" is not confirmed yet | The name may need to change | R-001 |

## Waiting on the owner

- Work through `MANUAL_DEVICE_TESTING.md` on a real phone and Windows
  (SMS pipeline, fingerprint, sync between the two devices).
- Confirm the project name "Locket" when convenient.
- v0.5.0 is released; no later version may be upgraded without explicit approval (R-049).

## How to run / test right now

1. Install Flutter 3.50.1.
2. Run `flutter pub get` in the project root.
3. Run `flutter run` with an Android or Windows target.
4. Run `flutter analyze` and `flutter test` to check the code.

## Session log

Newest first, one short entry per session.

- 2026-12-02: Published v0.5.0 as a GitHub Release built by GitHub Actions (Android APK and Windows zip), signed with the permanent release key; the published APK's certificate fingerprint was verified against the new release key. `flutter analyze` clean, 396 tests pass locally.
- 2026-12-02: Created one permanent release keystore for the Android APK (R-058, D-034): RSA 2048, self-signed, 30-year validity, stored as GitHub Actions secrets; the release workflow decodes it and writes android/app/key.properties before the build. Backup copy plus credentials in the owner's private workspace, never in the repo.
- 2026-12-02: Audited the app before the next release and fixed what the audit found (R-058, D-035): code audit (9 must-fix) and UI audit (10 must-fix) — tombstone last-write-wins, corrupt-JSON sync abort, session-restore wait, localized sync errors, SMS bank+clue routing and second accounts, opening-document backfill, serialized SMS applies, Notebook save-failure throws, PIN fail-closed with salted iterated hash and lockout, biometric error handling, persisted locale, overflow protection for balances/history/secrets, Accounting wide-screen cap, two-line chart labels. `flutter analyze` clean, 396 tests pass locally (62 new).
- 2026-12-02: The Realtime publication SQL was applied to the live Supabase project through the Management API at the owner's request (the table is in the supabase_realtime publication and replica identity is full, verified by query). Realtime is now live; two-device behaviour still needs the owner's check on a real phone and Windows.
- 2026-12-02: Implemented real-time Supabase synchronization (R-057, D-033): private `locket-sync` Realtime channel with a user_id filter, debounced batch apply through the same offline-first merge path, mirror echo/duplicate guard, full-sync fallback for unknown deletions and storage failures, live status on the sync page, and the idempotent Realtime publication SQL plus `REPLICA IDENTITY FULL` in `supabase/schema.sql`. `flutter analyze` clean, 334 tests pass locally (14 new). No version bump, no release, no new dependency.
- 2026-12-02: Added a More section (Persian: بیشتر) as a fourth main navigation destination holding Settings (R-056, D-032): the language toggle, lock settings, and synchronization moved out of the top app bar into More/Settings; the top app bar now carries only the brand. Also fixed the duplicate FloatingActionButton hero tags that broke route pushes in debug builds. `flutter analyze` clean, 320 tests pass locally (7 new). No version bump, no release.
- 2026-12-02: Implemented the app-wide language direction, RTL/LTR, and number localization fix (R-055, D-031): central locale-aware formatting in `lib/core/utils/format.dart` (formatToman/formatNumber/formatDecimal/formatDateTime take the locale; parseLocalizedNumber accepts Persian, Arabic-Indic and Latin digits), every screen routed through it (Dashboard, Bank Accounts, history, detected senders, Other Assets, Notebook list/detail, sync page, PIN keypad and setup), identifiers kept Latin and LTR, SMS sample text and dates follow the page direction, and the Dashboard chart keeps its fa reversal. `flutter analyze` clean, 313 tests pass locally (19 new locale tests). No version bump, no release, no stored-value or sync changes.
- 2026-12-02: Implemented the remaining approved work for v0.4.0: Supabase synchronization (R-026, D-030) with schema + RLS applied to the live project, an offline-first sync engine (LWW, tombstones, interrupted-run safety), auth screen and status UI; Android fingerprint unlock through the native BiometricPrompt with PIN fallback and lifecycle re-lock (R-024, D-029); SMS-to-ledger hardening — documents are saved before an SMS is marked processed, stale messages are skipped, Rial-denominated messages are converted to Toman, SMS-derived rows use deterministic ids (fixes the lost-transaction, 10x-balance, and late-arrival risks). `flutter analyze` clean; 294 tests pass locally. Commit 0caacc4 on main.
- 2026-12-02: Implemented R-053/R-054 (D-026, D-027): email-profile Notebook with Credentials and editable presets, encrypted secret storage through flutter_secure_storage, verified legacy migration with abort-on-failure, redesigned profile list/detail/forms; added a CI workflow that runs analyze, tests, and both platform builds on every push; bumped the version to 0.3.0+1 with the owner's approval, pushed to main, tagged v0.3.0, and published the GitHub Release built by GitHub Actions (Android APK and Windows zip).
- 2026-12-02: Owner approved the new Notebook model. Added R-053/R-054 and updated the implementation brief, roadmap, and decision log. Documentation only; no application code or user data changed.
- 2026-12-01: Implemented the full UI/UX redesign per `UI_UX_REDESIGN_BRIEF.md` (R-050, R-051, R-052, D-024, D-025): design system, responsive shell, all screens, forms and states; `flutter analyze` clean, 195 tests pass (96-render locale x theme x width matrix included), release APK built locally for arm64; Windows not built locally; no version bump, no release.
- 2026-12-01: Recorded R-051 and R-052, corrected the English section label to `Notebook`, moved R-050 back to In progress, and created `UI_UX_REDESIGN_BRIEF.md` with the full audit and implementation prompt.
- 2026-12-01 Muse: Fixed the first failed v0.2.0 release run (another_telephony Kotlin JVM target 1.8 vs Java 11, D-022) and moved the tag to the fixed commit for a new run.
- 2026-12-01 Muse: Built v0.2.0 and published it as a GitHub Release through GitHub Actions (Android APK and Windows zip), with SMS reading and the polished UI/UX; `flutter analyze` passes, all 85 tests pass.
- 2026-12-01 Muse: Polished the UI/UX (R-050, D-021): deep teal seed, central design system, redesigned Dashboard, bank cards and pager, pull-to-refresh, bottom-sheet add/edit, PIN keypad, shared empty/error states, fade transitions; `flutter analyze` passes, all 85 tests pass; no release made.
- 2026-12-01 Muse: Built SMS reading (another_telephony 0.4.1, bank detection, ledger with bank-wins adjustment, detected-senders screen, history page); `flutter analyze` passes, all 56 tests pass; no release made.
- 2026-12-01 Muse: Built v0.1.0 and published it as a GitHub Release through GitHub Actions (Android APK and Windows zip).
- 2026-12-01 Muse: Fixed the first failed Windows release run (removed local_auth, PIN lock only) and republished v0.1.0 successfully.
- 2026-12-01 Muse: Recorded R-048 and R-049 (GitHub Actions release, version upgrades only on owner approval) and D-018.
- 2026-12-01 Muse: Created the Flutter project scaffold (Flutter 3.50.1), `flutter analyze` passes, no features yet.
- 2026-12-01 Muse: Owner approved starting to build; creating the Flutter project (first build step).
- 2026-12-01 Muse: Recorded R-040 to R-047 (Vazirmatn font, Typography System, Persian writing rules) and D-017.
- 2026-12-01 Muse: Recorded R-027 to R-039 (bank account card logic) and D-016.
- 2026-12-01 Muse: Chose Supabase as the sync service (R-026, D-015).
- 2026-12-01 Muse: Recorded R-024 to R-026 (PIN and fingerprint lock, offline data, sync service) and D-014.
- 2026-12-01 Muse: Recorded R-023 (Daftarche section) and D-013.
- 2026-12-01 Muse: Recorded R-022 (Dashboard charts).
- 2026-12-01 Muse: Recorded R-020 and R-021 (Other Assets, Dashboard overview and shortcuts) and D-012.
- 2026-12-01 Muse: Recorded R-017 to R-019 (Dashboard, Accounting, Bank Accounts) and D-011.
- 2026-12-01 Muse: Recorded R-011 to R-016 (bilingual app, dark/light themes, SMS bank detection) and D-008 to D-010.
- 2026-12-01 Muse: Recorded R-010 (Material Design 3) and D-007, and updated the documentation.
- 2026-12-01 Muse: At the owner's request, deleted the old GitHub repositories, created a fresh Locket repository, and committed the documentation system in one commit.
- 2026-12-01 Muse: Read the starter kit, collected the owner's answers, and prepared the project documentation system.
