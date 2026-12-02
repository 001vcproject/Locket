# REQUIREMENTS.md: Everything the owner has asked for

This is my request book. Everything I ask for goes here: structure, appearance, behavior, rules, and every later change. It's the one place to check "what does the owner want?", so nothing I've said should be missing from it. It's written in English only. If I speak another language, my meaning is translated into clear English when it's recorded.

Last updated: 2026-12-02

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
| R-040 | The app must use only the Vazirmatn font family in the whole app, for all Persian and English text. No fallback font family and no mix with other font families are allowed. | Planned | 2026-12-01 | Reference: https://github.com/rastikerdar/vazirmatn |
| R-041 | The font files must be bundled locally in the project, so the app does not depend on the internet to display text. | Planned | 2026-12-01 | |
| R-042 | The font weights from 100 to 900 must be used, if the chosen version supports them. | Planned | 2026-12-01 | Vazirmatn offers a variable font and interpolated weights. |
| R-043 | A central Typography System must be created, and all text sizes, weights, and styles must be managed from it. | Planned | 2026-12-01 | |
| R-044 | Vazirmatn must be the default font for all pages, components, forms, buttons, menus, and other text elements. | Planned | 2026-12-01 | |
| R-045 | The app must support Persian, English, Persian and Latin digits, and mixed RTL and LTR text correctly. | Planned | 2026-12-01 | |
| R-046 | The persian-writing repository must be used as an auxiliary source to improve the quality of Persian text production, processing, and writing in the project. Only relevant and usable rules from it are extracted, and no capability is assumed that the repository does not really have. | Planned | 2026-12-01 | Reference: https://github.com/ali2000hos/persian-writing. Rules include Persian grammar, half-space (ZWNJ), Persian spacing and punctuation, correct Persian "ی" and "ک", avoiding unnatural or translated Persian, correct display of dates, numbers, amounts, and mixed Persian and English text, and right-to-left direction. |
| R-047 | All typography settings and Persian language rules must live in a central and manageable structure, with no scattered font or writing-rule definitions in different components, so they can be extended later without a wide rewrite. | Planned | 2026-12-01 | |
| R-048 | The initial version of the app must be built and published as a GitHub Release, using GitHub Actions. | Done | 2026-12-01 | The release must include only Android and Windows builds. No iOS, macOS, Linux, or web builds. v0.1.0 was published as a GitHub Release built by GitHub Actions. v0.2.0 was also published the same way on 2026-12-01, and v0.3.0 on 2026-12-02 with a CI workflow that verifies analyze, tests, and both platform builds before tagging. |
| R-049 | The app version must be upgraded only with the owner's approval, after each series of changes the owner gives. The assistant must not prompt the owner for a version upgrade; the owner will say so himself. | Planned | 2026-12-01 | |
| R-050 | The app's UI and UX must be polished and feel finished, not plain: a rich Material Design 3 look with clear visual hierarchy, consistent spacing, good empty and error states, and smooth navigation. | Done | 2026-12-01 | Superseded in scope by R-052: the full app-wide redesign was implemented on 2026-12-01 and includes and extends every item of the earlier polish pass. Waiting for the owner's review before Verified. |
| R-051 | The third main navigation section must be labelled exactly "دفترچه" in Persian and "Notebook" in English. "Daftarche" must not be used as the English UI label. | Done | 2026-12-01 | Implemented and verified by widget tests (English navigation shows Notebook and never Daftarche; Persian navigation shows دفترچه). Waiting for the owner's review before Verified. |
| R-052 | The owner requests a comprehensive audit and redesign of the entire app UI/UX, not another small visual-polish pass. | Done | 2026-12-01 | Implemented per UI_UX_REDESIGN_BRIEF.md: new design system (layered surfaces, page headers, responsive shell), redesigned Dashboard, Accounting switcher, Bank Accounts, detected senders, Other Assets, Notebook, history, PIN screens, forms and states; 195 tests pass including the full language/theme/width matrix; Android release APK built locally (arm64, sandbox-limited); Windows build verified only in CI. Waiting for the owner's review before Verified. |
| R-055 | The app must behave consistently in both languages: in Persian mode the whole app is RTL with Persian digits (۰۱۲۳۴۵۶۷۸۹) for user-facing numbers, and in English mode the whole app is LTR with English digits (0123456789). Text direction, number formatting, date formatting, and currency formatting must all follow the selected app locale as the single source of truth, through a central localization layer, not scattered per-screen decisions. Language switching must update the whole UI immediately without a restart. Technical identifiers (emails, URLs, IBANs, API keys, tokens, UUIDs) must never be localized or corrupted, and users must be able to enter Persian or English digits in form fields, parsed and stored correctly either way. Formatting affects presentation only, never stored values. | Done | 2026-12-02 | Owner's task on 2026-12-02: Persian characters and Persian digits appear in English mode, while English digits appear in Persian mode. Vazirmatn only (R-040) still applies; no new font family. Implemented 2026-12-02 (D-031): central locale-aware formatting in lib/core/utils/format.dart, all screens routed through it, identifiers kept Latin/LTR, Persian/Arabic/Latin digit input parsing, locale switching verified by tests. Waiting for the owner's review before Verified. |
| R-056 | The app must have a new main section named "More" (Persian: "بیشتر") that contains Settings. Settings must be moved out of the top of the page and into this More section. | Done | 2026-12-02 | Owner's request on 2026-12-02. Implemented 2026-12-02 (D-032): More is the fourth navigation destination in the bottom bar and the rail; Settings lives inside it with the language toggle, lock settings, and synchronization entries; the top app bar now carries only the brand. Waiting for the owner's review before Verified. |
| R-057 | Synchronization with Supabase must be real-time: when one device saves a change, the other device must receive it and update itself shortly after, without waiting for the next app start or manual sync. The existing offline-first behaviour must stay: the app works without internet and syncs later. Notebook secret values must still never be synchronized. | Done | 2026-12-02 | Owner's request on 2026-12-02, after asking how the sync model works. Implemented 2026-12-02 (D-033): private Realtime channel with a user_id filter, debounced batch apply reusing the offline-first merge path, mirror echo guard, offline fallback to full sync, live status on the sync page. The Realtime publication SQL was applied to the live project on 2026-12-02 through the Supabase Management API at the owner's request and verified (the table is in the supabase_realtime publication and replica identity is full). True two-device realtime behaviour has not been verified on a real phone/Windows yet. Waiting for the owner's review before Verified. |
| R-058 | Before the next release, audit the app — both its appearance (UI/UX: layout, readability, consistency across screens, Persian/English, light/dark themes) and its code (correctness, structure, security of secrets, sync and SMS logic, tests) — fix what the audit finds, then build the new version and publish it as a GitHub Release (Android APK and Windows zip). | Done | 2026-12-02 | Owner's request on 2026-12-02. Audit done 2026-12-02 (baseline: analyze clean, 334 tests pass): code audit found 9 must-fix items, UI audit 10 must-fix items; all fixed (D-035), 396 tests pass, analyze clean. The new APK must be signed so it installs over the previous install: a stable release key must be used for this and all future versions (past releases used a fresh per-run debug key, so their signatures differ). Implemented as D-034: one permanent RSA-2048 release keystore, stored as GitHub Actions secrets, backup in the owner's private workspace. The v0.5.0 tag and release were held at the owner's request to include the Authenticator (R-059) first — no v0.5.0 tag or release exists yet. Note: v0.5.0 cannot install over the currently installed app (different signature) — the owner must uninstall once and install fresh, after copying out Notebook secrets. v0.5.0 published as a GitHub Release 2026-12-02 (tag v0.5.0, Android APK signed with the permanent release key, fingerprint verified). Waiting for the owner's review before Verified. |
| R-059 | The app must have a separate Authenticator section (like Google Authenticator), as a fifth main navigation destination, in this order: Dashboard / Accounting / Notebook / Authenticator / More. For each account the owner adds its secret once (scan the QR code on Android, type it by hand on Windows), and the section shows the current 6-digit code that changes every 30 seconds, with a countdown. The secrets must be stored only on the device (like other Notebook secrets) and never synchronized. The Authenticator must follow the TOTP standard (RFC 6238): SHA1/SHA256/SHA512, otpauth:// parsing (secret, issuer, account, algorithm, digits, period), 6 or 8 digits, so it works interchangeably with Google Authenticator and other standard apps. | Done | 2026-12-02 | Owner's request on 2026-12-02. To be built before the v0.5.0 release, so the release includes it. Follow-up the same day: fully standards-based — algorithm from the otpauth:// URI, base32 secret case-insensitive ignoring spaces, period other than 30 supported, countdown ring/bar, RFC 6238 Appendix B test vectors in tests. Implemented 2026-12-02 (D-037): fifth navigation destination in the order Dashboard / Accounting / Notebook / Authenticator / More, RFC 6238 TOTP with SHA1/SHA256/SHA512, otpauth:// parsing, 6/8 digits, any period, QR scanning on Android (mobile_scanner 7.5.0) and manual entry on both platforms, secrets only in flutter_secure_storage and never synchronized; `flutter analyze` clean, 455 tests pass locally (59 new). QR scanning and the release builds are not verified on a real phone or Windows; v0.5.0 published as a GitHub Release 2026-12-02 (tag v0.5.0). Waiting for the owner's review before Verified. |
| R-027 | Each bank account must be shown as a card on the Bank Accounts page, showing the bank name as the main title, the grouped card number and account number, and the balance in full Toman with no decimals, thousand separators, and Persian digits. The card must have an eye icon to hide or show the numbers and a gear icon to edit the account details, such as the IBAN. | Planned | 2026-12-01 | Card numbers are grouped in fours with spaces. |
| R-028 | Bank account numbers must be masked by default, showing only part of the digits, and the eye icon must toggle between the masked and the full number. | Planned | 2026-12-01 | Masking is display only; the real value is stored complete in the database. |
| R-029 | Any account value that has not been registered, for example the IBAN, must be shown as a dotted placeholder with the text "not registered", not as zero, not as a dash, and not by removing the row. | Planned | 2026-12-01 | |
| R-030 | When there are several bank accounts, the cards must be shown as a swipe pager side by side, and the pager direction must match the right-to-left page direction. | Planned | 2026-12-01 | |
| R-031 | A bank account card must have no deposit, withdrawal, or edit-balance button. The card is display only, and account details are edited through the gear icon. | Planned | 2026-12-01 | |

## 4. Features and behavior

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-006 | The must-have features will be defined later by the owner. | Planned | 2026-12-01 | Owner said: "I will tell you." No must-have features have been named yet. |
| R-013 | The app must have access to the phone's SMS messages and be able to read them. | In progress | 2026-12-01 | Android only. SMS reading is not available on Windows. |
| R-014 | The app must check each SMS sender. If a bank is detected, it must show that sender to the admin (the owner) in a special section for confirmation. | In progress | 2026-12-01 | Detection is in the app. No sender is monitored before the admin confirms it. |
| R-015 | After the admin confirms a sender, the app must monitor that sender from that moment onward, and check every new SMS from it. | In progress | 2026-12-01 | Only confirmed senders are monitored. |
| R-016 | The account balance must be set from the latest SMS from a confirmed sender. | Done | 2026-12-01 | Owner's words: sometimes no SMS may arrive at all, so the balance stays at the last known value. Refined by R-032 and R-037: the balance is the ledger sum, the opening balance comes from the newest stated balance in the SMS messages, and the bank balance wins through an automatic adjustment. |
| R-019 | One sub-section of Accounting must be Bank Accounts, using the SMS logic in R-013 to R-016. | Planned | 2026-12-01 | Bank sender detection, admin confirmation, monitoring, and balance from the latest SMS. |
| R-020 | One sub-section of Accounting must be Other Assets, where other assets can be registered, for example cash, US dollar, and gold. Cryptocurrency must also be addable. | Planned | 2026-12-01 | Owner's examples: cash, dollar, gold, and crypto. The owner left the sectioning to the assistant for now. |
| R-021 | The Dashboard must show general overview items and shortcuts. | Planned | 2026-12-01 | The exact overview items and shortcuts are not defined yet. |
| R-022 | The Dashboard must have charts. | Planned | 2026-12-01 | Owner's words: every chart that is needed. The exact charts are to be decided during the build. |
| R-023 | The app must have a separate Notebook section, outside Accounting, to manage email profiles and their associated credentials for different services and projects. | Planned | 2026-12-01 | The detailed profile and credential model is defined by R-053; the displayed section labels are defined by R-051. |
| R-053 | Notebook must use email-only profiles. Each profile contains one required email address, an optional email password, an optional description, and any number of Credentials. Each Credential contains only a title and a value; duplicate titles are allowed. The user can choose a preset title or enter a custom title. The preset catalog must support adding, renaming, and removing presets; catalog edits must never rename or delete already-saved Credentials. Initial presets must cover GitHub (PAT, SSH Private Key), Supabase (Publishable/Anon Key, Secret/Service Role Key, Database Password, Access Token, Project URL), Vercel (Access Token, Project ID, Team ID), Netlify (Personal Access Token, Site ID, Team ID), OpenRouter (API Key), and a generic AI Provider API Key. | Done | 2026-12-02 | The owner approved this exact model. A profile is for one email only; the email password and profile description are optional. Credential notes/extra fields are intentionally excluded. Implemented in v0.3.0: email-profile store, profile list and detail screens, editable preset catalog (seeded titles deduplicated across groups), duplicate-normalized-email prevention, and full unit/widget test coverage. Waiting for the owner's review before Verified. |
| R-054 | Notebook secrets, including email passwords and Credential values, must be protected at rest with an appropriate secure encryption/key-storage design for Android and Windows, masked by default in the UI, and revealed only on explicit request. Existing Notebook data must not be silently deleted or overwritten during the model change; provide a safe backup/export or migration path before replacing the old data model. | Done | 2026-12-02 | UI masking alone is not encryption. Implemented in v0.3.0 (D-027): secrets live only in flutter_secure_storage (Android Keystore-backed encryption, Windows Credential Manager/DPAPI-protected storage), the JSON structure store never holds secret values, secrets are masked by default with one-at-a-time reveal and copy-without-reveal, and re-masking runs on app lock, background, and navigation. Migration is verified step by step (verbatim backup, secret write and read-back, structure reload and count check) and aborts with legacy data untouched on any failure. Waiting for the owner's review before Verified. |
| R-024 | The app must have both PIN lock and fingerprint lock for security. | Done | 2026-12-01 | Fingerprint is implemented natively on Android (BiometricPrompt, D-029) with the PIN as fallback and lifecycle re-lock; Windows stays PIN-only because the local_auth Windows plugin does not compile (D-018) — documented limitation, the UI never offers fingerprint there. |
| R-025 | The app data must be stored offline on the device. | Planned | 2026-12-01 | The app must work without internet. |
| R-026 | The app data must also be stored through a service, so the same data is available on Android and on Windows. | Done | 2026-12-01 | Supabase sync implemented (D-030): schema + RLS live on the project, offline-first engine with LWW + tombstones, auth screen and status UI, Notebook secret values never leave the device. End-to-end device-to-device verification is the owner's manual step (`MANUAL_DEVICE_TESTING.md`). |
| R-032 | A bank account balance must not be editable anywhere and must never change by hand. The balance shown on the card is calculated from the ledger, the sum of the registered documents of that account, and the only way it changes is a bank SMS and the automatic transaction it creates. There must be no form, button, or API to set the balance directly. | Done | 2026-12-01 | Refines R-016. Hardened 2026-12-02: a failed save never marks an SMS processed, deterministic document ids make retries idempotent, and stale messages are skipped. |
| R-033 | A bank account must be created only through SMS detection. There must be no manual "new account" button. When the admin confirms a bank sender, the account is created automatically. | In progress | 2026-12-01 | SMS reading built and tested locally on 2026-12-01; not yet tested on a real phone. |
| R-034 | The account name must come from the bank name identified from the SMS text, and the account number must be filled from the SMS messages of that bank, not entered by hand. The admin is not asked for the account holder name. | In progress | 2026-12-01 | SMS reading built and tested locally on 2026-12-01; not yet tested on a real phone. |
| R-035 | When a bank account is created, a matching account must also be created in the ledger chart of accounts, so every transaction of that account has an accounting document. | In progress | 2026-12-01 | SMS reading built and tested locally on 2026-12-01; not yet tested on a real phone. |
| R-036 | A bank account must not be created twice. If an account already exists for that bank and that account number or clue, confirming again must link to the same account, and no second account is created. One bank can have several accounts, if the account number or clue differs. | In progress | 2026-12-01 | SMS reading built and tested locally on 2026-12-01; not yet tested on a real phone. |
| R-037 | When a bank account is created, its opening balance is the newest stated balance in the SMS messages. Older transactions are never recorded, and newer transactions are added automatically on top of it. If the stated bank balance differs from the ledger, the bank balance wins and the difference is corrected with an automatic adjustment document. The admin never reconciles it by hand. | Done | 2026-12-01 | Refines R-016. Rial-denominated messages are converted to Toman at parse time (ambiguous messages stay Toman) so no 10x balance can appear; a late-arriving older message cannot drag the balance back. |
| R-038 | An IBAN must be exactly "IR" followed by 24 digits. An incomplete or badly formatted IBAN must be rejected on edit and must not be saved. | Planned | 2026-12-01 | |
| R-039 | The history of each bank account must be read from the ledger documents connected to that account, on a separate history page for each account. There is no second source for transactions; what the card and the history show is the output of the same registered documents. | In progress | 2026-12-01 | SMS reading built and tested locally on 2026-12-01; not yet tested on a real phone. |

## 5. General rules and constraints

| ID | Requirement | Status | Date | Notes |
|---|---|---|---|---|
| R-000 | All project documents and code must be in English only. | Verified | 2026-12-01 | Applies to all files |
| R-007 | Chat with the owner in Persian, but write everything in the project files in English only. | Planned | 2026-12-01 | From the starter kit. |
| R-008 | Store the project on GitHub, on the main branch. The owner will provide a GitHub token for full access. | In progress | 2026-12-01 | Repository 001vcproject/Locket was created fresh on 2026-12-01, after the old repositories were deleted at the owner's request. The token was provided through the secure vault. |
| R-009 | Do not write any project code until the owner approves the documentation and the first build step. | Planned | 2026-12-01 | From the starter kit. The owner approved starting to build on 2026-12-01, and the first build step (create the Flutter project) is in progress. |

---

## Change log

Every change of mind goes here, newest first, like this:
`YYYY-MM-DD: R-XXX (old request) replaced by R-YYY (new request). Reason: ...`

- 2026-12-01: Corrected the previously recorded English label for the third section; the requested labels are `دفترچه` (Persian) and `Notebook` (English), recorded in R-051.
- 2026-12-01: The owner said the current UI/UX is inadequate; R-050 is back in progress and a full app-wide redesign is recorded in R-052.
- 2026-12-02: R-053 and R-054 implemented and marked Done: the email-profile Notebook model, the editable preset catalog, encrypted secret storage through flutter_secure_storage (D-027), and the verified legacy migration with abort-on-failure safety. Tests added for the model, presets, masking, secret boundaries, and migration. The owner approved the v0.3.0 release as part of the implementation task.
- 2026-12-02: Added R-053 and R-054 after owner approval: email-only Notebook profiles, title/value Credentials, editable preset catalog, service-specific initial presets, encrypted secret storage, and safe legacy-data migration.
- 2026-12-01: R-050, R-051 and R-052 marked Done after the full redesign was implemented and tested; awaiting the owner's review (only the owner sets Verified).

## Open questions for the owner

Things the assistant isn't sure about and needs to ask me before recording or building.

- What are the must-have features of the accounting app? (R-006)
- Is "Locket" the correct project name, or should it be a different name?
- What are the other sub-sections of Accounting, besides Bank Accounts and Other Assets? (R-018, R-019, R-020)
- Which general items and which shortcuts should the Dashboard show? (R-017, R-021)
- Which charts should the Dashboard show? (R-022)
- How should the selected secure-storage and encryption design for Notebook be implemented and verified? (R-054)
