# REQUIREMENTS.md: Everything the owner has asked for

This is the owner's permanent request book. Everything requested goes here: scope, structure, appearance, behavior, rules, and every later change. It is the single source of truth for "what does the owner want?". It is written in English only. If the owner speaks another language, their meaning is translated into clear English when recorded.

Last updated: 2026-12-23

---

## How to edit this file

1. **Write it down first, build second.** Record each new request here before starting work.
2. **Summarize, don't reinterpret.** Keep the owner's meaning, be brief but complete, and ask if unsure.
3. **Never delete a row.** If the owner changes their mind, set the old row to `Superseded` (with the new ID) or `Cancelled` and add a new row. Delete a row only if the owner clearly says "delete it".
4. **IDs are permanent.** Use `R-001`, `R-002`, ... Never reuse or renumber them.
5. **Point out conflicts** with existing requirements and ask which one wins.
6. **Define acceptance checks.** Say briefly how we will verify the requirement actually works.
7. **Only the owner can set `Verified`.**

## Status values

| Status | Meaning |
|---|---|
| `Planned` | Written down, work not started |
| `In progress` | Work has started |
| `Done` | Built and verified locally with evidence, waiting for owner to check |
| `Verified` | The owner confirmed it is correct |
| `Cancelled` | The owner no longer wants it |
| `Superseded` | Replaced by a newer requirement (name the new ID) |

> **Tip for larger features:** When scope is big or unclear, create a focused PRD using `docs/templates/PRD.md` (save under `docs/specs/<feature>.prd.md`) and link it in the `Notes` column below.

---

## 1. Goal and scope

| ID | Requirement | Status | Date | Acceptance check | Notes |
|---|---|---|---|---|---|
| R-001 | The project is named Locket. It is built primarily for the owner; sharing it with other people later is possible but not decided. | Planned | 2026-12-23 | Project documents and app identity use the name Locket | Audience decision may change later |
| R-009 | Locket is a multi-purpose app with three initial modules: Accounting, Notebook, and Vault. More modules may be added later. | Planned | 2026-12-23 | The three modules exist and are reachable from the app home; unapproved future modules are not built | Design should allow adding modules later |

## 2. Structure and architecture

| ID | Requirement | Status | Date | Acceptance check | Notes |
|---|---|---|---|---|---|
| R-002 | Mobile is the primary focus; a desktop version is also wanted. Target platforms are Android and Windows. | Planned | 2026-12-23 | App runs on Android and Windows; layouts are designed mobile-first | |
| R-005 | Development happens locally first. Pushing to a GitHub repository happens later, when the owner asks. | Done | 2026-12-23 | No remote push occurs before the owner requests it | Owner requested the initial push on 2026-12-23 (R-059); private repo 001vcproject/locket |
| R-006 | The app must work offline. As soon as it comes online, data is sent to Supabase so the desktop version can update itself (and vice versa). | Planned | 2026-12-23 | Changes made offline appear on the other platform after reconnecting | Conflict rules defined by R-048 |
| R-007 | The app is built with Dart and Flutter. | Planned | 2026-12-23 | Project is a Flutter project written in Dart | |
| R-008 | Work proceeds in phases: planning first, then a prototype, and only after the owner's final approval of the prototype does application development begin. | Done | 2026-12-23 | No application code is written before the owner's recorded prototype approval | Phase gate |
| R-018 | Users must register with email and password to use the app. Each user has their own account and sees only their own data. | Planned | 2026-12-23 | A new user can register and sign in; one user cannot access another user's data | Supabase Auth; invite-only with email verification and reset (R-039) |
| R-019 | After registration, entering the app on a device requires a PIN whose length the user chooses (4 or 6 digits), and fingerprint unlock is enabled where the device supports it. | Planned | 2026-12-23 | Opening the app asks for PIN or fingerprint before showing data | User chooses PIN length (4 or 6 digits); PIN/biometrics are a per-device app lock, not a replacement for the account password |
| R-020 | All data is stored on Supabase and synchronized in real time while online. On another device, after signing in, the app fetches the data from Supabase and updates itself. | Planned | 2026-12-23 | A change on one signed-in device appears on another signed-in device without manual refresh | Combines with R-006: offline changes queue locally and sync as soon as the device is online |

## 3. Appearance and user interface

| ID | Requirement | Status | Date | Acceptance check | Notes |
|---|---|---|---|---|---|
| R-003 | The app's user-facing text is entirely standard Persian (fa-IR), right-to-left. | Planned | 2026-12-23 | All visible screens are Persian and RTL, checked against `docs/templates/PERSIAN_RTL.md` section 9 | Exception to R-000 for user-facing text only |
| R-004 | Only a light/default theme. No dark theme and no light/dark theme switcher. | Planned | 2026-12-23 | App always renders in the light theme; no theme setting exists | |

## 4. Features and behavior

| ID | Requirement | Status | Date | Acceptance check | Notes |
|---|---|---|---|---|---|
| R-010 | Accounting: inspect SMS senders on the owner's phone, identify bank senders, and only after the owner's approval track that bank account and its transactions. | Planned | 2026-12-23 | A bank sender is proposed, the owner approves it, and only then is the account tracked | Android reads SMS; Windows receives data via sync |
| R-011 | Accounting: every incoming and outgoing amount is tracked in real time from bank SMS; the account balance goes up and down accordingly and everything is recorded. | Planned | 2026-12-23 | A new bank SMS creates a transaction and updates the balance without manual entry | Duplicate/missed handling: R-041 to R-043 |
| R-012 | Accounting: the owner can record a reason/note for each transaction so it is clear later why money came in or went out. | Planned | 2026-12-23 | A reason can be added to and read back from any transaction | |
| R-013 | Accounting must be smart; its detailed behavior will be designed with the owner before building. | Planned | 2026-12-23 | Accounting design is reviewed and approved by the owner before implementation | Details intentionally not fixed yet |
| R-014 | Notebook: a Google Keep-like notebook for quickly saving whatever comes to mind; content syncs to cloud storage and is visible on all of the owner's devices. | Planned | 2026-12-23 | A note saved on one device appears on the other devices after sync | Text and checklists only for now (R-033) |
| R-015 | Notebook must be smart and include to-do lists, reminders, and management of debts, installments, and checks. | Planned | 2026-12-23 | Each item type can be created, tracked, and reminded about | Owner wants a brainstorming session on details |
| R-016 | Debts, installments, and checks in the Notebook connect to Accounting transactions to make the app smarter. | Planned | 2026-12-23 | A due debt/installment/check can be matched to its bank transaction | Confirmation-only linking with near-amount suggestions (R-035) |
| R-017 | Vault: a professional, personalized, complete password manager storing passwords, TOTP secrets/codes, and tokens for various services. | Planned | 2026-12-23 | Password, TOTP, and token entries can be stored, retrieved, and used | No separate lock (R-037); device-side encryption (R-040); data is highly sensitive |
| R-021 | Senders the user rejects (including wrongly detected ones) are kept in a separate section so the user can reconsider and approve them later. | Planned | 2026-12-23 | A rejected sender appears in the rejected section and can be approved from there | |
| R-022 | Accounting always considers the last 5 bank SMS together: it checks their dates/times and order, analyzes discrepancies, and records the final balance only after it is confident. Then it asks the user to add reasons to transactions if needed. | Planned | 2026-12-23 | Out-of-order SMS within the last 5 are reconciled by timestamp and balance chain before the final balance is recorded | Unresolved discrepancy goes to review, never guessed |
| R-023 | Reasons can be predefined (for example fee, daily shopping, bill payment, installment payment) and can link to related Notebook items, such as an installment; other items can connect the same way. | Planned | 2026-12-23 | Choosing the installment reason links the transaction to the matching Notebook installment | Category list and suggestion rules approved (R-032) |
| R-024 | Smart reason/category suggestions: the app learns from past choices for similar transactions and proposes reason/category for user confirmation. | Planned | 2026-12-23 | A similar new transaction shows a suggested reason/category the user can accept or change | Owner approved this proposal |
| R-025 | Transfers between the user's own tracked accounts are detected and marked as internal transfers, not counted as income plus expense. | Planned | 2026-12-23 | A matched out/in pair across own accounts is shown as one internal transfer | Owner approved this proposal |
| R-026 | On first setup, import bank SMS from the last 3 months. | Planned | 2026-12-23 | Approved senders' transactions from the past 3 months appear after setup | |
| R-027 | Accounting is based only on bank SMS. No manual transactions and no cash accounts. | Planned | 2026-12-23 | No manual-entry or cash-account feature exists | |
| R-028 | After each transaction is recorded, a silent notification arrives; tapping it whenever the user wishes opens reason entry for that transaction. | Planned | 2026-12-23 | Notification makes no sound; tapping it opens that transaction's reason entry | |
| R-029 | Monthly reports use Jalali months; times use Iran time (Asia/Tehran). Money inside the app is Toman only; bank SMS amounts in Rial are converted to Toman. | Planned | 2026-12-23 | A Rial SMS amount displays in Toman; monthly report boundaries follow the Jalali calendar in Asia/Tehran | Exact storage keeps Rial precision internally; display is Toman only |
| R-030 | The merchant name and amount in a dynamic-password (OTP) purchase SMS may be used locally to enrich the matching transaction's category/reason suggestion. The code itself is never stored or synced. | Planned | 2026-12-23 | A purchase matched to its OTP message shows the merchant name as a suggestion; no code exists anywhere in stored data | Owner approved |
| R-031 | Toman display drops the final Rial digit (truncation): for example 1,234 Rials displays as 123 Toman. Internal values stay exact in Rials. | Planned | 2026-12-23 | Displayed Toman equals the Rial amount with its last digit removed | Applies to amounts and balances |
| R-032 | Default Accounting categories are the approved income, expense, and neutral lists in the Accounting PRD Appendix B, with automatic suggestion rules seeded from SMS type, channel, description, and merchant; the owner can add, rename, or hide categories without losing history. | Planned | 2026-12-23 | New transactions offer the approved categories and seeded suggestions | Owner approved the list as proposed |
| R-033 | Notebook notes are text and checklists for now; image, voice, and file attachments are deferred. | Planned | 2026-12-23 | Notes can be created and edited as text/checklists on all devices | Owner: text only for now |
| R-034 | Reminders are broad, not only financial: birthdays, appointments/meetings, wedding anniversaries, death anniversaries/memorials, and other dated life events, with yearly Jalali recurrence and advance notice. | Planned | 2026-12-23 | A yearly birthday reminder fires with the chosen advance notice | More reminder types proposed in Notebook PRD |
| R-035 | Linking an Accounting transaction to a Notebook financial item always requires owner confirmation; the app suggests the link when the amount is close to an installment, check, or debt amount. | Planned | 2026-12-23 | No link is created without confirmation; near-amount matches are suggested | Never auto-link |
| R-036 | Notebook organization is minimal: no labels or colors by default; pin, archive, search, and simple type filters only. | Planned | 2026-12-23 | Notes are findable by search and type filter without label management | Owner prefers minimal design |
| R-037 | The Vault has no separate lock or extra password prompt beyond app entry with PIN/fingerprint, and all Vault contents are accessible on every device after sign-in. | Planned | 2026-12-23 | Opening the Vault after app entry needs no further prompt; items appear on other devices | Encryption model still to decide; see Vault PRD |
| R-038 | No additional device-side encryption: data is stored readable on Supabase, protected by account sign-in and per-user row-level security, for simplicity and full recoverability. | Superseded by R-040 | 2026-12-23 | Forgotten account password can be reset by email without data loss | Owner chose this over device-side encryption after the trade-off was explained |
| R-039 | Registration is invite-only: only people the owner invites can create an account. Email verification at registration and email password reset are enabled. | Planned | 2026-12-23 | An uninvited email cannot register; an invited email can, after verification | Can be opened later if the app goes public |
| R-040 | Device-side encryption for all three modules (Accounting, Notebook, Vault): data is encrypted on the device before sync, with a key derived from the account password and no extra prompt in daily use; Supabase only holds unreadable data. A one-time recovery key is issued at setup for the forgotten-password case. | Planned | 2026-12-23 | Server-side data is unreadable without the account password or recovery key; a new device unlocks after sign-in, then PIN/fingerprint locally | Owner reversed R-038 on 2026-12-23, chose encryption for all modules, and required it to be low-friction: no extra daily steps, recovery key only at setup |
| R-041 | System balance adjustment: when a balance discrepancy cannot be resolved from SMS, the app computes the difference itself and, only after owner confirmation, records a neutral adjustment transaction. The owner never types an amount, so SMS-only accounting (R-027) is preserved. | Planned | 2026-12-23 | A missing-SMS gap can be closed by confirming the computed adjustment; no manual amount entry exists | From external AI reviews, approved 2026-12-23 |
| R-042 | Variable SMS reconciliation window: at least the last 5 SMS, expanding automatically back to the last certain balance; the 3-month initial import reconciles the full history per account. Time authority order: balance chain, then in-text date/time, then arrival time. | Planned | 2026-12-23 | A late SMS outside the last 5 still reconciles; import of hundreds of SMS closes the chain | Refines R-022 and R-026 |
| R-043 | Mandatory catch-up SMS scan on app open, with a stable SMS fingerprint (sender, text, time, resulting balance) and server-side uniqueness, so reinstall or a second phone never duplicates transactions. | Planned | 2026-12-23 | SMS missed while the app was killed appear after reopening, exactly once | Background delivery is best-effort on Android |
| R-044 | Encrypted local storage on phone and Windows; PIN/fingerprint unlocks a device key (Android Keystore / Windows Hello-DPAPI); forgotten PIN is recovered by signing in again with the account password; increasing delay on failed attempts and sign-out with local wipe after 10 failures; auto-lock after 2 minutes idle; OS auto-backup excluded; no amounts on lock-screen notifications. | Planned | 2026-12-23 | Local files are unreadable without unlock; 10 wrong PINs sign out and wipe local data | Complements R-040 |
| R-045 | Report totals are computed from exact Rial values and converted to Toman only for display, with a short in-app explanation of possible small differences from summing displayed rows. | Planned | 2026-12-23 | Monthly total equals exact-Rial sum converted once | Refines R-029 and R-031 |
| R-046 | Notebook financial items can be settled outside SMS (cash or untracked account) as settled-without-bank-link, without touching bank balances. | Planned | 2026-12-23 | A cash-paid installment closes in Notebook with no Accounting entry | Preserves R-027 |
| R-047 | Only a masked account-number tail is stored for routing; full account numbers are never synced. Raw SMS text stays on the phone only and is never sent to Supabase; discrepancy review needing raw text happens on the phone. | Planned | 2026-12-23 | Server data contains no full account numbers and no raw SMS | Privacy proposals approved 2026-12-23 |
| R-048 | Backup/export of user data, and a sync-ready data design from the start (client-generated UUIDs, user_id, server timestamps, soft delete, idempotent offline queue, defined conflict rules). | Planned | 2026-12-23 | Export restores data; offline edits on two devices merge without duplicates | Free-tier Supabase has no automatic backups |
| R-049 | Small technical spikes alongside the prototype: SMS parser tested on the sanitized samples, and background SMS/notification behavior tested on the owner's real phone. Prototype focuses on daily flows plus discrepancy and unknown-sender screens. | Planned | 2026-12-23 | Spike results recorded in STATUS.md before app build | Supabase access from Iran already tested by owner 2026-12-23 |
| R-050 | Design system: modern iPhone-like Liquid Glass look with soft spring motion, minimal, light theme only, implementable in Flutter on Android and Windows; glass for navigation/floating controls, opaque readable content. Spec in docs/design/DESIGN_SYSTEM.md with tokens in docs/design/tokens.dart. | In progress | 2026-12-23 | Prototype screens follow the spec; tokens compile under dart analyze once Flutter is installed | Designed by Claude at owner request, reviewed by Alder; money-format rule corrected to R-031 truncation, integer toman only, no decimals |
| R-051 | Bank cards look like real bank cards (owner sample 2026-12-23): white card, bank-color gradient frame, bank name/logo, account type, grouped full card number (not masked; eye toggle can hide it), account number, footer with integer-toman balance, last-update time and refresh; eye hides/shows amounts. One card expanded by default, others collapsed; tapping a collapsed card expands it and collapses the rest (accordion, one open at a time). Main tab screens do not repeat the section name as a large title. | In progress | 2026-12-23 | Prototype Accounts screen behaves as an accordion with polished UI/UX | Owner feedback during prototype review |
| R-052 | Final Flutter app bundles the icon/logo of every Iranian bank (and digital branches such as Blu and Dima) so bank cards show the real bank logo and brand color. | Planned | 2026-12-23 | Every supported bank card renders its official logo asset offline | Requested 2026-12-23 for the final app, not only the prototype; check logo usage rights before any public release |
| R-053 | Every account gets a user profile created at registration: display name, email, avatar (initials/photo), and account info; profile is viewable/editable in the app. | In progress | 2026-12-23 | New account shows its profile; name/avatar edits persist and sync | Requested 2026-12-23 during prototype review |
| R-054 | Home layout: profile (avatar + name) top-right, search and notifications icons top-left, total balance directly below the header, then the sections that need attention (pending decisions, upcoming reminders, recent transactions, monthly summary). Global search covers transactions, notes, reminders and vault items; notifications center lists app alerts (discrepancies, unknown senders, due reminders). | In progress | 2026-12-23 | Prototype Home matches this layout; search and notifications open working screens | Requested 2026-12-23; extra Home sections proposed by Alder |
| R-055 | Bottom navigation has five tabs: Home, Accounts, Notebook, Vault, and More (بیشتر). More holds profile, settings, notifications, search, monthly report, SMS senders, reminders, debts/checks, backup/export, recovery key, lock and sign-out. Settings is reached from More/Profile, not from Home. | In progress | 2026-12-23 | Prototype tab bar and More screen work as described | Requested 2026-12-23 during prototype review |

| R-056 | The interactive prototype is rebuilt using the owner-provided complete Liquid Glass redesign (`prototype-redesign/`, React/Vite source) as its visual and interaction basis, while keeping all previously approved Locket behavior and screens (R-051 to R-055). | In progress | 2026-12-23 | Prototype screens visibly follow the redesign basis and the approved flows still work with sample data | Owner instruction 2026-12-23: use the redesign as the basis |

| R-057 | The interactive prototype is presented at real phone dimensions (a typical modern phone viewport, about 390x844 CSS px), scaled down proportionally only when the viewing window is smaller, never stretched. On an actual phone it fills the screen. | In progress | 2026-12-23 | On desktop the phone frame measures about 390x844 CSS px (or proportionally scaled to fit height) with correct aspect ratio | Owner feedback during prototype review |

| R-058 | The prototype preview is redesigned using both owner-provided external redesign candidates in `redesign-candidates/` (liquid-glass: self-contained interactive HTML, 23 screens; premium: React prototype, 28 screens), synthesizing the best of both while keeping all approved Locket behavior. | In progress | 2026-12-23 | Updated preview visibly follows the candidates' design systems and all approved flows still work at 390x844 | Owner instruction 2026-12-23 |

| R-059 | Owner approved starting the real application build and the initial push to the private GitHub repository (2026-12-23), after the prototype audit. Supabase project Locket already created (eu-central-1). Build proceeds in small verified steps: Flutter scaffold (Android + Windows), Persian RTL light-only shell with five tabs, then module features. | In progress | 2026-12-23 | Flutter app scaffold analyzes and tests pass; initial commit pushed to private repo 001vcproject/locket and verified by readback | Satisfies the R-008 phase gate and the R-005 push condition |

| R-060 | Owner asked for complete end-to-end phasing of the whole project, broken into small steps: every phase split into small numbered steps, each step one sitting with a clear done-check and an owner report/checkpoint after each step. ROADMAP.md is the canonical phase/step list; current step is marked there and in STATUS.md. | In progress | 2026-12-24 | ROADMAP.md lists all phases to release with small numbered steps, done-checks and owner checkpoints; current step marked | Owner instruction 2026-12-24: phase everything, small small steps |

| R-061 | Owner final goal: build the complete app end to end following project rules (AGENTS.md / starter kit), phase by phase and small step by small step, and finally publish the Android arm64-v8a release build in GitHub Releases of the private repo. Release signing keystore is created/stored only with owner approval and never committed. | Planned | 2026-12-24 | GitHub Release exists with a verified arm64-v8a APK asset; signing secrets absent from repo | Owner instruction 2026-12-24 |

| R-062 | Owner conditional instruction (2026-12-24): if a billing problem blocks progress anywhere (e.g. GitHub Actions on the private repo), make the project repository public and continue; otherwise keep it private. Secrets and private SMS samples must never be in the repository regardless of visibility, and a secret scan must pass before any visibility change. | In progress | 2026-12-24 | On a real billing blocker: secret scan clean, repo visibility changed to public and verified by API readback, work continues; no secrets/private samples in repo | Owner instruction 2026-12-24; billing blocker occurred in step 3.6 (Actions run not started: account payments/spending limit). Supersedes the private-repo wording in R-059/R-061 only under this condition |

| R-063 | Owner instruction (2026-12-24): after the first built version, the assistant audits it itself with screenshots of all current screens (lock, home, accounts, notebook, vault, more, settings, gallery) at about 390x844, checks RTL/clipping/overlap/tab bar/contrast/Persian text against the design system and prototype, fixes defects found, re-runs analyze/test, rebuilds the APK if fixes changed the app, and delivers screenshots plus a zip. | In progress | 2026-12-24 | Screenshot set + zip delivered; defects found are fixed or honestly reported; analyze/test pass; method and unverified items stated | Owner instruction 2026-12-24 |

| R-064 | Owner installed the first APK on his real phone (step 3.6 checkpoint confirmed, 2026-12-24) and reported the app does not resemble the approved prototype. The shell must be brought to prototype design fidelity: ambient gradient background, visible glass surfaces, hero balance like the prototype, colored bank cards resembling real bank cards, tinted icon chips, refined type/spacing, floating glass tab bar. | Done | 2026-12-24 | Before/after screenshots at 390x844 visually match prototype home/accounts/notebook/more/lock character; tests pass; rebuilt arm64 APK delivered | Owner feedback with phone screenshots 2026-12-24 |

| R-065 | Owner instruction (2026-12-24): apply the newly installed design skills (Hallmark, Unslop, Hairline, 21st, Astryx) to fix the project. Applicable here: Unslop audit/fix of AI-slop tells (incl. its RTL reference) and Hallmark audit gates, subordinate to Locket rules and approved prototype decisions (Persian RTL, light only, Liquid Glass mesh/glass, colored bank cards). Astryx is React-only, so it is skipped for this Flutter app; 21st sign-in completed 2026-12-24 (free plan, limited daily unlocks) and may be used for inspiration only, never spending an unlock without asking the owner which component to open; Hairline only if genuinely useful. | Done | 2026-12-24 | All screens audited with Unslop signs + Hallmark gates; defensible fixes applied with before/after screenshots at 390x844; analyze/tests pass; secret scan clean; rebuilt arm64 APK delivered; skipped skills/findings explained | Owner instruction 2026-12-24 (main chat, relayed to P-Locket) |

| R-066 | Owner instruction (2026-12-24): after the design-skills pass, publish a new Locket version in GitHub Releases containing ONLY (1) Android arm64-v8a APK with the version in the file name, installed app name stays Locket, installing/upgrading over the old version easily, and (2) a single-file portable Windows build named Locket (Locket.exe). Signing must be stable so future versions upgrade in place; the keystore is never committed (GitHub Actions secret + private backup outside the repo). Note: past CI debug APKs each had a different ephemeral debug certificate (verified), so the first stable-signed release cannot upgrade over the installed debug build; one final uninstall/reinstall is unavoidable, after which upgrades are smooth. | Done | 2026-12-24 | GitHub Release exists with exactly two assets (Locket-vX.Y.Z-arm64-v8a.apk, Locket.exe); APK label Locket, arm64-v8a only, stable release certificate, versionCode above the installed build; assets verified by API readback | Owner instruction 2026-12-24; signing approval implied by the easy-upgrade requirement and R-061 |

| R-067 | Owner sent a screen recording of v1.0.1 on his Xiaomi 12T (2026-12-24) and asked to see/fix its defects. Frame audit + prototype comparison found: notifications and transactions (and other main-UI rows) open wrench placeholder pages; page transitions ghost/overlap because routes are transparent over the ambient background; bank-card eye/refresh/settings buttons are dead; header date is hardcoded sample text instead of the current Jalali date; card numbers use Persian digits (prototype: Latin); the تومان unit is the same size as the amount (prototype: smaller); accounts screen has large dead empty space; Settings shows stale version 1.0.0. Fix all, replace placeholders reachable from the main UI with prototype-like sample screens (fake data), make card buttons work, then publish Release v1.0.2 with exactly Locket-v1.0.2-arm64-v8a.apk + Locket.exe, same stable signing, upgrading over v1.0.1. | Done | 2026-12-24 | No wrench placeholder reachable from main UI; transitions opaque; card buttons act; dynamic Jalali date; Latin card digits; smaller unit; before/after screenshots 390x844; analyze/tests pass; secret scan clean; Release v1.0.2 read back with exactly two assets, same certificate as v1.0.1, versionCode higher | Owner video 2026-12-24: «ایراداتشو ببین» |

| R-068 | Owner instruction (2026-12-24): full self-audit of v1.0.2 by driving EVERY reachable screen/state (lock PIN, five tabs, notifications, search, profile, monthly report, each bank card expanded, transactions + detail + filters, card settings sheet, notebook items/forms, reminders, debts/checks, vault items/copy/TOTP, More rows, Settings all groups scrolled, gallery, sheets/dialogs, creation forms, empty/error states) at 390x844 with animation frames, assembled into an MP4 tour video delivered to the owner; audit the frames, fix defects found, and if fixes are made publish Release v1.0.3 (exactly Locket-v1.0.3-arm64-v8a.apk + Locket.exe, same stable signing, upgrades over v1.0.2) and re-record the final tour. Rendered frames, not a real device; say so honestly. | Done | 2026-12-24 | Tour MP4 covers every reachable screen/state; defect list with before/after screenshots; analyze/tests pass; secret scan clean; if fixes, Release v1.0.3 read back with exactly two assets and same certificate | Owner instruction 2026-12-24: open every screen and audit, with video |

| R-069 | Owner instruction (2026-12-24 20:26 Tehran): start Phase 4, then carry every roadmap step one by one through the final phase (10), reporting after each step and pausing only at owner checkpoints (real-phone fingerprint/SMS permission, real-data go/no-go, public-release decision). After each phase completes, run an audit of that phase and fix findings before starting the next phase. | In progress | 2026-12-24 | Steps executed sequentially with per-step reports; phase-end audit recorded before each next phase | Owner: start Phase 4; carry steps one by one to the final phase; audit after each phase |
| R-070 | Owner instruction (2026-12-24 20:28 Tehran): the final app must have special, chic iOS-style animations (springy, fluid, deliberate micro-interactions in the iOS character), applied across navigation, cards, sheets, lock and list changes, while respecting reduce-motion settings. Recorded now; implementation is design polish work (phase 10, with animation touches allowed in earlier steps only where they do not expand step scope). | Planned | 2026-12-24 | Final app animation pass audited with recorded frames/video; reduce-motion still honored; owner review on real phone | Owner: final app should have special chic iOS-style animations |

## 5. General rules and constraints

| ID | Requirement | Status | Date | Acceptance check | Notes |
|---|---|---|---|---|---|
| R-000 | All project documents and code must be in English only. | Verified | 2026-12-23 | All project files reviewed; no mixed languages | User-facing Persian text is the recorded exception (R-003) |

## 6. Out of scope (non-goals)

Things explicitly NOT part of this project right now, so assistants do not build them by accident.

- Dark theme and any light/dark theme switching (R-004).
- Application code before prototype approval (R-008; approval given 2026-12-23, R-059).
- Pushing to GitHub before the owner asks (R-005; initial push requested 2026-12-23, R-059).
- Manual transactions and cash accounts in Accounting (R-027).

---

## Change log

Every change of mind goes here, newest first, like this:
`YYYY-MM-DD: R-XXX (old request) replaced by R-YYY (new request). Reason: ...`

- 2026-12-24: R-059/R-061 private-repository condition amended by R-062: make the repo public only if a billing problem blocks progress. Reason: GitHub Actions run for step 3.6 was not started due to account payments/spending limit.
- 2026-12-23: R-038 (no additional device-side encryption) replaced by R-040 (device-side encryption for all modules). Reason: owner reconsidered after the trade-off was explained; required it to stay low-friction.

## Open questions for the owner

Things the assistant isn't sure about and needs to ask before recording or building.

- Accounting reports beyond the monthly Jalali report (deferred to prototype review).
- Deferred by owner choice: lunar/Gregorian reminder calendars, note attachments, and any public release beyond invite-only registration.
