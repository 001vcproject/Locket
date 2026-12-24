# STATUS.md: Where the project is right now

This is the live snapshot of the project. Anyone who reads it -- human or AI -- should immediately understand what works (with evidence), what failed (do not retry), what was intentionally removed (do not recreate), and the exact next step. Update this file at the end of every work session. Written in English only.

Last updated: 2026-12-24
Updated by: Nox (restored and reconciled from the owner-provided project zip, chat transcript, and SMS samples)

---

## In one line

"Owner approved the build start (R-059). Flutter 3.50.4 scaffold (Android + Windows) with Persian RTL light-only five-tab shell analyzes clean and all 4 tests pass; initial push to private repo 001vcproject/locket."

## Current phase

Phase 3: Application foundation (see ROADMAP.md). Planning and prototype phases are complete.

## Done (what worked, with evidence)

List only items confirmed working. State HOW you know (test passed, command output, browser check, owner confirmation). Move unverified items to "In progress" or "What has NOT been tried yet".

- Project documentation system created locally from the owner's starter kit and filled with the first confirmed requirements (R-000 to R-008). Evidence: files exist in the local project folder on 2026-12-23.
- Planning decisions completed for all three modules: Accounting (R-010 to R-032), Notebook (R-033 to R-036), Vault (R-037), invite-only registration (R-039), and low-friction device-side encryption for all modules (R-040, superseding R-038). Evidence: REQUIREMENTS.md and the module PRDs in `docs/specs/`.
- 21 owner-provided bank SMS screenshots (Blu, Melli, Tejarat, Sepah, Refah, Mellat, Dima) were analyzed and recorded as sanitized templates only (no real account numbers, amounts, or codes) in the Accounting PRD. Evidence: PRD Appendix A. The original images are private, stored outside this project folder, and must never be committed or pushed.
- Three external AI reviews of the planning summary were received and reconciled; the owner approved the adopted fixes as R-041 to R-049 and confirmed Supabase is reachable from Iran on his network. Evidence: REQUIREMENTS.md; owner confirmation in chat on 2026-12-23.
- Design system recorded (R-050): modern iPhone-like Liquid Glass, light theme only, glass for navigation/floating controls and opaque readable content. Evidence: `docs/design/DESIGN_SYSTEM.md` and `docs/design/tokens.dart`. The Dart tokens have not been compiled yet (Flutter is not installed).
- A clickable Persian RTL sample-data prototype was built following the design system (no real SMS, Supabase, or auth), then audited across its screens and iterated with the owner: real-looking accordion bank cards with full card number (R-051), profile, new Home layout with quick actions and monthly summary (R-053, R-054), a More tab holding full grouped Settings (R-055), and no repeated section titles. Evidence: owner review rounds in chat on 2026-12-23 and 23 screenshots of the latest state, kept outside the repo with the owner's local files.
- Workspace check in the restored workspace: Git 2.43.0 is available; Flutter and Dart are not installed yet; this folder is not a Git repository yet. Evidence: command output on 2026-12-23. Installation is deferred until the build phase needs it.
- Project restored in the current workspace from the owner's zip on 2026-12-23: 37 files extracted and verified (zip integrity check passed), plus the 21 SMS samples restored separately outside the project folder.

## In progress

- Application foundation: shell only (PIN placeholder, five tabs, sample data). Module features, Drift/SQLCipher storage (D-012), and Supabase sync are next.
- Prototype rebuilt as an interactive Space from the owner-provided Liquid Glass redesign basis (R-056), covering lock, Home, accordion accounts, transactions, discrepancy and SMS-sender review, monthly report, Notebook, Vault with live TOTP, More, and full Settings. Builder audit passed (no console errors or mobile overflow; main flows driven at mobile width). Awaiting owner review rounds; `prototype/index.html` remains the earlier single-file version.
- Technical spikes agreed alongside the prototype (R-049): SMS parser tested on the sanitized samples, and background SMS/notification behavior tested on the owner's real phone. Neither has run yet.

## What did NOT work (do not retry)

Record every failed approach with the exact reason or error message. This prevents the next assistant from wasting time repeating the same dead end.

- [none yet]

## What has NOT been tried yet

Promising options or ideas worth exploring later (do not treat as approved requirements).

- SMS parser spike on the sanitized sample corpus (R-049).
- Background SMS reception and silent-notification behavior on the owner's real Android phone (R-028, R-043, R-049).
- Supabase project creation, schema, row-level security tests, and device-side encryption prototype (R-040, R-048). Whether a Supabase project already exists is still unconfirmed.
- Flutter installation and `dart analyze` on `docs/design/tokens.dart` (R-050).

## Delete-zone (intentionally removed -- do not recreate)

Track files, features, or approaches removed on purpose so future assistants do not accidentally rebuild them.

| Path or concept | Why removed | Replacement | Revisit condition |
|---|---|---|---|
| Dark theme and theme switcher | Owner wants light theme only (R-004) | Light/default theme | Only on explicit owner request |
| Manual transactions and cash accounts | Accounting is SMS-only (R-027); the only exception is the system-computed balance adjustment (R-041) and Notebook settle-without-bank-link (R-046) | SMS-derived transactions | Only on explicit owner request |
| Readable server-side storage of user data | Replaced by device-side encryption for all modules (R-040) | Encrypted sync with recovery key | None planned |
| Raw SMS text and full account numbers on the server | Privacy decision (R-047) | Raw SMS stays on the phone; only a masked account tail syncs | None planned |
| Original bank SMS screenshots inside the repo | They contain private financial data | Sanitized templates in the Accounting PRD; originals private, outside the repo | Never | |

## Verification snapshot

Latest real results (from `VERIFICATION.md`). Never mark an unrun check as `PASS`.

| Check | Status | Notes / evidence |
|---|---|---|
| Build | `PASS (CI)` | Debug arm64 APK built by GitHub Actions runs 51455819809, 51458257231, and 51491022781 (05:38 audit rebuild) 51499410828 (06:38 audit rebuild), 51508413940 (07:38 audit rebuild), 51517852774 (08:38 audit rebuild), 51525840470 (09:38 audit rebuild), and 51535268979 (10:38 audit rebuild, success; artifact locket-debug-arm64, arm64-v8a only, ir.locket.locket, minSdk 24) after repo made public per R-062 (private-repo Actions billing-blocked); local SDK 36/JDK 21 installed but local Gradle worker daemon cannot connect in this sandbox. Windows build impossible on Linux. Owner phone install pending |
| Types | `PASS` | flutter analyze: No issues found (Flutter 3.50.4, Dart 3.14.4) |
| Lint / Format | `PASS` | dart format applied; flutter analyze clean |
| Tests & Coverage | `PASS` | flutter test: 38/38 passed (money, shell, theme, components, home, more/settings, PIN keypad order, notebook/vault rows, sheet full width, tab bar at 200% text, tab state preservation, RTL divider inset, large-text stacking, 48dp icon targets, long button label at 200% text, text-size choice applies, PIN length reaches lock, settings app bar at 200%, soft badge pills, card margin zero, hide-amounts app-wide with masked card number, no repeated tab titles, lock landscape fit, card number one line at 320dp/200%, card/tab button semantics, tab labels fit 320dp, physical-keyboard PIN, system back to Home, wide 720 cap, Android identity/light splash/no auto-backup). Coverage not measured yet |
| Security Scan | `PASS` | Pattern scan over tracked files: no token/key patterns; .env.example blank; redesign dirs and zips excluded |
| Prototype visual audit | `REPORTED, NOT RE-VERIFIED HERE` | Previous assistant audited all screens and fixed findings on 2026-12-23; latest state evidenced by 23 screenshots. Re-verify after the interactive prototype is rebuilt |
| Target / Live Acceptance | `NOT APPLICABLE` | Local-only until deployed |

## Next step (one clear action)

Phase 3 step 3.6 (ROADMAP.md, R-060): Android SDK + first APK on owner's real phone; owner checkpoint.

## Active checkpoints

Optional milestone markers for safe rollback and comparison.

| Name | Date | Commit / Ref | Status |
|---|---|---|---|
| Initial scaffold + push | 2026-12-24 | 49bdf9b92f4fe7d2f4cf0344a509eb5f74ed1347 (remote main) | Verified by API readback: 76 files, private |

## Known problems and risks

| Problem | Impact | Related requirement |
|---|---|---|
| Flutter/Dart not installed in workspace | Build phase will need installation first; tokens.dart cannot be checked until then | R-007, R-050 |
| Latest interactive prototype source is missing (only screenshots + older index.html) | Further iteration needs a rebuild first; screenshots and R-051 to R-055 are the reference | R-008, R-051 to R-055 |
| Bank logo usage rights | Bundling every Iranian bank logo (R-052) is fine for personal use; public release needs a rights check | R-052 |
| Highly sensitive data (bank transactions, passwords, TOTP, tokens) | Device-side encryption for all modules (R-040) protects server data; recovery-key handling at setup is critical, since an email password reset without it cannot recover encrypted data | R-006, R-017, R-040 |
| SMS access is Android-only and permission-sensitive | Windows depends on sync; if published on Google Play later, a declared SMS-permission exception is required ("SMS-based money management" is an eligible category, subject to review) | R-001, R-010 |

## Waiting on the owner

Questions or approvals needed before work can continue.

- (none blocking; prototype approved 2026-12-23, R-059)
- Supabase project Locket created 2026-12-23 (eu-central-1); schema/RLS in sync phase.
- Accounting details deferred to prototype review: reports beyond the monthly Jalali report. Unresolved-discrepancy presentation now has an agreed direction (review queue plus system balance adjustment, R-041) and is shown in the prototype.
- Deferred by owner choice, not blockers: lunar/Gregorian reminder calendars, note attachments (image/voice/file), and any public release.

## How to run / test right now

Flutter app in `app/`: `cd app && flutter pub get && flutter test`. Android run needs Android SDK; Windows build needs a Windows machine. Earlier prototype at `prototype/index.html`.

## Session log

Newest first, one short entry per session.

- 2026-12-24 Nox: Hourly audit (10:38 Tehran): 13 screens/states captured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), plus wide 1280x800 home/lock and the launcher icon. Defects found and fixed: the installed app still carried the default Flutter launcher icon and lowercase "locket" label (now a white lock on accent indigo, adaptive icon included, label "Locket" per R-001; Windows .ico replaced too); on dark-mode phones the launch theme was black, flashing against the light-only app (R-004; night styles and launch background now canvas-light); Android auto-backup was still allowed (now allowBackup=false, R-044); the PIN pad had no physical-keyboard entry for Windows (digits + Backspace now work, design system 12); system back from a non-home tab left the app (now returns Home); wide windows stretched cards and the tab bar edge to edge (content, tab bar, Settings and Gallery now cap at the 720 column, design system 10; the full sidebar layout remains a later step). Analyze clean, 38/38 tests (4 new audit tests), secret scan clean. Screenshots saved outside repo (hourly audit 2026-12-24-1038, with a before set). Unverified: real phone install/feel and launcher-icon masking on the owner's phone (owner checkpoint pending); notebook/vault/accounts remain sample placeholders until Phases 5-7; fingerprint slot on the lock page is still empty until step 4.3; CI rebuilt the debug APK with these fixes (run 51535268979, success, artifact locket-debug-arm64 on GitHub; the first 10:38 CI run failed on a hex color in the launch drawable, fixed with a color resource; the local delivered APK file still predates the fixes).

- 2026-12-24 Nox: Hourly audit (09:38 Tehran): 20 screens/states captured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), plus lock landscape 844x390 and 320x568 at 200% text, home after hiding amounts, notebook pressed state, and sheet drag (drag dismiss verified working). Defects found and fixed: hiding amounts on Accounts leaked on Home (total, monthly summary and recent transactions stayed visible) and left the full card number visible -- the eye is now app-wide and masks the number keeping the last group (R-051, prototype); Accounts/Notebook/Vault repeated the section name as a large title, against R-051 (removed; the 03:38 audit had added them); the lock page overflowed by 94dp in landscape height (now centered when it fits, scrollable when it does not); at 320dp with 200% text the card number wrapped its last group alone, the expanded balance wrapped its unit alone, and tab labels clipped mid-word (all scale down on one line now); tappable cards and the home profile header announced as plain text with a tap action, not buttons, and tab labels were announced twice (merged button semantics). Analyze clean, 34/34 tests (5 new audit tests, 1 title expectation corrected), secret scan clean. Screenshots saved outside repo (hourly audit 2026-12-24-0938, with a before set). Unverified: real phone install/feel (owner checkpoint pending); notebook/vault/accounts remain sample placeholders until Phases 5-7; fingerprint slot on the lock page is still empty until step 4.3; CI rebuilt the debug APK with these fixes (run 51525840470, success, artifact locket-debug-arm64 on GitHub; the local delivered APK file still predates the fixes).

- 2026-12-24 Nox: Hourly audit (08:38 Tehran): 23 screens/states captured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), including Mellat expanded, amounts hidden, quiet-hours and version rows, settings with 200% text selected, gallery and sheet at 200% text, long-title placeholder, 6-digit lock with 5 dots, and notebook/vault/more-bottom at 200% text. No overflow exceptions; measured segmented control 48 high, copy button 48x48, switch tile 72 high. Defects found and fixed: row dividers were inset from the chevron (trailing) edge and ran under the icon to the card edge -- the earlier endIndent fix was backwards, since Divider.indent is the start edge (right in RTL, matching the prototype grouped lists); More-tab badges were grey outlined chips that read as disabled controls (now soft filled pills, danger for notifications and warning for attention, per prototype); account/notebook/vault cards carried the Material default 4dp margin and sat inside the screen padding, misaligned with their titles and LocketCard (card theme margin now zero); the sign-out row lacked the disclosure chevron every other row has. Analyze clean, 29/29 tests (2 new audit tests, divider test corrected), secret scan clean. Screenshots saved outside repo (hourly audit 2026-12-24-0838). Unverified: real phone install/feel (owner checkpoint pending); notebook/vault/accounts remain sample placeholders until Phases 5-7; fingerprint slot on the lock page is still empty until step 4.3; CI rebuilt the debug APK with these fixes (run 51517852774, success, artifact locket-debug-arm64 on GitHub; the local delivered APK file still predates the fixes).

- 2026-12-24 Nox: Hourly audit (07:38 Tehran): 23 screens/states captured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), including settings with 200% text size selected, fingerprint toggled off, sheet opened from the gallery, placeholder, and 160%/200% text for lock/home/accounts/settings. No overflow exceptions. Defects found and fixed: the text-size segmented control was dead (selecting 200% changed nothing; it now applies immediately as a preview inside Settings, starting from the system scale, app-wide application stays step 4.5); the PIN-length choice never reached the lock page (choosing 6 digits still unlocked with 4; shared sample setting now drives lock dots and unlock length); the Settings app-bar subtitle was clipped and overlapped the first group at 200% text (bar height now grows with text scale); settings nav subtitles ellipsized mid-sentence at large text (now two lines). Sheet verified opening full-width from the gallery in the full app. Analyze clean, 27/27 tests (3 new audit tests), secret scan clean (one false positive: an icon named password in design tokens). Screenshots saved outside repo (hourly audit 2026-12-24-0738). Unverified: real phone install/feel (owner checkpoint pending); CI rebuilt the debug APK with these fixes (run 51508413940, success, artifact locket-debug-arm64 52 MB on GitHub; the local delivered APK file still predates the fixes); notebook/vault/accounts remain sample placeholders until Phases 5-7.

- 2026-12-24 Nox: Hourly audit (06:38 Tehran): 23 screens/states captured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), including lock empty/3-digit, accounts with Mellat expanded and amounts hidden, settings with PIN length 6, long-title placeholders, long-label button and error state, and 130% text (the large-text reflow threshold) for home/accounts/more/settings plus 200% lock/vault/placeholder. No overflow exceptions. Defects found and fixed: icon-only buttons measured 40x40 instead of the 48x48 touch target (design system 5/12; search, notifications, eye, copy, back now 48 via theme); a long primary-button label was clipped mid-phrase at 200% text inside a fixed 52 height (52 is now a minimum, the label wraps and the button grows); the empty/error-state action shrink-wrapped its label (now full width); off switches were almost invisible (sunken track + separator outline on white, now prototype grey); the segmented control was a white track with an accent-soft segment and a check icon eating label width (now sunken track, white selected thumb, no check icon, per prototype/design system 7); the app bar showed a white/lavender band over the canvas with a hard scroll edge (now canvas background, start-aligned 18pt title); the disabled PIN backspace used the separator colour and was almost invisible (now textDisabled). Analyze clean, 24/24 tests (2 new audit tests), secret scan clean. Screenshots saved outside repo (hourly audit 2026-12-24-0638). Unverified: real phone install/feel (owner checkpoint pending); CI rebuilt the debug APK with these fixes (run 51499410828, success, artifact locket-debug-arm64 52 MB on GitHub; the local delivered APK file still predates the fixes); notebook/vault/accounts remain sample placeholders until Phases 5-7.

- 2026-12-24 Nox: Hourly audit (05:38 Tehran): 28 screens/states recaptured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), including home/more/settings bottoms, gallery bottom, sheet, placeholder, and 200% text for lock/home/accounts/notebook/vault/more/settings/gallery. No overflow exceptions. Defects found and fixed: row dividers indented from the wrong (physical-left) edge in RTL (now endIndent, icon side); settings PIN-length segmented squeezed its title and broke the subtitle mid-word at 200% (now stacks full-width below, design system 12); More-tab badge chips and settings nav values squeezed titles into one-word lines at 200% (now under the title / in the subtitle); home summary label touched its amount and transaction amounts squeezed titles at 200% (amounts stack below); home total balance wrapped the unit alone at 200% (one line, scale-down); tab switches reset scroll/hidden-amounts/expanded account (IndexedStack preserves state); home profile header was a dead control (opens profile placeholder); notification badge count disagreed with More tab (2 vs 3, now 3); sample last-backup date was in the future (14 Dey -> 2 Dey); PIN backspace looked enabled with an empty PIN (now dimmed/disabled). Analyze clean, 22/22 tests (4 new audit tests), secret scan clean. Screenshots saved outside repo (hourly audit 2026-12-24-0538). Unverified: real phone install/feel (owner checkpoint pending); CI rebuilt the debug APK with all audit fixes (run 51491022781, success, artifact locket-debug-arm64 52 MB on GitHub; the local delivered APK file still predates the fixes); notebook/vault/accounts remain sample placeholders until Phases 5-7.

- 2026-12-24 Nox: Hourly audit (03:38 Tehran): 18 screens/states recaptured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), including sheet, placeholder, hidden amounts, settings scrolled, and 200% text scale. Defects found and fixed: bottom sheet shrink-wrapped into a floating pill (now full width, top corners only); tab-bar labels overflowed the 64-high bar even at 100% text and badly at 200% (tabLabel line height + 1.3x label cap per design system 12, PIN digits capped too); accounts/notebook/vault tabs had no screen title (added, notebook rows gained disclosure chevrons); email broke mid-token at large text (LTR one-line ellipsis, isolate in settings subtitle, nav subtitles one-line ellipsis); collapsed account balance overflowed its row at 200% (moves below bank name); home quick actions broke labels mid-word at 200% (reflow to 2x2); sample home date corrected to Thursday 3 Dey. Analyze clean, 18/18 tests, secret scan clean. Screenshots saved outside repo (hourly audit 2026-12-24-0338). Unverified: real phone install/feel (owner checkpoint pending); delivered APK predates the 02:38 and 03:38 fixes until the next CI rebuild; notebook/vault/accounts remain sample placeholders until Phases 5-7.

- 2026-12-24 Nox: Hourly audit (02:38 Tehran, first APK already built): 8 screens recaptured at 390x844 via Flutter golden/widget rendering (not a real device/emulator) and visually audited against the design system and prototype screenshots. Defects found and fixed: PIN backspace was bottom-left and dots filled right-to-left (now forced-LTR keypad, backspace bottom-right, opaque round keys, dots left-to-right); signed amounts wrapped the unit inside the LTR isolate (now isolate is sign+digits only, U+2212 minus, matching prototype); expenses were danger red (now textPrimary, sender-attention icon warning); notebook reminder/debt rows and vault TOTP row/copy icons were dead controls (now open clear placeholders, copy is a real button); collapsed account cards showed no balance (now show it, respecting the eye toggle); switches used seed-derived slate (now accent token, segmented selected accent); settings version now Persian digits; gallery bottom padding. Analyze clean, 17/17 tests, secret scan clean. Screenshots saved outside repo (hourly audit 2026-12-24-0238). Unverified: real phone install/feel (owner checkpoint pending), fingerprint key (step 4.3), Phosphor icons, notebook/vault/accounts remain sample placeholders until Phases 5-7; the delivered APK predates these fixes until the next CI rebuild.

- 2026-12-24 Nox: Step 3.6 progress + screenshot audit (R-063): 8 screens captured at 390x844 via Flutter golden/widget rendering (not a real device/emulator), visually audited. Defects found and fixed: forward chevrons pointed the wrong way in RTL (auto-mirroring icon), PIN keypad order reversed, bank card number groups reversed, signed amounts bidi sign placement, faint empty PIN dots, loading-button spinner invisible on light background, disabled text/skeleton contrast, content hidden under floating tab bar (bottom padding). Analyze clean, 15/15 tests. Screenshots delivered outside repo (locket-app-screenshots-v1 + zip). Unverified: real phone install/feel (owner checkpoint pending), touch, animations on device.

- 2026-12-24 Nox: Step 3.6 billing blocker: GitHub Actions run 51440009139 was not started (account payments failed / spending limit). Owner conditional instruction recorded as R-062: make repo public if billing blocks progress, after secret scan; secrets/private SMS samples never in repo. Secret scan over 90 tracked files clean (no token/key patterns, no private/sample/zip/keystore files tracked). Local Android SDK/Java installed under workspace/tools; local build in progress via seeded local Maven repo (Java cannot use the egress proxy). Owner phone install still pending his checkpoint.

- 2026-12-24 Nox: Step 3.5 done: More tab + grouped Settings (app/lib/features/more.dart) per R-055/prototype screenshots, sample values with working toggles, every row navigates (screen or clear placeholder), lock returns to PIN page, home search/notifications wired. 3 widget tests, analyze clean, 15/15 tests. Next: step 3.6 Android SDK + first APK.
- 2026-12-24 Nox: Step 3.4 done: Home screen (app/lib/features/home.dart) per R-053/R-054 with sample data: profile header top-right, search+notifications top-left, total balance, quick actions wired to tabs, attention, monthly summary, recent transactions; shared components + Vazirmatn. 2 widget tests, analyze clean, 12/12 tests. Next: step 3.5 More + Settings.
- 2026-12-24 Nox: Step 3.3 done: shared components in app/lib/ui/components.dart (glass surface, floating glass tab bar wired into shell, card, buttons, sheet, empty/error/skeleton states), component gallery reachable from More tab, 5 new widget tests. dart format applied, flutter analyze clean, flutter test 10/10 pass. Next: step 3.4 Home screen.

- 2026-12-24 Nox: Step 3.2 done: Vazirmatn v33.003 (OFL) bundled locally (Regular/Medium/SemiBold/Bold + OFL.txt), fontFamily wired in theme, theme test added. flutter analyze clean, flutter test 5/5 pass. R-061 recorded (complete app + arm64-v8a GitHub Release; signing only with owner approval). Next: step 3.3 shared components.

- 2026-12-24 Nox: Owner asked for complete phasing in small steps (R-060). ROADMAP.md rewritten: 10 phases, each split into small numbered steps (one sitting, done-check, owner checkpoint). Phases 1-2 done, Phase 3 in progress, current step 3.2 (Vazirmatn font + theme tokens). Spikes R-049 placed at steps 5.1-5.2.

- 2026-12-24 Nox: Retry approved by owner. Flutter 3.50.4 tool built; scaffold created (org ir.locket, android+windows), staged shell merged, fa-IR localization wired (material_ui/cupertino_ui delegates). dart format applied, flutter analyze clean, flutter test 4/4 pass. Initial commit pushed to private repo 001vcproject/locket and read back. Unverified: Android/Windows builds, Vazirmatn font not bundled yet.
- 2026-12-23 Nox: Owner approved app build start + initial GitHub push (R-059); local storage decided as Drift/SQLite + SQLCipher (D-012). Starter-kit conformance verified: all 20 template files present with matching sections; only placeholder headings and generic .env examples differ (replaced by Locket content). Flutter stable cloned to workspace/tools/flutter (Dart 3.14.4), but the flutter tool first-build step timed out waiting for an approval card, so scaffold/analyze/test/push are NOT done yet. App shell source staged under app/lib and app/test (PIN placeholder, five Persian RTL tabs, money formatting with tests). Secret scan clean; redesign-candidates/ and prototype-redesign/ excluded from git.
- 2026-12-23 Nox: Supabase connected via secure card; project "Locket" created (ref ocnkmgpdicnhcrbuakbc, eu-central-1, free plan, ACTIVE_HEALTHY). GitHub token connected via secure card; private repo 001vcproject/locket created (empty, nothing pushed yet).
- 2026-12-23 Nox: Full prototype audit at owner request: 45 screens screenshot-reviewed at 390x844, 13 defects found and fixed, 75 flow checks driven and passed (including discrepancy, senders, sign-out/in, note/vault creation, copy, export). Final screenshots saved outside repo (v3, 45 PNGs + zip). Unverified: real phone/touch, Safari/Firefox, animation feel on device.
- 2026-12-23 Nox: Prototype preview redesigned by synthesizing both candidates (R-058): candidate A interaction depth, candidate B palette/typography/glass tokens. Audit passed; main tabs and unlock driven at 390px width, deeper flows inherited from candidate A smoke-tested code. Awaiting owner review.
- 2026-12-23 Nox: Owner provided two external redesign candidates (liquid-glass and premium, extracted to `redesign-candidates/`) and directed that the prototype preview be redesigned using them; recorded as R-058.
- 2026-12-23 Nox: Interactive prototype rebuilt from the redesign basis (R-056) and delivered to the owner for review; builder audit passed with main flows driven at mobile width, secondary forms wired but not each individually clicked.
- 2026-12-23 Nox: Owner provided a complete Liquid Glass redesign (React/Vite source, extracted to `prototype-redesign/`, zip integrity verified) and directed that the interactive prototype be built using it as the basis; recorded as R-056.
- 2026-12-23 Nox: Owner chose to tidy the project status first. Reconciled STATUS.md, ROADMAP.md, README.md, REQUIREMENTS.md, DECISIONS.md, CONTEXT.md, and AGENTS.md with the actual state (planning complete through R-055, prototype iterated but not finally approved, prototype source gap recorded). No requirements were added, removed, or renumbered.
- 2026-12-23 Nox: Restored the project from the owner's zip (37 files, integrity verified) and the 21 bank SMS samples into a private folder outside the repo. Read the full prior chat transcript; noted that STATUS.md was stale and `prototype/index.html` predates the latest Space prototype, whose state survives only as 23 screenshots.
- 2026-12-23 Alder: Prototype iterated with the owner (accordion bank cards with full card number, profile, new Home with quick actions and monthly summary, More tab with full grouped Settings; R-051 to R-055 recorded) and 23 screenshots of all screens delivered as a zip. Owner then received all local files as a zip plus the full chat transcript.
- 2026-12-23 Alder: Full prototype audit: all screens screenshot-checked against the design system and Persian RTL rules; findings fixed (settings gear icon, RTL arrow/sign direction, installment dates, balance consistency, vault reveal button size, touch targets, discrepancy handling, previously decorative controls made functional).
- 2026-12-23 Alder: Prototype rebuilt as an interactive Space at the owner's request so changes could be applied live, screen by screen.
- 2026-12-23 Alder: Planning summary sent to the owner as a standalone Persian file for external AI review; STATUS snapshot corrected to match completed planning decisions. Awaiting review feedback before the prototype.
- 2026-12-23 Alder: Owner started the Notebook brainstorming session; drafted `docs/specs/notebook.prd.md` proposals and asked five open questions, all answered later the same day (R-033 to R-036).
- 2026-12-23 Alder: Researched existing Iranian bank SMS parsers; recorded the `bank-sms-ir` candidate (MIT, 31 banks, shared test corpus, no Dart version) and the Google Play SMS-permission exception category in the Accounting PRD as proposals. Owner sample SMS are now only needed for uncovered banks.
- 2026-12-23 Alder: Owner gave go-ahead; prototype build started (clickable Persian RTL sample-data prototype following docs/design/DESIGN_SYSTEM.md; no real SMS/Supabase/auth). App build still gated on his final prototype approval (R-008).
- 2026-12-23 Alder: Design system by Claude reviewed and recorded (R-050, docs/design/); formatToman corrected to integer-toman truncation with no decimals per owner. tokens.dart not yet compiled (Flutter not installed).
- 2026-12-23 Alder: Owner approved the external-review proposals (R-041 to R-049) and confirmed Supabase is reachable from Iran (tested by owner). Not adopted: column encryption instead of device-side encryption, separating TOTP from Vault, shrinking the prototype, lunar/Gregorian reminder calendars (deferred).
- 2026-12-23 Alder: Owner reversed the no-encryption choice and chose device-side encryption for all three modules (R-040, D-009; R-038/D-008 superseded); planning review summary updated.
- 2026-12-23 Alder: Owner chose invite-only registration with email verification and reset (R-039). Planning phase decisions are complete; next is the prototype, pending owner go-ahead.
- 2026-12-23 Alder: Owner chose no additional device-side encryption (R-038, D-008); mitigations recorded in Vault PRD.
- 2026-12-23 Alder: Owner directed no separate Vault lock beyond app-entry PIN and full cross-device Vault access (R-037); Vault PRD draft created with server-readable vs device-encrypted options awaiting his decision.
- 2026-12-23 Alder: Notebook brainstorm round recorded: text-only notes for now, broad life-event reminders, confirmation-only transaction linking with near-amount suggestions, minimal organization (R-033 to R-036; Notebook PRD draft created).
- 2026-12-23 Alder: Owner approved the default Accounting category list and seeded suggestion rules (R-032, PRD Appendix B).
- 2026-12-23 Alder: Owner approved merchant-name enrichment from OTP SMS without storing codes (R-030) and Toman display by truncating the final Rial digit (R-031); Dima identified from public sources as Bank Mellat's digital branch.
- 2026-12-23 Alder: Analyzed 21 owner-provided bank SMS screenshots (Blu, Melli, Tejarat, Sepah, Refah, Mellat, Dima); recorded sanitized format templates and parsing rules in PRD Appendix A without real account numbers, amounts, or codes.
- 2026-12-23 Alder: Owner answered Accounting design questions; recorded R-021 to R-029 (rejected-sender section, last-5 reconciliation, predefined linked reasons, 3-month import, SMS-only, silent notification, Jalali/Tehran/Toman) and updated the PRD.
- 2026-12-23 Alder: Owner chose to design Accounting first; drafted `docs/specs/accounting.prd.md` (proposals marked as such) for owner review.
- 2026-12-23 Alder: Owner added account requirements (email/password registration, PIN + fingerprint app lock, real-time Supabase sync across devices); recorded R-018 to R-020.
- 2026-12-23 Alder: Owner defined the three modules (Accounting, Notebook, Vault); recorded R-009 to R-017 and updated README, ROADMAP, DECISIONS, and CONTEXT.
- 2026-12-23 Alder: Reviewed the starter kit, recorded R-000 to R-008 from the owner's answers, created the local documentation system, and checked the workspace (Git present, Flutter/Dart not installed).
