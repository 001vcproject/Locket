# CONTEXT.md: Domain Glossary (Optional)

> **Optional file.** Use this only when business terms are confusing, overloaded, or repeatedly explained across sessions. Keep it strictly about *what business terms mean* -- never put task lists, schedules, current status, code implementation details, or decision rationale here. Those belong in `ROADMAP.md`, `STATUS.md`, code, and `DECISIONS.md`. Written in English only.

Glossary for Locket, a multi-purpose personal app with Accounting, Notebook, and Vault modules.

## Core terms

| Term | Precise definition | Avoid using | Source / evidence |
|---|---|---|---|
| `Accounting` | The module that tracks bank accounts and transactions in real time from bank SMS, after the owner approves each bank sender. | `finance`, `banking` | R-010 to R-013 |
| `Notebook` | The Google Keep-like smart notebook module: quick notes, to-dos, reminders, debts, installments, and checks, synced across devices. | `notes app` (too narrow) | R-014 to R-016 |
| `Vault` | The password-manager module storing passwords, TOTP secrets, and service tokens. | `safe`, `wallet` | R-017 |
| `Bank sender` | An SMS sender identified as a bank, proposed to the owner for approval before its account is tracked. | `number` | R-010 |
| `Transaction reason` | The owner's own note on a transaction explaining why money came in or went out. | `description` (reserved for bank SMS text) | R-012 |

## Concept relationships

- `Notebook` debts, installments, and checks connect to `Accounting` transactions (R-016).
- `Vault` data is independent of `Accounting` and `Notebook` data.

## Resolved ambiguities

- `Desktop` means the Windows version of the same Flutter app, fed by Supabase sync; it never reads phone SMS directly.

## Needs confirmation

- None open. Persian UI names used in the prototype: Home, Accounts (the Accounting tab), Notebook, Vault, and More (five bottom tabs, R-055). Final wording is confirmed at prototype approval.
