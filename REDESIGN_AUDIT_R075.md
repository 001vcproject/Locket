# REDESIGN_AUDIT_R075.md: Design audit of the v0.7.0 design (R-075, Phase 0)

Phase 0 of the R-075 redesign. Docs only; no code changed. The owner
rejected the v0.7.0 redesign (R-072) after seeing it on his phone: the
theme, colours and appearance were not what he wanted. This audit names
concretely what feels wrong in the shipped design, verified against the
code, and records what must stay. The R-072 feature inventory
(`REDESIGN_AUDIT.md`, 1,041 lines) is reused, not redone; section 4
confirms it still holds.

Scope: `lib/core/design_system/` (colors, theme, typography, spacing,
icons, contrast, components) and the screens built on it: Dashboard,
Accounting bank cards, Notebook list/detail, Authenticator list,
More/Settings, sync page, PIN lock screen. Read 2026-12-03, against
main head e0189a0 (v0.7.0).

## 1. Findings — what makes v0.7.0 feel wrong

### F1. Electric Cobalt #536DFE is too saturated and too dominant
- `colors.dart`: `LocketColors.cobalt = Color(0xFF536DFE)` is the
  `primary` in BOTH themes (`LocketColorScheme.light` and `.dark`,
  `primary: LocketColors.cobalt`). There is no light/dark step: the
  same raw, fully saturated blue is the primary fill, the focus
  border, the text-selection colour, the tab indicator, the progress
  colour, the navigation indicator tint, and the PIN keypad dot/fill
  (`theme.dart` progressIndicatorTheme, inputDecorationTheme,
  textSelectionTheme; `pin_keypad.dart:79,83,130`).
- The white label on that cobalt is 4.21:1 — below the 4.5:1 text bar
  — and the code itself records the exception (`colors.dart`, D-047)
  instead of fixing it. A primary colour that needs a documented
  contrast exception is a sign the colour is wrong, not the rule.
- Effect: cobalt is the loudest thing on every screen, in both
  themes. Nothing in the app is allowed to be quieter than the
  button colour, so the whole app shouts.

### F2. Five per-module accent colours create visual noise
- `colors.dart` gives every module its own accent, each with light
  and dark values: Dashboard sky `#0369A1`/`#38BDF8`, Accounting teal
  `#0F766E`/`#2DD4BF`, Notebook violet `#6D28D9`/`#C4B5FD`,
  Authenticator rose `#BE185D`/`#F9A8D4`, More slate `#475569`/`#B6C2D2`.
- The accents are not used sparingly. Every `LocketCard` with a
  `module` grows a 4 px accent bar across its top edge
  (`components/cards.dart`); every `PageHeader` gets a 48 px accent
  rule under its title (`core/widgets/page_header.dart:53`); every
  `LocketSectionHeader` gets an accent bar
  (`components/section_header.dart:48`); icon tiles, hero chips and
  list rows repeat the module container + accent
  (`dashboard_page.dart:100-119,168-185,473-486`,
  `bank_account_card.dart:341-362`,
  `daftarche_page.dart:376-396`, `settings_page.dart:125-184`).
- The Dashboard alone shows four of the five: its own sky, plus teal
  and violet shortcut tiles, plus the chart bars coloured cobalt,
  sky, teal and violet (`dashboard_page.dart:529-531`). A single
  screen carries sky + teal + violet + cobalt. The rose Authenticator
  is deliberately the most distinct hue (D-047), which makes the
  security section look like a different app.
- Effect: colour is used to label modules, so colour is everywhere
  and means nothing. The eye has no resting place.

### F3. The Dashboard hero is oversized and heavy
- The hero balance is `balanceHero`: 40 px, w800, tight tracking
  (`typography.dart`), rendered in a full-width card that also holds
  an "Active" pill, a scope line, a progress bar and two chips before
  the action (`dashboard_page.dart`, hero card). Page titles are
  30 px w800 (`pageTitle`). The hierarchy has only two gears — huge
  and bold — with nothing light in between.
- The progress bar is cobalt on a neutral track
  (`dashboard_page.dart`, `LinearProgressIndicator`, `color:
  colors.primary`), so a decorative "bank share" figure reads as a
  second primary action. The hero then ends in one large
  full-width, fully-rounded (`rounded: true`, `LocketRadii.full`)
  cobalt button (`LocketPrimaryButton`, `buttons.dart`).
- Effect: the first thing on the home screen is a giant number, a
  blue bar and a giant blue pill-button. It feels like a banner
  advert, not a private ledger. The rates card, summary cards and
  chart are pushed below the fold on a phone.

### F4. The cobalt-tint "Active" pill
- `components/status_pill.dart`: the pill background is
  `colors.primaryContainer` — `#E2E7FF` in light, `#2B355E` in dark —
  with cobalt-step text and a cobalt dot. It sits in the hero next
  to the total balance, where it competes with the number it labels.
- "Active" is an identity state, not a status, yet it is dressed in
  the loudest colour family in the system. A status pill should
  whisper; this one is blue on blue.
- Effect: the pill adds a third cobalt element to the hero (pill +
  progress + button) and teaches the eye that blue means "normal".

### F5. Semantic colours are loud, not muted
- `colors.dart`: success `#15803D`/`#4ADE80`, warning `#B45309`/
  `#FBBF24`, error `#B3261E`/`#F2B8B5`. The dark-theme values in
  particular (`#4ADE80` bright green, `#FBBF24` bright amber) are
  fully saturated signal colours. They sit next to the saturated
  cobalt and the five module accents, so a gain in the history list
  or a warning banner reads as loudly as a primary button.
- Effect: status and action compete for attention at the same volume.

### F6. Typography is heavy, not editorial
- `typography.dart`: display/headline/title weights are w700–w800
  throughout; `pageTitle` is w800, `balanceHero`/`balanceLarge`
  w800, section titles w700. There is no light-weight display
  style in the system at all — the lightest large text available
  is w700.
- Effect: every heading and every number shouts. A private-banking
  feel needs light display numerals with weight contrast, not
  uniform bold.

### F7. The navigation indicator is a cobalt tint in both themes
- `theme.dart` (navigationBarTheme / navigationRailTheme):
  `indicatorColor: colors.primaryContainer` — the same cobalt tint
  as the "Active" pill. The selected destination is marked by a
  blue pill, so the navigation repeats the hero's colour story
  instead of staying neutral.
- Minor, but it is one more cobalt surface on every screen.

## 2. What must change (Phase 1 + Phase 2)

1. Remove Electric Cobalt entirely. One accent only, everywhere:
   warm Brass/Gold (D-051). No per-module colours: modules are
   distinguished by layout, typography and icons, never by colour.
   Delete the `LocketModule` accent map, the card accent bars, the
   page-header accent rule and the section-header accent bar.
2. Rebuild the Dashboard hero: smaller, light-weight display
   balance; no cobalt progress bar; no "Active" pill in a colour
   tint; the primary action becomes a quiet gold fill with charcoal
   text, standard corners, and only where an action is genuinely
   primary.
3. Mute the semantic colours (soft sage / muted amber / muted brick,
   D-051) so status never competes with the brass accent.
4. Rebuild the typography scale: light-weight display numerals,
   small tracked section labels, generous whitespace; restraint over
   decoration. The w800-everywhere hierarchy goes.
5. Make the navigation indicator neutral (surface tone), not a
   colour tint.
6. Fix the primary-button contrast properly this time: no documented
   exception. The brass ramp in D-051 is contrast-checked; see the
   open point in D-051 about the brass fill + charcoal label (3.72:1)
   — Phase 1 must resolve it (deeper fill with ivory text, or brass
   reserved for large display use).

## 3. What is GOOD and must stay

- **Charcoal/Ivory base** (`#343A40` / `#FEFBED`): the brand colours
  from the owner's logo; they are the one part of the palette the
  owner chose himself and never rejected. Light theme ivory
  surfaces, dark theme deep charcoal surfaces, never pure black.
- **Vazirmatn only** (R-040): the single font family, bundled
  locally, with the central typography scale and tabular figures
  for amounts. Keep the structure; change the weights.
- **Hairline structure where it exists**: flat cards (elevation 0)
  with a hairline border (`components/cards.dart`, `theme.dart`
  cardTheme), hairline dividers, generous section gaps
  (`sectionGap: 32`). This quiet structure is the right skeleton
  for the new direction.
- **The uncropped icon** (R-074, D-049): the full logo artwork on
  Android and Windows. Untouched by this redesign.
- **All features, flows, data and security**: five destinations in
  order, SMS detection and ledger balance, bank cards with
  tap-to-copy, Notebook profiles/credentials, RFC 6238
  Authenticator, PIN + fingerprint lock, Supabase sync of
  everything (R-070), TGJU daily rates, theme switch, bilingual
  RTL/LTR with the central formatter (R-055, R-064). Nothing in
  this redesign changes behaviour — only how it looks.
- **The Design System shape itself**: one token file, one theme
  builder, reusable components, contrast helpers
  (`contrast.dart`) and contrast tests. The system stays; its
  colour and typography values change.

## 4. Feature-inventory confirmation (spot-check vs REDESIGN_AUDIT.md)

The R-072 inventory still holds for R-075. Spot-checked against the
current code (main head e0189a0):

- Five navigation destinations in order Dashboard / Accounting /
  Notebook / Authenticator / More, `LocketTheme` wired into
  `main.dart:114-115` — confirmed.
- Dashboard (hero, rates card, summary cards, shortcut tiles, chart),
  Accounting (bank cards, history, detected senders, Other Assets),
  Notebook (profile list/detail, sheets, presets), Authenticator
  (account list, countdown ring, QR scanner), More/Settings, sync
  page, PIN lock screen — all present with the same files the
  inventory lists. Confirmed by reading the screens named above.
- Drift since the R-072 audit: the inventory counted 51 lib files
  (~17,500 lines); the tree now has 67 lib files (~19,300 lines) —
  the difference is the new `lib/core/design_system/` directory
  (19 files) plus the R-074 icon work; no feature file was added or
  removed. The test map's 13 logic-only files still pass unchanged
  per the Phase 2 record (660 tests). No feature drift found.
- The audit's stale-copy finding (Sync page privacy note) was fixed
  in Phase 2 (D-050); no equivalent stale copy was found in this
  spot-check.

## 5. Audit method and limits

Read-only code review of the Design System tokens, components and
the key screens listed above, 2026-12-03. No phone was available;
the owner already saw the design on his phone and rejected it, so
this audit takes his verdict as the ground truth and explains it
from the code. Contrast ratios were computed with the WCAG formula
in `contrast.dart` (same math as the design-system tests).
