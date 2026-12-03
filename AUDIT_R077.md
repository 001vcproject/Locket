# AUDIT_R077.md: Round 1 audit of Locket (R-077 / R-078)

Merged audit of the whole Locket project, produced by combining three parallel
Round 1 passes (code & architecture, UI/UX, security) read on 2026-12-03.
Docs only; no code changed, no push, no version change.

- Scope: `~/workspace/goals/locket/app/locket` (67 `lib/` files, ~19,000 lines),
  repo `001vcproject/Locket`, main head `3ce7f23`, released version v0.8.0,
  665 tests pass, `flutter analyze` clean (per STATUS.md; no audit pass ran
  `flutter analyze` or `flutter test`).
- Palette: Ledgerly (D-052/D-053). All features, data models, storage and
  security behaviour as shipped in v0.8.0.
- Prior audits consulted: `REDESIGN_AUDIT.md` (R-072 inventory) and
  `REDESIGN_AUDIT_R075.md` (R-075 design audit). Findings already fixed there
  are not re-reported; findings still open are called out explicitly
  (notably C-S05 and C-S10, which are REDESIGN_AUDIT.md findings 9 and 10,
  still open).
- Method: each pass read the code (plus grep verification and small read-only
  scripts); the UI/UX pass independently recomputed WCAG 2.1 contrast ratios
  from the hex values. Nothing was run on a real phone; every width claim is
  arithmetic from the code and is labelled as such where a live render would
  still be needed to confirm it.

## Summary

| Pass | Must-fix | Should-fix | Nice-to-have | Total |
|---|---|---|---|---|
| Code & architecture (C-) | 3 | 12 | 4 | 19 |
| UI/UX (U-) | 6 | 30 | 12 | 48 |
| Security (S-) | 3 | 12 | 8 | 23 |
| **Raw total** | **12** | **54** | **24** | **90** |
| Merged duplicates removed | 0 | 3 | 1 | 4 |
| **Final total** | **12** | **51** | **23** | **86** |

Reading the counts: the Design System itself is in good shape (tokens complete,
every checked text pair clears 4.5:1, the R-075 design findings F1–F7 are
confirmed fixed). The problems cluster in four places: (1) silent-failure
paths that can lose or resurrect data (C-01, C-S11, C-02); (2) screens escaping
the Design System or breaking at 320 px (U-M2, U-M3, U-M6, C-S04, C-S12);
(3) stale or false security statements and real exposure of secrets (C-03,
S-M1, S-M2, S-M3); (4) weak selection and feedback signals (U-S1, U-S4, U-M4).
The animation story is thin across the whole app (one 200 ms dot animation is
the only custom motion) — see the Animation inventory, which feeds Round 3.

IDs keep the pass prefix: `C-` code & architecture, `U-` UI/UX, `S-` security.
Within the code pass, `C-Sxx` are its should-fix items and `C-Nxx` its
nice-to-have items. Merged rows keep one primary ID and cite the folded ID;
see "Merged duplicates" below. No finding was dropped silently: anything
judged wrong or already fixed is listed under "Disputed / not findings".

## Must-fix

| ID | Finding | Evidence | Why it matters |
|---|---|---|---|
| C-01 | Corrupt local JSON reads as empty; the next write permanently overwrites real data | `lib/core/storage/local_store.dart:44-60` (`JsonStore.loadList` returns `[]` on parse failure); consumed by `lib/features/accounting/ledger_store.dart:114-137,462-497`, `lib/features/daftarche/notebook_store.dart:105-121`, `lib/features/authenticator/authenticator_store.dart:44` | A corrupt ledger JSON plus one incoming bank SMS overwrites the full transaction history with a single document; same shape for Notebook and Authenticator data. D-035 fixed this only inside the sync path (`sync_repository.dart:1454-1482` throws on corrupt JSON); the feature path was never given the same protection. |
| C-02 | Preset removal has no error handling at all | `lib/features/daftarche/notebook_sheets.dart:337-370` (`_removePreset`); siblings `_addPreset` (`:289-306`) and `_renamePreset` (`:309-335`) both catch | A storage failure during remove (or a reload failure right after a successful remove) becomes an unhandled async error: no message, unknown list state, invisible to the owner. |
| C-03 | `supabase/schema.sql` still claims secrets never reach the sync table — false since R-070 | `supabase/schema.sql:15-17`; `lib/core/sync/sync_repository.dart:55-63,92-94` defines the `authenticator_secret`, `profile_secret`, `credential_secret` rows | Anyone auditing the Supabase project, re-applying this file, or reasoning about RLS exposure will conclude secrets stay on-device — the exact misunderstanding the R-070 trade-off requires people not to have. (Merged with S-S11.) |
| U-M1 | QR scanner camera-error screen is unreadable in the light theme | `lib/features/authenticator/qr_scanner_page.dart:122-213` (`_onCameraError`); full-screen `ColoredBox(color: LocketColors.darkPaper)` with `scheme.onSurface` text | Ink #1E2A32 on Dark Paper #12191D is 1.21:1 — the owner cannot read why the camera failed or what "Enter manually" says, in the default theme, on the screen built for the failure case. |
| U-M2 | Authenticator account card overflows at 320 px wide | `lib/features/authenticator/authenticator_page.dart:380-400` (code row: `Expanded` code + 3 × 48 px `IconButton`s) | ~254 px needed vs 240 px available at 320 px (320 − 48 page padding − 32 card padding); the row clips in release on a daily-use screen. |
| U-M3 | History rows squeeze the document title out of existence at 320 px | `lib/features/accounting/account_history_page.dart:233-258` (trailing amount in `ConstrainedBox(maxWidth: 180)` + `FittedBox(scaleDown)`) | A large Persian amount leaves ~12–40 px for the title column, so the kind label ellipsizes to one or two characters and the history becomes amounts with unreadable labels. |
| U-M4 | Lock-screen PIN dots always show 6 slots, even for a 4- or 5-digit PIN | `lib/core/security/pin_lock.dart:620` (`pinLength: 6`); `lib/core/design_system/components/pin_keypad.dart` renders `pinLength` dots; `_isValidPin` (`pin_lock.dart:195-197`) accepts 4–6 digits | A 4-digit PIN owner enters 4 digits, sees 2 empty dots, and has no signal entry is complete — the dots actively imply "2 more digits", on the first screen seen at every lock. (See Conflicts.) |
| U-M5 | In Persian mode every bank avatar shows the same letter "ب" | `lib/features/accounting/bank_account_card.dart:344-352` (initial is `displayName.characters.first` of "بانک تجارت", "بانک ملت", …) | The avatar is the only visual identity on the card; in Persian mode it carries zero information and all cards look identical at a glance. |
| U-M6 | Other Assets rows shrink the amount to unreadable at 320 px | `lib/features/accounting/other_assets_page.dart:244-356` (`_assetRow`: 44 px tile + name + `Flexible` + `FittedBox(scaleDown)` amount + 2 × 48 px buttons) | A normal amount (~150–180 px intrinsic) is scaled to ~0.3× in a ~48 px slot, i.e. an effective ~4–5 px font; `FittedBox` prevents overflow by making the text illegible. |
| S-M1 | All secrets sync to Supabase in plaintext — **owner decision needed, not a routine code fix** | `lib/core/sync/sync_repository.dart:373` (`profile_secret` payload `{'password': password}`), `:402` (`credential_secret` `{'value': value}`), `:430` (`authenticator_secret` `{'secret': secret}`); `lib/core/sync/supabase_transport.dart:195-232`; `lib/core/sync/realtime_source.dart` (`locket-sync` channel) | No end-to-end encryption anywhere in the sync path: anyone with project-level access (compromised Supabase login, leaked service-role key, breach, backup, dashboard) gets every Notebook password, credential value (GitHub PATs, Supabase service keys, SSH private keys) and every TOTP secret — both factors at once. RLS only stops other Supabase users. See "Owner-decision items". |
| S-M2 | No `FLAG_SECURE`: secrets are visible in the recents-app screenshot | `android/app/src/main/AndroidManifest.xml` (no `FLAG_SECURE`, no `excludeFromRecents`); `android/app/src/main/kotlin/com/locket/locket/MainActivity.kt` (never sets `FLAG_SECURE`); grep for `FLAG_SECURE` across `android/`, `windows/`, `lib/` returns nothing | Android screenshots the app for the recents thumbnail whenever it leaves the foreground; the bank card shows CVV2/card/account/IBAN in full (R-063), the Authenticator shows live TOTP codes, a revealed Notebook secret stays on screen — the thumbnail bypasses every masking rule. |
| S-M3 | Android Auto Backup is left on: non-secret financial data leaves the device in plaintext | `android/app/src/main/AndroidManifest.xml` (no `android:allowBackup`, default is `true`); `lib/core/storage/local_store.dart` (all non-secret data as plain JSON in SharedPreferences); no `res/xml/backup_rules.xml` or `data_extraction_rules.xml` | Auto Backup copies banks, account numbers, IBANs, balances, ledger history and emails to the owner's Google account; a compromise of that account, or a restore onto another device, yields the full financial picture in plaintext, while the app is locked. (Secrets are probably safe — Keystore keys are not backed up — but that was not verified.) Confirm the owner does not rely on Auto Backup to move data between phones. |

## Should-fix

| ID | Finding | Evidence | Why it matters |
|---|---|---|---|
| C-S01 | Data models live in UI widget files; `core/sync` imports a widget file | `BankAccount` in `lib/features/accounting/bank_account_card.dart:18`; `OtherAsset` in `lib/features/accounting/other_assets_page.dart:46`; imported by `lib/core/sync/sync_repository.dart:6`, `lib/features/accounting/ledger_store.dart`, `lib/features/dashboard/dashboard_page.dart:10-11` | Editing the bank card widget risks breaking sync/ledger compilation; the dependency direction is inverted (core depends on a feature's presentation layer). Notebook and Authenticator did this right (`notebook_models.dart`, `authenticator_models.dart`). |
| C-S02 | Two god files | `lib/core/sync/sync_repository.dart` (1,490 lines, `SyncRepository` with collect + 13 `_apply*` methods); `lib/core/security/pin_lock.dart` (971 lines: `PinLock` service + `LockScreen` + `PinSetupScreen`) | The file most likely to need the next change (every new synced entity lands in `sync_repository.dart`) is the hardest to review; a UI change touches the file that owns the PIN hash/lockout logic. |
| C-S03 | Dead Design System surface (verified unreferenced in production code) | `LocketChip` (`lib/core/design_system/components/chips.dart:16`, zero uses in `lib/`); `LocketIcons.outlinedFor`/`filledFor` (`lib/core/design_system/icons.dart:33-64`, zero uses in `lib/` and `test/`); `showLocketSheet`/`LocketBottomSheet` (`lib/core/design_system/components/sheets.dart:21,138`, zero callers in `lib/`) — all four real sheets use `showEditSheet` + `EditBottomSheet` (`lib/core/widgets/edit_sheet.dart:128`) | A second, untested-in-production sheet API plus unused components invite the next feature to pick the wrong one; the two sheet behaviours (keyboard safe area, desktop max width) will diverge unnoticed. (Merged with the `LocketChip` half of U-S16.) |
| C-S04 | Raw `TextFormField`s bypass the Design System input | `LocketTextField` (`lib/core/design_system/components/inputs.dart:17`) used in production only inside `LocketSearchField`; 13 raw `TextFormField`s outside the system, e.g. `lib/features/accounting/other_assets_page.dart:599,606`, `lib/features/daftarche/daftarche_page.dart:544,557,607`, `lib/features/daftarche/notebook_sheets.dart:167,189`, `lib/features/sync/sync_page.dart:304,327`, `lib/features/authenticator/authenticator_page.dart:563` | D-052 promises one input style for every form; in practice most forms style their own inputs, so a future input-token change will not reach them and form styling drifts per screen. (Merged with the input half of U-S16, which counts 29 raw inputs app-wide.) |
| C-S05 | `formatToman` still defaults to `'fa'` (REDESIGN_AUDIT.md finding 9, still open) | `lib/core/utils/format.dart:140` (`String formatToman(int amount, [String locale = 'fa'])`); every sibling formatter requires the locale (`formatNumber` `:107`, `formatDecimal` `:117`, `formatDateTime` `:152`) | Latent trap, not a live bug (every current caller passes the locale): the next screen that forgets the argument silently renders Persian digits and 'تومان' in English mode — exactly the R-055 bug class this file exists to prevent. |
| C-S06 | Preset storage failures report the wrong message ("required field") | `lib/features/daftarche/notebook_sheets.dart:304-306` (`_addPreset` generic `catch`) and `:332-334` (`_renamePreset` generic `catch`) both show `AppStrings.t('requiredField', …)` | The owner sees "required field" for a storage failure that has nothing to do with a missing field, and cannot tell a validation problem from a storage problem. |
| C-S07 | CI/release workflows: no caching, no concurrency guard, Windows jobs skip analyze/test | `.github/workflows/ci.yml` and `.github/workflows/release.yml`: no `actions/cache` for `~/.pub-cache` or Gradle; no `concurrency: cancel-in-progress`; the `build-windows` jobs run only `flutter pub get` + `flutter build windows`, never `flutter analyze` or `flutter test` | D-036 makes GitHub Free minutes a hard constraint the owner has already hit once; uncached, un-cancelled runs burn that budget, and a Windows-only compile or test failure would never surface (tests run on Linux only). (Merged with S-N7.) |
| C-S08 | The real Supabase transport has zero direct tests | `lib/core/sync/supabase_transport.dart` (258 lines); no test file imports it — only production importer is `lib/main.dart`; all sync tests use a fake transport | The auth-error mapping (`:138-140,161-163`), generic `catch (_)` → `SyncTransportException` mapping (`:90,106,116,125,172,220,237`), session-restore behaviour and upsert/fetch batching are untested; a wrong mapping is invisible until a real failure happens on the owner's devices. |
| C-S09 | Windows runner hardcodes a 1280x720 landscape window (R-079) | `windows/runner/main.cpp:32-34` (`Win32Window::Size size(1280, 720)` — stock Flutter template size, untouched); nothing in `windows/runner/` or Dart constrains the window to portrait | The one structural blocker for R-079 (Windows in portrait/mobile dimensions): the fix is a runner change (portrait size plus resizable/min-max decision), not a Dart change, and should be made deliberately rather than discovered mid-release. |
| C-S10 | Render matrix still covers only 6 screens (REDESIGN_AUDIT.md finding 10, still open) | `test/theme_locale_matrix_test.dart:89-178` pumps Dashboard, Bank Accounts, Other Assets, Notebook, Lock screen, Detected senders; Authenticator, More, Settings, Sync, Account History, Profile Detail, QR Scanner, PIN setup are missing | The matrix is the only test proving a screen renders in both locales × both themes; the unlisted screens (notably Settings, Sync, Account History, all rebuilt in Phase 2) can regress in fa/dark without any test noticing. |
| C-S11 | Corrupt sync mirror silently resets the diff baseline (can resurrect deleted rows) | `lib/core/sync/sync_engine.dart:55-58` (`_loadMirror`: `catch (_) { return {}; }`); mirror's role explained at `sync_engine.dart:118-126` | A corrupt mirror decodes as "never synced": the next run can re-apply server rows the owner deleted locally, resurrecting them — including a deliberately deleted secret, whose secret row the server still holds. (Merged with S-S10.) |
| C-S12 | 16 files read raw `Theme.of(context).colorScheme` instead of the Design System tokens | `Theme.of(context).colorScheme` in 16 files outside `lib/core/design_system/`: `dashboard_page.dart`, `daily_rates_card.dart`, `account_history_page.dart`, `bank_account_card.dart`, `bank_accounts_page.dart`, `detected_senders_page.dart`, `other_assets_page.dart`, `daftarche_page.dart`, `notebook_sheets.dart`, `profile_detail_page.dart`, `sync_page.dart`, `qr_scanner_page.dart`, `authenticator_page.dart`, `pin_lock.dart`, `core/widgets/edit_sheet.dart`, `app_shell.dart` | The Design System builds a `ThemeData` whose `colorScheme` mirrors the tokens, so this works today — but it is a second colour source, and a future token change that does not map 1:1 onto `ColorScheme` roles will silently not reach these call sites. (The QR scanner's direct `LocketColors.darkPaper` use is documented as intentional — a camera surface stays dark in both themes — and is not counted here.) |
| U-S1 | The selected Accounting segment is nearly invisible in the light theme | `lib/core/design_system/theme.dart:165-190` (`segmentedButtonTheme` sets `side`, `shape`, `textStyle` but no `backgroundColor`); selected fill falls back to Material default `secondaryContainer` (#F1EEE8) vs page surface #FAF8F4 = 1.09:1 (dark 1.43:1) | The segmented control is the only way to switch between Bank Accounts and Other Assets; a user cannot tell at a glance which section they are in. |
| U-S2 | Tapping the theme Switch may toggle twice (row tap + switch tap) | `lib/features/more/settings_page.dart:138-156` (row `onTap: () => _toggleTheme(!_isDark)` plus trailing `Switch(onChanged: _toggleTheme)` inside the row's `InkWell`) | A double toggle is a no-op — the user taps the switch and nothing appears to happen, which reads as a broken setting. |
| U-S3 | There is no way back to "follow system theme" | `lib/features/more/settings_page.dart:95-110` (`_toggleTheme`); `lib/main.dart` (`themeModeToSaved` never stores `system`) | The switch is binary dark/light and always writes an explicit choice; once the owner touches it, the pre-existing "follow the system theme" behaviour is unrecoverable from the UI. |
| U-S4 | Tappable `LocketCard`s have no visible press feedback | `lib/core/design_system/components/cards.dart:38-52` (`onTap` builds `Material(transparent) > InkWell > Material(opaque card)`; the opaque inner card sits above the ripple and hides it) | Every tappable card (Dashboard shortcut tiles, Notebook profile cards) feels dead on tap, while `LocketListRow` ripples correctly — the inconsistency looks like a bug. |
| U-S5 | The FAB overlaps the last list content on four screens | `lib/features/accounting/other_assets_page.dart:496`, `lib/features/daftarche/daftarche_page.dart`, `lib/features/daftarche/profile_detail_page.dart` (bottom padding 48 px), `lib/features/authenticator/authenticator_page.dart:399-462` (24 + 24 = 48 px) | The FAB zone is ~56 px button + 16 px margin = ~72 px, but lists reserve only 48 px; the last item sits partially under the FAB until the user scrolls past it. |
| U-S6 | The bank-card balance copies on tap but nothing says so | `lib/features/accounting/bank_account_card.dart:395-413` (balance is an `InkWell` that copies the raw number, no copy icon, hint or tooltip — unlike every `_valueRow` on the same card) | R-063 tap-to-copy is a headline behaviour of the card; the balance is the value most likely to be copied, and users will never discover it. |
| U-S7 | Tracked labels put letter-spacing on Persian text, breaking letter joining | `lib/core/design_system/typography.dart`: `overlineLabel` and `sectionLabel` (12/11 px, `letterSpacing: 1.2`); also `labelMedium`/`labelSmall` (`letterSpacing: 0.2`) | These styles label Persian strings (Dashboard section labels, hero "موجودی کل", bank-card "موجودی"); `letterSpacing` inserts space between Arabic-script characters, disrupting joining and ligatures in the owner's primary language. |
| U-S8 | Hardcoded English tooltips and screen-reader labels | `lib/core/design_system/components/inputs.dart:122` (`tooltip: 'Clear'`), `sheets.dart:89` (`tooltip: 'Close'`), `pin_keypad.dart:133/147/158` (`Semantics(label: 'Fingerprint' / '0' / 'Backspace')`) | These strings bypass `AppStrings`, so in Persian mode a screen-reader or long-press tooltip user hears English; keypad digits expose Latin labels while the visible digits are Persian. |
| U-S9 | The rates "could not update" note can overflow its row | `lib/features/dashboard/daily_rates_card.dart:182-197` (stale-note `Row` is `Icon + SizedBox + Text` with no `Expanded`/`Flexible`) | It appears only when a refresh fails (offline) — exactly when the user is already looking at a degraded state — and any longer localized phrasing overflows instead of wrapping. |
| U-S10 | The bank pager is reversed in English too, and its dots disagree with the page position | `lib/features/accounting/bank_accounts_page.dart:382` (`PageView(reverse: true)` unconditional) and `:240-275` (`_pagerDots` in a plain LTR `Row`); dots are not tappable | In English mode swiping goes right-to-left against LTR expectations, and dot 0 sits leftmost while page 0 sits rightmost — the active dot's position does not match the visible card. (The pager staying reversed in `fa` is required by R-030; only its unconditional application in `en` is flagged.) |
| U-S11 | Sync page: no progress feedback while syncing; icon-only sign-out; email colour not explicit | `lib/features/sync/sync_page.dart`: while `controller.syncing` is true the only feedback is the button label changing (`:240-280`); sign-out is a bare `IconButton.outlined` with only a tooltip (`:275-280`); signed-in email rendered with `bodyLarge` and no colour (`:210-224`) | Sync is the feature the owner is most anxious about (R-070); a sync with no spinner looks stalled, and sign-out is a destructive-adjacent action with no label. |
| U-S12 | The More destination is a one-row pass-through page | `lib/features/more/more_page.dart:58-76` (page header plus a single Settings row) | Every use of More costs one extra tap to reach the only thing on it; a navigation destination should earn its slot. (Round 3 input: fold Settings into More, or give More real content.) |
| U-S13 | The bank pager nests a vertical scroll view inside a vertical list | `lib/features/accounting/bank_accounts_page.dart:382-402` (each pager page is a `SingleChildScrollView` inside the outer `ListView`, inside a fixed-height `SizedBox` with `pagerHeight` clamped 340–560) | Two nested vertical scrollers fight over the same gesture; on a short phone the card is taller than the pager box, so this is the normal case, not an edge case. |
| U-S14 | No text-scaling guard anywhere; large text is untested by design | App-wide: no `MediaQuery.withClampedTextScaling`, no `textScaler` handling in `lib/` | At 200% system text scale, `FittedBox(scaleDown)` saves balances by shrinking them, but `SegmentedButton` labels, navigation labels, keypad digits and `LocketListRow` titles have no equivalent protection and can clip or overflow; width-matrix tests render at fixed text scale. |
| U-S15 | The bank edit dialog breaks the form pattern and hides the CVV2 | `lib/features/accounting/bank_account_card.dart:612-720` (`_BankAccountEditDialog`): raw `AlertDialog` with raw `TextField`s (every other form is a `LocketBottomSheet`/`EditBottomSheet`); CVV2 field is `obscureText: true` with no eye toggle; disabled bank-name field renders at 38% opacity | A mistyped CVV2 is saved silently because the owner types a 3–4 digit secret blind; the dialog's entry animation, button layout and drag handle differ from every other form. (The raw-dialog half of C-N04 is merged here.) |
| U-S17 | The navigation rail's lock avatar looks interactive but does nothing | `lib/app_shell.dart` (leading of the `NavigationRail`: `CircleAvatar` with a lock icon, radius 20; no tooltip, no semantics label, no tap handler) | On Windows — where the rail actually appears — an avatar in a rail reads as a profile/account button, and the first thing a user tries is tapping it. |
| U-S18 | Hardcoded widths that ignore the layout tokens | `lib/features/sync/sync_page.dart:167` (`maxWidth: 520` — neither `maxFormWidth` 560 nor `maxContentWidth` 760); `lib/features/authenticator/authenticator_page.dart:399` (body padding `xxl` 24 instead of the 16 px page padding every other page uses) | On a wide Windows window the sync page is 40 px narrower than every form and the Authenticator has visibly different gutters — the kind of drift the Design System exists to prevent. |
| U-S19 | PIN setup fields show a Latin "0/6" counter under each field | `lib/core/security/pin_lock.dart` (`PinSetupScreen` — three `TextField`s with `maxLength: 6`) | The default counter shows Latin digits even in Persian mode, tripling the visual noise on a three-field form, for a length the fields already validate on save. |
| U-S20 | Detected-sender cards use a raw Chip and a non-expandable sample message | `lib/features/accounting/detected_senders_page.dart:517` (raw `Chip` for the message count — the only raw `Chip` in the app) and `:540-575` (sample message `maxLines: 3`, ellipsis, no expand) | Confirming the wrong sender creates a bank account; the quoted SMS is the evidence for that decision and is truncated with no way to read the rest. |
| U-S21 | The language row shows the *target* language with no current-language marker | `lib/features/more/settings_page.dart:125-137` (trailing text is "FA" while in English and "EN" while in Persian, no chevron, checkmark or current-language label) | A user reading quickly can take "FA" to mean "currently Persian"; the language switch is the most-used row in Settings for a bilingual owner. |
| U-S22 | The QR scanner has no viewfinder frame and no torch toggle | `lib/features/authenticator/qr_scanner_page.dart:228-258` (raw camera feed plus a hint text pill at the bottom) | First-scan success is the flow that already crashed once (R-069); a frameless scanner is slower and more error-prone, especially in dim light. (Round 3 input.) |
| U-S23 | The Authenticator countdown ring jumps in 1-second steps | `lib/features/authenticator/authenticator_page.dart:114` (1-second `Timer.periodic` + `setState`) and `lib/core/design_system/components/countdown_ring.dart` (`CircularProgressIndicator(value: progress)`) | The ring visibly steps once per second rather than sweeping, and the code text swaps instantly at the period boundary with no "expiring soon" cue — it reads as laggy. (Round 3 input.) |
| U-S24 | The Dashboard chart is invisible to screen readers | `lib/features/dashboard/dashboard_page.dart` (`AssetBarChart` — `CustomPaint` with `_BarChartPainter`, no `Semantics` wrapper) | The bar heights (the actual data) are painted on canvas; a screen reader only gets the value/category `Text` widgets with no announcement that they belong to a chart or which bar is which. |
| U-S25 | The PIN-check loading state is a bare spinner | `lib/app_shell.dart:239` (`_checkingPin` → `Center(child: CircularProgressIndicator())`, no text, no semantics label) | It is the very first paint of the app on every cold start; if storage is slow the app looks hung and a screen reader announces nothing. |
| U-S26 | Disabled keypad keys still look enabled | `lib/core/design_system/components/pin_keypad.dart` (`_keyButton`: digit colour set explicitly in the child `Text` style, `color: onSurface`, not through the button's foreground colour) | During verification the keys look tappable while they do nothing, so the owner may tap repeatedly thinking the tap was missed. |
| U-S27 | Banner action buttons ignore the banner's content colour | `lib/core/design_system/components/banners.dart` (`LocketBanner` — the action is a `LocketTextButton` whose foreground is always `onSurface`) | On the warning container (#FBEFD5) or error container (#F8E6E1) the action text is Ink rather than the banner's `contentColor` (amber/clay), so it looks like page text that wandered in. |
| U-S28 | A revealed secret is ellipsized with no way to see the whole value | `lib/features/daftarche/profile_detail_page.dart` (`revealedSecretText`, `maxLines: 1`, `overflow: ellipsis`) | A long API key or token shows its first ~30 characters and an ellipsis; copy still copies the whole value, but the owner cannot visually verify what was copied — the reveal action exists to let the owner check a value. |
| U-S29 | Other Assets copy copies the *formatted, localized* string, not the raw number | `lib/features/accounting/other_assets_page.dart:168-176` (`_copyAmount` copies `_formatAmount`, through `formatToman`/`formatDecimal` with the locale) | In Persian mode this copies Persian digits plus the unit ("۱۲٬۳۴۵ تومان"); the bank card copies the raw Latin number with no separators and no unit (R-063). Pasting Persian digits + "تومان" into a bank form or spreadsheet is unusable. |
| U-S30 | Dashboard "Check SMS" is a quiet button to a tab, not to the scan | `lib/features/dashboard/dashboard_page.dart:296-300` (secondary button, `onNavigate(1)`) vs `lib/features/accounting/bank_accounts_page.dart:330` (primary button, opens `DetectedSendersPage`) | The same label is a quiet secondary button on the Dashboard and a primary button on Bank Accounts, and the Dashboard one does not open the scan — it opens the Accounting tab, where the owner must tap Check SMS again. (Round 3 input.) |
| S-S1 | PIN key-derivation is weak: 10,000 iterations of a custom iterated-HMAC construction, on a 4–6 digit PIN | `lib/core/security/pin_lock.dart:55-76` (`_hashIterations = 10000`, `_saltBytes = 16`; `_derive` iterates HMAC over its own output) | A 4-digit PIN has 10,000 candidates: if the vault is ever extracted, the whole 4-digit space costs 10^8 HMAC-SHA-256 operations — seconds on a GPU; a 6-digit PIN costs 10^10 — hours. OWASP's current PBKDF2 guidance is 600,000 iterations for HMAC-SHA-256. The real protection today is the hardware Keystore, not this hash. (See Conflicts re PIN length.) |
| S-S2 | Legacy v1 bare SHA-256 PIN hash is still accepted | `lib/core/security/pin_lock.dart:118-124` (`_matchesStored` accepts `^[0-9a-f]{64}$` as bare `sha256(PIN)`), upgrade at `:240-249` | A bare SHA-256 of a 4–6 digit PIN is instantly crackable if the stored hash is ever seen (one SHA-256 per candidate, no salt, no iteration); upgrade-on-next-login mitigates it only for active users, with no forced migration or expiry. |
| S-S3 | Clipboard is never cleared: secrets and codes persist indefinitely after copy | All four copy sites, no clearing code anywhere: `lib/features/accounting/bank_account_card.dart:196` (card number / account / CVV2 / expiry / IBAN / balance), `lib/features/daftarche/daftarche_page.dart:630` (secret value, copy-without-reveal), `lib/features/authenticator/authenticator_page.dart:190` (live TOTP code), `lib/features/accounting/other_assets_page.dart:174` (formatted amount) | A copied TOTP code stays valid 30 seconds but stays in the clipboard for hours; a copied Notebook password / GitHub PAT / CVV2 stays until the user copies something else; any foreground app can read the clipboard, and Windows clipboard history persists it to disk and across reboots. (Related: C-N02 — two of these sites also do not `await` the write.) |
| S-S4 | SMS sender identity is spoofable; a spoofed confirmed sender can fabricate ledger entries | `lib/features/sms/bank_detector.dart:225-245` (`detectBank` — substring matching on sender or body; Mellat matches the bare short code `300033`, Blu the bare word `بلو`); `lib/features/sms/sms_service.dart` (nothing authenticates the sender); `lib/features/accounting/bank_accounts_page.dart:137,167` (only gate is exact match against the owner-confirmed list); `lib/features/sms/sms_parser.dart` (parser trusts the body completely) | SMS is untrusted input driving financial records: an attacker spoofing an already-confirmed sender string can inject a fake deposit/withdrawal or balance, which the bank-wins rule (R-037) then propagates into the ledger. Exact-match gating and owner confirmation are real mitigations, but they are the only ones, and neither can distinguish a real bank short code from a spoofed one. |
| S-S5 | Biometric unlock uses `BIOMETRIC_WEAK` with no cryptographic binding | `android/app/src/main/kotlin/com/locket/locket/MainActivity.kt` (`canAuthenticate(BIOMETRIC_WEAK)`, `setAllowedAuthenticators(BIOMETRIC_WEAK)`, no `CryptoObject`); success is a plain boolean over the `locket/android` method channel (`lib/core/security/biometric_service.dart:33-36,100-160`) | `BIOMETRIC_WEAK` (Class 2) admits weaker modalities than `BIOMETRIC_STRONG` (Class 3) on some devices, and without a `CryptoObject` the result is a UI gate whose "yes" is a boolean from the platform channel, not a key release. |
| S-S6 | Supabase self-registration is open and email confirmation is disabled | `lib/core/sync/supabase_transport.dart:160-177` (`signUp`; comment records email confirmation disabled); `lib/features/sync/sync_page.dart:30-31,80-83,349` (sign-up one toggle from sign-in; client-side password rule only "at least 6 characters"); anon key and project URL baked into the APK via `--dart-define` (`release.yml:39-40`, `ci.yml:44-45`) | Single-user app (R-002) with an open sign-up endpoint: anyone can create an account on the owner's Supabase project. RLS isolates them from the owner's rows (verified sound), so they cannot read the owner's data, but they can consume project resources, create noise rows, and hold a standing unverified credential on the project that now holds all the owner's secrets in plaintext (S-M1). Fix needs a dashboard change (disable sign-up, enable email confirmation) — owner decision. |
| S-S7 | Windows storage: DPAPI is user-scoped and all non-secret data is plaintext on disk | `lib/features/daftarche/secret_vault.dart:1-16` (Windows: encrypted file under AppData, key protected by user-scoped DPAPI); `lib/core/storage/local_store.dart` (SharedPreferences JSON, no encryption in the app's own code) | User-scoped DPAPI means any process running as the same Windows user can decrypt the vault file — no per-app isolation as with the Android Keystore — and every non-secret datum sits in plaintext on disk, readable by any process, backup tool, or disk image. |
| S-S8 | CVV2 is shown in full, permanently, with no auto-hide (owner-chosen, R-063) | `lib/features/accounting/bank_account_card.dart:136,180-195` (`_loadCvv2` reads the vault on mount and holds the value in widget state; no mask, no eye) | The CVV2 — the one value whose entire purpose is "never shown except at payment time" — is rendered in full on every view of the card and held in memory for the card widget's lifetime. The owner explicitly asked for full display (R-063), so auto-hide or reveal-on-tap needs owner approval; at minimum S-M2 (`FLAG_SECURE`) closes the screenshot half. |
| S-S9 | TGJU fetch has no response-size limit (unbounded body in memory) | `lib/features/rates/daily_rates.dart:133-168` (`_defaultFetcher`: `HttpClient`, 10-second timeouts, `response.transform(utf8.decoder).join()` with no `Content-Length` check and no byte cap); five parallel fetches (`:230-250`) | A compromised TGJU endpoint, hostile network, or TLS-defeating MITM could return an arbitrarily large body and the app will buffer all of it — five times in parallel — before parsing; the rates card is fetched on every app open (R-065), so a crash here is a crash on launch. |
| S-S12 | Re-lock is asynchronous and Windows does not lock on focus loss | `lib/app_shell.dart:84-117` (`didChangeAppLifecycleState` awaits `PinLock().hasPin()` before `setState(() { _locked = true; })`); `lib/core/security/biometric_service.dart` (`shouldRelockOnLifecycle`: Android re-locks on `inactive`/`hidden`/`paused`; desktop only on `hidden` / minimized) | There is a window between backgrounding and the lock screen rendering, and on Windows Alt-tabbing, clicking another window, or screen-sharing leaves the app unlocked and fully visible — in exactly the situations where someone else can see the secrets. The comment claiming the lock screen is on screen "BEFORE the OS takes the recents-app snapshot" is not guaranteed by the async code path. |

## Nice-to-have

| ID | Finding | Evidence | Why it matters |
|---|---|---|---|
| C-N01 | `cupertino_icons` is an unused direct dependency | `pubspec.yaml` (`cupertino_icons: ^1.0.8`, locked at 1.0.9); zero references to `CupertinoIcons` in `lib/` or `test/` (verified by grep); the app uses `material_ui` icons; `cupertino_ui` (used in `lib/main.dart:1` for localizations) is the one actually needed | Removing it also removes its bundled icon font from the app. |
| C-N02 | Two unawaited clipboard writes | `lib/features/accounting/other_assets_page.dart:174` and `lib/features/daftarche/daftarche_page.dart:630` call `Clipboard.setData(...)` without `await`; `lib/features/accounting/bank_account_card.dart:196` and `lib/features/authenticator/authenticator_page.dart:190` await the identical call | A clipboard failure on those two paths is silently dropped, and any "copied" feedback shown after the call can precede the actual write. (Related: S-S3 — the clipboard is never cleared anywhere.) |
| C-N03 | Duplicate wrapper layer: `core/widgets/` mirrors Design System components | `lib/core/widgets/empty_state.dart` (`EmptyState` + `EmptyStateTone` mirroring `LocketEmptyState` + `LocketEmptyStateTone`), `lib/core/widgets/info_banner.dart` (`InfoBanner` + `BannerSeverity` mirroring `LocketBanner` + `LocketSeverity`), `lib/core/widgets/edit_sheet.dart` (`showDeleteConfirm` wrapping `showLocketDeleteConfirm` in `sheets.dart:181`) | A second API surface with mirrored enums that must be kept in sync by hand; pick one layer to be canonical. |
| C-N04 | Raw dialogs duplicate the Design System delete-confirm | `lib/features/daftarche/notebook_sheets.dart:76-80` (preset picker `showDialog` + `AlertDialog`), `:338-366` (remove-preset confirm — the exact layout `showLocketDeleteConfirm` at `sheets.dart:181-214` already provides) | Three hand-rolled dialogs that will drift from the DS dialog (spacing, icon size, button order) the next time the DS dialog changes. (The bank edit dialog part is merged into U-S15; the preset picker and remove-preset confirm remain here.) |
| U-N1 | No undo after a delete | `lib/core/design_system/components/banners.dart` (`showLocketSnackBar` takes no action) | Every delete (asset, credential, profile, authenticator account) is confirmed by dialog and then final; a 5-second undo would cover the accidental confirm. |
| U-N2 | Pull-to-refresh has no visible affordance on the Dashboard | `lib/features/dashboard/dashboard_page.dart:214` (`RefreshIndicator` exists, nothing on the page hints that pulling refreshes) | A small cue (or a refresh button next to the hero) would surface a feature that currently only exists for users who already know to pull. |
| U-N3 | No skeleton loaders anywhere | Every loading state is a bare `CircularProgressIndicator` (`app_shell.dart:239`, `bank_accounts_page.dart:279`, `daftarche_page.dart:269`, `profile_detail_page.dart:320`, `authenticator_page.dart:417`, `pin_lock.dart:867`, `notebook_sheets.dart:471`) | Content pops in after the load; skeleton rows would feel faster and less jumpy. |
| U-N4 | The rates card's empty state has no icon | `lib/features/dashboard/daily_rates_card.dart:225-245` (empty branch is two `Text`s and a button, while every other empty state uses `LocketEmptyState` with an icon) | Inconsistent with the shared empty state used everywhere else. |
| U-N5 | No search or filter on long lists | Detected senders (`detected_senders_page.dart`) and Authenticator accounts (`authenticator_page.dart`) have no search field, while Notebook and Other Assets do | With many senders/accounts the lists become hard to scan. |
| U-N6 | The Dashboard chart has no legend or axis | `lib/features/dashboard/dashboard_page.dart` (`AssetBarChart` — four bars in four tones with no legend explaining the mapping and no axis/gridlines) | The colour mapping is currently guesswork; the value labels carry the numbers, so this is cosmetic. |
| U-N7 | No "forgot PIN" path | `lib/core/security/pin_lock.dart` (no recovery UI at all) | A forgotten PIN today means reinstalling and losing device-local data. Any recovery design is a security decision for the owner, not a UI-only fix — flagged for Round 3 discussion, not as a defect. |
| U-N8 | The app-bar brand is text-only | `lib/app_shell.dart` (`_brandMark` — a pill with the word "Locket"; the L logo SVG exists at `assets/brand/locket-logo.svg` but is never shown in-app) | The lock screen and app bar use a generic lock icon / text instead of the owner's logo. |
| U-N9 | No app version anywhere in the UI | Nothing under More/Settings shows the version (0.8.0) | When the owner reports a bug from his phone, the first question ("which version?") has no in-app answer. |
| U-N10 | The "Active" pill always says Active | `lib/features/dashboard/dashboard_page.dart` (hero) + `lib/core/design_system/components/status_pill.dart` (always rendered with the same label) | An identity state that never changes is decoration; either give it a real state or remove it. |
| U-N11 | Realtime status is a pill only when connected | `lib/features/sync/sync_page.dart` (`_statusCard` — "connected" gets a `LocketStatusPill`, "connecting"/"offline" get plain text) | The emphasis is inverted: the states that need attention are the quiet ones. |
| U-N12 | Tapping the active navigation destination does nothing | `lib/app_shell.dart` (`_select` — re-tapping the current tab neither scrolls to top nor refreshes) | The standard expectation (scroll to top / re-scan on Accounting) is unimplemented on all five tabs. |
| S-N1 | Release builds use no code obfuscation or split debug info | `.github/workflows/release.yml` and `ci.yml` build with plain `flutter build apk --release` / `flutter build windows --release`; no `--obfuscate`, no `--split-debug-info`; grep for `obfuscate|split-debug|shrink|minify` returns nothing | The APK ships full Dart symbol names; the Supabase URL, anon key, table name, vault key prefixes (`locket_cvv_`, `locket_authenticator_`) and sync entity names are all recoverable with `strings`. Obfuscation is not encryption, but it raises the bar and costs nothing. |
| S-N2 | GitHub Actions are pinned to tags, not commit SHAs | `release.yml` uses `actions/checkout@v4`, `actions/setup-java@v4`, `subosito/flutter-action@v2`, `actions/upload-artifact@v4`, `softprops/action-gh-release@v2`; `ci.yml` the same pattern | A compromised or re-pointed tag on any of these actions would run attacker-controlled code in the release job — the job that holds the keystore secrets and the Supabase keys. |
| S-N3 | TOTP period has no upper bound | `lib/features/authenticator/totp.dart` (`parseOtpauthUri` — `period` rejected only when `parsed == null || parsed <= 0`) | A QR code with `period=1000000000` is accepted; the code effectively never changes, weakening the "one-time" property. |
| S-N4 | `SecretVault.readAll()` dumps every secret into one in-memory map | `lib/features/daftarche/secret_vault.dart:91-98` (`readAll()` returns `Map<String, String>` of all vault entries; only caller is orphan cleanup, `lib/features/daftarche/notebook_store.dart:660-676`) | Any caller (or a crash/memory dump at the wrong moment) gets every secret at once instead of one at a time; keep it restricted to the migration/cleanup path and clear the map promptly after use. |
| S-N5 | `deleteProfile` deletes secrets before the final structure save | `lib/features/daftarche/notebook_store.dart:244-260` (order: save credentials without the removed ones → delete vault secrets → save profiles) | If `_saveProfiles` throws, the profile structure still exists but its credentials and secrets are already gone — a storage failure during deletion destroys secrets the owner did not intend to lose yet. |
| S-N6 | Revealed secrets re-mask on lifecycle change but not on navigation | `lib/features/daftarche/profile_detail_page.dart:66-89` (`_maskAll()` runs on `inactive`/`paused`/`hidden` only; no re-mask on route push/pop or when a sheet opens over the detail page) | R-054 claims re-masking "on app lock, background, and navigation"; a revealed secret stays revealed if the user opens another page/sheet and comes back, or while the page stays mounted in the shell's `IndexedStack`. |
| S-N8 | PIN removal is dead code: `clearPin()` has no caller | `lib/core/security/pin_lock.dart:259` defines `clearPin()`; grep for `clearPin|removePin` across `lib/` and `test/` finds only the definition and the `removePin` UI string (`app_strings.dart:74,358`) — no button, no call | Not a bypass (there is no unauthenticated PIN-removal path), but the owner cannot remove a PIN at all, and a future re-add of the button must require the current PIN first. Either wire the remove action back in behind a current-PIN check, or delete the string and the dead method. |

## Merged duplicates

The same issue appeared in more than one pass. Each was merged into a single
row citing both passes; no finding was lost.

| Merged row | Sources merged | What was folded |
|---|---|---|
| C-03 (must-fix) | Code C-03 + Security S11 | `supabase/schema.sql` still claiming secrets never reach the sync table (false since R-070). |
| C-S11 (should-fix) | Code S-11 + Security S10 | Corrupt sync mirror silently treated as empty, so pending deletions are forgotten and deleted rows can resurrect. |
| C-S07 (should-fix) | Code S-07 + Security N7 | Windows CI/release jobs skip `flutter analyze` and `flutter test` (folded into the code pass's wider workflow finding: no caching, no concurrency guard). |
| C-S04 (should-fix) | Code S-04 + UI/UX S16 (input half) | Raw `TextFormField`s bypass `LocketTextField` (code pass: 13 sites; UI/UX pass: 29 raw inputs app-wide). |
| C-S03 (should-fix) | Code S-03 + UI/UX S16 (chip half) | `LocketChip` has zero production call sites (UI/UX pass also noted the three chip patterns: hand-rolled `_heroChip`, raw `Chip` in detected senders, unused `LocketChip`). |
| U-S15 (should-fix) | UI/UX S15 + Code N-04 (bank-dialog half) | The bank edit dialog is a raw `AlertDialog` duplicating the Design System delete-confirm/form pattern (the preset-picker and remove-preset dialogs from C-N04 remain in that row). |

Related but deliberately kept separate (different defects, cross-referenced):
C-01 (corrupt local JSON in feature stores) vs the sync-path corrupt-JSON abort,
which the security pass verified as sound — the sync path is fixed, the feature
path is not. S-S3 (clipboard never cleared) vs C-N02 (two clipboard writes not
awaited). C-N03 (duplicate `core/widgets/` wrapper layer) vs U-S16's chip
patterns. C-02 (preset remove has no error handling) vs C-S06 (preset
add/rename report the wrong message).

## Conflicts

The passes disagree here. The fix round must resolve each from the code; no
side was picked in this document.

### K1. PIN length: 4-digit, 6-digit, or 4–6?

- Security pass (S-S1, S-S2): frames the PIN as a 4–6 digit PIN, computes
  offline crack cost for a 4-digit PIN (10,000 candidates) and a 6-digit PIN,
  and suggests "consider a 6-digit minimum for new PINs".
- UI/UX pass (U-M4): the lock screen always draws 6 dots (`pinLength: 6`) and
  auto-submits only at 6 digits, while the Unlock button enables at 4 digits.
- Code (verified during the merge): `_isValidPin` accepts `^\d{4,6}$`
  (`lib/core/security/pin_lock.dart:195-197`); `LockScreen` passes
  `pinLength: 6` (`lib/core/security/pin_lock.dart:620`); `LocketPinKeypad`
  renders `pinLength` dots (`lib/core/design_system/components/pin_keypad.dart:68`).
- What must be decided from the code: what PIN length the owner actually uses
  (the stored length is not recorded alongside the hash), whether the dots
  should reflect the stored length, whether auto-submit should happen at the
  stored length, and whether a 6-digit minimum for new PINs is wanted at all.
  The U-M4 claim that the Unlock button enables at 4 digits and that
  auto-submit happens only at 6 digits was not re-verified from the code in
  this merge — the fix round must confirm both before changing the keypad.

No other direct conflict was found between the passes. (The security pass's
Strix mapping mentions a "PIN lockout design caps at 5 min" under A06; the code
and UI/UX passes do not discuss the lockout cap, so it is recorded in the
Strix mapping below, not as a conflict.)

## Owner-decision items

These are not routine code fixes. They need the owner's decision (or
re-acknowledgement) before the fix round touches them.

| Item | What it needs | Why it is a decision, not a fix |
|---|---|---|
| S-M1 — secrets sync to Supabase in plaintext | Passphrase-based end-to-end encryption of the `*_secret` payloads (encrypt client-side with a key derived from an owner passphrase, never sent to Supabase; decrypt after fetch/apply), or an explicit re-acknowledgement of the plaintext-sync risk | The owner already chose exact sync over passphrase-encrypted sync on 2026-12-03 after being told the trade-off (R-070, D-045) and said the method does not matter, just make it happen. Fixing it properly adds one extra step (a passphrase) he has not approved. Acceptance was for "stored in his Supabase project too"; the plaintext form plus the Realtime broadcast plus backup copies deserve an explicit re-acknowledgement. |
| S-S8 — CVV2 shown in full, permanently | Auto-hide the CVV2 a few seconds after the card appears, or reveal it only on an explicit tap | The owner explicitly asked for full display with no mask (R-063, D-040). Auto-hide changes that behaviour; it needs his approval. S-M2 (`FLAG_SECURE`) closes the screenshot half without changing the display. |
| S-S6 — open Supabase self-registration | Disable sign-up in the Supabase dashboard (or remove the sign-up UI and keep a single pre-created owner account), enable email confirmation, set a real password policy server-side | A dashboard change that affects how the owner signs in; the fix round cannot do it from the code alone. |
| Strix live two-account RLS probe | Run a live pentest with two Supabase accounts at different privilege levels against the owner's live Supabase project | Sends real exploit traffic at the project that holds his data; needs his explicit go-ahead. Would prove the RLS isolation (verified sound by code review) instead of asserting it. |
| Strix LLM-keyed pentesting / CI scanning | Run Strix (Docker sandbox + an LLM API key) against the code or the live project, and/or add its CI scan on every PR with SARIF output | Needs an external LLM key, Docker, runner minutes (which conflicts with the D-036 GitHub Free budget), and — for the live target — real exploit traffic against his live Supabase project. Needs owner approval, not silent adoption. |

S-M2 (`FLAG_SECURE`) is listed as a must-fix, not an owner-decision item, but
the owner should be told it also blocks screenshots and screen recording of the
app. S-M3 (`allowBackup="false"`) is a one-line manifest change, but the fix
round should first confirm the owner does not rely on Auto Backup to move data
between phones (he uses Supabase sync for that).

## Disputed / not findings

No finding from any of the three passes was judged wrong or already fixed, so
nothing was deleted. Both passes had already excluded previously-fixed items:
the code pass verified REDESIGN_AUDIT.md findings 1–2 (stale R-070 wording in
the app strings) are genuinely fixed and finding 8 (hard-coded QR scanner
colours) and finding 11 (FAB hero tags) still hold; the UI/UX pass verified the
R-075 findings F1–F7 (cobalt, per-module colours, oversized hero, cobalt pill,
loud semantics, w800 type, cobalt nav indicator) are all fixed and did not
re-report them; the security pass verified the R-058 fixes (PIN fail-closed,
salted PIN hash, lockout, tombstone last-write-wins, corrupt-JSON sync abort,
session-restore wait, SMS serialization, stale sync privacy note) and did not
re-report them except where a residual gap remains (S-S2 legacy v1 hash,
S-S10/S-S11 mirror and schema staleness). The two REDESIGN_AUDIT.md findings
still open (finding 9, `formatToman` default; finding 10, 6-screen matrix) are
reported above as C-S05 and C-S10.

## Strix mapping summary (R-078)

Source: https://github.com/usestrix/strix (public, Apache-2.0, ~78k stars) and
https://docs.strix.ai/. Strix is an open-source AI penetration-testing tool,
not a security checklist, framework, or hardening guide: a CLI plus a managed
cloud where autonomous AI agents (Docker sandbox + an LLM API key) run a
target's code, probe a running app/API, and report only vulnerabilities they
can prove with a working proof-of-concept. There is no "Strix checklist" to map
1:1 onto Locket. What Strix documents is (a) a coverage taxonomy — the OWASP
Top 10:2025 categories plus the OWASP API Security Top 10 (2023) — with an
honest statement of what an agent can and cannot test; (b) a workflow: code
review first, then a live pentest with two accounts at different privilege
levels, then CI scanning on every PR with SARIF output; (c) a triage rule: rank
by proven impact, never present unproven observations as confirmed
vulnerabilities. This audit used Strix as that taxonomy reference (D-055), not
as a checklist.

OWASP Top 10:2025 (from Strix's `owasp-top-10-testing` skill) mapped to Locket:

| # | Category | Status | Locket mapping |
|---|---|---|---|
| A01 | Broken Access Control (incl. SSRF) | Already done (code) / test gap (live) | RLS owner-only policies verified sound; no live two-account cross-user test has ever been run — a Strix API run with two Supabase accounts would prove it. |
| A02 | Security Misconfiguration | Applies | S-M2 (no `FLAG_SECURE`), S-M3 (Auto Backup on), S-N1 (no obfuscation), S-N2 (actions not SHA-pinned). |
| A03 | Software Supply Chain Failures | Applies (partial) | Deps are pinned in `pubspec.lock` (`flutter_secure_storage` 11.2.0, `supabase` 2.16.5, `crypto` 3.0.8); no SCA / known-vulnerability scan runs in CI — add one; no CVEs claimed here. |
| A04 | Cryptographic Failures | Applies | S-M1 (plaintext secret sync), S-S1 (weak PIN KDF), S-S2 (legacy v1 hash), S-S7 (Windows DPAPI scope). |
| A05 | Injection | Applies (narrow) | No SQL/XSS surface (no web, Supabase client is parameterized); the injection-like surface is SMS parsing — S-S4 (spoofed sender fabricates ledger entries). |
| A06 | Insecure Design | Applies | S-S3 (clipboard never cleared), S-S8 (CVV2 always visible), PIN lockout design caps at 5 min (per the security pass's mapping; lockout cap not otherwise audited). |
| A07 | Authentication Failures | Applies | S-S1/S-S2 (PIN KDF + legacy hash), S-S5 (`BIOMETRIC_WEAK`, no `CryptoObject`), S-S6 (open sign-up, no email confirmation). |
| A08 | Software / Data Integrity Failures | Already done (mostly) | Permanent release keystore + verified APK fingerprints are done; S-N2 (actions not SHA-pinned) is the residual. |
| A09 | Security Logging & Alerting Failures | Already done (code) / not testable by Strix | Strix itself says this is "not testable from outside"; code review found no secret/PII logging — already done. |
| A10 | Mishandling of Exceptional Conditions | Applies | Fail-closed PIN and corrupt-JSON abort are already done; C-S11 (corrupt mirror treated as empty) is the residual fail-open. |

OWASP API Security Top 10 (2023), per Strix's `api-security-testing` skill:
does not apply as a separate exercise — Locket has no custom API; the only API
is Supabase, and its object-level authorization (API1 BOLA / API3 broken
object-property authorization) is exactly the RLS already verified under A01.
Running Strix against the Supabase project URL as a black-box API target is
possible but needs the owner's explicit approval (it sends real exploit traffic
at the live project that holds his data).

Strix workflow practices, mapped the same way:

| Strix practice | Status | Reason |
|---|---|---|
| Code review before live testing, cheapest first | Already done | This audit (and the R-058 audit) is that step; keep doing it per release. |
| Live pentest with two accounts at different privilege levels | Applies | Never done for Locket; would prove the RLS isolation (A01) instead of asserting it. Needs owner approval. |
| CI scanning on every PR, diff-scoped, fail on validated findings (SARIF) | Applies (with a caveat) | Would catch regressions, but needs Docker + an LLM key + runner minutes, which conflicts with the D-036 free-plan budget — needs owner approval, not silent adoption. |
| Rank by proven impact, never present unproven notes as confirmed | Already done | This report separates proven findings (with file:line) from hardening notes, and states what was not verified. |
| Fix root cause, re-scan to prove the fix | Applies | Adopt for S-M1–S-M3 / S-S1–S-S12: re-run the relevant checks after each fix round. |
| Keep SCA + secret scanning alongside the AI review | Applies | No dependency-vulnerability or committed-secret scan exists in CI today. |
| Test only assets you own, prefer staging over production | Does not apply | Locket has no staging environment; the "production" target is the owner's own phone and Supabase project — live probing needs his explicit go-ahead. |

Bottom line on R-078: Strix is a useful tool for the next verification round
(especially a two-account RLS/API probe and a CI gate), not a source of new
checklist items for Locket: its taxonomy maps cleanly onto the findings above,
and it adds no practice this audit did not already cover except the live
two-account test and CI scanning — both of which need the owner's approval
(external LLM key, Docker, real exploit traffic against his live Supabase
project, runner minutes). Strix would not have found S-M2, S-M3, S-S4 or S-S7:
it is built for web apps, APIs and codebases and has no mobile-specific checks
(Android Keystore, `FLAG_SECURE`, Auto Backup, SMS trust, Windows DPAPI).

## Animation inventory (feeds Round 3)

What exists today, by exact location:

| Motion | Where | Notes |
|---|---|---|
| Page transitions | `lib/core/design_system/theme.dart` (`pageTransitionsTheme`) | Android/Linux `FadeUpwardsPageTransitionsBuilder`, Windows `FadeForwardsPageTransitionsBuilder`. All pushed routes (`MaterialPageRoute` in `bank_accounts_page.dart`, `detected_senders_page.dart`, `daftarche_page.dart`, `authenticator_page.dart`, `more_page.dart`, `settings_page.dart`, `sync_page.dart`, `pin_lock.dart`) inherit this fade. No slide, no shared-axis, no custom transition anywhere. |
| Pager dots | `lib/features/accounting/bank_accounts_page.dart:253` | `AnimatedContainer`, 200 ms, active dot widens 8 → 24 px. The only custom animation in the app. |
| Countdown ring | `lib/core/design_system/components/countdown_ring.dart` + `authenticator_page.dart:114` | No animation: 1-second `Timer.periodic` + `setState` steps `CircularProgressIndicator(value:)` once per second; code text swaps instantly at the boundary. |
| Pull-to-refresh spinner | `dashboard_page.dart:214`, `bank_accounts_page.dart` | Default M3 `RefreshIndicator` only; no custom indicator. Present on 2 of 7 list screens (missing on Notebook, Other Assets, Authenticator, Detected Senders, History). |
| Loading spinners | Everywhere (see U-N3) | Bare `CircularProgressIndicator`, no entrance animation, no skeleton. |
| Button / switch / FAB press feedback | Theme defaults | M3 state layers on buttons and switches; FAB default. Except `LocketCard` onTap, whose ripple is hidden (U-S4). |
| Bottom sheets & dialogs | `components/sheets.dart`, `core/widgets/edit_sheet.dart`, `showLocketDeleteConfirm` | Default M3 modal transitions (sheet slides from bottom, dialog fades/scales). No custom spring or duration. |
| Snackbar | `components/banners.dart` (`showLocketSnackBar`) | Default slide/fade, fixed 3 s, no action slot. |
| PIN keypad | `components/pin_keypad.dart` | No animation at all: dots are plain `Container`s that swap colour instantly; keys have no press scale, no haptic, no shake on wrong PIN (error is text-only). |
| QR scanner | `qr_scanner_page.dart:34` | The 350 ms `startDelay` is a camera-start workaround, not an animation; the loading placeholder appears instantly. |
| Locale / theme switch | `main.dart`, `settings_page.dart` | Instant full rebuild; no cross-fade. |
| Tab switching | `app_shell.dart` (`IndexedStack`) | Instant swap, no transition; pages stay mounted so there is no entrance motion either. |
| Chart bars | `dashboard_page.dart` (`_BarChartPainter`) | Paints final heights immediately; no grow-in animation. |
| TOTP code change | `authenticator_page.dart` | Instant text replacement each period. |
| Hero / shared-element | — | None anywhere. |
| List entrance / stagger | — | None anywhere. |
| Balance count-up | — | None anywhere; balances appear at final value. |
| Scroll-to-top on tab re-tap | — | None (U-N12). |

What is missing or janky, in priority order for Round 3: (1) press feedback on
tappable cards (U-S4 — a bug, not a wish); (2) a smooth countdown sweep +
last-seconds cue (U-S23); (3) chart bar grow-in and code-change transitions;
(4) PIN keypad feedback (dot pop, wrong-PIN shake); (5) skeleton loaders
replacing bare spinners; (6) shared-element transition from profile/account
card to its detail page; (7) list stagger on first paint; (8) pull-to-refresh
on the remaining list screens.

Bottom navigation assessment (from the UI/UX pass): five destinations in the
required order (Dashboard / Accounting / Notebook / Authenticator / More),
labels always shown, filled icon when selected, neutral indicator (D-051/D-052).
The neutral indicator is too neutral: 1.15:1 (light) / 1.29:1 (dark) against the
bar background, so selection is carried by icon fill + label weight alone.
Width risk at 320 px: each destination gets 64 px; "Authenticator" (13 chars,
~78 px at 12 px) and Persian "احراز هویت" (~70 px) exceed the slot. The bar has
no overflow protection (no `FittedBox`, no smaller compact label style). This
needs a 320 px render check — flagged as a should-fix risk rather than a
confirmed overflow because the bar's internal label layout could not be
verified from code alone. The rail (600–1024 px) and extended rail (≥1024 px)
reuse the same destinations; the rail's decorative lock avatar (U-S17) is the
only rail-specific issue. Tab re-tap does nothing (U-N12); tab switches are
instant `IndexedStack` swaps with no transition.

## Verified-clean summary

Things checked and found sound, so the fix round does not redo them. (Code-pass
and security-pass items merged; UI/UX-pass per-screen notes included.)

### Code & architecture

- Disposal discipline is good. Every `TextEditingController` has a `dispose`
  (verified in `bank_account_card.dart:519`, `other_assets_page.dart:138,550`,
  `daftarche_page.dart:77,498`, `notebook_sheets.dart:69,269,563`,
  `sync_page.dart:60`, `pin_lock.dart:434,737`); the search listener is removed
  (`daftarche_page.dart:78`); the lifecycle observer is removed
  (`app_shell.dart:79`, `profile_detail_page.dart:65`); the Authenticator
  1-second ticker is cancelled in `dispose` and only runs while the tab is
  active (`authenticator_page.dart:91-127`); `SyncController.dispose` cancels
  the debounce timer and all three subscriptions (`sync_controller.dart:334-347`,
  realtime stop is deliberately `unawaited` with a comment).
- No silent-catch epidemic. 90 `catch` sites were scanned; the overwhelming
  majority either rethrow, return a typed result, or show a localized error.
  The sync engine's never-throw contract is implemented with typed exceptions
  (`SyncAuthException` / `SyncTransportException` / `SyncLocalException`,
  `sync_engine.dart:201-225`) rather than swallowed errors. The exceptions are
  C-01, C-02, C-S06, C-S11 above.
- Mounted guards are systematic: 75 `if (mounted)` / `if (!mounted)` checks;
  async loaders guard `setState` after `await` (e.g.
  `bank_accounts_page.dart:63,73,92,102`, `dashboard_page.dart:57`); the QR
  scanner's 350 ms delayed start checks `mounted`
  (`qr_scanner_page.dart:72-79`).
- No `print`/`debugPrint`, no `TODO`/`FIXME`/`XXX`/`HACK`, no `// ignore:`
  comments anywhere in `lib/`, `test/`, `.github/`, `tools/`, `supabase/`.
- All 243 `AppStrings` keys are used (scripted check: defined keys vs `'key'`
  occurrences across `lib/` + `test/` — zero unused keys).
- No duplicate digit/format logic: Persian/Arabic digit handling lives only in
  `lib/core/utils/format.dart` (`toLatinDigits` `:77`, `parseLocalizedNumber`,
  `isValidIban` `:251` as the single IBAN check); IBAN validation has exactly
  one implementation and one call site (`bank_account_card.dart:558`).
- Performance is reasonable for the app's size. Lists use `ListView.builder`
  where the list is unbounded (history, assets, profiles, senders, presets);
  Dashboard totals are small `fold`/`where`/`map` passes over already-loaded
  lists; the only custom painter is the small bar chart; no images are loaded
  at runtime (the logo is used only as the launcher icon); `HttpClient` is
  closed in `finally` (`daily_rates.dart:150-152`); the Authenticator ticker is
  the only timer and is tab-gated.

### Security

- RLS on `locket_sync_items` (`supabase/schema.sql`): RLS enabled; four
  policies (`select`/`insert`/`update`/`delete`, all `to authenticated`, all
  `auth.uid() = user_id`); primary key `(user_id, id)`; `user_id` defaults to
  `auth.uid()`. The REST transport sends no `user_id`
  (`supabase_transport.dart` `_rowToDb`), so a client cannot even attempt to
  claim another user's id — the default binds the row to the caller. `fetchAll`
  selects with no client-side filter and relies entirely on RLS, which is
  correct here.
- Realtime channel (`realtime_source.dart`): private channel `locket-sync`
  (`private: true`, server enforces RLS with the JWT) plus an explicit
  `user_id = <current user>` filter; DELETE events carry the full old row via
  `REPLICA IDENTITY FULL`; an entity-less delete triggers a full resync rather
  than a guessed deletion.
- PIN fail-closed (`pin_lock.dart:195-215,230-256`; `app_shell.dart:130-147`):
  `hasPin()` throws `PinStorageException` on error/timeout and the shell locks
  and shows an error instead of opening; `verifyPin` returns false on any
  storage failure; lockout is checked before verification; a correct PIN resets
  the counter.
- No secret/PII logging: grep for `print(`/`debugPrint`/`log(` across `lib/`
  returns no logging calls; error types (`SecretStorageException`,
  `SyncResult.error`, `RatesFetchException`, `TotpException`) carry key names /
  short messages, never values; the one value-bearing message (`decodeBase32`
  invalid character) leaks a single character at most.
- Secrets never in the JSON store (device-local): `BankAccount.toJson()` has no
  CVV2 key; Notebook structure holds no secret values; Authenticator structure
  holds no secret (`authenticator_store.dart`, `notebook_store.dart`,
  `cvv_store.dart` — write-then-read-back verification on every secret write).
  The only exception is the sync path (S-M1), the deliberate R-070 change.
- Corrupt local JSON aborts sync (`sync_repository.dart:1449-1483`): a stored
  list that cannot be parsed, or parses to the wrong shape, throws
  `SyncLocalException` instead of being read as a mass deletion. A claimed
  secret that cannot be read also aborts the run (`:321-336`) instead of
  tombstoning the secret everywhere.
- Sync privacy note is now accurate (`app_strings.dart:104-107,386-389`): it
  says Notebook and Authenticator secrets sync through the private sync — the
  R-072-audit staleness finding is fixed. (The `schema.sql` copy of the old
  claim is not — see C-03.)
- TOTP is standards-correct (`totp.dart`): HMAC-SHA1/256/512, base32
  case-insensitive with spaces/padding ignored, `otpauth://` parsing rejects
  non-`totp` types, unknown algorithms, digits other than 6/8, non-positive
  periods, and missing secrets; RFC 6238 Appendix B vectors are covered by
  tests per D-037.
- SMS OTP/ad filtering (`sms_parser.dart`): strong OTP markers
  (`رمز پویا`, `رمز:`, `OTP`, …) are checked before the transaction gate, so a
  dynamic-password message quoting a purchase amount cannot create a
  transaction; ad keywords need a parseable transaction/balance to escape the
  filter.
- No hardcoded secrets: grep for `ghp_`, `sk-`, `eyJ`, `api key` patterns
  across `lib/`, `android/`, `windows/`, `supabase/`, `.github/` returns
  nothing; `.env.example` holds fake values only; `key.properties` and the
  `.p12` are gitignored (D-034) and the release workflow writes them from
  GitHub secrets.
- Supabase session handling (`supabase_transport.dart:58-125`): the session
  (including refresh token) is persisted only in `flutter_secure_storage`
  (`locket_sync_session_json`); the pure-Dart `supabase` client holds no
  plaintext session copy of its own; sign-out deletes the persisted session;
  the sync password field is `obscureText` and is cleared after a successful
  submit (`sync_page.dart:85`).
- Biometric failure handling (`biometric_service.dart`): every native error is
  a plain failure, never a throw on the lock screen; user-cancel is
  distinguished from failure; a second prompt while one is active is reported
  as a cancellation, not queued.
- TGJU transport (`daily_rates.dart`): HTTPS only, 10-second timeouts, no
  credentials, no third-party proxy, all-or-nothing parse, cache never synced,
  fetch failure can never crash the Dashboard. (Unbounded body — see S-S9.)
- Background SMS handler (`sms_service.dart`): records only sender + date in
  `pending_sms` (capped at 50); the message body never leaves the inbox in the
  background path.
- Release signing (D-034): permanent RSA-2048 keystore as GitHub Actions
  secrets, APK fingerprint verified for v0.5.0–v0.8.0; local builds without
  `key.properties` fall back to debug keys by design.
- Masked secrets do not leak length (`profile_detail_page.dart:521-531`): the
  masked display is a capped number of bullets.
- Payload hashing (`sync_models.dart`): `payloadHash` is SHA-256 over canonical
  (key-sorted) JSON — no weak hash in the mirror/diff logic.

### UI/UX

- Contrast: all headline claims in `colors.dart` reproduce exactly (Ink on
  Paper 13.82:1, Dark Ink on Dark Paper 15.34:1, white on Deep Teal 7.38:1, Dark
  Paper on light teal 8.51:1, teal text on Paper 6.96:1); every text pair checked
  clears WCAG AA 4.5:1 (light `onSurfaceVariant` 5.83/6.18/4.91, dark 7.84/6.97/
  5.50; light success 5.24/5.56/4.78, warning 5.59/5.20, error 5.56/5.90/4.89;
  dark semantics 9.20/9.69/7.45 on Dark Paper, 6.44/6.91/5.65 on their
  containers; white on error clay 5.90; FAB 6.31/6.19; status pill 11.66/10.76;
  history amounts 5.56/5.90). Weak only as signal, fine as decoration: light
  `outline` 3.39:1, hairline `outlineVariant` 1.24:1 (border only, exempt),
  navigation indicator 1.15:1 light / 1.29:1 dark, segmented selected fill 1.09:1
  light (see U-S1).
- R-075 findings F1–F7 confirmed fixed: no Electric Cobalt anywhere, no
  per-module colours, no accent bars, quiet Dashboard hero (no progress bar,
  Check SMS is a secondary button), neutral "Active" pill, muted semantics,
  nothing heavier than w600, neutral navigation indicator.
- R-072 feature inventory still holds (same screens, same flows). R-058 audit
  items (overflow protection for large balances, two-line chart labels,
  Accounting wide-screen cap) still present and working.
- Light/dark: no hardcoded hex outside the token file (only `theme.dart:70-71`
  black shadow/scrim, which is correct); the QR error screen (U-M1) is the
  only place a light-theme colour is used on a dark surface. The rates card is
  a plain card in both themes (R-071 honoured).
- RTL/LTR: chevrons mirror (`Icons.chevron_right` is `matchTextDirection`),
  identifiers (emails, card numbers, IBANs, TOTP codes, senders) are wrapped in
  LTR `Directionality`, numbers go through the central formatter, the chart
  reverses in `fa`. No new RTL defect found beyond U-S7 (letter-spacing) and
  U-S10 (pager direction in `en`).
- Empty/loading/error states: every screen has designed empty states; error
  states exist for PIN-check failure, sync errors, camera failure, migration
  failure, and secret-save failure. No screen was found with a missing empty
  state. (Loading is uniformly a bare spinner — see U-N3.)
- Per-screen walk (no finding beyond the tables above): Dashboard (hero
  `FittedBox`-protected balance, rates card states all present, summary cards
  stack below 360 px, chart fa reversal with two-line labels); Bank Accounts
  (dots window of 7, permission banners, empty state with platform-correct
  action); bank card (full numbers, tap-to-copy Latin, CVV2 from vault, expiry
  auto-format, IBAN validation, no mask/eye per R-063); History (neutral
  `LocketListRow`s, kind by icon/label/signed amount, stated-balance subtitle,
  masked card number in header — intentional per D-040); Detected senders (six
  states all designed; Confirm/Ignore spacing deliberate); Other Assets (totals
  per unit, never summed across units; search; empty/search-empty states; FAB);
  Notebook (search across email/description/titles, masked secrets with
  one-at-a-time reveal, copy-without-reveal, re-mask on background, preset
  picker/manager, migration-failure banner); Authenticator (ticker gated by
  `isActive`, codes Latin/LTR, countdown number localized, QR scan with 350 ms
  delayed start + retry screen, manual entry on Windows); More/Settings (one
  flat card of `LocketListRow`s, hairline dividers, sync-error icon colour,
  persisted theme switch); Sync (unconfigured banner, localized errors,
  privacy note correct post-R-070, realtime pill); PIN lock/setup (fail-closed
  storage errors, lockout with localized seconds, fingerprint auto-prompt once,
  hardware keyboard support, lifecycle re-lock); sheets/dialogs
  (`LocketBottomSheet` with drag handle, close, Cancel/Save; `LocketDeleteConfirm`
  consistent everywhere except the bank edit dialog — U-S15);
  `LocketSearchField` used on Notebook and Other Assets. The history header
  masking the card number while the card shows it in full is intentional per
  D-040, not a contradiction.
