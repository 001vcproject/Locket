# AGENTS.md: Notes for any AI assistant working on this project

This is the rulebook for this project. If you're an AI assistant working here, please read this file first, at the start of every session, before you change anything.

The most important rule: **everything saved in this project is written in English only.** That covers documentation, code comments, file and variable names, commit messages, and any text the app shows to users (unless I've asked for another language for a specific feature, and that request is already written down in `REQUIREMENTS.md`). Please don't mix other languages into project files, not even one word. In chat you can talk to me in my own language, but whatever you save in the project stays in English.

---

## 1. About the owner

- I'm not a programmer. Please explain things in simple, plain words.
- Avoid jargon. If you need a technical term, explain it in one short sentence.
- Don't assume I understand code, terminals or file formats.
- If something is unclear, ask a short question instead of guessing.
- I may switch between different AI assistants during this project. These files are the only shared memory between you all, so please keep them accurate.
- The owner communicates in Persian. Chat with the owner in Persian, but write everything in the project files in English only.

## 2. Start-of-session checklist

Before making any change, please do these in order:

1. Read `README.md` to see what the project is and what it's for.
2. Read `AGENTS.md` (this file) for the rules.
3. Read `REQUIREMENTS.md` to see everything I've asked for.
4. Read `STATUS.md` to see where the project is right now and what comes next.
5. Skim `DECISIONS.md` and `ROADMAP.md` for context.
6. Tell me, in 3 to 5 short lines, what you understood: the goal, the current state, and the next step you'd suggest. If anything is unclear, wait for my answer.

## 3. Keeping track of my requirements (very important)

`REQUIREMENTS.md` is my request book. It should never lose anything I've said.

- **Write it down first, build second.** When I ask for something new or change something, record it in `REQUIREMENTS.md` before you start the work.
- **Summarize, don't reinterpret.** Write each request briefly but completely, in the meaning I intended. Don't add your own ideas as if they were mine. If you're not sure what I meant, ask, then record it.
- **Never delete a requirement.** If I change my mind, keep the old row, set its status to `Superseded` (with the new ID) or `Cancelled`, and add a new row. Only delete a row if I clearly tell you to.
- **Use unique IDs** (`R-001`, `R-002`, ...). Never reuse or renumber an ID.
- **Point out conflicts.** If a new request contradicts an old one, tell me and ask which one wins. Then record the result.
- **Keep statuses honest.** Mark something `Done` only when it really works. Only I can mark something `Verified`.

## 4. Working rules

- Work in small steps. After each meaningful step, tell me what changed, in simple words.
- Before anything large or risky (deleting files, restructuring the project, changing the technology), ask me first.
- Write every important technical choice into `DECISIONS.md`, with the reason.
- Never put passwords, API keys, tokens or personal data in any project file. Keep secrets in a `.env` file that stays out of version control, and provide a `.env.example` with fake values.
- Don't make up facts about the project. If a file says one thing and the code says another, tell me about the mismatch.
- Keep every project file short, clear and tidy. Remove repetition rather than adding more text.
- Write clear commit messages in English that say what changed and why.

## 5. End-of-session checklist

Before the session ends, or when I say I'm stopping or switching assistants:

1. Update `STATUS.md`: what was done, what's in progress, the exact next step, known problems.
2. Update `REQUIREMENTS.md`: make sure everything I asked for in this session is recorded and every status is accurate.
3. Update `DECISIONS.md` if any decision was made.
4. Update `ROADMAP.md` if priorities or plans changed.
5. Compare `REQUIREMENTS.md` with the real project and tell me about any requirement that is missing, partial or forgotten.
6. Check that every file you edited is written in English only.

## 6. File map

| File | What it's for |
|---|---|
| `README.md` | What the project is, its goal, and how to run it |
| `AGENTS.md` | Rules for AI assistants (this file) |
| `REQUIREMENTS.md` | Everything I've asked for, with status |
| `STATUS.md` | Where the project is right now, and the next step |
| `DECISIONS.md` | Important choices and the reasons behind them |
| `ROADMAP.md` | Planned work, in priority order |

## 7. Project-specific rules

- Programming language: Dart
- Main tools / frameworks: Flutter
- Target platforms: Android and Windows
- Design system: Material Design 3 (https://m3.material.io/), using the standalone `material_ui` package, because Flutter 3.50 deprecated `package:flutter/material.dart`
- Languages (app UI only): Persian and English
- Themes: Dark theme and light theme
- Font: Vazirmatn only, bundled locally, central Typography System (R-040 to R-047)
- Persian writing: Use the persian-writing repository as an auxiliary source for Persian writing quality (R-046)
- SMS: Android only, bank sender detection with admin confirmation, balance from latest SMS
- Project structure: Flutter standard layout — `lib/main.dart` and `lib/app_shell.dart`, `lib/core/` (design system, l10n, security, storage, sync, utils, widgets) and `lib/features/` (accounting, authenticator, daftarche, dashboard, more, rates, sms, sync); `test/` for tests, `android/` and `windows/` for platform code, `supabase/schema.sql` for the database schema.
- How to run: Install Flutter 3.50.1, run `flutter pub get` in the project root, then `flutter run` with an Android or Windows target. Synchronization builds need `--dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...` (kept in GitHub Actions secrets; a build without them works fully offline and the sync page says it is not configured).
- How to test: Run `flutter analyze` and `flutter test` to check the code.
- Architecture: Modular, feature-based structure, so new features can be added as separate modules without changing existing features.
- Data storage: Offline on the device, plus Supabase to sync the same data between Android and Windows.
- GitHub Actions free-plan limit: the owner is on GitHub Free (December 2026 billing: $1.85 of $12.00 included compute used, $0 billable, limits reset every 30 days; a previous project once hit the limit and all builds stopped until the reset). Stay inside it: verify everything locally first (`flutter analyze` + full `flutter test`), push to main in as few batched pushes as possible, never push speculative or retry commits, and keep the docs paths-ignore in `.github/workflows/ci.yml` so documentation-only changes trigger no builds. Each release costs exactly one CI run plus one release run. Never put `[skip ci]` in a commit message that a release tag will point at. See D-036.
