# Locket

This is the front page of the project. It explains what the project is, why it exists, how it is organized, and how to run it. It is written in English only and kept short and accurate.

---

## What is this project?

Locket is a mobile-first, multi-purpose personal application built with Flutter. It has three initial modules: Accounting (real-time bank transaction tracking from SMS, after owner approval of each bank sender), Notebook (a Google Keep-like smart notebook with to-dos, reminders, debts, installments, and checks), and Vault (a professional password manager for passwords, TOTP, and service tokens). More modules may be added later.

## Goal

One personal app for money tracking, notes/tasks, and secrets. The app must work fully offline and synchronize its data through Supabase when a connection is available, so the Android and Windows versions stay up to date with each other. Because the data is highly sensitive, all modules use low-friction device-side encryption before sync (R-040), decided during planning, before building.

## Who is it for?

Invite-only registered users, each with their own email/password account and private data (R-039). It is built primarily for the owner and may be shared with other people later; that decision is not final yet.

## Current status

The live status is in `STATUS.md`. In one line: "Build started 2026-12-23 (R-059): Flutter scaffold with Persian RTL light-only five-tab shell, analyze clean, tests passing."

## Tech stack

- Language / runtime: Dart
- Framework / tools: Flutter (Android primary, Windows desktop secondary)
- Database / storage: Offline-first, sync-ready, encrypted local storage (Drift/SQLite + SQLCipher, D-012) with Supabase synchronization
- User interface: Standard Persian (fa-IR), right-to-left, light/default theme only
- Testing: `flutter test` (in `app/`)

## Prerequisites

- Flutter SDK 3.50.4 stable (Dart 3.14.4)
- Supabase project Locket (eu-central-1), needed from the sync phase

## How to run it

App code is in `app/`. Run `cd app && flutter pub get && flutter test`; `flutter run` needs an Android device/emulator with Android SDK, or a Windows machine for the Windows build. The earlier prototype is at `prototype/index.html`.

## Project structure

```text
[project-name]/
|-- AGENTS.md                        Project conventions for AI assistants
|-- CLAUDE.md                        Short pointer to AGENTS.md for Claude Code
|-- GEMINI.md                        Short pointer to AGENTS.md for Gemini CLI
|-- README.md                        This file (overview & map)
|-- REQUIREMENTS.md                  What the owner has asked for (+ status)
|-- STATUS.md                        Live state, evidence, failed tries & next step
|-- DECISIONS.md                     Important choices and reasons (ADRs)
|-- ROADMAP.md                       Planned phases, exit criteria & ideas parking lot
|-- VERIFICATION.md                  Quality gate & honest verification report template
|-- SECURITY.md                      Project security checklist & leak protocol
|-- CONTEXT.md                       Optional domain glossary (fill only if needed)
|-- .env.example                     Blank placeholder environment variable names
|-- .gitignore                       Files excluded from version control
|-- .github/pull_request_template.md Pull request checklist
|-- docs/specs/                      Module PRDs (Accounting, Notebook, Vault)
|-- docs/design/                     Design system spec and Dart design tokens
|-- docs/templates/                  Optional PRD, Plan, Code Review, Persian/RTL & harness templates
|-- prototype/index.html             Earlier single-file clickable prototype (sample data)
`-- src/                             Main project code (added after prototype approval)
```

## Where to find things

| If you want to know... | Read |
|---|---|
| Project conventions and workflow | `AGENTS.md` |
| What was requested and how we know it is done | `REQUIREMENTS.md` |
| What works now, what failed, and what is next | `STATUS.md` |
| Why something was built a certain way | `DECISIONS.md` |
| What is planned next and phase exit criteria | `ROADMAP.md` |
| How to verify changes before calling work done | `VERIFICATION.md` |
| Security checks and how to handle leaked secrets | `SECURITY.md` |
| Definitions of confusing business terms | `CONTEXT.md` *(if populated)* |
| Larger feature specs, plans, review, or editor pointers | `docs/templates/` |
| Persian / RTL UI, copy, locale, or document rules *(when requested)* | `docs/templates/PERSIAN_RTL.md` |

## License

Private / All rights reserved [to be confirmed by the owner]
