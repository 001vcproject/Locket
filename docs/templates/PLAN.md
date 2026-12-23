# Implementation Plan: [Feature or Task Name]

> Optional staging document for non-trivial changes (save as `docs/plans/<feature>.plan.md`). Answers **how** -- link to the PRD or requirement instead of copying it. Written in English only.

- **Status:** Draft / Approved / In progress / Done
- **Date:** YYYY-MM-DD
- **Linked requirements / PRD:** [R-XXX / `docs/specs/<feature>.prd.md`]

## 1. Approach and existing patterns to reuse

- Existing files or modules to reuse: [paths]
- External libraries or standard tools to reuse (instead of hand-rolling): [names]
- Key design choice (link `DECISIONS.md` if hard to reverse): [summary]

## 2. Files to create or modify

| File | Action | Purpose |
|---|---|---|
| `path/to/file` | Create / Modify | [Short purpose] |

## 3. Phased task breakdown

### Phase 1: [Name]
- [ ] Write failing test(s) first (RED)
- [ ] Implement minimal code to pass (GREEN)
- [ ] Refactor cleanly while keeping tests green (IMPROVE)

### Phase 2: [Name]
- [ ] [Task]

## 4. Risks and edge cases

- [Risk] -> [Mitigation]

## 5. Verification plan

- Build / Type / Lint commands: [exact commands]
- Test command (target 80%+ coverage): [exact command]
- Manual / acceptance check: [how to confirm from a user's perspective]
- Security checks needed (from `SECURITY.md`): [e.g. auth, validation, uploads]
