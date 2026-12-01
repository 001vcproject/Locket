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
| R-017 | The app must have a Dashboard (Home) section as a main section. | Planned | 2026-12-01 | Owner's words: Dashboard, or Home, or in Persian "پیشخوان / خانه". |
| R-018 | The app must have an Accounting section as a main section, divided into several sub-sections. | Planned | 2026-12-01 | Sub-sections named so far: Bank Accounts (R-019) and Other Assets (R-020). The owner left the sectioning to the assistant for now. |

## 3. Appearance and user interface

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-010 | Use Material Design 3 for the design system. | Planned | 2026-12-01 | Owner's choice. Reference: https://m3.material.io/ |
| R-011 | The app must be bilingual: Persian and English. | Planned | 2026-12-01 | Exception to R-000 for user-facing text in the app only. Project documents and code stay in English only. |
| R-012 | The app must have a dark theme and a light theme. | Planned | 2026-12-01 | Use Material Design 3 themes. |

## 4. Features and behavior

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-006 | The must-have features will be defined later by the owner. | Planned | 2026-12-01 | Owner said: "I will tell you." No must-have features have been named yet. |
| R-013 | The app must have access to the phone's SMS messages and be able to read them. | Planned | 2026-12-01 | Android only. SMS reading is not available on Windows. |
| R-014 | The app must check each SMS sender. If a bank is detected, it must show that sender to the admin (the owner) in a special section for confirmation. | Planned | 2026-12-01 | Detection is in the app. No sender is monitored before the admin confirms it. |
| R-015 | After the admin confirms a sender, the app must monitor that sender from that moment onward, and check every new SMS from it. | Planned | 2026-12-01 | Only confirmed senders are monitored. |
| R-016 | The account balance must be set from the latest SMS from a confirmed sender. | Planned | 2026-12-01 | Owner's words: sometimes no SMS may arrive at all, so the balance stays at the last known value. |
| R-019 | One sub-section of Accounting must be Bank Accounts, using the SMS logic in R-013 to R-016. | Planned | 2026-12-01 | Bank sender detection, admin confirmation, monitoring, and balance from the latest SMS. |
| R-020 | One sub-section of Accounting must be Other Assets, where other assets can be registered, for example cash, US dollar, and gold. Cryptocurrency must also be addable. | Planned | 2026-12-01 | Owner's examples: cash, dollar, gold, and crypto. The owner left the sectioning to the assistant for now. |
| R-021 | The Dashboard must show general overview items and shortcuts. | Planned | 2026-12-01 | The exact overview items and shortcuts are not defined yet. |
| R-022 | The Dashboard must have charts. | Planned | 2026-12-01 | Owner's words: every chart that is needed. The exact charts are to be decided during the build. |
| R-023 | The app must have a "Daftarche" (Notebook) section, separate from Accounting, to manage emails, usernames, passwords, and tokens for different accounts, services, and projects. | Planned | 2026-12-01 | Owner's words: he has 5-6 emails with different passwords and accounts, and different projects with a special token for each service, and managing them is hard. The owner chose the name "Daftarche"; the name "Vault" was rejected. |
| R-024 | The app must have both PIN lock and fingerprint lock for security. | Planned | 2026-12-01 | Both methods must be available. |
| R-025 | The app data must be stored offline on the device. | Planned | 2026-12-01 | The app must work without internet. |
| R-026 | The app data must also be stored through a service, so the same data is available on Android and on Windows. | Planned | 2026-12-01 | The sync service has not been chosen yet. |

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
- For SMS: should a bank SMS also create a transaction, or only update the balance? (R-013 to R-016)
- For SMS: should the app scan old SMS messages, or only new SMS messages after a sender is confirmed? (R-015)
- For SMS: how should OTP, ads, and promo messages be handled? (R-013 to R-016)
- What are the other sub-sections of Accounting, besides Bank Accounts and Other Assets? (R-018, R-019, R-020)
- Which general items and which shortcuts should the Dashboard show? (R-017, R-021)
- Which charts should the Dashboard show? (R-022)
- How should the Daftarche section be locked and protected? (R-023)
- Which service should store and sync the data between Android and Windows? (R-026)
