# Typography Audit — R-086 (Phase 1: Audit Only)

- Date: 2026-12-03
- Scope: every screen of Locket for text with wrong colours or inconsistent sizes, against the Design System (`LocketTypography`, `LocketColors` / Ledgerly palette D-052, `LocketTheme`).
- Method: static read/grep audit of `app/locket/lib/` only. No file under `lib/` or `test/` was edited. `flutter test` was not run (a parallel agent is testing in the tree); `flutter analyze` was not run because a grep-based audit settles every question below and the tree is shared. Contrast ratios were recomputed from the hex values in `colors.dart` with the WCAG 2.1 formula (the same formula as `lib/core/design_system/contrast.dart`).
- Excluded (per brief): `lib/features/accounting/bank_account_card.dart` and `lib/features/accounting/bank_accounts_page.dart` — a parallel agent is redesigning the bank card (R-085). The coordinator will have the card re-checked in the fix phase.
- Language: English only. No palette change and no layout redesign is proposed anywhere in this document.

## What the audit found, in one paragraph

30 findings: 3 high, 6 medium, 21 low. The single most important result is F-01: the Design System defines no colour on any text style, so every `Text` that uses a DS style without an explicit colour renders in the Material default — black at 87% opacity in light theme, white at 70% opacity in dark theme — instead of the Ledgerly Ink (`#1E2A32` / `#EDEFEA`). In dark theme that visibly dims a large share of the app's text and makes it inconsistent with the neighbouring text that does carry an explicit `onSurface` colour. That is the most likely cause of the owner's report that texts show with inappropriate colours. The other two high findings are genuine contrast failures below 4.5:1: the snackbar "Undo" action (1.99:1 light, 1.80:1 dark) and the QR camera-error screen's secondary button in light theme (1.21:1). Everything else that uses a Design System token colour passes 4.5:1 (see "Verified clean").

## Contrast numbers used in this document

Recomputed with the WCAG 2.1 formula from the hex values in `colors.dart`. All pairs below pass 4.5:1 unless marked FAIL.

| Foreground on background | Light | Dark |
|---|---|---|
| `onSurface` on page surface | 13.82:1 | 15.34:1 |
| `onSurfaceVariant` on page surface | 5.83:1 | 7.84:1 |
| `onSurfaceVariant` on `surfaceContainerHighest` (thinnest margin) | 4.65:1 | 4.82:1 |
| `primary` (teal) on page surface | 6.96:1 | 8.51:1 |
| `success` on page surface / on white card | 5.24:1 / 5.56:1 | 9.20:1 / 8.66:1 |
| `warning` on page surface | 5.59:1 | 9.69:1 |
| `error` on page surface / on white card | 5.56:1 / 5.90:1 | 7.45:1 / 7.01:1 |
| Banner content on its container (info / success / warning / error) | 6.31 / 4.78 / 5.20 / 4.89 :1 | 6.19 / 6.44 / 6.91 / 5.65 :1 |
| Danger button text on its fill | 5.90:1 | 7.45:1 |
| Unselected chip label on `surfaceContainerHigh` | 4.91:1 | 5.50:1 |
| No-colour text (F-01) on page surface: effective `#202020` / `#B8BABB` | 15.36:1 | 9.12:1 |
| Snackbar action, teal on inverse surface — FAIL | **1.99:1** | **1.80:1** |
| QR secondary button, ink on dark paper — FAIL (light only) | **1.21:1** | 15.34:1 |

---

## Cross-cutting / Design System findings

### F-01 (HIGH) — Text with a DS style but no explicit colour renders in the Material default, not the Ledgerly Ink

- Where: `lib/core/design_system/typography.dart` (every style has `fontFamily`/`fontSize`/`fontWeight`/`height` but no `color`); every call site below.
- What is wrong: `LocketTypography` never sets a colour. `ThemeData` merges the app's `textTheme` over the Material default text theme (`material_ui` 1.12.0 `theme_data.dart`: `textTheme = defaultTextTheme.merge(textTheme)`), so a null colour falls back to the default — `Colors.black87` in light theme, `Colors.white70` in dark theme. A `Text(style: LocketTypography.cardTitle)` therefore renders as generic Material black/white, not Ink `#1E2A32` / Dark Ink `#EDEFEA`. Effective rendered colours: light `#202020` (black 87% over Paper), dark `#B8BABB` (white 70% over Dark Paper). Contrast still passes (15.36:1 / 9.12:1), so this is a wrong-colour finding, not a contrast failure — but in dark theme the text is visibly dimmer and greyer than the intended near-white ink, and on the same screen it sits next to explicitly coloured `onSurface` text at full `#EDEFEA` (15.34:1), so two identical-looking roles render in two different greys.
- Sites (22): `app_shell.dart:282` (`checkingPin`, `bodyMedium`); `lock_screen.dart:315` (app title, `pageTitle`); `lock_screen.dart:320` (`enterPin`, `sectionTitle`); `pin_setup_screen.dart:321` (fingerprint switch title, `bodyLarge`); `account_history_page.dart:166` (bank name, `cardTitle`); `detected_senders_page.dart:577` (bank name, `cardTitle`); `detected_senders_page.dart:604` (sender address, `numberText`); `detected_senders_page.dart:643` (sample SMS body, `bodySmall`); `other_assets_page.dart:258` (asset name, `cardTitle`); `other_assets_page.dart:316` (asset amount, `signedAmount`); `other_assets_page.dart:370` (totals kind label, `bodyMedium`); `other_assets_page.dart:387` (totals value, `numberText`); `qr_scanner_page.dart:197` (`scanNotAvailable`, `bodyLarge`); `notebook_sheets.dart:116` (preset picker title, `titleMedium`); `daily_rates_card.dart:128` (rate label, `bodyMedium`); `daily_rates_card.dart:136` (rate value, `numberText` + `w600`); `daily_rates_card.dart:161` (card title, `titleMedium` + `w600`); `daily_rates_card.dart:251` (`ratesEmpty`, `bodyMedium`); `dashboard_page.dart:172` (summary value, `balanceSmall`); `dashboard_page.dart:217` (shortcut label, `cardTitle`); `sync_page.dart:246` (last-sync value, `bodyMedium`). Plus the unstyled `Text` children of `DropdownMenuItem`/`PopupMenuItem` (`other_assets_page.dart:288,302,562`; `authenticator_page.dart:721,745`), which inherit the same ambient colour.
- Should become: the DS text theme carries the colour once — `body`/`display` colour `onSurface` per brightness — so every bare DS style resolves to Ink/Dark Ink; or every site above adds `.copyWith(color: colors.onSurface)`. The theme-level fix is one change and is the recommended one (see "Fix-phase prerequisites").
- Themes affected: both; visibly worse in dark (dimmed to 70% white).

### F-02 (HIGH) — Snackbar action ("Undo") is unreadable in both themes

- Where: `lib/core/design_system/components/banners.dart:130-135` (`showLocketSnackBar`, `SnackBarAction(textColor: colors.primary, ...)`).
- What is wrong: the action label is teal (`#1F5F5B` light / `#6FC2B6` dark) on the inverse surface (`#1E2A32` light / `#EDEFEA` dark): **1.99:1 light, 1.80:1 dark** — far below 4.5:1. The snackbar body text itself is fine (`onInverseSurface`, 13.82:1 / 15.34:1), so only the action fails. Affects every undo snackbar in the app (delete asset, delete profile undo, and any other `actionLabel` use).
- Should become: action text in `onInverseSurface` (13.82:1 / 15.34:1), the same colour as the snackbar body. The theme's `snackBarTheme` does not set an action colour, so the fix belongs in `showLocketSnackBar`.
- Themes affected: light and dark.

### F-03 (MEDIUM) — The main instruction paragraph is set in the secondary colour on four screens

- Where: `lib/features/accounting/detected_senders_page.dart:394-399` (`smsPermissionExplanation`, `bodyMedium` + `onSurfaceVariant`, also a one-off `height: 1.5` — see F-11); `lib/core/security/lock_screen.dart:323-328` (`pinHint`, `bodyMedium` + `onSurfaceVariant`); `lib/core/security/pin_setup_screen.dart:187-192` (same `pinHint` string, same style); `lib/core/security/forgot_pin_sheet.dart:273-278` (`forgotPinIntro`) and `:315-320` (`forgotPinNewPin`), both `bodyMedium` + `onSurfaceVariant`.
- What is wrong: on each of these screens the paragraph is the primary copy the user must read to proceed, but it renders in `onSurfaceVariant` (5.83:1 / 7.84:1 — passes contrast, wrong role). Supporting subtitles (`PageHeader` subtitle, empty-state message, chart note) are correctly variant; these are not subtitles, they are the instruction itself.
- Should become: `bodyMedium` with `onSurface`. The `height: 1.5` one-off on the detected-senders copy should go with it (the DS `bodyMedium` height is 1.45).
- Themes affected: both (role error, not a contrast failure).

### F-04 (MEDIUM) — `LocketListRow` title redefines `bodyLarge` as semibold

- Where: `lib/core/design_system/components/list_rows.dart:85-90` — `LocketTypography.bodyLarge.copyWith(color: onSurface, fontWeight: FontWeight.w600)`.
- What is wrong: `bodyLarge` is defined as 16 px / w400, but every list-row title in the app renders it at w600. The same token therefore means two different things: w400 in the sync page "Signed in as" RichText (`sync_page.dart:209-224`), the PIN-setup fingerprint switch title (`pin_setup_screen.dart:321`), and the QR "not available" message (`qr_scanner_page.dart:197`), but w600 in every `LocketListRow` (settings, preset manager, history rows). It also duplicates `cardTitle`/`titleMedium`, which are also 16 px / w600.
- Should become: the row title uses `cardTitle` (or a new DS `listTitle` role) with no weight override, and `bodyLarge` is never weight-overridden again.
- Themes affected: both.

### F-05 (MEDIUM) — Delete-dialog body text is set in the secondary colour

- Where: `lib/core/design_system/theme.dart` (`dialogTheme.contentTextStyle` = `bodyMedium` + `onSurfaceVariant`); `lib/core/design_system/components/sheets.dart:58` (`Text(body)` with no style, so it inherits that theme style).
- What is wrong: the dialog's explanatory body — the text that tells the owner what is about to be deleted — renders in `onSurfaceVariant`, while the item name directly above it is `titleMedium` 16 px / w600 in `onSurface`. The primary content of the dialog is dimmer than its own heading content. (Contrast passes: 5.83:1 / 7.84:1.)
- Should become: dialog `contentTextStyle` in `onSurface`; the item name keeps its emphasis by size/weight, not by the body being dimmed.
- Themes affected: both.

### F-06 (LOW) — Card titles use two different DS roles with identical metrics

- Where: `cardTitle` (16 px / w600) — dashboard shortcut tiles (`dashboard_page.dart:217`), history header (`account_history_page.dart:166`), notebook profile email (`daftarche_page.dart:432`), credential titles (`profile_detail_page.dart:763`), asset names (`other_assets_page.dart:258`); `titleMedium` (also 16 px / w600) — authenticator account titles (`authenticator_page.dart:384`), daily-rates card title (`daily_rates_card.dart:161`), preset-picker sheet title (`notebook_sheets.dart:116`).
- What is wrong: the same job (a card's title) is expressed with two tokens that happen to share metrics today. A future change to either token silently splits the app's card titles.
- Should become: one role — `cardTitle` — at all seven sites.
- Themes affected: both.

### F-07 (LOW) — Sheet titles are 18 px in three sheets, 16 px in one

- Where: `sectionTitle` 18 px / w600 — `EditBottomSheet` (`core/widgets/edit_sheet.dart:63`), forgot-PIN sheet (`forgot_pin_sheet.dart:259`), preset manager (`notebook_sheets.dart:428`); `titleMedium` 16 px / w600 — preset picker (`notebook_sheets.dart:116`).
- What is wrong: the same role (bottom-sheet title) at two sizes. The preset picker is the odd one out.
- Should become: `sectionTitle` at all four sites (and note F-01: the picker title is also a no-colour site).
- Themes affected: both.

### F-08 (LOW) — Section headers are 11 px on the Dashboard, 18 px everywhere else

- Where: `lib/core/design_system/components/section_header.dart` — `quiet: true` renders `sectionLabel` 11 px / w600 in `onSurfaceVariant`; the normal form renders `sectionTitle` 18 px / w600 in `onSurface`. Quiet is used for all three Dashboard sections (`dashboard_page.dart:382,440,483` — Overview, Shortcuts, Charts); normal is used for the Other Assets totals (`other_assets_page.dart:351`) and the Notebook credentials section (`profile_detail_page.dart:536`).
- What is wrong: the same component role (section heading) at two sizes in two colours. This one is documented as intentional (D-052, "quiet" form), so it is recorded here as a decision the fix phase must confirm with the owner rather than silently "fix": if the quiet form stays, it is not a bug; if the owner wants one section style, the Dashboard headers become `sectionTitle`.
- Should become: owner/DS decision; no code change until decided.
- Themes affected: both.

### F-09 (LOW) — No DS role exists for avatar initials; three sites invent their own

- Where: `detected_senders_page.dart:567-570` (initial, `titleMedium` + redundant `w600`, `onSurface`); `daftarche_page.dart:417-420` (same); `profile_detail_page.dart:460-463` (initial, `titleLarge` 22 px + redundant `w600`, `onSurface`).
- What is wrong: three avatar circles (44 px, 44 px, 52 px) with two different text sizes and no named role, each re-stating a weight the base style already has.
- Should become: a DS role (e.g. `avatarInitial`, sized to the circle) used at all three sites; see "Fix-phase prerequisites".
- Themes affected: both.

### F-10 (LOW) — Redundant no-op `fontWeight: FontWeight.w600` on styles that are already w600

- Where: `daily_rates_card.dart:161-163` (`titleMedium`); `detected_senders_page.dart:567-570` (`titleMedium`); `daftarche_page.dart:417-420` (`titleMedium`); `profile_detail_page.dart:460-463` (`titleLarge`); `settings_page.dart:149-153` (`labelLarge`); `dashboard_page.dart:612-615` (`labelMedium`); `core/design_system/components/status_pill.dart:59` (`labelMedium`); `core/design_system/components/countdown_ring.dart:106` (`labelMedium`).
- What is wrong: eight call sites re-state a weight the DS role already carries. Harmless visually today, but it proves call sites do not trust the token, and it hides the places where a weight change is real (F-04, F-11).
- Should become: drop the redundant `fontWeight` at all eight sites.
- Themes affected: both.

### F-11 (LOW) — One-off `copyWith` overrides with no DS role behind them

- Where: `daily_rates_card.dart:136-138` (`numberText`, w500 → w600, no colour — also an F-01 site); `detected_senders_page.dart:632-635` (`caption`, w400 → w600 for the "Sample message" label — a 12 px semibold label that duplicates `overlineLabel`/`sectionLabel`); `detected_senders_page.dart:396-399` (`bodyMedium`, `height: 1.5` instead of the DS 1.45 — see F-03).
- What is wrong: three ad-hoc size/weight/height combinations exist nowhere else in the app and have no recorded reason.
- Should become: rate value uses the DS number role as defined (or a new `rateValue` role if w600 is genuinely wanted); the sample label uses `overlineLabel`; the permission copy drops the `height` override.
- Themes affected: both.

---

## Dashboard (including daily rates card)

### F-12 (MEDIUM) — Rates failure note is neutral while its icon is amber

- Where: `lib/features/dashboard/daily_rates_card.dart:195-208`. The warning icon uses `warning.color`; the message text next to it uses `caption` + `onSurfaceVariant`.
- What is wrong: a warning message rendered in the neutral secondary colour, visually identical to the update-time caption (`:172-175`) sitting in the same card header. The icon alone carries the warning meaning, against the app's own rule that meaning is never carried by colour/icon alone.
- Should become: `caption` with `warning.color` (5.59:1 light / 9.69:1 dark on the page surface; 5.93:1 on the white card).
- Themes affected: both.

### F-13 (LOW) — Chart value and category name are the same size

- Where: `lib/features/dashboard/dashboard_page.dart:612-615` (bar value, `labelMedium` 12 px / w600, `onSurface`) and `:675-678` (category name, `labelMedium` 12 px, `onSurfaceVariant`); the unit sits between them at `labelSmall` 11 px (`:623`).
- What is wrong: the value a bar represents and the category name under it are the same size, so the value does not read as the more important of the two. (The redundant `w600` on the value is F-10.)
- Should become: value one step larger than the category label (e.g. value `titleSmall` 14 px / w600, category stays `labelMedium`).
- Themes affected: both.

---

## Accounting — history and Other Assets

### F-14 (LOW) — Other Assets amounts reuse `signedAmount` without a sign

- Where: `lib/features/accounting/other_assets_page.dart:314-318` — `LocketTypography.signedAmount` with no colour (also an F-01 site).
- What is wrong: `signedAmount` is defined for signed history amounts (`+`/`−` + Toman, `account_history_page.dart:94`); unsigned asset amounts reuse it, so the same style means "signed" in one place and "unsigned" in another, and the amount renders at 14 px / w600 while the totals on the same page use `numberText` 15 px / w500 (`:387`).
- Should become: asset amounts use `numberText` (or a dedicated `assetAmount` role), matching the totals card.
- Themes affected: both.

### F-15 (LOW) — Popup "Delete" label is neutral while its icon is clay

- Where: `lib/features/accounting/other_assets_page.dart:288-305` — the popup menu item: `Text('delete')` with no style (inherits the ambient colour, see F-01) next to `Icon(Icons.delete_outline, color: scheme.error.color)`.
- What is wrong: inside one menu row the destructive meaning is shown by the icon only; the label does not carry it. Every other delete affordance in the app colours the text/icon in `error.color` (preset manager, profile detail).
- Should become: the Delete label in `error.color` (and an explicit `bodyMedium` style, not an inherited one).
- Themes affected: both.

### F-16 (LOW) — The stated balance hides inside a 12 px caption subtitle

- Where: `lib/features/accounting/account_history_page.dart:210-216` — the subtitle string appends the stated balance as a second line; `LocketListRow` renders every subtitle as `caption` 12 px in `onSurfaceVariant` (`list_rows.dart:96-102`).
- What is wrong: financial data (the balance the bank stated) is set at caption size in the secondary colour, smaller and dimmer than the row's kind label and amount. It is readable (5.83:1 / 7.84:1) but hierarchically wrong for data.
- Should become: keep the date in the caption; give the stated balance its own line in `bodySmall`/`bodyMedium` in `onSurface`, or accept the caption treatment as a deliberate DS decision for list-row subtitles.
- Themes affected: both.

---

## Detected senders page

### F-17 (LOW) — The quoted SMS body is set at 12 px, the same size as its label

- Where: `lib/features/accounting/detected_senders_page.dart:631-646` — "Sample message" label is `caption` 12 px / w600 in `onSurfaceVariant` (with the F-11 weight override); the quoted message itself is `bodySmall` 12 px with no colour (an F-01 site).
- What is wrong: message content — the text the owner must read to judge the sender — is the same size as the label above it and smaller than body copy everywhere else (14 px). The label ends up as prominent as the content.
- Should become: sample body in `bodyMedium` 14 px in `onSurface`; label in `overlineLabel`.
- Themes affected: both.

---

## Notebook — list, detail, sheets

### F-18 (LOW) — Profile descriptions are set at 12 px, smaller than the metadata below them

- Where: `lib/features/daftarche/daftarche_page.dart:441-446` and `lib/features/daftarche/profile_detail_page.dart:484-489` — description in `bodySmall` 12 px + `onSurfaceVariant`, directly above a credential-count label in `labelMedium` 12 px / w600.
- What is wrong: body content (the owner's description) at 12 px, while the count metadata on the same card is the same size but bolder. The description should read larger than the metadata, not equal to it.
- Should become: description in `bodyMedium` 14 px in `onSurfaceVariant` (or `onSurface`); count label stays `labelMedium`.
- Themes affected: both.

### F-19 (LOW) — The "not registered" placeholder is a value set in the secondary colour

- Where: `lib/features/daftarche/profile_detail_page.dart:677-681` — `'··· not registered'` in `bodyMedium` + `onSurfaceVariant`, in the secret row where the masked value beside it is `numberText` in `onSurface`.
- What is wrong: a value (the row's content, not a label) in the secondary colour. The same pattern is used correctly for identifiers elsewhere (history card number is a `caption`, i.e. deliberately secondary).
- Should become: `bodyMedium` in `onSurface`.
- Themes affected: both.

### F-20 (LOW) — The read-failure note is smaller than the value it replaces

- Where: `lib/features/daftarche/profile_detail_page.dart:617-621` (`revealedSecretText`) — "value unavailable" in `bodySmall` 12 px + `error.color`, where a successfully revealed value is `numberText` 15 px.
- What is wrong: the error state of a secret row renders at 12 px while the normal state renders at 15 px. (Contrast is fine: 5.90:1 light / 7.01:1 dark.)
- Should become: `bodyMedium` 14 px + `error.color`, matching the other error texts in the app (keypad, PIN setup, forgot-PIN sheet — all `bodyMedium`).
- Themes affected: both.

---

## Authenticator

### F-21 (LOW) — The TOTP code is the only `letterSpacing` outside the Design System

- Where: `lib/features/authenticator/authenticator_page.dart:413-417` — `numberText.copyWith(color: onSurface, letterSpacing: 2)`.
- What is wrong: the only hard-coded `letterSpacing` in the app outside `typography.dart`. It is not a U-S7 Persian-joining violation — the code is Latin digits, and `groupCode()` already inserts spaces between digit groups, so the extra 2 px tracking is redundant rather than harmful. But it is a one-off tracking value with no DS role.
- Should become: drop the `letterSpacing` (grouping already comes from `groupCode`), or add a DS `totpCode` role that owns the tracking.
- Themes affected: both.

### F-22 (LOW) — The account delete icon has no colour; every other delete icon is clay

- Where: `lib/features/authenticator/authenticator_page.dart:449` — `const Icon(Icons.delete_outline)` with no colour, in the account card's copy/edit/delete row.
- What is wrong: the same destructive action is clay (`error.color`) in the Notebook profile detail (`profile_detail_page.dart:783`, and the AppBar delete at `:426`) and in the preset manager (`notebook_sheets.dart:532`), but neutral here. A bare `Icon` also inherits the ambient default icon colour (`kDefaultIconDarkColor`/`kDefaultIconLightColor` from the theme) instead of any DS token.
- Should become: `color: scheme.error.color`, matching the other delete icons.
- Themes affected: both.

---

## QR scanner page

### F-23 (HIGH) — The camera-error screen's secondary button is unreadable in light theme

- Where: `lib/features/authenticator/qr_scanner_page.dart:166-169` — `LocketSecondaryButton` ("Enter manually") inside `_onCameraError`, on a hard-coded `darkPaper` background (`:134`).
- What is wrong: `LocketSecondaryButton` takes its text colour from the current theme (`foregroundColor: colors.onSurface`, `buttons.dart:93-103`). In light theme that is Ink `#1E2A32` on Dark Paper `#12191D`: **1.21:1**. The primary button on the same screen is fine (teal fill, white text, 7.38:1), so one of the two actions on the error screen is invisible in light theme. In dark theme the same button is 15.34:1 and fine. The hard-coded dark camera surface is deliberate and documented (U-M1: light `onSurface` on dark paper was 1.21:1 for the error text, fixed by using `darkInk` for the text) — but the same trap was left open for the button, which reads its colour from the theme instead of from the dark surface.
- Should become: a dark-surface button variant for this screen (secondary text in `darkInk` with a `darkInk`-tinted border), or move the error screen onto the theme surface. Do not "fix" it by changing `LocketSecondaryButton` globally — the button is correct everywhere else.
- Themes affected: light only.

### F-24 (MEDIUM) — The invalid-QR notice is indistinguishable from the hint

- Where: `lib/features/authenticator/qr_scanner_page.dart:310-317` — `_notice ?? scanQrHint` in `bodyMedium` + `onSurface`, on the bottom pill.
- What is wrong: an error message ("not a TOTP QR code") renders in exactly the same style and place as the neutral hint. Nothing — colour, size, weight, icon — tells the owner that this text is an error and the previous scan failed.
- Should become: the notice in `error.color` (or an error-styled pill), keeping the hint in `onSurface`.
- Themes affected: both.

### F-25 (LOW) — Hard-coded `Colors.white` / `Colors.black54` instead of DS tokens

- Where: `lib/features/authenticator/qr_scanner_page.dart:255` (viewfinder border, `Colors.white`), `:273` (torch button disc, `Colors.black54`), `:280` (torch icon, `Colors.white`).
- What is wrong: the only `Colors.*` uses in the app outside the Design System (the other two are `Colors.transparent` backgrounds in `list_rows.dart:117` and `chips.dart:57`, which are fine). These are icon/decoration colours on a live camera feed, not text, so no contrast ratio is asserted for them — but they bypass the token system, and the torch disc's effective contrast depends on whatever the camera sees.
- Should become: DS dark-surface tokens (`darkInk` for the frame/icon, `darkPaper` with alpha for the disc), matching the rest of the page's deliberate dark treatment.
- Themes affected: both.

---

## Sync page

### F-26 (MEDIUM) — The page title appears twice: AppBar and PageHeader

- Where: `lib/features/sync/sync_page.dart:129` (`AppBar(title: Text('sync'))`) and `:165-168` (`PageHeader(title: 'sync', subtitle: 'syncSubtitle')`).
- What is wrong: "Sync" is shown twice, stacked, at two sizes (AppBar `cardTitle` 16 px via the theme, PageHeader `pageTitle` 30 px). `page_header.dart` states the page title "lives here exactly once and is never duplicated (R-052, section A)". Sync is the only page that breaks that rule — every other pushed page has an AppBar title only (History, Detected Senders, Settings, Profile, QR scanner) and every main page has a PageHeader only (Dashboard, Accounting, Notebook, Authenticator).
- Should become: drop the AppBar title on the sync page (keep the PageHeader), matching the other pages that use a PageHeader.
- Themes affected: both.

### F-27 (LOW) — "Signed in as" label and email are visually identical

- Where: `lib/features/sync/sync_page.dart:207-233` — RichText with both the label span and the email `Text` in `bodyLarge` 16 px / w400 + `onSurface`.
- What is wrong: label and value share size, weight and colour, so the account email does not stand out from its label. Compare the "Last sync" row directly below (`:238-249`), where the label is `bodyMedium` + `onSurfaceVariant` and the value is `bodyMedium` in `onSurface` — the label/value distinction the status card itself already uses.
- Should become: label in `bodyMedium` + `onSurfaceVariant` (or keep `bodyLarge` for the email and drop the label to `bodyMedium` variant), matching the rows below it.
- Themes affected: both.

---

## More / Settings and app shell

### F-28 (LOW) — The PIN-check-failed error is the only error text at 16 px

- Where: `lib/app_shell.dart:303-307` — `pinCheckFailed` in `bodyLarge` 16 px / w400 + `error.color`.
- What is wrong: every other error text in the app is `bodyMedium` 14 px + `error.color` (keypad `pin_keypad.dart:154-160`, PIN setup `:208-211` and `:239-245`, forgot-PIN sheet `:214-220`). Same role, two sizes.
- Should become: `bodyMedium` + `error.color`, matching the other error texts.
- Themes affected: both.

### F-29 (LOW) — Settings chevrons have no colour; every other chevron is `onSurfaceVariant`

- Where: `lib/features/more/settings_page.dart:211` and `:224` — `trailing: const Icon(Icons.chevron_right)` with no colour.
- What is wrong: the Dashboard (`dashboard_page.dart:218`) and Notebook (`daftarche_page.dart:476`) chevrons explicitly use `onSurfaceVariant`; these two inherit the ambient default icon colour instead of any DS token.
- Should become: `color: scheme.onSurfaceVariant` (via the theme's `onSurfaceVariant`, as the other chevrons do).
- Themes affected: both.

### F-30 (LOW) — The AppBar brand mark is 14 px; every AppBar title is 16 px

- Where: `lib/app_shell.dart:256-259` — `_brandMark` renders "Locket" in `titleSmall` 14 px / w600 + `onSurface`, while the theme's `AppBarTheme.titleTextStyle` is `cardTitle` 16 px / w600 + `onSurface` (used by every pushed page's AppBar title).
- What is wrong: the same slot (AppBar title) at two sizes. The brand mark is a logo + word, not a page title, so a size difference can be justified — but it is currently an accident of the `titleSmall` choice, not a recorded decision.
- Should become: keep 14 px only if recorded as the brand-mark size, otherwise use the AppBar title style.
- Themes affected: both.

---

## Lock screens

No standalone findings beyond the cross-cutting ones: the lock screen (`lock_screen.dart:315,320,323`), PIN setup (`pin_setup_screen.dart:187,321`) and forgot-PIN sheet (`forgot_pin_sheet.dart:259,273,315`) are all covered by F-01 (no-colour text) and F-03 (instruction copy in variant). The keypad itself is clean: digits `headlineMedium` 28 px in `onSurface`, error `bodyMedium` in `error.color` (`pin_keypad.dart:154-160,191,240`). Disabled keypad digits dim to 0.38 opacity (effective 2.19:1 light / 3.18:1 dark) — that is the deliberate U-S26 disabled treatment, and disabled controls are exempt from the 4.5:1 bar, so it is not counted as a finding.

## Bank card (R-085) — excluded

`bank_account_card.dart` and `bank_accounts_page.dart` were not audited. They will be re-checked in the fix phase once the parallel redesign lands.

---

## Verified clean (checked, no finding)

- No `fontSize`, `fontWeight`, `height` or `letterSpacing` is hard-coded in any `TextStyle` outside `typography.dart` — except the single `letterSpacing: 2` in F-21 and the `copyWith` overrides in F-10/F-11. No `TextStyle(` is constructed outside the Design System; no `fontFamily` is set outside it; Vazirmatn is the only font.
- No letter-spacing is applied to Persian strings anywhere (U-S7 is respected; the DS styles that carry tracking are the Latin display numerals, and `overlineLabel`/`sectionLabel` deliberately carry none).
- No hex colour literal exists outside `colors.dart`/`theme.dart`. No `Color(0x…)` outside the Design System.
- Every text pair that uses a DS token colour passes 4.5:1 in both themes, including the thinnest margins (`onSurfaceVariant` on `surfaceContainerHighest`: 4.65:1 light / 4.82:1 dark) and all banner, chip, danger-button, success/warning/error and empty-state pairs (see the table above).
- `outline` (`#7D8A84` / `#6E7B81`, 3.39:1 / 4.07:1 on the page surface) is never used for text — only as a chart-bar fill and a keypad-dot border. If it is ever used for text it will fail; treat it as border/decoration only.
- Button labels are bare `Text(label)` in `buttons.dart`, but they inherit the correct colour from the button theme (`labelLarge` + `foregroundColor`); the primary/secondary/text/danger variants all clear 4.5:1. The segmented-button unselected label (w500, `onSurfaceVariant`) and the chip unselected label (w500, `onSurfaceVariant`) are deliberate weight-by-state treatments, documented in `theme.dart`/`chips.dart`, not findings.
- AppBar titles with no explicit style are fine: the theme supplies `cardTitle` + `onSurface`. Dialog titles likewise (`titleLarge` + `onSurface`). Tooltips, snackbars (body), banners, chips, status pill, empty states, section headers, inputs (label/hint/helper/error via the theme) and the countdown ring all use DS roles with passing contrast.
- The sample-SMS quote background (`surfaceContainerHighest` at 0.55 alpha over the card) and the QR hint pill (`surfaceContainerHighest` at 0.92 alpha over the camera feed) both keep `onSurface` text above 7.4:1 even in the worst case (bright camera behind the pill).
- Text scaling is clamped 0.8x–1.3x in `main.dart` (U-S14, documented); that clamp is not a typography defect.

## Summary table

| Screen / area | Findings | Worst issue |
|---|---:|---|
| Design System / cross-cutting | 11 | F-01: no-colour text renders as Material black87/white70 instead of Ink (dark theme visibly dimmed); F-02: snackbar action 1.99:1 / 1.80:1 |
| Dashboard (incl. daily rates card) | 2 | F-12: failure note neutral while its icon is amber |
| Accounting (history + Other Assets) | 3 | F-14/F-15/F-16 — all low (role reuse, popup label, caption data) |
| Detected senders | 1 | F-17: quoted SMS body at 12 px |
| Notebook (list / detail / sheets) | 3 | F-18/F-19/F-20 — all low (12 px body copy, placeholder/value colours) |
| Authenticator | 2 | F-21/F-22 — both low (code tracking, delete icon colour) |
| QR scanner | 3 | F-23: secondary button 1.21:1 in light theme |
| Sync | 2 | F-26: "Sync" title shown twice |
| More / Settings / app shell | 3 | F-28: error text at 16 px vs 14 px elsewhere |
| Lock screens | 0 standalone | Covered by cross-cutting F-01 and F-03 |
| Bank card (R-085) | — | Excluded from this audit; re-check in fix phase |
| **Total** | **30** | **3 high (F-01, F-02, F-23), 6 medium, 21 low** |

## Fixes applied (R-086 phase 2)

- Date: 2026-12-03. Applied in the isolated copy `~/.cache/locket-r086/` only; never pushed, no version bump. `flutter analyze` clean; full `flutter test` green (935 tests — 928 baseline + 7 new in `test/typography_r086_test.dart`). No palette change, no layout redesign.
- DS roles added: `LocketTypography.textThemeFor(onSurface)` (all 14 M3 slots carry the colour), `avatarInitial` (16 px / w600, 44 px circles) and `avatarInitialLarge` (22 px / w600, 52 px circle). List-row titles reuse `cardTitle` and the TOTP code reuses `numberText` (no new roles needed there).

| Finding | Fix |
|---|---|
| F-01 (HIGH) | Theme-level fix: `LocketTheme.themeData` now uses `textThemeFor(colors.onSurface)`, so every M3 slot carries Ink `#1E2A32` / Dark Ink `#EDEFEA`, and the ambient `DefaultTextStyle` (built from `bodyMedium`) gives every bare DS-styled `Text` the Ink colour. No per-site colour fixes. Popup/dropdown menu text styles also carry `onSurface` explicitly. Verified by `test/typography_r086_test.dart`: all 14 slots carry `onSurface` in both themes, and 8 bare styles (`cardTitle`, `pageTitle`, `sectionTitle`, `bodyMedium`, `bodyLarge`, `numberText`, `balanceSmall`, `caption`) resolve to `onSurface` when pumped in both themes. |
| F-02 (HIGH) | `showLocketSnackBar`: action `textColor` is now `onInverseSurface` (13.82:1 / 15.34:1). Test asserts the Undo action colour in both themes. |
| F-03 (MEDIUM) | Instruction paragraphs now `bodyMedium` + `onSurface` at all 5 sites (detected senders, lock screen, PIN setup, forgot-PIN intro and new-PIN). The detected-senders `height: 1.5` override is gone. |
| F-04 (MEDIUM) | `LocketListRow` title now uses `cardTitle` (16 px / w600) with no weight override; `bodyLarge` is never weight-overridden again. Test asserts the row title metrics and colour. |
| F-05 (MEDIUM) | Dialog `contentTextStyle` is now `bodyMedium` + `onSurface`. Test asserts it in both themes. |
| F-06 (LOW) | Card titles unified on `cardTitle`: authenticator account title and daily-rates card title changed from `titleMedium`. |
| F-07 (LOW) | Preset-picker sheet title is now `sectionTitle` (18 px) like the other three sheet titles, with explicit `onSurface`. |
| F-08 (LOW) | Kept as-is per coordinator decision: the Dashboard quiet 11 px section headers are documented intentional (D-052). No change. |
| F-09 (LOW) | New DS roles `avatarInitial` / `avatarInitialLarge` used at all three avatar sites; the redundant `w600` restatements are gone. |
| F-10 (LOW) | Redundant `fontWeight: w600` dropped at all eight sites (daily rates title, two avatar initials, profile-detail avatar, settings language label, dashboard chart value, status pill, countdown ring). |
| F-11 (LOW) | Rate value uses `numberText` as defined (no w600 override); the "Sample message" label uses `overlineLabel`; the permission copy drops the `height` override (with F-03). |
| F-12 (MEDIUM) | Rates failure note is now `caption` + `warning.color`. Visible as amber text in the screenshots. |
| F-13 (LOW) | Chart bar value is now `titleSmall` (14 px / w600) in `onSurface`; the category label stays `labelMedium`. |
| F-14 (LOW) | Other Assets amounts now use `numberText` (15 px / w500) instead of `signedAmount`, matching the totals card. |
| F-15 (LOW) | Popup "Delete" label is now `bodyMedium` + `error.color`; the "Edit" label gets an explicit `bodyMedium` style. |
| F-16 (LOW) | Stated balance moved out of the caption subtitle into a new `LocketListRow.subtitleDetail` line (`bodySmall` in `onSurface`); the date stays in the caption. Visual pass found the first version truncated the value (see V-01): the detail line now allows 2 lines. |
| F-17 (LOW) | Sample SMS body is now `bodyMedium` in `onSurface`; its label is `overlineLabel`. |
| F-18 (LOW) | Profile descriptions are now `bodyMedium` (14 px) in `onSurfaceVariant` on both the list and the detail page. |
| F-19 (LOW) | The "not registered" placeholder is now `bodyMedium` in `onSurface`. |
| F-20 (LOW) | The read-failure note is now `bodyMedium` (14 px) + `error.color`. |
| F-21 (LOW) | TOTP code drops the one-off `letterSpacing: 2` and reuses `numberText` (grouping already comes from `groupCode()`); no new DS role. |
| F-22 (LOW) | Authenticator account delete icon now uses `error.color`, like every other delete icon. |
| F-23 (HIGH) | `LocketSecondaryButton` gained optional `foregroundColor` / `borderColor` overrides; the QR camera-error screen passes dark ink (`LocketColors.darkInk`, border at 0.5 alpha) so the button reads on the hard-coded dark-paper surface in light theme. The global button is unchanged. Test asserts the override colours reach the outlined button. |
| F-24 (MEDIUM) | The QR notice is now in `error.color` when a notice is set, and stays `onSurface` for the neutral hint. |
| F-25 (LOW) | Viewfinder border and torch icon now use `darkInk`; the torch disc uses `darkPaper` at 0.54 alpha. No `Colors.*` left outside the Design System except the two `Colors.transparent` backgrounds noted as fine. |
| F-26 (MEDIUM) | Sync page AppBar title dropped (`AppBar()` with no title, so the back button stays); the PageHeader is now the only "Sync" title. |
| F-27 (LOW) | "Signed in as" label is now `bodyMedium` + `onSurfaceVariant`; the email stays `bodyLarge` in `onSurface`. |
| F-28 (LOW) | PIN-check-failed error is now `bodyMedium` + `error.color`, matching the other error texts. |
| F-29 (LOW) | Both Settings chevrons now use `onSurfaceVariant`, like the Dashboard and Notebook chevrons. |
| F-30 (LOW) | Kept as-is per coordinator decision: the 14 px AppBar brand mark is the brand-mark size, not a page title. No change. |

## Visual pass (R-086, screenshots)

- Method: a temporary harness test (`test/r086_visual_harness_test.dart`, deleted after the pass) pumped each main screen with realistic fake data (synthetic bank names, amounts, emails; no real data, no network — the rates card used a seeded cache plus a failing fetcher) and saved PNGs with `flutter test --update-goldens`. 24 screenshots: Dashboard, Other Assets, History, Notebook list/detail, Authenticator list + add sheet, Settings, Sync, Lock screen, Forgot-PIN sheet — each in light+dark and Persian+English where the brief required it (Dashboard in all four combinations; the rest in en-light and fa-dark, plus the add sheet in both). The harness had to load the bundled Vazirmatn fonts explicitly (`FontLoader` in `setUpAll`); without that, `flutter test` renders every glyph as a block. PNGs are at `~/workspace/goals/locket/screen-audit/r086/` (scratch only, never committed). Icons render as empty squares and the L logo as a black square in the harness only (the Material Icons font and the SVG `<style>` element are not loaded by `flutter test`); both render correctly on a real phone.
- Not renderable in the harness: the QR scanner live camera view and its camera-error screen (F-23) need a real camera / a `MobileScannerException` from the plugin, so F-23 was verified by the unit test above, not by a screenshot. The bank card was excluded (parallel agent, R-085). The snackbar Undo action and the dialog body were verified by unit tests, not screenshots (transient UI).

| Screen | What the screenshot showed | Change made | Re-check |
|---|---|---|---|
| Dashboard (en light/dark, fa light/dark) | Clean in all four. Rates failure note amber (F-12 confirmed visually); chart values 14 px bold over 12 px categories (F-13 confirmed); all text full Ink in dark, not dimmed (F-01 confirmed). "Cryptocurrency" legend label wraps to two lines at 390 px — pre-existing layout, not a typography token issue; left as-is. | None. | — |
| Other Assets (en light, fa dark) | Clean. Asset amounts and totals both read 15 px `numberText` (F-14 confirmed). | None. | — |
| History (en light, fa dark) | V-01 (new, caused by the F-16 fix itself): the stated-balance detail line truncated with an ellipsis in both languages ("Stated balance: 950,000 T…" / "موجودی اعلام‌شده: ۹۵۰٬۰۰۰ توم…"), so the value was unreadable. | `subtitleDetail` now allows 2 lines instead of 1, so the value wraps instead of truncating. | Re-rendered both history screenshots: the full value now shows ("Stated balance: 950,000 Toman" / "موجودی اعلام‌شده: ۹۵۰٬۰۰۰ تومان"), rows slightly taller. |
| Notebook list (en light, fa dark) | Clean. Descriptions 14 px, clearly larger than the 12 px credential-count label (F-18 confirmed); avatar initials 16 px (F-09 confirmed). | None. | — |
| Notebook detail (en light, fa dark) | Clean. Description wraps at 14 px; "Not registered" reads in full-strength `onSurface` (F-19 confirmed); credential titles 16 px w600; delete icons clay (F-22 pattern confirmed here too). The read-failure error state (F-20) is not visible in this shot because the secrets stay masked; it is covered by code review and the shared error-text pattern only. | None. | — |
| Authenticator list (en light, fa dark) | Clean. Titles 16 px `cardTitle`; codes grouped Latin digits with no visible tracking change (F-21 confirmed); delete icon clay (F-22 confirmed); countdown ring shows Persian digits in fa mode. | None. | — |
| Authenticator add sheet (en light, fa dark) | Clean. Sheet title 18 px `sectionTitle`; field labels 12 px variant, values 14–16 px; Save/Cancel consistent. | None. | — |
| Settings (en light, fa dark) | V-02 (pre-existing, not a token issue): the theme segmented control wraps its English labels at phone width — "Light theme" on two lines, "Follow system theme" on three — while the shorter Persian labels fit. The labels all use the same DS role (`labelLarge`), so this is segment width, not inconsistent typography; fixing it would be a layout/string change, out of the R-086 typography scope. Not changed; noted here for the owner. Row titles and chevrons consistent (F-04/F-29 confirmed). | None. | — |
| Sync (en light, fa dark) | "Sync" now appears exactly once, as the 30 px PageHeader (F-26 confirmed); subtitle and banner read correctly. | None. | — |
| Lock screen (en light, fa dark) | Clean. App title 30 px in full Ink, "Enter PIN" 18 px, hint paragraph in full `onSurface` (F-01/F-03 confirmed in dark in particular); keypad digits 28 px, Persian digits in fa mode. | None. | — |
| Forgot-PIN sheet (en light, fa dark) | Clean. Intro paragraph in full `onSurface` (F-03 confirmed); sheet title 18 px. | None. | — |

## Fix-phase prerequisites (what must be decided/added first)

1. **F-01 must be fixed first, and it is a DS decision, not a per-site fix.** Either (a) give the DS text theme colours — the recommended one-change fix: `body`/`display` colour `onSurface` per brightness in `theme.dart` (or colour on each role in `typography.dart`) — or (b) add explicit `color:` at all 22 sites plus the dropdown/popup items. Do not do (b) site by site while (a) is undecided: a theme-level fix would make every per-site colour redundant, and a per-site fix done first would have to be reverted. This is the one item that blocks the rest of the fix phase from being verified, because after the F-01 fix the rendered colour of every bare style changes.
2. **Three small DS roles should be added before the site fixes that need them:** an avatar-initial role (F-09), a TOTP-code role or a decision to drop the tracking (F-21), and a list-row title role (F-04 — or a decision to reuse `cardTitle`). None of these blocks starting, but fixing the sites first without them would repeat the ad-hoc pattern this audit records.
3. **Two decisions needed from the owner/DS, no code until decided:** whether the Dashboard's quiet 11 px section headers stay (F-08, documented intentional) and whether the 14 px brand mark stays (F-30).
4. **Nothing else blocks the fix phase.** F-02 and F-23 are local (one line each) and can be fixed independently of F-01. No finding requires a palette change; the Ledgerly palette stays exactly as it is.
5. **Verification note for the fix phase:** this audit is static only. After the fixes, re-check in both themes and both languages, and on a real phone in dark theme in particular — F-01's dimming is only visible there, and the QR error screen (F-23) needs a light-theme camera-failure run to confirm.
