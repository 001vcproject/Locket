# REQUIREMENTS.md: Everything the owner has asked for

This is my request book. Everything I ask for goes here: structure, appearance, behavior, rules, and every later change. It's the one place to check "what does the owner want?", so nothing I've said should be missing from it. It's written in English only. If I speak another language, my meaning is translated into clear English when it's recorded.

Last updated: 2026-12-01

---

## How to edit this file

1. **Write it down first, build second.** Record each new request here before starting the work.
2. **Summarize, don't reinterpret.** Keep my meaning, be brief but complete, and ask if you're unsure.
3. **Never delete a row.** If I change my mind, set the old row to `Superseded` or `Cancelled` and add a new row. Delete a row only if I clearly say so.
4. **IDs are permanent.** Use `R-001`, `R-002`, ... Never reuse or renumber them.
5. **Point out conflicts** with existing requirements and ask me which one wins.
6. **Only I can set `Verified`.**

## Status values

| Status | Meaning |
|---|---|
| `Planned` | Written down, work not started |
| `In progress` | Work has started |
| `Done` | Built and working, waiting for me to check |
| `Verified` | I've confirmed it's correct |
| `Cancelled` | I no longer want it |
| `Superseded` | Replaced by a newer requirement (name the new ID) |

---

## 1. Goal and scope

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-001 | Build a personal financial and digital accounting app. | Planned | 2026-12-01 | No big detailed idea yet; the owner will add details step by step. |
| R-002 | The app is for the owner only, for personal use. | Planned | 2026-12-01 | Single user. No other users are planned. |

## 2. Structure and architecture

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-003 | The app must be expandable, with no limitation on adding new features later. | Planned | 2026-12-01 | Use a modular structure so new features can be added without rebuilding existing features. |
| R-004 | Build the app with Dart and Flutter. | Planned | 2026-12-01 | Owner's choice, spelled Dart / Flutter. |
| R-005 | The app must run on Android and Windows, and be optimized for both. | Planned | 2026-12-01 | Flutter is chosen for this reason. |

## 3. Appearance and user interface

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-010 | Use Material Design 3 for the design system. | Planned | 2026-12-01 | Owner's choice. Reference: https://m3.material.io/ |

## 4. Features and behavior

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-006 | The must-have features will be defined later by the owner. | Planned | 2026-12-01 | Owner said: "I will tell you." No must-have features have been named yet. |

## 5. General rules and constraints

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-000 | All project documents and code must be in English only. | Verified | 2026-12-01 | Applies to all files |
| R-007 | Chat with the owner in Persian, but write everything in the project files in English only. | Planned | 2026-12-01 | From the starter kit. |
| R-008 | Store the project on GitHub, on the main branch. The owner will provide a GitHub token for full access. | In progress | 2026-12-01 | Repository 001vcproject/Locket was created fresh on 2026-12-01, after the old repositories were deleted at the owner's request. The token was provided through the secure vault. |
| R-009 | Do not write any project code until the owner approves the documentation and the first build step. | Planned | 2026-12-01 | From the starter kit. |

---

## Change log

Every change of mind goes here, newest first, like this:
`YYYY-MM-DD: R-XXX (old request) replaced by R-YYY (new request). Reason: ...`

- [none yet]

## Open questions for the owner

Things the assistant isn't sure about and needs to ask me before recording or building.

- What are the must-have features of the accounting app? (R-006)
- Is "Locket" the correct project name, or should it be a different name?
