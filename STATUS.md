# STATUS.md: Where the project is right now

This is a live snapshot of the project. Anyone who reads it, human or AI, should quickly understand what's been done, what's happening now and what comes next. It's the most useful file when I switch from one assistant to another, so it gets updated at the end of every work session. It's written in English only.

Last updated: 2026-12-05
Updated by: Beny

---

## In one line

v0.10.4 is published as a GitHub Release (R-102, R-103, 2026-12-05): the sync visibility and stale-list fixes (sent/received counter, page re-read after sync, stale-list guard) and the realtime policy fix, on top of the v0.10.3 phone-sync fix (R-101, primary key (user_id, entity, id), upsert conflict target 'user_id, entity, id'). Phone sync FIXED with v0.10.3 — Last sync 2026/12/05 00:12, no error (owner's screenshot). v0.10.4 is on main (4a7651d, 1d3bf47, 1f04cc7, 11685d0, cccaa7d), CI run 47513181799 green, release run 47515961913 success, release https://github.com/001vcproject/Locket/releases/tag/v0.10.4 with app-release.apk (72,999,861 bytes) and locket-windows.zip (13,617,953 bytes). The owner re-tests T3/T4 and re-checks the Live pill after the release. The v0.10.5 build (R-106 to R-110 + R-116) is done on branch `redesign-more-accounting-2026-12-05` from 6b1f751c, PR open against `sms-balance-fix-2026-12-05`, not merged; the L logo black square (O-01) and the lowercase launcher label are fixed in it, pending release.

## Current phase

v0.10.4 is published (R-102, R-103). The v0.10.5 build is done on branch
`redesign-more-accounting-2026-12-05` from 6b1f751c — R-106 to R-110 polish plus
R-116 SMS safety — PR open against `sms-balance-fix-2026-12-05`, not merged; the owner
reviews it, then merges PR #2, then PR #1, then this PR. No version bump yet (needs
owner approval, R-049). Next after that: v0.11.0 (R-117 Jalali, R-111 card, R-105 More,
R-112 valued assets, R-118 transfers/chips) once the owner approves it. Verified only in
widget tests, CI and harness renders, not on a real phone or Windows.

## In progress

- R-104 Blu campaign SMS balance fix (branch `sms-balance-fix-2026-12-05`, PR #2 https://github.com/001vcproject/Locket/pull/2, open, mergeable): the Blu "2x" campaign SMS was read as a balance of 2 Toman; the parser fix and regression tests are done. Follow-up commit 6b1f751c (2026-12-05) fixed a `match.end()` typo that failed `flutter analyze`; CI is green on the new head (build-windows success, analyze-test-android success). The owner merges PR #2, then PR #1; only the owner can set Verified.
- v0.10.5 build (R-106 to R-110 polish batch, R-116 SMS parser safety, R-120 doc trim): built 2026-12-05 from commit 6b1f751c (tip of sms-balance-fix-2026-12-05), branch `redesign-more-accounting-2026-12-05`, PR against `sms-balance-fix-2026-12-05`, not merged. R-106 (app name "Locket" in Android label + Windows title/ProductName/FileDescription), R-107 (sender number off the bank card face, still on Detected senders), R-108 (logo SVG rewritten with inline fills + pixel test), R-109 (foregroundColor in the segmented-button theme + 14-test guard, negative control verified), R-110 (blue rule deleted), R-116 ("Balance looks wrong" banner: suspicious balances held for Accept/Ignore + 19 tests) are all Done. The harness gained the AccountingPage render and the balance-banner render (93 goldens, 48 changed exactly as the fixes require, all inspected visually). `flutter analyze` clean, full test suite green (see session log). The R-120 doc trim is the second commit on this branch (docs-only); then the owner reviews the PR. Flutter 3.50.1 is installed at ~/workspace/flutter-sdk/flutter; the 85 BEFORE goldens are copied to ~/workspace/locket-review/redesign-screenshots/before/.
- Owner review of the v0.3.0 Notebook redesign; only the owner can set Verified.
- Owner review of the R-055 language direction and number localization fix; only the owner can set Verified.
- Owner review of the More section and the Settings move (R-056); only the owner can set Verified.
- Owner review of real-time synchronization (R-057); only the owner can set Verified.
- Owner review of the v0.5.0 audit fixes and release (R-058); only the owner can set Verified.
- Owner review of the v0.5.0 audit fixes, Authenticator, and release (R-058, R-059); only the owner can set Verified.
- Owner review of v0.6.0 on his phone (R-060, R-061, R-062, R-063, R-064, R-065, R-066, R-067, R-068); only the owner can set Verified.
- Owner review of the new app icon and charcoal/cream theme on main (R-066, R-067); only the owner can set Verified.
- Owner review of the full sync (R-070); only the owner can set Verified.
- Owner review of the rates card restyle (R-071); only the owner can set Verified.
- Redesign again with Muse's own judgment (R-075): Phase 0 (design audit) done 2026-12-03, docs only, no code changed — docs/audits/REDESIGN_AUDIT_R075.md names what makes v0.7.0 feel wrong (raw Electric Cobalt #536DFE dominant in both themes with a documented 4.21:1 contrast exception; five per-module accents on cards, headers and icon tiles; oversized w800 Dashboard hero with cobalt progress and one huge fully-rounded cobalt button; cobalt-tint "Active" pill; loud semantic colours; w800-everywhere typography; cobalt-tint navigation indicator) and what must stay (Charcoal/Ivory base, Vazirmatn, hairline structure, uncropped icon, all features). New direction recorded as D-051 ("quiet luxury / private banking": one warm Brass/Gold accent, no per-module colours, muted semantics, editorial typography). The R-072 feature inventory (docs/audits/REDESIGN_AUDIT.md) was spot-checked and still holds (67 lib files now vs 51 then — the difference is the design_system directory; no feature drift). Mid-Phase-1 the owner changed the brief: the Charcoal/Ivory base goes too — pull a good palette from the internet. Phase 1 (Design System rework) done 2026-12-03 on main with the researched "Ledgerly" palette (D-052, superseding the D-051 palette); `flutter analyze` clean, 659 tests pass. The owner approved the palette from a preview on 2026-12-03 (D-053) and said to rebuild the screens. Phase 2 (rebuild the screens) done 2026-12-03 on main (D-054); `flutter analyze` clean, 665 tests pass. R-075 is Done; published as v0.8.0 (R-076) on 2026-12-03 at the owner's request.
- R-077 Round 2 fix round (docs/audits/AUDIT_R077.md, docs/audits/AUDIT_R077_FIXES.md): done on main 2026-12-03 — all 86 findings fixed except the 5 owner-decision blocks and 3 deliberate deferrals (D-056 to D-071); `flutter analyze` clean, 890 tests pass; no version bump, no release. Verified only in widget tests and CI, not on a real phone or Windows.

## Next step (one clear action)

The owner installs/apply v0.10.4 (or applies the R-102 patches), restarts the app on both devices, re-checks the Live sync pill (R-103 policy is already live on the server), then re-runs T3 and T4 (QA test items, both ways): 'QA-SYNC-TEST-1204' (12345 Toman) phone -> Windows, then 'QA-SYNC-TEST-WIN-1204' (54321 Toman) Windows -> phone. The Sync page's new counter (Sent N, Received M) must show the real traffic of each run. Then he sends the UI/UX screenshots listed under "Waiting on the owner".

## Known problems and risks

| Problem | Impact | Related requirement |
|---|---|---|
| v0.3.0 awaits the owner's review | The implementation is tested, but only the owner can confirm the result feels right and mark requirements Verified | R-053, R-054 |
| SMS reading has not been tested on a real phone | Inbox reading, live listening, and the background handler are unproven on a real device | R-013, R-015 |
| Fingerprint unlock is Android-only | Implemented natively through Android's BiometricPrompt (D-029), which avoids the broken local_auth Windows plugin; Windows stays PIN-only and the UI never offers fingerprint there | R-024 |
| Sync end-to-end device verification is pending | The sync engine, schema, and RLS are implemented and unit-tested against a fake transport (D-030), and the schema is live on the project; real Android-to-Windows verification against the same project is a manual step for the owner (`MANUAL_DEVICE_TESTING.md`) | R-026 |
| v0.5.0 cannot install over the currently installed app | v0.1.0–v0.4.0 were signed with a fresh per-run debug key, so their signatures differ from the permanent release key used from v0.5.0 onward; the owner must uninstall once and install v0.5.0 fresh. Uninstalling wipes local data: synced data comes back after sign-in, but Notebook secrets must be copied out first because they are device-local and never synced. Authenticator accounts are wiped too and have no export: each one must be added again from the service's own QR code or secret after the fresh install | R-058, R-059 |
| QR scanning and the release builds are not verified on a real phone or Windows | The Authenticator QR scanner (mobile_scanner), the Android release APK and the Windows release build are verified only by `flutter analyze`, the test suite, and the CI run on the combined push; a real-phone scan and a real-device check of the codes are still manual steps for the owner | R-059, R-048 |
| Real-time sync is live on the project but not yet verified on real devices | The Realtime publication SQL was applied to the live project on 2026-12-02 and verified; two-device realtime behaviour has not been verified on real devices yet | R-057 |
| Migration failure state is minimal | If secure storage is unavailable on first start, the Notebook shows a retry banner and keeps the legacy data untouched until the migration succeeds | R-054 |
| The Android release "vital lint" pass is disabled | `lintVital` on release builds died twice on CI with OutOfMemoryError: Metaspace on runner memory variance (third-party plugin sources and the app module); the quality gate stays `flutter analyze` + `flutter test`, and explicit lint runs remain possible | R-048 |
| A token-shaped string exists in the git history | Investigated (2026-12-02): the string is `ghp_` + 25 characters, while real classic PATs are `ghp_` + 36; it is synthetic screenshot seed data (dummy card numbers, sample emails), so revocation is not required. No history rewrite was done (owner approval required for that) | R-048 |
| Round 2 fixes verified only in widget tests and CI | `flutter analyze` clean and 890 tests pass, but nothing in this round was checked on a real phone or Windows — including FLAG_SECURE, the Windows JSON encryption, the portrait window, and the measured bank pager | R-077 |
| Round 4 fixes verified only in widget tests and CI | `flutter analyze` clean and 913 tests pass, but nothing in this round was checked on a real phone or Windows — including the strict mirror read, the clipboard read-back, and the SMS scan guards | R-077 |
| R-096 deep audit verified only in widget tests and CI | `flutter analyze` clean, 1108 tests pass, CI green on both jobs, but nothing in this round was checked on a real phone or Windows — including the strict sync reads, the TOTP trust-boundary validation, the empty-id guards, the hero contrast fixes, and the solid-cobalt screens | R-096 |
| v0.9.0 verified only in widget tests and CI | `flutter analyze` clean and 913 tests pass, the release builds are green in CI and the APK fingerprint is verified, but v0.9.0 was not checked on a real phone or Windows — including the redesigned screens, the motion polish, and the Windows portrait window | R-077, R-080 |
| Round 3 polish verified only in widget tests and CI | `flutter analyze` clean and 907 tests pass, but animation smoothness, the count-up, the ring sweep, the keypad shake and the new navigation state were not seen on a real phone or Windows | R-077 |
| "Forgot PIN" path exists but is untested on a real phone (U-N7, R-082) | The lock screen now has a "Forgot PIN?" path (D-081): ownership proved by a fresh Supabase password sign-in, new PIN replaces only the hash, no offline recovery by design. It was verified only in widget tests with a fake transport — the owner still needs to try a real forgotten-PIN reset on his phone | R-082, R-077 |
| Synced secrets have no end-to-end encryption (S-M1) | Secrets sync through Supabase as-is by the owner's explicit R-070 choice; only RLS protects them | R-070, R-077 |
| The Electric Cobalt redesign is verified only in widget tests, CI and harness renders | `flutter analyze` clean and 1030 tests pass, and 49 harness renders were inspected, but the new bold look has not been seen on a real phone or Windows | R-093, R-095 |
| v0.10.0 verified only in widget tests and CI | `flutter analyze` clean, 1108 tests pass, CI green on both jobs, release run green, and the APK fingerprint is verified, but v0.10.0 was not checked on a real phone or Windows — including the solid-cobalt screens, the R-087 to R-091 features, and the R-096 fixes | R-094 |
| v0.10.1 verified only in widget tests and CI | `flutter analyze` clean, 1121 tests pass, CI green on both jobs for the fix and the bump commits, release run green, and the APK fingerprint is verified, but v0.10.1 was not checked on a real phone or Windows — including the new sign-up mode, and whether creating the account from the app and the first sync to Windows actually work on his devices | R-097 |
| R-102 fixes are verified only in widget tests and harness renders | `flutter analyze` clean, 1132 tests pass (1124 + 8 new), but the page re-read and the stale-list guard have not been exercised on a real phone or Windows yet; the T3/T4 re-test is the device-level proof | R-102 |
| R-103 realtime policy is applied on the server but not yet proven from the devices | The realtime.messages join policy is on the live project (verified by read-back) and in schema.sql; whether the Live pill actually turns green on both devices after an app restart is still an owner check — if it stays Offline, the next suspect is the WebSocket path (network/VPN), not the database | R-103 |
| v0.10.5 fixes verified only in widget tests and harness renders | `flutter analyze` clean and the full test suite green, 93 harness renders inspected (Accounting switcher white-on-cobalt, logo cream tile, no sender on the card face, no rule under any page title, balance banner), but the fixes have not been seen on a real phone or Windows — including the "Locket" launcher label, the logo in the app bar, and the "Balance looks wrong" banner | R-106, R-107, R-108, R-109, R-110, R-116 |

## Waiting on the owner

- Re-test T3 and T4 with v0.10.4 and re-check the Live sync pill on both devices after an app restart (R-103).
- Send the UI/UX screenshots for the visual audit round (Phase 2): the signed-in Sync page on Windows (Light + Dark) showing the new counter and the Live pill, the Windows Dashboard with real data (Light + Dark), the Windows Accounting → Other Assets tab after the fix (the dollar asset must be visible), and any phone page he considers problematic.
- Work through `MANUAL_DEVICE_TESTING.md` on a real phone and Windows
  (SMS pipeline, fingerprint, sync between the two devices).
- Confirm the project name "Locket" when convenient.
- v0.6.0 is published as a GitHub Release (R-060 to R-068), and the owner reviews it on his phone when he installs it; only the owner can set Verified.
- Seven decisions from the owner-approved Claude review (D-136): (1) account number on the card face or behind the gear? (2) Persian=Jalali / English=Gregorian, right? (3) thresholds for the "Balance looks wrong" banner? (4) does a received cheque need a "bounced" status? (5) USDT or ETH values, or only Bitcoin and Solana? (6) a bank account outside the 24 supported banks addable by hand (reverses R-033)? (7) repository private again (done, D-135).

## How to run / test right now

1. Install Flutter 3.50.1.
2. Run `flutter pub get` in the project root.
3. Run `flutter run` with an Android or Windows target.
4. Run `flutter analyze` and `flutter test` to check the code.

## Session log

Newest first, one short entry per session. Older entries live in
docs/archive/STATUS-history-2026-12-05.md.

- 2026-12-06: v0.10.5 release (Beny): PR #1, #2 and #3 all merged to main (main 3aa6b3a5); version bumped to 0.10.5+1 with the owner's approval (R-049) and pushed to main. Local verification on this tree before the push: `flutter analyze` clean, full `flutter test` green (1174 tests). The CI run on the bump commit must go green first; then tag v0.10.5 triggers the release run (Android APK + Windows zip). The repo is public (owner's decision 2026-12-05, so Actions runs free after the GitHub Free compute was exhausted). Only the owner can set Verified.

- 2026-12-05: Doc trim (R-120, Beny): STATUS.md cut from 224 to 99 lines (18 KB; history moved to docs/archive/STATUS-history-2026-12-05.md); audit files moved to docs/audits/; REQUIREMENTS.md rows now in ID order (R-000 first) with R-120 Done; `docs/**` added to the CI paths-ignore plus a pull_request paths-ignore for doc-only changes, so moving docs costs no CI run. Note: the review's "reading list under about 40 KB" cannot be met literally — REQUIREMENTS.md (97 KB) and DECISIONS.md (208 KB) cannot be cut without deleting requirements or decisions, which the project rules forbid (D-140).

- 2026-12-05: v0.10.5 build done, PR open (Beny): R-106 (app name "Locket": Android label + Windows title/ProductName/FileDescription), R-107 (sender off the bank card face, still on Detected senders), R-108 (logo SVG rewritten with inline fills; pixel test renders it and checks tile/L/dot colours), R-109 (foregroundColor in the segmented-button theme, selected onPrimary / unselected onSurfaceVariant; 14-test guard over 12 pages x light+dark x en+fa at a 3:1 bar, negative control verified at 2.83:1), R-110 (blue rule under the page title deleted), R-116 ("Balance looks wrong" banner: suspicious balances held for Accept/Ignore, 19 tests; thresholds are a starting point, D-138). Harness gained the AccountingPage render and the balance-banner render — 93 goldens, 48 changed exactly as the fixes require, all inspected visually. One pre-existing test broke on R-107 (it expected the sender on the card face) and was updated to assert the sender is absent. Decisions D-137 to D-139 recorded; R-106 to R-110 and R-116 Done (R-104 stays In progress until the owner merges PR #2 and confirms on his phone). `flutter analyze` clean, full `flutter test` green (1174 tests). Branch `redesign-more-accounting-2026-12-05` from 6b1f751c, PR against `sms-balance-fix-2026-12-05`, not merged. R-120 doc trim follows as a separate docs-only commit on the same branch. Verified only in widget tests and harness renders, not on a real phone or Windows.

- 2026-12-05: Owner approved Claude's reviewed plan (Beny): the review was read and summarised in Persian; the owner approved it and said to continue. Recorded R-105 to R-115 as revised and new R-116 to R-120; release trains v0.10.5 to v0.13.0 in ROADMAP.md; decisions D-131 to D-136. The repository was made private again (P0-5, D-135). PR #2 CI is green on the follow-up commit 6b1f751c (match.end() fix) — the owner merges PR #2, then PR #1. The v0.10.5 build resumes now (R-106 to R-110 + R-116). Seven owner decisions stay open (see Waiting on the owner).
