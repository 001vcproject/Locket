# STATUS.md: Where the project is right now

This is a live snapshot of the project. Anyone who reads it, human or AI, should quickly understand what's been done, what's happening now and what comes next. It's the most useful file when I switch from one assistant to another, so it gets updated at the end of every work session. It's written in English only.

Last updated: 2026-12-01
Updated by: Muse

---

## In one line

v0.2.0 is released. A full app-wide UI/UX redesign is now in progress under R-050 and R-052. The English section label has been corrected to Notebook; the Persian label remains دفترچه. No newer version is released.

## Current phase

v0.2.0 released; full UI/UX audit and redesign requested, with implementation brief prepared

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
- Built v0.1.0: Flutter app with Dashboard, Accounting (Bank Accounts and Other Assets), Daftarche, PIN lock only, local-first storage, and a GitHub Actions release (Android APK and Windows zip). `flutter analyze` passes and all 12 tests pass. SMS reading, Supabase sync, and Daftarche encryption are not in v0.1.0.
- The first v0.1.0 release run failed on the Windows build: the local_auth Windows plugin does not compile with MSVC 14.52 (error C2338, STL1011). Fingerprint unlock was removed from v0.1.0, leaving PIN only, and the tag was moved to the fixed commit for a new run.
- The first v0.2.0 release run failed on the Android build: another_telephony compiles Kotlin at JVM target 1.8 while its Java target is 11, so Gradle's JVM-target validation failed (`:another_telephony:compileReleaseKotlin`). The Windows build succeeded. The first fix used the deprecated `kotlinOptions` API, which the Kotlin 2.4 script compiler rejects as an error; it was replaced with the `compilerOptions` DSL (D-022). The tag was moved to the fixed commit for a new run.
- Built SMS reading on top of v0.1.0: another_telephony 0.4.1 for inbox reading and incoming-SMS listening on Android, permission_handler for the SMS permission, Persian/Arabic digit parsing, balance and transaction parsing, bank detection for 23 Iranian banks, detected-senders screen with Confirm/Ignore, automatic account creation with ledger account and opening balance from the newest stated balance, no duplicates, bank-wins adjustment, OTP/ad filtering, and a per-account history page from ledger documents. `flutter analyze` passes and all 56 tests pass. SMS is not available on Windows. Background listening is best-effort only: the background handler only records sender and date, and the reliable path is the inbox re-scan when the Bank Accounts page opens. No real-device test has been done yet, and no new version was released.
- Built v0.2.0: SMS reading (another_telephony, 23 Iranian banks, sender confirmation, ledger balance with bank-wins adjustment) plus the polished UI/UX (deep teal Material Design 3 system, redesigned Dashboard and bank cards, bottom-sheet forms, finished PIN keypad), published as a GitHub Release built by GitHub Actions (Android APK and Windows zip). `flutter analyze` passes and all 85 tests pass. SMS reading has not been tested on a real phone yet, background SMS listening is best-effort only, Daftarche entries are not encrypted, the lock is PIN only, and Supabase sync is not in v0.2.0.
- Polished the UI/UX (R-050, D-021): deep teal seed colour with central spacing, radii, elevation and typography systems (AppTheme/AppSpacing/AppTypography); redesigned Dashboard with a total-balance header, overview cards, shortcut tiles and a labelled RTL-aware bar chart with an empty state; richer bank account cards (bank avatar, large balance, LTR numbers, IBAN keeps its "IR" prefix when masked, tonal history button) with a clearer pager indicator (active pill dot plus page count); pull-to-refresh and a loading state on the Bank Accounts page, plus a permission-needed notice; Daftarche and Other Assets with search, copy buttons, and add/edit as validated Material 3 bottom sheets; a numeric PIN keypad with PIN dots and a clear wrong-PIN error state; shared empty/error states everywhere; selected navigation icons, state-preserving tabs, and fade page transitions. `flutter analyze` passes and all 85 tests pass. No release made. Also fixed two real bugs found while testing: edit-sheet/dialog controllers were disposed while the pop animation still used them, and the chart used a Persian thousands separator in English.

## In progress

- Full app-wide UI/UX redesign under R-050 and R-052. The source-level audit and implementation brief are complete; the coding agent must now redesign all screens and flows.
- R-051: the English localization was changed from `Daftarche` to `Notebook`; widget verification and a full search for user-facing occurrences remain.
- The version is upgraded only when the owner explicitly approves it.

## Next step (one clear action)

Implement the full UI/UX redesign from `UI_UX_REDESIGN_BRIEF.md`, verify the Notebook labels, and test Android and Windows in both languages and themes. Do not bump the version or publish a release without the owner's approval.

## Known problems and risks

| Problem | Impact | Related requirement |
|---|---|---|
| Owner considers the current UI/UX inadequate | The previous polish pass did not meet the owner's expectations; a full redesign across all screens, platforms, languages, and themes is now required | R-050, R-052 |
| SMS reading has not been tested on a real phone | Inbox reading, live listening, and the background handler are unproven on a real device; the Android native build with the new plugin is also unverified until the next GitHub Actions run | R-013, R-015 |
| Fingerprint unlock is not in v0.2.0 | The local_auth Windows plugin fails to compile with MSVC 14.52 (error C2338, STL1011), so the lock is PIN only for now | R-024 |
| Supabase sync is not in v0.2.0 | Data is local only and is not shared between Android and Windows yet | R-026 |
| Notebook entries are not encrypted in v0.2.0 | Passwords and tokens are stored as plain JSON in local storage; UI masking is not encryption | R-023 |
| Project name "Locket" is not confirmed yet | The name may need to change | R-001 |

## Waiting on the owner

- The coding agent is expected to implement the approved UI/UX redesign brief. The owner will review the result.
- Confirm the project name "Locket" when convenient.
- Approve any future version upgrade explicitly; no version prompt or release should be initiated by the assistant.

## How to run / test right now

1. Install Flutter 3.50.1.
2. Run `flutter pub get` in the project root.
3. Run `flutter run` with an Android or Windows target.
4. Run `flutter analyze` and `flutter test` to check the code.

## Session log

Newest first, one short entry per session.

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
