# Locket — Full UI/UX Audit and Redesign Brief

**Date:** 2026-12-01  
**Requirements:** R-050, R-051, R-052, R-053, R-054  
**Purpose:** This document is the implementation brief for the coding agent. It is not permission to change product rules, accounting logic, security architecture, or release versions.

---

## 1. Instructions to the coding agent

You are working on the owner's existing private project, `001vcproject/Locket`.

Before editing code, read these files in this order:

1. `README.md`
2. `AGENTS.md`
3. `REQUIREMENTS.md`
4. `STATUS.md`
5. `DECISIONS.md`
6. `ROADMAP.md`
7. This file: `UI_UX_REDESIGN_BRIEF.md`

The owner communicates in Persian. Explain progress and decisions to the owner in clear Persian. All repository files, source code, comments, identifiers, commit messages, and documentation must remain in English, except the Persian UI strings explicitly required by the app's bilingual specification.

The owner has explicitly said that the previous UI polish is not good enough. Do not make another small colour/spacing pass and call the work complete. Perform a real, app-wide UI/UX redesign: audit every screen, improve the visual system and the complete interaction flows, then verify the result on both target platforms.

### Non-negotiable project rules

- Preserve all existing owner-approved product requirements and behaviours.
- Preserve Android and Windows support.
- Preserve Persian and English, light and dark themes, Material Design 3, and the locally bundled Vazirmatn font.
- Keep the implementation modular and consistent with the existing Flutter project and its chosen UI package.
- Do not silently add product features, remove features, change business rules, or invent data.
- Do not change the accounting ledger, SMS parsing, bank detection, persistence format, encryption design, Supabase architecture, or other non-UI logic as part of this visual redesign. If a UI defect exposes a functional defect, document it separately and ask before making a risky functional change.
- Do not delete user data, reset local storage, or introduce a breaking data migration.
- Do not bump the app version, create a release tag, or publish a release. The owner controls version approval under R-049.
- Do not add a dependency merely to achieve a visual effect. Prefer the current Flutter / Material 3 stack.
- Never mark an owner requirement as `Verified`. Only the owner can do that.
- Update `REQUIREMENTS.md`, `STATUS.md`, `ROADMAP.md`, and `DECISIONS.md` where appropriate. Keep all saved content in English.

## 2. Confirmed source-level audit findings

These findings were observed in the current repository source. They are the starting point for the redesign, not a limit on the audit. Inspect the live implementation again before changing it.

### App shell and navigation

- `AppShell` shows a global AppBar title of `Locket` on every main page. The current page title is therefore not clearly represented in the app chrome, and the Dashboard also repeats its own title.
- The mobile BottomNavigationBar and desktop NavigationRail are functional but very plain. The desktop layout does not yet feel deliberately designed for a desktop application.
- The shell switches layout at a single 600-pixel threshold. Review compact, medium, and expanded layouts rather than assuming every screen should use the same structure.
- The app needs a clearer visual identity, active-section hierarchy, page title, and page-level actions without duplicating titles.

### Dashboard

- The Dashboard is a vertically stacked page with a large total-balance panel, two overview cards, shortcut cards, and one chart. It is orderly but visually generic and does not communicate a strong financial overview.
- The same general layout is used on narrow and wide screens. A wide Windows window needs a more intentional content grid, sensible maximum widths, and better use of space.
- The current total balance adds bank balances and cash only. Do not visually imply that it includes the value of dollars, gold, or crypto. Make the current calculation scope explicit unless the product owner approves a real valuation model.
- The asset chart displays amounts from categories with different units. Do not make values in Toman, USD, grams, and crypto units look directly comparable or imply a single meaningful total. Display category-specific units clearly, or use a common valuation only if a real, approved conversion source exists. Never invent exchange rates.
- Improve visual hierarchy, useful summaries, shortcuts, chart clarity, and empty/loading/error states without fabricating figures or trends.

### Accounting and Bank Accounts

- Accounting currently has a simple two-tab layout for Bank Accounts and Other Assets. Improve the section header and tab/segmented navigation while keeping the accounting sub-sections clear.
- The bank account screen uses a fixed-height 420-pixel PageView with an additional nested scroll view. Review this carefully for small phones, landscape, large text, tablet, and Windows layouts. Preserve the required swipe pager and RTL-aware direction from R-030, but make its dimensions responsive and avoid awkward clipping or excessive empty space.
- Make the bank balance, bank name, masked account identifiers, missing information, and history action easier to scan.
- Keep the account balance read-only. Do not add deposit, withdrawal, or manual balance controls.
- Improve SMS permission, scan, progress, failure, no-candidate, and detected-sender states. Explain the next action clearly without overwhelming the page with long paragraphs.
- Windows must clearly explain that SMS inbox access is Android-only; do not show a fake empty inbox or a broken permission action.

### Other Assets

- Improve the visual distinction between asset type, asset name, amount, unit, and available actions.
- Make search, add, edit, delete, validation, and empty states feel like one coherent interaction system.
- Clearly label the unit for each item. Do not imply that different units can be added together without valuation.

### Notebook (currently implemented under internal Daftarche names)

- The exact visible labels are **Notebook** in English and **دفترچه** in Persian. Never display `Daftarche` as the English section name.
- The current English localization value was corrected to `Notebook`. Keep the existing localization key `daftarche`, Dart class names, folder names, and storage keys unless a separate, safe migration is genuinely required. They are internal implementation details, not the user-facing name.
- The current page is a list of cards with search and add/edit/delete actions. Improve the hierarchy, grouping, scannability, and action placement without inventing features.
- Passwords and tokens are sensitive: mask both by default, reveal only on explicit action, and make reveal state short-lived and easy to understand. Do not claim that visual masking encrypts stored data. Do not change the storage/security implementation in this UI-only task.
- Keep copy actions deliberate and discoverable. Avoid cluttering every row with competing icons.

### Account history, detected senders, and PIN screens

- Give account history a clear account identity, understandable document rows, readable signed values, dates, and a useful empty state.
- Give the detected-senders flow a clear sequence: permission explanation, request/denial states, scanning progress, candidate review, confirm/ignore, and no candidates. Keep the sample message readable and avoid accidental confirmation.
- Give PIN setup and lock screens a polished, calm, focused design. Ensure keypad targets, error feedback, keyboard behaviour where applicable, and layout work on small and large screens.

### Forms and shared components

- Establish one consistent form pattern for modal sheets, dialogs, validation, labels, helper text, buttons, and keyboard insets.
- Review all edit sheets and dialogs for small screens, Windows, large font sizes, keyboard overlap, long labels, and validation errors.
- Ensure buttons, icon buttons, fields, cards, and empty states are consistent. Every icon-only action must have a tooltip and semantic label.
- Avoid relying on colour alone for status, selection, errors, or success.

## 3. Desired design direction

Create a refined, premium personal-finance application that feels purpose-built, calm, trustworthy, and complete — not a generic admin dashboard and not a collection of default Flutter cards.

### Visual language

- Continue using the existing deep-teal seed colour and Material 3 colour generation unless the audit demonstrates a concrete contrast or usability problem. Do not change the palette just for novelty.
- Build a considered light and dark colour system with clear surface levels, readable text, restrained accent use, and consistent semantic colours for success, warning, and error.
- Use surfaces, tonal containers, borders, and elevation intentionally. Avoid excessive cards nested inside cards, heavy outlines, random shadows, decorative gradients, and colour overload.
- Create a stronger visual hierarchy: page title, supporting context, primary financial figure, section headings, secondary values, metadata, and actions must have visibly different roles.
- Use a consistent layout grid, spacing scale, corner radii, icon sizing, control heights, and content widths. Reuse central tokens rather than scattering hard-coded style values.
- Use a small set of consistent icon styles. Do not use an icon as decoration when it does not help recognition.
- Use subtle, purposeful motion for navigation and state changes. Avoid animations that delay tasks or make financial data feel unstable.

### Typography and content

- Vazirmatn remains the only font family, locally bundled, in every language and on every platform.
- Use the central typography system. Do not define one-off font families or arbitrary text sizes inside screens.
- Support readable financial numbers, aligned values, clear signs, grouped digits, and consistent labels.
- Use tabular-looking number presentation where supported and keep financial numbers visually stable.
- Keep Persian copy natural, concise, and professionally written. Use correct Persian letters, half-spaces, punctuation, and RTL reading order.
- In Persian mode, keep account identifiers, IBANs, email addresses, tokens, and other inherently LTR values in explicit LTR directionality. Do not allow punctuation or digits to reverse.
- In English mode, use natural English UI terms. The section must say `Notebook`, not `Daftarche`.

## 4. Screen-by-screen redesign requirements

### A. Shared application shell

- Show the current section/page title in a deliberate location. Avoid a static `Locket` AppBar title repeated across all pages.
- Keep the Locket identity present but secondary to the active page.
- Redesign mobile navigation and desktop navigation as parts of the same visual system.
- Use responsive navigation appropriate to the available width. Consider BottomNavigationBar for compact screens and a well-composed NavigationRail / expanded navigation for larger screens.
- Make the selected destination immediately recognisable through icon, label, and tonal treatment.
- Avoid duplicate page titles between AppBar and page content.
- Place page-level actions in predictable locations.
- Preserve tab/page state where useful and make transitions feel consistent.
- Respect system insets, window resizing, and orientation changes.

### B. Dashboard

- Make the first screen answer the most important question quickly: what is the current recorded financial position, and what needs attention?
- Present the primary balance with its scope and currency clearly stated.
- Design a useful summary area for bank accounts and other assets without inventing values.
- Use a balanced responsive grid on desktop and a comfortable vertical rhythm on mobile.
- Make shortcuts visually secondary to financial information but easy to find.
- Improve charts with clear labels, category names, value formatting, unit labels, and a meaningful empty state.
- Do not combine incomparable units into a misleading total or chart.
- Handle loading, empty, partial-data, and error states.

### C. Accounting overview

- Give Bank Accounts and Other Assets an obvious, polished section switcher.
- Keep the selected state visible and accessible.
- Make it clear that both are sub-sections of Accounting, not independent top-level destinations.

### D. Bank Accounts

- Preserve the required swipe pager and RTL-aware page direction.
- Improve card composition: bank identity, balance, masked identifiers, missing-value placeholders, and history action.
- The balance must remain read-only.
- Keep sensitive numbers masked by default and make reveal/hide state obvious.
- Use a responsive container rather than a hard-coded screen height.
- On wide screens, use available width thoughtfully while keeping the pager usable and centred; do not stretch a phone-sized card across an entire desktop window.
- Clearly show SMS permission status and what action is needed.
- Ensure no-account, no-permission, scanning, scan-failed, and account-present states all feel designed.

### E. Detected bank senders

- Make permission rationale understandable and concise.
- Separate permission, scanning, candidate list, and empty states.
- Each candidate should clearly show the bank, sender, a readable sample, and the available message context.
- Confirm and Ignore must be visually distinct and not too close to accidental taps.
- Provide clear feedback after an action.
- Keep Android-only messaging explicit on Windows.

### F. Other Assets

- Present items with strong name/type/amount/unit hierarchy.
- Use consistent category visuals without turning every card into a large decorative tile.
- Make add/edit forms responsive, validated, and easy to scan.
- Keep search and empty/no-results states consistent with the rest of the app.
- Clearly distinguish a true zero amount from a missing value.

### G. Notebook — approved email-profile and Credential model (R-023, R-053, R-054)

The owner explicitly approved this model on 2026-12-02. Implement this model rather than the previous generic service/username/password/token list.

#### Naming and hierarchy

- Display exactly `Notebook` in English and `دفترچه` in Persian everywhere in the UI: navigation, page title, dashboard shortcut, tooltips, empty states, and accessibility labels.
- The hierarchy is: Notebook → Email Profiles → Credentials.
- Every profile represents exactly one email account. Do not introduce non-email profile types.
- Each profile has one required email address, an optional email password, and an optional profile description.
- Email addresses should be treated as LTR values in Persian mode. Prevent accidental duplicate profiles for the same normalized email address; show the existing profile instead of silently creating a duplicate.

#### Credentials

- Each profile can contain any number of Credential entries.
- Each Credential has exactly two fields: title and value. Both are required. Do not add notes, username, URL, service, or other per-Credential fields.
- Duplicate Credential titles are allowed; a user may store multiple tokens for the same service.
- When adding a Credential, let the user select a title from the preset catalog or enter a custom title. Save the selected/custom title as a standalone title on that Credential.
- Preset catalog management must support adding, renaming, and removing presets. Removing or renaming a preset must never modify or delete Credentials already saved with that title.
- A custom title must always be possible, even if it is not in the preset catalog.

#### Initial preset catalog

Provide these initial title choices, grouped for discoverability:

- GitHub: `GitHub PAT`, `SSH Private Key`.
- Supabase: `Publishable / Anon Key`, `Secret / Service Role Key`, `Database Password`, `Access Token`, `Project URL`.
- Vercel: `Access Token`, `Project ID`, `Team ID`.
- Netlify: `Personal Access Token`, `Site ID`, `Team ID`.
- OpenRouter: `API Key`.
- Other AI providers: `AI Provider API Key` as a generic starting preset. The owner can add custom titles for providers such as OpenAI, Gemini, or DeepSeek.

#### Security and existing data

- Treat email passwords and all Credential values as secrets. Mask values by default; reveal only after an explicit user action, with a clear way to hide them again.
- Protect secrets at rest using an appropriate encryption and key-storage design that works on both Android and Windows. Do not mistake UI masking for encryption.
- Never put secret values in logs, analytics, debug output, previews, or accessibility announcements.
- Copy actions must be explicit and must not reveal the secret on screen merely because it was copied.
- Before changing the old Notebook data model, preserve existing user data. Do not silently delete, reset, or overwrite legacy entries. Design and test a safe migration or backup/export path; if automatic migration is unsafe, ask the owner before proceeding.
- Keep the interface calm and organised, with responsive profile list/detail views and clear add/edit/delete flows. Confirm destructive deletion and explain what will be deleted.
- Do not rename internal code identifiers or storage keys unnecessarily; any storage migration must be deliberate, reversible where practical, and documented.

### H. Account history

- Identify which bank account the history belongs to.
- Make opening, transaction, and adjustment documents visually distinguishable without relying only on colour.
- Show signed amount, stated balance when present, and date in a consistent structure.
- Use readable date and number formatting for the selected language.
- Make the empty state useful and concise.

### I. PIN lock and settings

- Keep the lock screen focused and uncluttered.
- Ensure the keypad and primary action fit short phone screens and desktop windows.
- Improve PIN dots, error feedback, disabled/loading states, and focus/keyboard behaviour.
- Do not imply that UI polish itself improves cryptographic security.

## 5. Responsive design requirements

Test at a minimum of these logical widths and adapt the exact breakpoints to the content:

- Compact phone: 360–390 px.
- Large phone: 420–480 px.
- Tablet / narrow desktop: 700–900 px.
- Desktop: 1024–1440 px and wider.

Requirements:

- No horizontal overflow, clipped controls, or unreadable squeezed rows.
- Do not use a fixed height for major content that can vary with text scale or window size.
- Use sensible maximum content widths and responsive columns.
- On wide screens, do not make text lines excessively long.
- On narrow screens, stack content and actions cleanly.
- Support portrait and landscape layouts.
- Keep keyboard access and visible focus indicators on Windows.

## 6. Accessibility and interaction quality

- Aim for at least 48×48 logical-pixel touch targets for primary interactive controls.
- Every icon-only button needs a tooltip and semantic label.
- Maintain sufficient text/background contrast in both themes.
- Support enlarged system text without overflow or inaccessible actions.
- Give buttons, fields, tabs, navigation items, and dialogs clear focus behaviour.
- Do not communicate selected, error, success, or warning states by colour alone.
- Use confirmation for destructive actions and make the consequence understandable.
- Provide immediate and clear success/error feedback for user actions.
- Avoid silent failures and dead/inert UI controls.
- Keep animations subtle and respect reduced-motion/accessibility expectations where supported.

## 7. Functional boundaries and risks to report separately

This redesign is primarily a UI/UX task. The source audit also identified non-visual concerns, including plaintext Notebook storage, non-atomic local writes, potential SMS-history replay, sender/account linking edge cases, and ambiguous SMS currency units.

Do not hide these issues, but do not quietly rewrite financial logic or security/storage architecture under the guise of a UI redesign. Record them as separate findings in the final report and request a separately approved implementation phase where changes are high-risk.

## 8. Required verification

Do not claim the redesign is complete just because `flutter analyze` passes.

Run:

1. `flutter pub get`
2. `flutter analyze`
3. `flutter test`
4. Android build for the current supported configuration.
5. Windows build for the current supported configuration.

Add or update widget tests for at least:

- English navigation displays `Notebook`, never `Daftarche`.
- Persian navigation displays `دفترچه`.
- Main page titles and actions do not duplicate or overlap.
- Navigation works on compact and expanded layouts.
- Dashboard content is readable and does not overflow.
- Bank account pager and its RTL direction remain correct.
- Empty, permission, scanning, candidate, and error states are readable.
- Other Assets and Notebook forms work with the keyboard open.
- Notebook password and token are masked by default.
- All main screens render in light and dark themes.
- All main screens render in Persian and English.

Test the UI in this matrix:

| Platform | Language | Theme |
|---|---|---|
| Android | Persian | Light |
| Android | Persian | Dark |
| Android | English | Light |
| Android | English | Dark |
| Windows | Persian | Light |
| Windows | Persian | Dark |
| Windows | English | Light |
| Windows | English | Dark |

Also inspect multiple window sizes and at least one large text-scale setting. Capture screenshots for the main screens in both languages and both themes when the development environment supports it. Inspect the screenshots; do not merely generate them.

If a real Android device is unavailable, state that SMS-related visual states were verified with tests or mocks only, not with real device SMS.

## 9. Definition of done

The work is complete only when:

- Every screen and primary user flow has been reviewed and improved.
- The result feels cohesive, purposeful, and product-quality, not like lightly restyled default widgets.
- Android and Windows layouts are both intentionally designed.
- Persian/English and light/dark combinations are checked.
- The third section is shown as `Notebook` in English and `دفترچه` in Persian, with no visible English `Daftarche`.
- Existing approved business rules and stored user data remain intact.
- No new release or version bump was made.
- All tests, analysis, and builds are reported honestly, including any environmental limitation.
- `REQUIREMENTS.md`, `STATUS.md`, `ROADMAP.md`, and `DECISIONS.md` are updated where appropriate.
- The final report lists what changed, what was tested, what remains incomplete, and any separate functional/security risks found.

---

# Copy-ready implementation prompt

You are the coding agent responsible for implementing this task in `001vcproject/Locket`.

Read `AGENTS.md`, `REQUIREMENTS.md`, `STATUS.md`, `DECISIONS.md`, `ROADMAP.md`, and this full brief before changing code. The owner says the current UI/UX is inadequate. A previous visual-polish pass is not accepted as completion. Perform a full, app-wide UI/UX redesign, not a superficial restyling.

Audit and redesign the shared app shell, navigation, Dashboard, Accounting tabs, Bank Accounts, detected bank senders and SMS permission states, Other Assets, Notebook, account history, PIN lock/setup, forms, dialogs, empty states, errors, loading states, and success feedback.

Use the existing Material 3 foundation, deep-teal identity, Vazirmatn-only typography, bilingual architecture, and light/dark themes. Create a coherent design system and apply it consistently. Design intentionally for Android phones and Windows desktop sizes. Improve responsive layout, visual hierarchy, page titles, information density, forms, readable financial data, accessibility, keyboard/focus behaviour, and Persian RTL / English LTR presentation.

The third main section must be displayed exactly as `Notebook` in English and `دفترچه` in Persian. The existing localization key `daftarche` and internal identifiers may remain unchanged; do not unnecessarily rename folders, classes, storage keys, or stored data. No user-facing English label may say `Daftarche`.

Preserve the swipe pager for bank accounts and every owner-approved accounting rule. Do not add manual balance editing, deposit/withdrawal controls, fake exchange rates, invented figures, or new features. Do not modify ledger/SMS/security/storage business logic in this UI-only task. Report any such problems separately.

Implement the redesign in small, coherent steps. Update or add meaningful widget tests. Verify the app in Persian and English, light and dark themes, compact and expanded layouts, and on both Android and Windows. Run `flutter analyze`, `flutter test`, and both platform builds. Inspect screenshots when available.

Keep all repository files in English, except required Persian UI strings. Update the project documentation honestly. Do not mark anything Verified. Do not bump the version, tag a release, or publish anything; the owner alone approves version changes.

Do not stop after describing recommendations or producing mockups. Implement the working UI in the existing application. In your final response to the owner, use simple Persian and report the changed screens, key design decisions, tests/builds actually run, remaining limitations, and separate non-UI risks.


## 8. Notebook model implementation checklist (R-053, R-054)

The owner approved the new Notebook data model. This checklist was completed in v0.3.0 (2026-12-02):

- [x] Inspect the current Notebook model, repository, storage format, and all existing user data before editing.
- [x] Propose a data model with an EmailProfile (email, optional email password, optional description) and child Credentials (title, value only).
- [x] Define how the editable preset catalog is stored separately from saved Credential titles.
- [x] Seed the exact initial presets listed in section 4.G (deduplicated across groups in the flat catalog).
- [x] Implement profile creation, editing, listing, detail view, and deletion; prevent duplicate normalized email profiles.
- [x] Implement adding, editing, copying, revealing, hiding, and deleting Credentials. Allow duplicate titles.
- [x] Implement preset add/rename/remove and custom title entry. Catalog changes must not mutate saved Credential records.
- [x] Design and implement secure at-rest encryption and platform-appropriate key protection for Android and Windows (D-027: flutter_secure_storage; Android Keystore-backed encryption, Windows Credential Manager/DPAPI-protected storage).
- [x] Mask secrets by default and re-mask them on app lock, background lifecycle, page reload, and other security boundaries.
- [x] Provide safe migration or backup/export for legacy Notebook data. Migration runs a verified pipeline (backup, secret write and read-back, structure reload check) and aborts with legacy data untouched on any failure.
- [x] Add tests for data-model validation, duplicate emails, duplicate Credential titles, preset independence, masking, encryption/decryption boundaries, and migration.
- [x] Verify Persian/English, RTL/LTR, light/dark, compact Android, and desktop Windows layouts (locale x theme x width matrix; Android and Windows builds produced by GitHub Actions).
- [x] Update REQUIREMENTS.md, STATUS.md, ROADMAP.md, and DECISIONS.md with actual implementation and test results.

Note: the owner approved the version bump and release of v0.3.0 explicitly in the implementation task, superseding the original "do not release" line of this checklist for this approved work (R-049).
