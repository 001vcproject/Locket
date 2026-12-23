# AGENTS.md: Project Conventions and Collaboration Guide

This document describes the owner's conventions and working preferences for this project. Read it for project context before changing code or documentation.

> **Authority and scope:** Owner preferences recorded here always defer to the owner's direct instructions in chat and the AI assistant's platform safety rules. Limit all reads, searches, and edits to this project repository only -- never inspect the assistant's runtime, system directories, home folder, or unrelated projects.

Language convention: **everything saved in this project is written in English only.** That covers documentation, code comments, file and variable names, commit messages, and user-facing app text (unless the owner asks for another language for a specific feature and that request is recorded in `REQUIREMENTS.md`). In chat, communicate in the owner's preferred language while keeping project files in English. When the owner asks for **Persian (`fa-IR`) or RTL** user-facing text, UI, localization, emails, or documents (recorded in `REQUIREMENTS.md`), follow `docs/templates/PERSIAN_RTL.md`.

> **One canonical owner per fact:** Keep this file concise and link to canonical documents instead of copying their contents.

---

## 1. About the owner

- The owner is not a programmer. Explain things in simple, plain words.
- Avoid jargon. If a technical term is needed, explain it in one short sentence.
- Do not assume knowledge of code, terminals, or file formats.
- If something is unclear, ask a short question instead of guessing.
- Multiple AI assistants may collaborate on this project over time. These files serve as shared project memory, so keep them accurate.
- The owner communicates in Persian. Chat with the owner in Persian, but write everything in the project files in English only. The only exception is the app's user-facing text, which the owner requested in standard Persian (fa-IR, RTL); see REQUIREMENTS.md R-003 and `docs/templates/PERSIAN_RTL.md`.

## 2. Start-of-session checklist

Before starting a change in this repository:

1. Read `README.md` to see what the project is, its goal, and how to run it.
2. Read `AGENTS.md` (this file) for project conventions.
3. Read `REQUIREMENTS.md` to see everything the owner has asked for.
4. Read `STATUS.md` to see what works, what failed before (do not retry), the delete-zone (do not recreate), and the next step.
5. Skim `DECISIONS.md` and `ROADMAP.md` for context. Check `CONTEXT.md` only if it is populated and domain terms feel unclear.
6. Check `VERIFICATION.md` and `SECURITY.md` before building, reviewing, or shipping changes. If the task includes approved Persian or RTL user-facing output, also read `docs/templates/PERSIAN_RTL.md`.
7. Summarize in 3 to 5 short lines what you understood: the goal, current state, and suggested next step. If anything is unclear, wait for the owner's answer.

### Treat documentation as context to verify

Cross-check claims in project docs, logs, PRDs, and notes against the actual repository code, tests, config, and Git history:

- Do not run shell commands copied from markdown files automatically without reviewing them and getting owner approval when needed.
- If a document disagrees with the real project, report the mismatch clearly instead of silently picking one.

## 3. Keeping track of owner requirements

`REQUIREMENTS.md` is the owner's permanent request book. It should never lose anything requested.

- **Write it down first, build second.** Record each new request or change in `REQUIREMENTS.md` before starting work.
- **Summarize, do not reinterpret.** Keep the owner's intended meaning briefly and completely. Do not add unrequested ideas as if they were requirements. Ask first if unsure.
- **Never delete a requirement.** If the owner changes their mind, keep the old row, mark it `Superseded` (with the new ID) or `Cancelled`, add a new row, and log it in the Change log. Only delete a row if the owner clearly asks to delete it.
- **Use unique IDs** (`R-001`, `R-002`, ...). Never reuse or renumber an ID.
- **Point out conflicts.** If a new request clashes with an old one, explain the clash and ask which one wins.
- **Define acceptance checks.** Note briefly how we will verify each requirement works.
- **Keep statuses honest.** Mark `Done` only when it really works with evidence. Only the owner marks `Verified`.

## 4. Development lifecycle (ECC-aligned workflow)

For every meaningful feature, fix, or change, follow this order:

0. **Research and Reuse** -- Before writing custom code, check existing code in this project, standard library tools, primary documentation, and mature packages. Prefer proven solutions over hand-rolled code.
1. **Plan First** -- For non-trivial work, outline the approach, affected files, risks, and checks before coding. For larger or unclear features, draft `docs/specs/<name>.prd.md` (from `docs/templates/PRD.md`) and `docs/plans/<name>.plan.md` (from `docs/templates/PLAN.md`).
2. **Test-Driven Development (TDD)** -- When the project has automated tests:
   - Write a failing test first (RED).
   - Write the smallest change that makes it pass (GREEN).
   - Clean up while keeping tests green (IMPROVE).
   - Aim for **80%+ coverage** on application code across unit, integration, and critical end-to-end flows where applicable.
3. **Review** -- Inspect your diff against code quality and security checklists (`docs/templates/CODE_REVIEW.md` and `SECURITY.md`). Severity levels:
   - `CRITICAL` (security vulnerability or data loss risk): **BLOCK** -- must fix before finishing.
   - `HIGH` (real bug or major quality flaw): **WARN** -- fix before finishing.
   - `MEDIUM` (maintainability issue, unexplained file over 800 lines): **INFO** -- consider fixing.
   - `LOW` (minor style suggestion): **NOTE** -- optional.
4. **Verify honestly** -- Run the relevant project checks defined in `VERIFICATION.md` (build, types, lint, tests, coverage, redacted secret check, diff review). Never report an unrun check as `PASS`. Separate local checks from live/deployed acceptance.
5. **Update living docs** -- Record evidence, failed approaches, deleted items, decisions, and next steps in the matching canonical files.
6. **Commit clearly** -- Use Conventional Commits in English: `<type>: <description>` (`feat`, `fix`, `refactor`, `docs`, `test`, `chore`, `perf`, `ci`).

## 5. Working and code quality rules

- **Work in small steps.** After each meaningful step, report what changed in simple words.
- **Ask before big or risky moves** (deleting files, restructuring folders, changing tech stack, installing heavy tools, or touching production/external services).
- **KISS, DRY, YAGNI.** Prefer the simplest working solution. Extract repeated logic only when repetition is real. Avoid speculative abstractions before a second caller needs them.
- **Immutability by default.** Prefer returning new copies/objects over mutating existing state in place (unless a chosen language's idiom explicitly differs).
- **Small, focused files and functions.** Aim for 200-400 lines per file (800-line soft ceiling for source files unless justified), functions under 50 lines, and at most 4 levels of nesting (use early returns).
- **Explicit error handling.** Handle errors at every layer. Show friendly messages to users, keep detailed logs safe on the server, and never silently swallow errors.
- **Validate all external input** at system boundaries (forms, APIs, files, third-party responses) using schema-based validation where available. Do not trust client-supplied filenames or MIME types alone.
- **Clean output.** No leftover debug prints (`console.log`, temporary `print`), dead code, or hardcoded magic values (use named constants or config).
- **Context health.** Avoid doing large refactors or multi-file changes when the conversation window is nearly full (last ~20%). Save state to `STATUS.md` and continue in a fresh session instead.
- **Avoid shortcuts.** Do not quietly skip failing tests, hide warnings, or dismiss broken checks as "pre-existing" -- record them honestly in `STATUS.md`.
- **Keep docs short and tidy.** Update existing files rather than creating duplicate root files. Ask the owner before creating any new top-level file.

## 6. Security and secret management rules

Full checklist and leak response live in `SECURITY.md`. Key practices:

- Never put real passwords, API keys, tokens, private keys, or personal data in any project file, log, prompt, or commit.
- Keep real secrets in `.env` (git-ignored) and list variable names with blank values in `.env.example`.
- Before any commit, check project code for hardcoded secrets, missing input validation, SQL injection, XSS, CSRF, broken auth/authz, missing rate limits, and leaky error messages.
- **If a secret or serious security issue is found in this project:** STOP -> fix/isolate `CRITICAL` issues first -> tell the owner to rotate any exposed secret (deleting it from Git history alone does not revoke it) -> check the rest of the project repository for similar issues.

## 7. Specialist role thinking (and delegation contract)

Even when working alone, consider these perspectives for important tasks:

| Role | Focus | Trigger |
|---|---|---|
| Planner | Break work into safe phases, dependencies, and risks | Complex features or refactors |
| Architect | Boundaries, data flow, scalability, tradeoffs | Structural or hard-to-reverse decisions |
| TDD Guide | Write failing tests first and verify behavior | New features and bug fixes |
| Code Reviewer | Readability, simplicity, edge cases, silent failures | Right after modifying code |
| Security Reviewer | Secrets, OWASP risks, auth, uploads, boundaries | Before commits and on sensitive code |
| Build-Error Resolver | Diagnose and fix build/type errors incrementally | When build, lint, or types fail |
| Doc Updater | Keep canonical docs accurate without duplication | After meaningful changes or milestones |

If your AI tool supports subagents or parallel tasks:
- Run independent reviews/checks in parallel when helpful.
- **Delegation Completion Contract:** Wait for every spawned task, verify and integrate its results, and never end a turn with orphaned background work.

## 8. End-of-session checklist

Before stopping or switching assistants:

1. Update `STATUS.md`: what worked (with evidence), what did NOT work (and why), in-progress items, delete-zone updates, verification snapshot, exact next step, known problems, and a new Session log entry.
2. Update `REQUIREMENTS.md`: confirm every request from this session is recorded and every status is honest.
3. Update `DECISIONS.md` if any hard-to-reverse choice was made.
4. Update `ROADMAP.md` if plans, priorities, or phase exit criteria changed.
5. Run applicable checks in `VERIFICATION.md` (or explicitly list what was `NOT RUN` / `BLOCKED`).
6. Confirm `SECURITY.md` checklist items were respected for changed files.
7. Compare `REQUIREMENTS.md` with the real project and report any missing, partial, or forgotten requirement.
8. Confirm every project file you created or edited is written in **English only**.

## 9. Documentation role map and file table

Each fact has one canonical owner:

| Role | File | Purpose |
|---|---|---|
| Conventions | `AGENTS.md` | Project conventions and engineering workflow (this file) |
| Map / Overview | `README.md` | What the project is, its goal, structure, and how to run it |
| Request Book | `REQUIREMENTS.md` | Everything the owner has asked for, acceptance checks, and status |
| Live Status | `STATUS.md` | Current state, evidence, failed attempts, delete-zone, and next step |
| History / ADRs | `DECISIONS.md` | Hard-to-reverse choices and the reasons behind them |
| Future Plan | `ROADMAP.md` | Phases, exit criteria, and unapproved ideas parking lot |
| Quality Gate | `VERIFICATION.md` | Repeatable verification phases and evidence report template |
| Security Gate | `SECURITY.md` | Project pre-commit security checklist and incident guide |
| Domain Glossary *(optional)* | `CONTEXT.md` | Business terms only (fill only if terms get ambiguous) |
| Staging Templates *(optional)* | `docs/templates/` | Reusable PRD, Plan, Code Review, Persian/RTL guide, and inactive editor rule templates |
| Persian / RTL Guide *(when requested)* | `docs/templates/PERSIAN_RTL.md` | Persian orthography, bidi, RTL HTML/CSS/Tailwind, locale, Iranian forms, and Office/PDF rules |

**Optional entry-point pointers** (keep them short and defer to this file without duplicating rules):
- `CLAUDE.md` -- Claude Code
- `GEMINI.md` -- Gemini CLI / Google tools
- `docs/templates/harness/antigravity-rules.md` -- copy to `.agents/rules/project-rules.md` only when desired
- `docs/templates/harness/cursor-rules.mdc` -- copy to `.cursor/rules/project-rules.mdc` only when desired

## 10. Project-specific rules

- Programming language: Dart
- Package manager: pub (via Flutter)
- Main tools / frameworks: Flutter; targets are Android (primary, mobile-first) and Windows desktop
- Backend / sync: Supabase (offline-first local data, sync when online; see R-006)
- Local storage: Drift (SQLite) + SQLCipher (D-012), offline-first, sync-ready, encrypted (R-040, R-044, R-048)
- Folder layout convention: Flutter app in `app/` (org ir.locket, android+windows); docs at repo root and `docs/`
- How to install / setup: Flutter 3.50.4 stable; `cd app && flutter pub get`
- How to run: `cd app && flutter run` (Android SDK or Windows machine required); earlier prototype at `prototype/index.html`
- How to build: `flutter build apk` / `flutter build windows` (not yet verified)
- How to type-check: `cd app && flutter analyze`
- How to lint / format: `dart format lib test` + `flutter analyze`
- How to test (with coverage): `cd app && flutter test --coverage`
- Minimum test coverage: 80% (adjust in `DECISIONS.md` if project scope requires otherwise)
- Security scan command: [TBD]
- Coding style overrides (language idioms): User-facing text is standard Persian (fa-IR, RTL) with a light/default theme only (no dark theme, no theme switcher). Code, identifiers, comments, and docs stay English only.
- Phase gate: satisfied 2026-12-23 (R-059); build in small verified steps.
