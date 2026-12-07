# UI/UX Audit — Locket R-139 Redo (D-156)

- **Date:** 2026-12-07
- **Branch:** `redo-design-tokens-r139` (commit `914d8cd7`, PR #6 — phase 1, the R-139 redo)
- **Auditor:** phase 2, read-only audit of the running application as rendered by the screenshot harness
- **Reference look:** the owner's two ChatGPT dashboard mockups (`~/workspace/user/media_library/image/image-ddd57a23.png` dark, `image-d2fc3235.png` light) — neutral base, minimal premium feel, black primary button in light / white in dark, sparse blue accent, no glowing hero
- **Token source:** `docs/design-tokens.css`; token rules in `DECISIONS.md` D-156

## Verdict

The redo does what D-156 asked. The literal `--primary` is the main-action fill only
(black button in light, off-white in dark), the accent blue is sparse and reserved for
icons, selected states and the countdown ring, and the dark hero is deep (`#1F1F1D`),
never the bright `#7AA7FF` flood. Contrast passes WCAG AA on every pair checked
(see §5). RTL mirroring is correct throughout, 320 px renders do not overflow, and
1.3x text scale does not overflow either.

No Critical issues were found. The one High issue is a safety judgement, not a crash
or a broken layout: the "Balance looks wrong?" banner — the guard against the exact
R-104 failure — is styled as a calm info notice and its risky action ("Accept") is
the prominent primary button. Everything else is Medium polish or Low detail. The
app is shippable from a visual standpoint; the High item and the Medium items in §3
are what phase 3 should fix first.

**Counts:** Critical 0 · High 1 · Medium 8 · Low 11

## 1. Methods

### How the app was inspected

The audit inspected the application as rendered by the project's screenshot harness,
`test/screenshots_test.dart`, not by reading source alone. The harness pumps real
screens with the bundled Vazirmatn font and Material Icons, in both themes and both
locales, and writes PNG renders to `test/goldens/`.

Commands run by the auditor (read-only; no `--update-goldens`, no code changed):

```
LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart
# -> 00:25 +2: All tests passed! (2 screenshot tests, renders match the phase 1 goldens)

flutter test
# -> full suite (see §1.1 for the outcome)
```

### Coverage

| Axis | Covered |
|---|---|
| Themes | Light + Dark |
| Locales | English (LTR) + Persian (RTL, Jalali dates, Persian digits) |
| Phone | 390x844 @2x (main set) |
| Narrow | 320x844 @2x (Authenticator, History, Other Assets, Settings) |
| Short | 390x600 (Dashboard) |
| Large text | 1.3x text scale (Dashboard fa, Settings en) |
| Desktop | 1280x800 (Dashboard fa, Notebook en) |
| States | SMS reason banner, held-balance banner, forgot-PIN sheet, QR camera-error screen, authenticator backup/restore sheets, export confirmation dialog, sync sign-up form, unconfigured sync page, detected-senders empty state (Windows) |

Renders personally inspected with vision (36 files): all Dashboard variants
(en/fa, light/dark, desktop, short, text-scale, both banners), Bank (en light/dark,
fa light/dark), Accounting (en light, fa dark), Other Assets (en light, fa dark),
Authenticator (en light/dark, narrow en light), Notebook (en light/dark, desktop),
Vault (en light, fa dark), Reminders (en light, fa dark), Settings (en light/dark,
narrow fa dark, text-scale en light), Sync (en light), Sync sign-up (en light),
History (en light, narrow fa light), Monthly report (en light, fa dark), Lock
(en light/dark), PIN setup (en light), app shell (en/fa light), forgot-PIN sheet
(en light), QR error (en light), backup sheet (en light), restore sheet (fa light),
export dialog (en light), detected senders (fa light). The remaining 65 goldens are
theme/locale variants of these same screens; they were not all opened individually,
and the report says so where a claim rests on a variant.

### What was NOT inspected — the no-device caveat

No Appium run and no real device is available on this VM. Everything below rests on
the harness renders. Not covered by this audit and still the owner's, per
`MANUAL_DEVICE_TESTING.md` §§1–7: the SMS pipeline on a real phone, notifications
and Paid/Snooze actions, exact alarms, autostart/reboot, `FLAG_SECURE`, the
full-backup restore round-trip, T3/T4 sync and the Live pill, touch targets and
scroll physics on a real screen, and anything that needs interaction beyond the
harness's scripted taps (add-transaction sheet, add-asset form, add-profile and
credential detail, profile detail, dues detail, Lock Settings, Notifications
settings, the signed-in sync state, language/appearance pickers, PIN-entry error
state, balance-hide state, empty bank/history states). The harness renders only the
first viewport of scrollable pages; content below the fold was not seen.

A harness artifact, not an app defect: the two `shell_*` renders show the Flutter
debug banner in the top corner, because `runShots` pumps `MyApp()` directly without
`debugShowCheckedModeBanner: false`. The standalone screen renders do not show it.

### 1.1 Verification status of the audited commit

- `LOCKET_SCREENSHOTS=1 flutter test test/screenshots_test.dart` — 2 tests, all passed
  (renders byte-match the phase 1 goldens, so the renders inspected here are exactly
  what the audited commit produces).
- Full `flutter test` — **1348 tests, all passed** (04:59, re-run read-only by
  the auditor on 2026-12-07; confirms the phase 1 claim of 1348 green).

## 2. What passes — the redo against D-156 and the reference look

- **Literal primary, applied consistently.** The main action is a black filled button
  in light and an off-white filled button in dark on every screen checked:
  Dashboard "Try again", Bank/Accounting "Check SMS", "Monthly report",
  Authenticator "Add account"/"Back up", Notebook "Add profile", Reminders
  "New due", sync "Create account", sheets ("Save", "Sign in"). No screen still
  uses a blue primary.
- **Sparse accent, used correctly.** Blue appears only for icons, icon tiles,
  selected segments/tabs, the active nav item, check marks, the authenticator
  countdown ring, links and focus. It never floods a surface. The selected nav
  item (Dashboard, blue icon + blue label + pill) and the selected segments
  (Accounting, Vault) read clearly.
- **Deep hero, no flood.** Light hero is `#141414` with white content (18.42:1);
  dark hero is `#1F1F1D` with off-white content (14.85:1). No `#7AA7FF` flood
  anywhere. The hero count pills stay translucent white over the hero.
- **Bank cards keep per-bank gradients** (D-143(1)) with white text; the checked
  gradients pass AA on their lightest stop (Mellat `#9E1C1C` 7.96:1, Tejarat
  `#1D4E89` 8.39:1, Saman `#7C2D12` 9.37:1).
- **RTL is correct.** Mirroring, chevron direction, Persian digits, Jalali dates
  (`۱۴۰۵/۰۷/۱۵ ۱۲:۰۰`), and right-aligned layouts are right in every fa render
  checked, including the fa shell navigation labels (داشبورد، حسابداری، یادآورها،
  گاوصندوق، بیشتر).
- **Responsive, no overflow.** 320 px renders do not overflow: authenticator
  emails ellipsize (`meelad@example…`), "Back up"/"Restore" stack full-width,
  history amounts shrink via FittedBox. 1.3x text scale wraps instead of
  overflowing (one truncation, see L-1).
- **Good empty states.** Reminders (bell + "Add a cheque, installment or bill and
  Locket will remind you"), detected senders (Windows: "SMS reading is available
  on Android only"), and the sync sign-up explainer all tell the user what to do
  next instead of showing a blank page.
- **Good safety copy where it counts.** The authenticator backup sheet warns in a
  proper amber warning container that the password "is never stored anywhere and
  cannot be recovered"; the export dialog and the Settings export row both state
  plainly that the file contains no passwords, secrets or CVV2 codes; the forgot-PIN
  sheet explains the two-step reset before asking for a password.

## 3. Prioritized findings

Severity means: **Critical** — broken, misleading or data-risking; **High** — likely
to cause a wrong action or real user harm; **Medium** — a real UX or design defect
worth fixing in phase 3; **Low** — polish, edge case, or a question to confirm.

### High

#### H-1 — The "Balance looks wrong?" banner reads as routine info, and its risky action is the primary button

- **Evidence:** `test/goldens/r096_dashboard_balance_en_light.png` (and the
  fa/dark variants). The banner is a pale-blue info container with blue text; only
  the small amber icon tile signals "warning". Its actions are a quiet blue text
  link ("Ignore") and a filled black primary button ("Accept").
- **Location:** Dashboard, `lib/features/dashboard/balance_check_banner.dart`.
- **Why it matters:** this banner is the guard against the exact R-104 failure
  (a campaign SMS once parsed as a 2 Toman balance). "Accept" writes the stated
  balance into the ledger — the risky action — while "Ignore" drops it. As drawn,
  the banner looks like the routine SMS reason banner below it, and the visual
  hierarchy pushes the user toward the risky tap. The info styling and the
  primary-Accept choice are deliberate per the code comment (D-137: "a warning,
  not an error… Accept is the primary action"), so this is a decision to
  reconsider, not an oversight — but the R-104 history is the reason to
  reconsider it.
- **Recommendation:** style the banner with the warning tokens (amber container
  `#F6EBCB`, brown text `#8F5A00`, as the authenticator backup sheet already
  does) so it cannot be mistaken for an info notice; demote "Accept" to an
  outlined button and give "Ignore" equal weight, or require a confirm step for
  Accept when the stated balance differs by an order of magnitude. Owner decides;
  record the decision.

### Medium

#### M-1 — The daily spending chart has no value scale: a lone bar whose value is unreadable

- **Evidence:** `test/goldens/report_en_phone_light.png`,
  `test/goldens/report_fa_phone_dark.png`. "Daily spending" shows one tall, thin
  blue bar and x-axis day labels (1, 8, 15, 22, 31) — no y-axis, no gridline
  values, no value label on the bar. The reader cannot tell whether the bar is
  50,000 or 5,000,000 Toman. The bar is also so thin it reads as a line, not a bar.
- **Location:** Monthly report, daily spending chart.
- **Recommendation:** put the value on the bar (or above it) and add a light
  y-axis with at least the max value in Toman; widen the bars. A chart without a
  readable value is decoration.

#### M-2 — History rows show only the generic kind label, never what the transaction was

- **Evidence:** `test/goldens/history_en_phone_light.png` — both rows read
  "Transaction" + date; the seeded descriptions never appear. Verified in code:
  the row title is `_kindLabel(doc.kind)` (`lib/features/accounting/account_history_page.dart:280`);
  the detail lines carry only a stated balance and a reason, never the
  description.
- **Location:** Account history.
- **Recommendation:** show the transaction description (merchant / SMS text) as
  the row title when one exists, with the kind as a secondary label; keep the
  date as the subtitle. Two same-day transactions are currently indistinguishable
  except by amount.

#### M-3 — "Check SMS" has two different treatments, and Accounting stacks two competing primaries

- **Evidence:** `test/goldens/bank_en_phone_light.png` and
  `test/goldens/accounting_en_phone_light.png` — "Check SMS" is a filled black
  primary button; `test/goldens/dashboard_en_phone_light.png` — the same action
  inside the black hero is an outlined button. On Accounting, "Monthly report"
  and "Check SMS" are two stacked full-width black buttons of different widths,
  so the screen has two primary actions competing.
- **Location:** Dashboard hero, Bank Accounts page, Accounting page.
- **Recommendation:** give "Check SMS" one treatment everywhere (filled primary
  on light surfaces; on the dark hero, keep the outlined form but document it as
  the on-hero variant, not a second primary). On Accounting, demote one of the two
  stacked buttons to outlined/secondary — one primary per screen.

#### M-4 — On the QR camera-error screen the "Try again" button is black-on-black

- **Evidence:** `test/goldens/r096_qrerror_en_light.png`. The camera screen is
  always black, but "Try again" uses the light-theme primary (`#141414`), so the
  button's shape is invisible against the background — only its white label
  reads. "Enter manually" (outlined, blue edge) is the only button that looks
  like a button.
- **Location:** QR scanner error state.
- **Recommendation:** on the always-black camera surface use the dark-theme
  primary (off-white fill) or an outlined button for "Try again".

#### M-5 — Unvalued assets show a bare "—" with no explanation; only BTC gets the hint

- **Evidence:** `test/goldens/assets_en_phone_light.png` (same in fa/dark). USD
  and Gold rows show "—" for the value and only "Quantity: 850 USD" /
  "Quantity: 12.5 gram" beneath; the BTC row adds "No rate yet. Open this asset
  and choose its symbol to price it." The "—" reads as zero or as missing data,
  and the copy icon on those rows copies nothing meaningful.
- **Location:** Other Assets list.
- **Recommendation:** show the same "No rate yet" hint line under every unvalued
  asset (and hide/disable the copy action while there is no value to copy).

#### M-6 — PIN setup has a large dead zone between the header and the form

- **Evidence:** `test/goldens/pinsetup_en_phone_light.png`. Between "Set PIN" and
  the "Enter PIN" field there is roughly 40% of the screen height of empty white
  sheet. The form looks lost at the bottom of the page.
- **Location:** PIN setup screen.
- **Recommendation:** move the fields up under the header or vertically centre
  the form content in the sheet.

#### M-7 — Authenticator cards waste vertical space and hide edit/delete as small bare icons

- **Evidence:** `test/goldens/authenticator_en_phone_light.png` (and the narrow
  render). Each card has a large empty gap between the code row and the
  edit/delete row; edit (blue pencil) and delete (red trash) are small unlabeled
  icon buttons sitting far from the account they act on. The search field also
  shows a clear (X) button while empty (see L-7).
- **Location:** Authenticator page.
- **Recommendation:** compact the card (code row + actions on one row, or an
  overflow menu per account) and give Delete a text label or a confirm step that
  names the account — deleting a TOTP account is destructive and currently one
  small red icon away.

#### M-8 — The light-mode hero is a large black block; the reference look has no hero block at all

- **Evidence:** `test/goldens/dashboard_en_phone_light.png` vs the owner's light
  mockup (`image-d2fc3235.png`): the mockup opens with a greeting and two light
  stat cards; the app opens with a black hero that is the biggest, darkest mass
  on the screen. The dark hero is fine (deep, subtle). The light hero follows
  D-156 literally (flood `#141414`), so this is a direction question for the
  owner, not a defect in the redo.
- **Location:** Dashboard hero.
- **Recommendation:** owner to confirm: keep the black hero as the app's
  signature (it does make the total balance unmissable), or soften it toward the
  mockup — a light surface card with black text and a black primary button
  beneath it. If kept, consider reducing the hero's height/padding so the
  balance does not dominate the whole first screen.

### Low

#### L-1 — At 1.3x text scale, labels wrap and one truncates

- **Evidence:** `test/goldens/r096_textscale_dashboard_fa_light.png` — the
  Overview card labels ("مجموع بانک‌ها", "تعداد دارایی‌ها") wrap to two lines and
  crowd the values; `test/goldens/r096_textscale_settings_en_light.png` —
  "Notifications & backgro…" truncates with an ellipsis. Nothing overflows, but
  the truncation hides the row's meaning.
- **Recommendation:** allow the settings row label to wrap to two lines (or
  shorten the label to "Notifications"), and let the Overview cards grow taller
  instead of squeezing the value.

#### L-2 — "Restore full backup" wraps to two lines while "Full backup" beside it is one line

- **Evidence:** `test/goldens/r096_export_en_light.png` (seen behind the export
  dialog). Two buttons in the same row end up different heights.
- **Recommendation:** equal-height buttons in the row; shorten the label
  ("Restore backup") or let both buttons size to the taller one.

#### L-3 — Lock-screen keypad keys look different in light and dark

- **Evidence:** `test/goldens/lock_en_phone_light.png` vs
  `test/goldens/lock_en_phone_dark.png`. In dark the keys are filled circles; in
  light the digits float on the sheet with no visible key background, so the
  light keypad reads as bare text rather than buttons.
- **Recommendation:** use the same key treatment in both themes (filled circles
  in both, or text-only in both).

#### L-4 — The Persian zero in the Reminders summary reads as a bullet, and the values have no unit

- **Evidence:** `test/goldens/reminders_fa_phone_dark.png` — Pay / Receive / Net
  show "۰" as a tiny dot, easily mistaken for decoration; no "Toman" unit is
  shown (the EN render shows plain "0" too).
- **Recommendation:** show the unit with the values ("۰ تومان") or use a
  tabular/larger digit style for the zero state.

#### L-5 — Latin text inside RTL rows renders its trailing punctuation on the wrong side

- **Evidence:** `test/goldens/vault_fa_phone_dark.png` — profile descriptions
  render as ".Personal email with 2FA" (the full stop jumps to the left end).
  The same seed strings appear in the Notebook fa renders.
- **Recommendation:** isolate Latin strings in RTL rows (Unicode isolates or a
  `Directionality` wrapper) so trailing punctuation stays with its sentence.

#### L-6 — "Sign in" is not visually distinct from the sentence around it

- **Evidence:** `test/goldens/sync_signup_en_phone_light.png` — "Already have an
  account? Sign in" renders as one uniform line of text; the tappable part does
  not look tappable.
- **Recommendation:** render "Sign in" in the accent colour (and/or underlined).

#### L-7 — The Authenticator search shows a clear (X) button while empty

- **Evidence:** `test/goldens/authenticator_en_phone_light.png` (also the 320 px
  render). A clear button with nothing to clear is noise and invites a tap that
  does nothing.
- **Recommendation:** show the clear button only when the field has text.

#### L-8 — The unconfigured sync page is a near-empty screen

- **Evidence:** `test/goldens/sync_en_phone_light.png` — a hero card, one info
  banner ("Synchronization is not configured in this build"), and nothing else.
- **Recommendation:** either hide the sync entry when the build is unconfigured
  or say what the user should do (this is a build configuration, not something
  the user can fix — so say that in one line).

#### L-9 — No "Add bank account" action is discoverable from the Bank/Accounting screens

- **Evidence:** `test/goldens/bank_en_phone_light.png` — the page ends with the
  SMS explainer and a large empty area; no add-account button is visible in the
  viewport, and a code search found no add-account entry point in the bank
  pages (the card gear opens an account-details dialog; accounts appear to
  arrive via SMS sender confirmation).
- **Recommendation:** verify on device: if manual account creation exists, put
  its entry point on the Bank page; if accounts only arrive via SMS detection,
  say so on the empty area instead of leaving it blank.

#### L-10 — On desktop the "Daily rates" card leaves half its width empty

- **Evidence:** `test/goldens/dashboard_fa_desktop_light.png` (1280x800). The
  centred column is right for desktop, but the rates card's content is all
  right-aligned with the left half blank.
- **Recommendation:** on wide layouts, use two columns for the rates/overview
  sections instead of stretching single-column cards.

#### L-11 — The "Assets Count" subtitle is a wrapping unit list

- **Evidence:** `test/goldens/dashboard_en_phone_light.png` — "Toman · USD ·
  gram · unit" wraps to two lines under the count. It reads like metadata, not
  information.
- **Recommendation:** replace with a plain summary ("4 assets") or drop the
  subtitle; the per-asset rows already carry the units.

## 4. Redesign roadmap (phase 3 order)

1. **Safety first (H-1).** Restyle the balance-check banner with warning tokens
   and rebalance Accept/Ignore. Owner decision required — this is the one item
   that touches money data.
2. **Make numbers readable (M-1, M-2, M-5).** Value labels on the spending chart;
   descriptions as history row titles; the "No rate yet" hint on every unvalued
   asset. These three are the biggest information gaps in the app.
3. **One primary per screen (M-3, M-4).** Unify "Check SMS"; fix the QR "Try
   again" button on the black camera surface.
4. **Tighten the two loosest screens (M-6, M-7, M-8).** PIN setup dead zone,
   authenticator card density and destructive-action affordance, and the
   owner-confirmed hero direction for light mode.
5. **Polish pass (L-1…L-11).** Text-scale truncation, button heights, keypad
   consistency, bidi punctuation, link affordances, empty states. Small,
   independent, good for a single pass with fresh renders.
6. **Re-render and re-audit.** Regenerate the 101 harness renders after the fixes
   and re-inspect; then the owner does the device checks in
   `MANUAL_DEVICE_TESTING.md` §§1–7, which no harness render can replace.

## 5. Contrast checks (measured, not claimed)

Computed from the token values in `lib/core/design_system/colors.dart` against
WCAG AA (4.5:1 text, 3:1 graphics). All pass.

| Pair | Ratio | Verdict |
|---|---|---|
| White on hero `#141414` (light) | 18.42:1 | Pass |
| Off-white `#F3F3F0` on dark hero `#1F1F1D` | 14.85:1 | Pass |
| White on Mellat card `#9E1C1C` | 7.96:1 | Pass |
| White on Tejarat card `#1D4E89` | 8.39:1 | Pass |
| White on Saman card `#7C2D12` | 9.37:1 | Pass |
| Accent `#2056D6` on primary container `#E8EFFD` (light) | 5.41:1 | Pass |
| Accent `#7AA7FF` on primary container `#172A52` (dark) | 5.91:1 | Pass |
| Muted `#6B6B67` on page `#F6F6F4` / on white (light) | 4.95 / 5.35:1 | Pass |
| Secondary `#52524E` on page `#F6F6F4` (light) | 7.25:1 | Pass |
| Muted `#8A8A85` on card `#151514` (dark) | 5.27:1 | Pass |
| Warning `#8F5A00` on `#F6EBCB` (light) | 4.87:1 | Pass |
| Warning `#E3B04B` on `#3A2E12` (dark) | 6.70:1 | Pass |
| Success `#17794F` / danger `#B93A31` on white (light) | 5.41 / 5.66:1 | Pass |
| Success `#4CC38A` / error `#FF7A6E` on their dark containers | 6.17 / 6.04:1 | Pass |
| Info `#0E6F8E` on `#DCF1F8` (light) / `#5BC0E8` on `#10303D` (dark) | 4.88 / 6.71:1 | Pass |
| Accent `#2056D6` on white (light, links) | 6.24:1 | Pass |

Colour is never the only carrier of meaning in the renders checked: money in/out
use labels plus up/down arrows, history amounts use an explicit sign, the
authenticator ring has a numeric countdown, and the segmented controls use a check
mark plus fill. The one place where meaning leans on colour alone is the
Reminders summary (Pay red / Receive green / Net blue) — the labels are present,
so it passes, but the numbers themselves are colour-coded without a sign on
Receive; consider a `+`/`−` sign on all three values.

## 6. Coverage gaps (what this audit did not see)

- The 65 goldens not opened individually (theme/locale variants of the screens
  in §1). No defect is claimed or cleared for a variant that was not opened.
- Below-the-fold content on scrollable pages (Dashboard "Quick actions" and any
  dues section, the lower half of Settings, the full Notebook detail flow).
- Every interactive flow the harness does not script: add-transaction sheet,
  add-asset and add-profile forms, credential detail, dues detail, Lock Settings,
  Notifications settings, signed-in sync state, language/appearance pickers,
  PIN-entry error state, balance-hide state, empty bank/history states, and the
  authenticator reveal-code interaction (codes render masked as dots in the
  harness).
- All device-level behaviour: real SMS, notifications, alarms, autostart,
  `FLAG_SECURE`, backup restore round-trip, sync, touch targets, scroll physics.
  See `MANUAL_DEVICE_TESTING.md` §§1–7 — still the owner's checks.

## 7. Files

- This report: `docs/audits/UI_UX_AUDIT_2026-12-07.md`
- Renders cited: `test/goldens/*.png` (101 files, regenerated in phase 1, not
  committed — see the note at the top of `test/screenshots_test.dart`)
- Reference look: `~/workspace/user/media_library/image/image-ddd57a23.png`
  (dark), `image-d2fc3235.png` (light) — outside the repo
- Token source: `docs/design-tokens.css`; decisions: `DECISIONS.md` D-156
