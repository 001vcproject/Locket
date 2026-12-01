# STATUS.md: Where the project is right now

This is a live snapshot of the project. Anyone who reads it, human or AI, should quickly understand what's been done, what's happening now and what comes next. It's the most useful file when I switch from one assistant to another, so it gets updated at the end of every work session. It's written in English only.

Last updated: 2026-12-01
Updated by: Muse

---

## In one line

Planning phase: requirements are being collected, the documentation system is ready, no code yet.

## Current phase

Planning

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

## In progress

- Building the first features on top of the Flutter scaffold.

## Next step (one clear action)

The owner approves the first build step, and tells me the must-have features. Then the first build step is to create the Flutter project.

The owner approved starting to build on 2026-12-01, and the Flutter project is being created now.

## Known problems and risks

| Problem | Impact | Related requirement |
|---|---|---|
| Must-have features are not defined yet | The first feature cannot be built until the owner defines them | R-006 |
| Project name "Locket" is not confirmed yet | The name may need to change | R-001 |

## Waiting on the owner

Questions or approvals I need to give before work can continue.

- Approve the first build step.
- Confirm the project name "Locket".
- Tell me the must-have features of the accounting app.

## How to run / test right now

Not runnable yet.

## Session log

Newest first, one short entry per session.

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
