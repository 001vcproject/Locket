# UI/UX Audit R-095: Electric Cobalt redesign, screenshot review

- Date: 2026-12-04
- Requirement: R-095 (screenshot all app pages with the new Electric Cobalt design, audit the UI/UX, fix what the audit finds, then build v0.10.0)
- Related: R-093 (the rebuild being audited), R-094 (v0.10.0 release, follows this audit), D-091 (Electric Cobalt palette), D-092 (audit outcome)
- Method: the screenshot harness in `test/screenshots_test.dart` (runs only with `LOCKET_SCREENSHOTS=1`, so CI is unaffected). The harness was extended for this audit with the pages it did not cover before: Authenticator (seeded with two accounts and a fixed RFC 6238 clock), Settings (one shot per brightness with the matching theme mode), Sync, Account History (seeded ledger), Monthly Report (seeded ledger, October 2026), PIN Setup. 49 renders were produced into `~/workspace/goals/locket/screen-audit/r093/` (scratch, never committed): every page light + dark x Persian + English at phone size 390x844 @2x, plus Dashboard fa and Notebook en at desktop 1280x800. Every render was looked at, not just generated.
- Result: 5 findings, all fixed in production code (no test weakened), re-rendered to confirm. `flutter analyze` clean, 1030 tests pass. One open item needs the owner (O-01, the logo); it cannot be fixed without his approval.

## What looked right (no finding)

- Dashboard: the cobalt-to-pink gradient hero with the 48 w800 white balance, white pills and outlined Check SMS button reads as the bold hero the direction calls for, in all four combinations. The rates card, Overview tiles and the cobalt chart bars are consistent. RTL mirrors correctly; Persian digits render correctly.
- Bank card face: the gradient card keeps the R-085 layout exactly (bank name/logo, grouped card number, account number, display-only balance with refresh pill, View history, gear) and is striking in both themes and both locales. Card numbers show Persian digits in Persian mode and copy as Latin, per R-060/R-064.
- Authenticator: big cobalt TOTP codes (36 w800), enlarged countdown rings, copy/edit/delete in their own row, Back up (filled cobalt) / Restore (outlined). Codes stay Latin digits in Persian mode; the countdown follows the locale digits.
- Notebook: solid-cobalt avatar tiles with white initials, cobalt chevrons, cobalt key tiles on credential cards. All masking/reveal/copy behaviour untouched.
- Other Assets: bold amounts, cobalt kind tiles, clean cards. Settings rows, export card and Export data button are consistent; the Sync gradient hero is clean.
- Desktop (1280x800): Dashboard and Notebook scale to the centred max-width layout with no overflow.

## Findings fixed

### F-01: Lock screen and PIN setup ended above an empty gradient band (must-fix)

- Seen in: `lock_en_phone_light.png`, `lock_fa_phone_dark.png`, `pinsetup_en_phone_light.png` (and the fa/dark variants). The surface panel ended about 60% down the screen and the remaining ~40% was bare cobalt-to-pink gradient with nothing on it. It read as unfinished, not as a flood.
- Root cause: the panel sized to its content inside a `SingleChildScrollView`; nothing stretched it to the viewport.
- Fix: `lib/core/security/lock_screen.dart` and `lib/core/security/pin_setup_screen.dart` now size the scroll view to at least the viewport height (`LayoutBuilder` + `ConstrainedBox(minHeight:)` + `IntrinsicHeight`) and the panel takes the remaining space (`Expanded`). When the content is taller than the viewport the intrinsic height wins instead and the screen scrolls, so the 600 px fit the R-064 lockout test needs is kept (the lockout, PIN widget, biometric and forgot-PIN tests all still pass).
- Re-render confirms: both panels now reach the bottom edge in every combination; the lock screen's white panel and the setup screen's form (centred in the stretched panel) read as finished sheets.

### F-02: Settings theme segmented control wrapped badly (should-fix)

- Seen in: `settings_en_phone_light.png` ("Follow system theme" wrapped to three lines, one word per line) and `settings_fa_phone_dark.png` ("پیروی از تم سیستم" wrapped to two uneven lines).
- Root cause: the segment labels inherited the theme's `labelLarge` (14 px) in ~100 px segments.
- Fix: `lib/features/more/settings_page.dart` sets `LocketTypography.labelMedium` (12 px) on the three segment labels. No string changed.
- Re-render confirms: "Follow system theme" is two tidy lines, "Light theme" two lines with the checkmark, "Dark theme" one line; the Persian label is two tidy lines.

### F-03: Monthly report chart x-axis labels were clipped to one digit (must-fix, pre-existing)

- Seen in: `report_en_phone_light.png` ("1", "8", "1", "2", "2", "3") and `report_fa_phone_dark.png`. The labels were meant to be 1, 8, 15, 22, 29, 31.
- Root cause (pre-existing, not from the R-093 rebuild — the rebuild only changed bar colours): the label row built one `Expanded` per day, so each label got an ~11 px slot and "15"/"22"/"29"/"31" were clipped to their first digit. A second, RTL-only half of the same bug: the `Row` mirrors in Persian mode while the painted bars do not, so the labels sat under the wrong bars in fa mode.
- Fix: `lib/features/accounting/spending_report_page.dart` replaces the row with a new `_DayLabels` widget that positions each label under its own bar at the same physical x as the bar (clamped to stay on screen), in both locales. Days past the end of the month never appear (February has no day 29) and an empty month renders nothing instead of dividing by zero.
- Re-render confirms: labels read 1, 8, 15, 22, 31 (en) and ۱, ۸, ۱۵, ۲۲, ۳۱ (fa), aligned with the bars.

### F-04: The 29 and 31 labels printed on top of each other (must-fix, found on re-render)

- Seen in: the first re-render after F-03 — "29" and "31" overlapped at the right edge. Two days apart is only ~21 px at phone width, but each label box is 36 px wide.
- Fix: `_DayLabels` drops colliding boxes from the left, with the last day (the month end) always winning. A 31-day month shows 1, 8, 15, 22, 31; a 30-day month shows 1, 8, 15, 22, 30.
- Re-render confirms: no overlap in en or fa; the October bar (day 5) sits correctly between labels 1 and 8.

### F-05: Bank card face pooled empty gradient at the bottom (should-fix)

- Seen in: `bank_en_phone_light.png` — about 50 logical px of bare gradient under the View history button. The pager stretches every card to the tallest card's height, so the shorter card had slack; on the pale Ledgerly card it was invisible, on the vivid gradient it showed.
- Fix: `lib/features/accounting/bank_account_card.dart` centres the face content vertically (`MainAxisAlignment.center`), so the slack splits above and below instead of pooling at the bottom. No layout or behaviour changed when there is no slack.
- Re-render confirms: the content sits centred in the card in both locales.

## Harness fix (not an app bug)

- H-01: the first History renders showed the empty state ("No history yet") because the seeded ledger documents carried `accountId: 'acc-1'` while `AccountHistoryPage` loads `documentsForAccount(widget.account.id)` (`'a1'`). The seed in `test/screenshots_test.dart` now uses the account id. The re-render shows the account header card (bank name, masked card, current balance) and the two seeded transactions (+200,000 Toman green, -50,000 Toman red, with dates). No production code changed.

## Open items

### O-01: The L logo renders as a solid black square in the harness (needs the owner)

- Seen in: the lock screen, the Settings hero and the app shell — everywhere `SvgPicture.asset('assets/brand/locket-logo.svg')` is used. The logo file uses a `<style>` block (`.cls-1{fill:#fefbed;}.cls-2{fill:#343a40;}`) for its fills, and flutter_svg logs `unhandled element <style/>` and draws everything with the default black fill. The same black square appears in the R-086 renders, so it predates this redesign.
- Why it is open, not fixed: the task brief forbids changing `assets/brand/locket-logo.svg`, and the fix is in that file (inlining the two fills as presentation attributes keeps the logo identical). Whether the real phone shows the same black square cannot be settled from this VM — the harness and the phone use the same library and the same file, so it probably does, but only the owner can confirm by looking at his lock screen.
- Ask the owner: on his phone, is the logo on the lock screen a black square, or the cream square with the dark L? If it is black, the fix is a logo-file change that needs his explicit approval.

### O-02: FABs render with a thick black ring in the harness (harness artifact, no action)

- Seen in: the Notebook and Authenticator "Add" FABs (and Other Assets). The identical ring appears in the R-086 renders, so it predates this redesign. It is the test rasterizer drawing the FAB elevation/shadow as a solid outline; no border is set in the theme or the pages. Not fixed, not an app bug.

## Minor notes (left as-is)

- N-01: the Dashboard "Assets Count" card subtitle ("Toman · USD · gram · unit") wraps with "unit" alone on the second line at phone width. Cosmetic; shortening it needs a string decision, so it is left for the owner to notice.
- N-02: the History and Monthly Report sub-pages use a smaller page title than the five main destinations. Consistent between the two sub-pages; left as the existing sub-page pattern.
- N-03: the Daily rates empty state shows a trend icon twice (the card header tile and the empty-state illustration). Normal empty-state pattern; left.
- N-04: the Sync page in the harness shows only the "Synchronization is not configured in this build" banner — the test environment has no Supabase, so the sign-in form cannot be rendered there. Harness limitation, not an app finding.

## Verification

- `flutter analyze`: clean (whole tree).
- `flutter test`: 1030/1030 pass (baseline 1028 at the start of R-093; +2 from the Stage 1 contrast tests; the audit fixes changed no test and added none).
- Renders re-generated after every fix and re-inspected: lock, PIN setup, Settings, report, history, bank card — en + fa, light + dark.
- Verified only in widget tests, CI and harness renders, not on a real phone. The owner still needs to see the Electric Cobalt look on his phone with the next version (R-094) — including O-01, the logo.
