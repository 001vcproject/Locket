# ROADMAP.md: Planned work, in priority order

This is the plan for the future: what gets built, in what order, and how we know each phase is complete. `STATUS.md` looks at the present and `REQUIREMENTS.md` records what the owner asked for, while this file looks ahead. Every item should trace back to a requirement. Written in English only.

Last updated: 2026-12-23

---

## Planning gate flow

For larger features, follow these plain-text gates so nothing is lost between sessions:

`Requirement (REQUIREMENTS.md) -> Optional PRD (docs/specs/) -> Plan (docs/plans/) -> Build with Tests (TDD) -> Review & Verify (VERIFICATION.md) -> Release`

Small, clear fixes can skip the PRD and plan files and go straight to test-first implementation and verification.

---

## Phases

### Phase 1: Planning and requirements
- Status: Done (2026-12-23)
- Goal: Define what Locket is for, its data, main screens, sync and security rules.
- Exit criteria: Core requirements recorded in REQUIREMENTS.md and a plan/PRD reviewed by the owner.

- [x] Define core purpose and modules with the owner (R-009 to R-017)
- [x] Accounting design discussion with the owner (R-010 to R-013); sanitized bank SMS templates recorded from 21 samples
- [x] Notebook brainstorming session with the owner (R-014 to R-016)
- [x] Vault security design: no separate lock (R-037), device-side encryption for all modules with recovery key (R-040)
- [x] Decide registration policy and Vault key design (R-018, R-019): invite-only registration (R-039), key derived from account password (R-040)
- [x] Draft PRDs in `docs/specs/` and design system in `docs/design/` (R-050); three external AI reviews reconciled (R-041 to R-049)

### Phase 2: Prototype
- Status: In progress (built and iterated; final approval pending)
- Goal: A reviewable prototype of the main screens and flow, in Persian RTL with the light theme.
- Exit criteria: Owner gives final approval of the prototype (recorded in STATUS.md). No application code before this gate (R-008).

- [x] Build prototype of the three modules' main screens (R-003, R-004, R-009), including discrepancy review, unknown/rejected senders, monthly Jalali report, profile, search, notifications, More tab, and full Settings (R-051 to R-055)
- [ ] Rebuild the interactive prototype in the current workspace (the restored zip holds only the earlier `prototype/index.html` plus 23 screenshots of the latest state)
- [ ] Technical spikes alongside the prototype (R-049): SMS parser on sanitized samples; background SMS/notification behavior on the owner's phone
- [ ] Owner review and revision rounds (in progress; several rounds done on 2026-12-23)
- [ ] Record owner's final approval

### Phase 3: Application foundation
- Status: In progress (started 2026-12-23, R-059)
- Goal: Flutter scaffold for Android and Windows with Persian RTL, light theme, and offline local storage.
- Exit criteria: App runs on Android and Windows; offline create/read/update/delete works; checks in VERIFICATION.md pass or are honestly reported.

- [x] Install Flutter tooling and scaffold the project (R-007) — Flutter 3.50.4, org ir.locket, android+windows
- [x] Persian RTL shell and light theme (R-003, R-004) — five tabs, fa-IR, analyze clean, tests pass
- [ ] Offline-first, sync-ready, encrypted local data layer (R-006, R-040, R-044, R-048); engine decided: Drift + SQLCipher (D-012); implementation pending
- [ ] Bundle Iranian bank logos and brand colors for bank cards (R-052); check logo rights before any public release

### Phase 4: Supabase synchronization
- Status: Planned
- Goal: Data syncs through Supabase when online; Android and Windows converge.
- Exit criteria: Offline changes made on one platform appear on the other after reconnecting; security checklist in SECURITY.md passes.

- [ ] Supabase schema, invite-only email/password authentication, and row-level security per user, with automated RLS tests (R-018, R-039)
- [ ] Device-side encryption for all modules with recovery key (R-040); server stores only unreadable data
- [ ] PIN and fingerprint app lock per device (R-019)
- [ ] Real-time sync while online; idempotent offline queue, retry, and defined conflict handling (R-006, R-020, R-048)
- [ ] Backup/export of user data (R-048)
- [ ] Security review before any real data is synced

### Phase 5: Polish, verification, and GitHub
- Status: Planned
- Goal: Tested, documented release candidate; repository pushed when the owner asks.
- Exit criteria: VERIFICATION.md report is READY; owner decides on sharing and GitHub push (R-001, R-005).

- [ ] Full verification pass (build, analyze, tests, security, diff)
- [x] Initial push to private GitHub repo at owner request (R-005, R-059)

## Ideas parking lot

Ideas not approved yet. Do not build these until the owner approves them and they are recorded in `REQUIREMENTS.md`.

- Lunar and Gregorian reminder calendars alongside Jalali (deferred by owner, 2026-12-23).
- Note attachments: image, voice, file (deferred, R-033).
- Public release / sharing beyond invite-only (undecided, R-001, R-039); would require SMS-permission and bank-logo rights review.
