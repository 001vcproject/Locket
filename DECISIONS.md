# DECISIONS.md: Important choices and why they were made

This file records the important technical and design decisions, with the reasons behind them. It helps a later assistant understand a choice instead of questioning it or quietly undoing it. Please add an entry whenever a meaningful choice is made. It's written in English only.

---

## Rules

- Never delete an entry. If a decision changes, mark the old one `Replaced by D-XXX` and add a new entry.
- Keep entries short: what was decided, why, and what else was considered.
- Link to the related requirement ID when there is one.

## Entry template

```
### D-XXX: [Short title]
- Date: YYYY-MM-DD
- Status: Active / Replaced by D-YYY
- Decision: [What was decided]
- Reason: [Why]
- Alternatives considered: [Other options and why they weren't chosen]
- Related requirements: [R-XXX, ...]
```

---

## Decisions

### D-001: All project content is written in English only
- Date: 2026-12-01
- Status: Active
- Decision: Every project file, code comment and commit message is in English only.
- Reason: It keeps the project consistent and easy for any AI assistant or tool I use to read.
- Alternatives considered: Mixed languages (rejected because it causes confusion between assistants).
- Related requirements: R-000

### D-002: Use Dart and Flutter
- Date: 2026-12-01
- Status: Active
- Decision: Build the app with Dart and Flutter.
- Reason: The owner chose Dart and Flutter so the app can run on both Android and Windows from one codebase.
- Alternatives considered: A separate native app for each platform (rejected because it would mean building and maintaining the app twice).
- Related requirements: R-004, R-005

### D-003: Target Android and Windows first
- Date: 2026-12-01
- Status: Active
- Decision: The first platforms are Android and Windows.
- Reason: The owner asked for both, and wants the app optimized for both.
- Alternatives considered: Android only, or web only (rejected because the owner asked for Android and Windows).
- Related requirements: R-005

### D-004: Personal app for one user only
- Date: 2026-12-01
- Status: Active
- Decision: Locket is a personal app for the owner only. No multi-user system is planned.
- Reason: The owner said the app is for himself only.
- Alternatives considered: A multi-user app with accounts (rejected because it was not asked for).
- Related requirements: R-002

### D-005: Modular, expandable architecture
- Date: 2026-12-01
- Status: Active
- Decision: Build the app in separate feature modules, so new features can be added later without changing existing features.
- Reason: The owner wants the app to be expandable, with no limitation on adding new things later.
- Alternatives considered: A single, fixed structure for one set of features (rejected because it would make later changes harder).
- Related requirements: R-003

### D-007: Use Material Design 3
- Date: 2026-12-01
- Status: Active
- Decision: Use Material Design 3 (https://m3.material.io/) as the design system for all UI.
- Reason: The owner asked for Material Design 3. It is the standard design system for Flutter, works on Android and Windows, and gives consistent colors, typography, and components.
- Alternatives considered: A custom design system (rejected because the owner asked for Material Design 3, and a custom system would take longer and be less consistent).
- Related requirements: R-010

### D-006: GitHub for version control, on the main branch
- Date: 2026-12-01
- Status: Active
- Decision: Store the project on GitHub, on the main branch. The first commit will be "Add project documentation system".
- Reason: GitHub keeps the project files safe and shared, and the owner will provide a token for full access.
- Alternatives considered: No version control (rejected because the files would not be shared or backed up).
- Related requirements: R-008
