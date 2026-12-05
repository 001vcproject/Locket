# REDESIGN_AUDIT.md: Inventory for the Locket UI/UX redesign (R-072)

Phase 0 audit. Read-only inventory of the app as it stands on `main` at
commit `3fccfca`, version `0.6.0+1`. No code was changed for this audit.
Purpose: so the redesign phases (Design System, then screens) know every
screen, component, token and behaviour that exists, and what must not be
lost. All file paths are relative to the Flutter project root
(`~/workspace/goals/locket/app/locket`).

Scope of the audit: 51 Dart files under `lib/` (about 17,500 lines),
44 test files under `test/` (plus 3 test helpers), `pubspec.yaml`,
`assets/brand/locket-logo.svg` (logo, not read in detail — geometry and
character must stay unchanged per R-072).

Rules the redesign inherits from the owner (do not re-decide them here):
R-010 Material Design 3 (via the standalone `material_ui` package, because
Flutter 3.50 deprecated `package:flutter/material.dart`); R-011 bilingual
Persian/English; R-012 dark + light themes; R-040 Vazirmatn is the ONLY font
family; R-072 Swiss Modern style, Playful brand personality, Premium
positioning, Electric Cobalt `#536DFE` as primary interactive colour,
Charcoal `#343A40` + Ivory `#FEFBED` as brand base, controlled multi-colour
module system, independent semantic colours, logo unchanged, one unified
Design System first, then all screens.

---

## 1. Architecture map

### 1.1 Entry and app state

| Piece | File | What it does |
|---|---|---|
| Entry point | `lib/main.dart` (160 lines) | Reads saved locale (`locale` key) and saved theme (`themeMode` key) from `JsonStore` before the first frame; builds `MyApp`. Creates the `SyncController` only when the build carries a Supabase config (`--dart-define`); without it the app works fully offline and the sync page explains itself. |
| App widget | `lib/main.dart` (`MyApp`) | `StatefulWidget` holding `_locale` (`'en'`/`'fa'`, default `'en'`) and `_themeMode` (`ThemeMode.system` default). `MaterialApp` with `AppTheme.lightTheme` / `darkTheme`, `locale: Locale(_locale)`, `supportedLocales` en/fa, `localeResolutionCallback` falling back to en, and `flutter_localizations` delegates (Material, Widgets, Cupertino). Locale/theme changes rebuild the whole app immediately, no restart. |
| Shell | `lib/app_shell.dart` (373 lines) | PIN gate first, then navigation. Owns the current tab index, lifecycle re-lock observer, and the brand-only app bar. |

### 1.2 Navigation (five destinations, in this order)

`AppShell` (`lib/app_shell.dart`): Dashboard / Accounting / Notebook /
Authenticator / More. Labels come from `AppStrings` (`dashboard`,
`accounting`, `daftarche`, `authenticator`, `more`); the third label is
exactly "دفترچه" in Persian and "Notebook" in English (R-051, D-023).

- Compact width (< 600 px): `NavigationBar` (bottom), height 72, always-show
  labels, selected icon filled, unselected outlined.
- 600–1023 px: labelled `NavigationRail` with a lock `CircleAvatar` leading.
- >= 1024 px: extended rail (`minExtendedWidth: 200`).
- Pages stay mounted in an `IndexedStack`, so tab state is preserved.
- Icons: `dashboard`, `account_balance`, `menu_book`, `verified_user`,
  `more_horiz` (outlined unselected / filled selected).
- App bar carries only a brand chip ("Locket" text in a `primaryContainer`
  pill, `AppTypography.titleSmall`); no settings actions there (R-056).
- Page transitions: fade-upwards on Android, fade-forwards on Windows
  (`pageTransitionsTheme` in `app_theme.dart`).
- Content width cap: `AppLayout.maxContentWidth = 760` on every main page;
  bank pager capped at `maxPagerCardWidth = 560`; forms capped at
  `maxFormWidth = 560`.

### 1.3 State / storage layers

| Layer | Files | What it holds |
|---|---|---|
| Local JSON store | `lib/core/storage/local_store.dart` — `JsonStore` implements `LedgerBackend` (load/save list, string, string list over SharedPreferences) | All non-secret structured data: `bank_accounts`, `ledger_documents`, `other_assets`, `daftarche_profiles`, `daftarche_credentials`, `daftarche_presets`, `authenticator_accounts`, `monitored_senders`, `ignored_senders`, `processed_sms`, `daily_rates` cache, saved `locale` / `themeMode`. |
| Secure vault | `lib/features/daftarche/secret_vault.dart` — `SecretVault` interface + `SecureSecretVault` (flutter_secure_storage) | All secrets: PIN hash, Notebook profile passwords + credential values, Authenticator TOTP secrets, bank CVV2 (`CvvStore`, key `locket_cvv_<account id>`). Android: Keystore-backed AES-GCM; Windows: Credential Manager / DPAPI. |
| Feature stores | `lib/features/accounting/ledger_store.dart` (`LedgerStore`, `LedgerDocument`), `lib/features/daftarche/notebook_store.dart` (`NotebookStore`), `lib/features/authenticator/authenticator_store.dart` (`AuthenticatorStore`), `lib/features/accounting/cvv_store.dart` | Each feature owns its own store; stores read/write the JSON store and the vault. No global state manager (no Provider/Riverpod/Bloc): state lives in `StatefulWidget`s that load from their store in `initState` and `setState` after writes. Injectable stores/services (`store:`, `service:`, `clock:` params) exist for tests. |
| Sync engine | `lib/core/sync/` — `sync_engine.dart` (`SyncEngine`), `sync_repository.dart` (`SyncRepository`, `SyncEntities`), `sync_controller.dart` (`SyncController`, a `ChangeNotifier`), `sync_transport.dart` (interface), `supabase_transport.dart` (`SupabaseSyncTransport`, pure-Dart `supabase` client, session persisted in the app's own encrypted storage), `realtime_source.dart` (`SupabaseRealtimeSource`, private `locket-sync` channel, `RealtimeState`: disconnected/connecting/connected/offline), `sync_models.dart` (`SyncRow`, `SyncResult`, `SyncStatus`) | Offline-first, one table `locket_sync_items` (id, entity, payload JSONB, updated_at, deleted tombstone), RLS by `auth.uid()`. Per run: full pull, merge with last-write-wins on each row's modification time (ties keep local), mirror diff, idempotent upsert push, mirror written only after each step succeeds. 12 entity types: `profile`, `credential`, `preset`, `account`, `document`, `asset`, `monitored_sender`, `ignored_sender`, `authenticator`, `authenticator_secret`, `profile_secret`, `credential_secret`. Realtime: ~800 ms debounced batch apply through the same merge path, echo/duplicate guard, full-sync fallback. |
| SMS (Android only) | `lib/features/sms/` — `sms_service.dart` (`SmsService`, another_telephony + permission_handler), `sms_parser.dart`, `bank_detector.dart` (24 banks), `sms_models.dart` (`SmsRecord`) | Inbox read (limit 500), incoming-SMS listening (foreground; background handler records sender+date only, reliable path is the inbox re-scan when Bank Accounts opens). `supportsSms` is `Platform.isAndroid`; Windows gets an explanation, never a fake empty state. |
| Rates | `lib/features/rates/daily_rates.dart` (`DailyRates`, `DailyRatesService`) | `GET https://api.tgju.org/v1/market/indicator/profile/{slug}`, browser User-Agent, 10 s timeout, all-or-nothing fetch, device-local JSON cache under key `daily_rates`, never synced. Slugs: gold `geram18`, dollar `price_dollar_rl`, coin `sekee` (Emami), bitcoin `crypto-bitcoin`, solana `crypto-solana`. Rial prices / 10 to Toman; crypto stays USD. |
| TOTP | `lib/features/authenticator/totp.dart` | Hand-written RFC 6238: HMAC-SHA1/SHA256/SHA512, base32 decode, `otpauth://` parse/build, `generateTotp`, `totpRemainingSeconds`, `totpCounter`. Verified against RFC 6238 Appendix B vectors in tests. |
| Security | `lib/core/security/pin_lock.dart` (`PinLock`, `LockScreen`, `PinSetupScreen`), `lib/core/security/biometric_service.dart` (`BiometricService`, `BiometricAttempt`, `shouldRelockOnLifecycle`) | PIN + Android-native BiometricPrompt over the `locket/android` method channel (MainActivity extends FlutterFragmentActivity). No local_auth (breaks the Windows build). |
| Formatting | `lib/core/utils/format.dart` | THE central formatter (D-031): `formatToman`, `formatNumber`, `formatDecimal`, `formatDateTime`, `parseLocalizedNumber` / `parseLocalizedInt`, `toPersianDigits` / `toLatinDigits` / `toLocalizedDigits`, `groupCardNumber`, `maskNumber`, `groupIban`, `maskIban`, `isValidIban`, `isValidExpiry`. All screens pass their locale string down from `AppShell`; no screen formats digits itself. |
| Strings | `lib/core/l10n/app_strings.dart` | `AppStrings.t(key, locale)`: one map, ~238 keys per locale (en + fa), English fallback, then the key itself. Persian strings use correct ی/ک and half-space (ZWNJ). |

### 1.4 How screens get their data

Every screen is a `StatefulWidget` that takes `locale` (a plain `String`)
as a constructor parameter and loads its own data from its store in
`initState` (async `_load()` + `setState`). There is no shared view-model
layer and no inherited widget for data. Consequences for the redesign:

- **UI-only (safe to rebuild freely):** every `build()` method, all widgets
  in `lib/core/widgets/`, `PageHeader` usage, card layouts, navigation
  chrome, dialogs/sheets layout, icons, colours, spacing, typography
  application, empty/loading/error presentations, the chart painter.
- **Business logic (must not change):** everything in `lib/core/sync/`,
  `lib/core/storage/`, `lib/features/*/…_store.dart`, `ledger_store.dart`,
  `sms_parser.dart`, `bank_detector.dart`, `totp.dart`, `format.dart`,
  `pin_lock.dart` (hash/verify/lockout), `biometric_service.dart`,
  `daily_rates.dart` fetch/cache rules, `notebook_store.dart` migration,
  `secret_vault.dart` / `cvv_store.dart`. The redesign may change how these
  are *called from UI* (same calls, new layout) but not what they do.
- **Boundary to respect:** screens pass `locale` down manually; the
  redesign must keep a single locale source of truth flowing from `MyApp`
  through `AppShell` (do not introduce per-screen locale state).
- **Ticker rule:** `AuthenticatorPage` runs its 1-second refresh ticker only
  while `isActive` (its tab is selected), because the `IndexedStack` keeps
  all pages mounted. Any redesign of the shell must preserve this.

---

## 2. Screen-by-screen inventory

Counts: 13 routes/pages (including the lock + setup screens), 6 bottom
sheets/dialogs, 4 shared widgets, 8 feature-specific card/row widgets.
Every page below lists purpose, key elements, user actions, and data shown.
States are listed per page; "loading / empty / error" are called out where
they exist in code.

### 2.1 AppShell states (before navigation)

| State | File | UI | Actions |
|---|---|---|---|
| PIN check loading | `app_shell.dart` | Full-screen `CircularProgressIndicator` | None |
| PIN check error (secure storage unreadable) | `app_shell.dart` | Error icon (40 px, `scheme.error`), `pinCheckFailed` text, FilledButton "Try again" | Retry re-checks; app stays locked (fail-closed) |
| Locked | `app_shell.dart` → `LockScreen` | See 2.2 | — |
| Unlocked | `app_shell.dart` | App bar (brand chip only) + IndexedStack + bottom bar / rail | Switch the 5 tabs |

### 2.2 Lock screen — `LockScreen` (`core/security/pin_lock.dart:319`)

- Purpose: gate the whole app when a PIN is set.
- Elements: numeric keypad (digits 1–9, 0, backspace), PIN dots, "Enter PIN"
  title, hint text, wrong-PIN error state, lockout message with remaining
  seconds (localized, via central formatter), Unlock button (submits a 4–5
  digit PIN; a 6-digit PIN submits automatically), fingerprint button
  (`Icons.fingerprint`, `IconButton.filledTonal`) when available.
- Actions: type PIN (touch keypad; hardware keyboard digits, backspace and
  Enter work on Windows), tap fingerprint to retry the system prompt
  (auto-prompted once when the screen appears; cancel/failure falls back
  to the keypad, never unlocks), wait out a lockout.
- Data shown: no account data, only lock state. Keypad digits follow the
  locale digits; PIN itself is stored as Latin digits.
- Behaviour: re-locks on lifecycle change — Android at inactive/hidden/
  paused, desktop only when the window is actually hidden
  (`shouldRelockOnLifecycle`, `biometric_service.dart:165`).

### 2.3 PIN / lock settings — `PinSetupScreen` (`core/security/pin_lock.dart:804`)

- Purpose: set, change or remove the PIN; enable/disable fingerprint unlock.
- Elements: PIN entry fields (set PIN / confirm PIN, mismatch error
  `pinsDoNotMatch`, `pinMustBeDigits` 4–6 digits), current-PIN field for
  change, fingerprint enable switch (shown only when the device reports a
  usable authenticator), remove-PIN action, "PIN saved" snackbar.
- Actions: set a new PIN, change PIN (requires current PIN), remove PIN
  (also clears the fingerprint preference), toggle fingerprint unlock.
- Note: reached only from More → Settings → Lock Settings.

### 2.4 Dashboard — `DashboardPage` (`features/dashboard/dashboard_page.dart`, 626 lines)

- Purpose: overview of recorded money (R-021, R-022). Pull-to-refresh
  reloads assets + accounts. Content capped at 760 px.
- Elements, top to bottom:
  1. `PageHeader`: "Dashboard" + subtitle "A quick overview of your
     recorded money."
  2. Total-balance hero: `primaryContainer` rounded panel (radius 24),
     wallet icon + "Total Balance" overline, hero balance
     (`balanceHero`, 40 px, `FittedBox` scale-down), scope line "Bank
     balances and cash, in Toman", two chips (bank accounts count, other
     assets count).
  3. `DailyRatesCard` (see 2.5).
  4. "Overview" section: two summary cards side by side (stacked below
     360 px width, `IntrinsicHeight` equal heights): Bank total (icon
     `account_balance`, `formatToman`, support "`N` Bank Accounts") and
     Assets Count (icon `pie_chart`, count, support "Toman · USD · gram ·
     unit"). Each card: 40 px tonal icon tile, label, `balanceSmall`
     (20 px) value, caption support line.
  5. "Shortcuts" section: two tiles (Accounting, Notebook) — Card +
     InkWell, 40 px `secondaryContainer` icon tile, title, chevron_right.
     Tap navigates to tab 1 / 2. (No shortcut to Authenticator or More.)
  6. "Charts" section: Card with `AssetBarChart` (custom painter, 150 px
     high, 4 bars: cash / dollar / gold / cryptocurrency, each with value
     label above, own unit under the value, category name below; bars use
     primary / secondary / tertiary / primary 55%; order reversed in fa
     so it reads RTL; values never combined across units) + units note
     caption. Empty state when no asset data: `EmptyState` (bar_chart
     icon, "No asset data yet…", action "Accounting" navigates to tab 1).
- Data shown: bank balances + cash only in the total (dollars/gold/crypto
  excluded from the total by design, stated in the scope line); per-kind
  asset totals in their own units; counts. All from local JSON store.
- Known layout fact: the rates card sits between the hero and the overview,
  so the chart is below the fold on a phone (noted in STATUS.md).

### 2.5 Daily rates card — `DailyRatesCard` (`features/dashboard/daily_rates_card.dart`, 264 lines)

- Purpose: today's market rates from TGJU (R-065, R-071).
- Elements: plain Material `Card` in the theme surface colour (same padding
  as sibling cards since R-071 — no own inverted colour), title "Daily
  rates", update time ("Updated at HH:MM"), refresh `IconButton` (spinner
  while loading; refresh ignored while a fetch runs), five rows: Gold per
  gram, US dollar, Emami coin (Toman), Bitcoin, Solana (USD with `$`,
  LTR number text, bold).
- States: loading (spinner in header; or centred spinner when nothing
  cached), loaded, stale (cached rates + "Could not update" warning row
  with `warning_amber_outlined`), empty (title "No rates yet", explanation,
  FilledButton "Try again").
- Actions: tap refresh to fetch again. Fetches once when first shown (once
  per app open — Dashboard stays mounted) plus per refresh tap, never on a
  timer. A failure can never crash the card or block the Dashboard.

### 2.6 Accounting — `AccountingPage` (`features/accounting/accounting_page.dart`)

- Purpose: container for the two Accounting sub-sections (R-018).
- Elements: `PageHeader` ("Accounting" + "Bank accounts and other assets"),
  `SegmentedButton` switcher (Bank Accounts / Other Assets, icons
  `account_balance_outlined` / `pie_chart_outline`, `showSelectedIcon:
  false`), `IndexedStack` of the two sub-pages (state preserved).
- Actions: switch sub-section. Header + switcher capped at 760 px like the
  content below.

### 2.7 Bank Accounts — `BankAccountsPage` (`features/accounting/bank_accounts_page.dart`)

- Purpose: the bank account cards + SMS pipeline entry point (R-019, R-027–R-039).
- Elements:
  - Loading: centred spinner while accounts load.
  - Empty: `EmptyState` (account_balance icon, "No bank accounts yet.",
    note "Bank accounts are created only through SMS detection…" with a
    "Check SMS" action on Android; on Windows the message is "SMS reading
    is available on Android only" and no action). Pull-to-refresh works
    in the empty state too.
  - With accounts: top row — FilledButton.icon "Check SMS" (sms icon) +
    outlined refresh `IconButton` (spinner while scanning) + linear
    progress indicator while scanning; warning `InfoBanner` when Android
    permission is not granted ("SMS permission is needed…", action "Grant
    permission" → detected senders); info `InfoBanner` on Windows ("SMS
    reading is available on Android only."); swipe pager (see below);
    pager dots (active pill 24 px + inactive 8 px dots, max 7 visible
    windowed around the current page, plus "`n` / `N`" label); footnote
    caption about automatic re-scan.
  - Pager: `PageView.builder`, `reverse: true` (always RTL direction per
    R-030, in both locales), height 58% of available space clamped to
    340–560 px, card max width 560 px centred, each card in a
    `SingleChildScrollView` so a tall card never clips.
- Actions: tap "Check SMS" → Detected Senders page (reloads on return);
  pull down or tap refresh → re-scan inbox for monitored senders (Android
  + permission only); swipe pager; tap a card's gear → edit dialog; tap
  "View history" → history page; tap any value row → copy.
- Data shown: one `BankAccountCard` per account (see 2.8). On open, the
  inbox is re-scanned (oldest first, monitored senders only) and new SMS
  are applied through the ledger; incoming SMS are also listened to
  (best-effort) while the page is alive.

### 2.8 Bank account card — `BankAccountCard` (`features/accounting/bank_account_card.dart`)

- Purpose: one bank account, full details, no masking (R-063).
- Elements (top to bottom): identity row — 44 px circle avatar with the
  first character of the bank name, bank display name (Persian "بانک تجارت"
  in fa, "Tejarat" in en; stored name unchanged), sender address below in
  LTR, gear `IconButton` (`settings_outlined`, tooltip "Edit"); "Balance"
  overline + large balance (`balanceLarge`, 32 px, `FittedBox` scale-down,
  tap copies the raw number without separators); divider; five value rows
  (icon + label + LTR value + copy icon button; whole row tappable):
  Card Number (grouped in fours), Account Number, CVV2 (spinner while the
  vault read is pending; shown in full), Expiry date (MM/YY), IBAN
  (grouped in fours, "IR" prefix stays Latin). Missing values show
  "··· Not registered" (R-029). FilledButton.tonalIcon "View history"
  (history icon) at the bottom when a history callback is given.
- Actions: tap any shown value (or its copy button) → copies the original
  Latin value (Persian display copies Latin; balance copies the raw
  number) + "Copied" snackbar; tap gear → edit dialog (see 2.9).
- Data: balance is a cached copy of the ledger sum, display-only, never
  editable; CVV2 is read from the vault on mount (`CvvStore`), never from
  JSON. Numbers are LTR even in fa mode; digits follow the locale.

### 2.9 Bank account edit dialog — `_BankAccountEditDialog` (`bank_account_card.dart`, AlertDialog)

- Elements: disabled bank-name field (shown, not editable), card number,
  account number, IBAN, CVV2 (obscured), expiry (MM/YY, auto-formatted
  while typing, numeric keyboard) — all LTR fields; inline errors
  (`invalidIban`, `invalidCvv2`, `invalidExpiry`, `secretSaveFailed`);
  Cancel / Save actions.
- Actions: edit card number, account number, IBAN, CVV2, expiry; save
  writes CVV2 to the vault first (a vault failure keeps the dialog open),
  then returns the updated account (bank name never changed, balance
  never editable). IBAN must be exactly "IR" + 24 digits (R-038);
  Persian-digit input is normalized to Latin on save (R-064).

### 2.10 Account history — `AccountHistoryPage` (`features/accounting/account_history_page.dart`)

- Purpose: one account's ledger documents, newest first (R-039). Own
  `Scaffold` + AppBar ("History").
- Elements: identity header Card (44 px avatar, bank name localized,
  masked card number via `maskNumber` — masking still applies here even
  though the card itself is unmasked — "Current balance" + compact
  balance, `FittedBox`); document rows as Cards with `ListTile`: leading
  `CircleAvatar` (icon + container tone by kind: opening `flag_outlined` /
  primaryContainer, adjustment `tune` / tertiaryContainer, transaction
  `receipt_long_outlined` / secondaryContainer — kind told apart by icon,
  label and tone, never colour alone), title = kind label (Opening /
  Transaction / Adjustment), subtitle = date (`yyyy/MM/dd HH:mm`,
  locale digits) + optional "Stated balance: …" line, trailing signed
  amount (`+`/`−` + `formatToman`, `signedAmount` 14 px bold, negative in
  error colour, positive in primary, max width 180 px, `FittedBox`).
- Empty state: `EmptyState` (receipt_long icon, "No history yet.").
- Actions: back only; rows are not tappable. Data comes only from
  `LedgerStore.documentsForAccount`.

### 2.11 Detected senders — `DetectedSendersPage` (`features/accounting/detected_senders_page.dart`)

- Purpose: owner confirms bank SMS senders before monitoring (R-014, R-015).
  Own `Scaffold` + AppBar ("Detected senders") with a refresh action when
  ready.
- States: checking/scanning (spinner + "Scanning inbox…"); not-Android
  (`EmptyState`, sms_failed icon, "SMS reading is available on Android
  only."); need-permission / denied (88 px tonal circle with sms icon,
  explanation text, FilledButton.icon "Allow SMS access"; denied adds an
  error `InfoBanner` "SMS permission was denied." + TextButton "Open
  settings"); ready-empty (`EmptyState`, mark_email_read icon, "No bank
  senders were detected in your inbox."); ready-list (info banner with the
  explanation on top, then one `DetectedSenderCard` per candidate).
- `DetectedSenderCard` elements: 44 px circle avatar (first letter of bank
  name), bank name, Chip "`N` Messages", "Sender:" + sender address LTR,
  quoted sample-message container (surfaceContainerHighest, hairline
  border, "Sample message" caption + up to 3 lines of the SMS body),
  date row (schedule icon + localized date), actions row: quiet TextButton
  "Ignore" (spaced away from Confirm) + FilledButton.icon "Confirm".
- Actions: request permission; re-scan inbox (most recent 500); Confirm →
  creates the account (or links to the existing one when the bank+clue
  already exists) with opening balance from the newest stated balance of
  that account's own messages, marks the sender monitored, removes the
  card, snackbar "Bank account created." / "Linked to the existing
  account."; Ignore → saves the sender to the ignored list (never shown
  again), snackbar "Sender ignored…". A failed save keeps the candidate
  and shows "Could not save the bank account. Please try again." so a
  retry backfills the missing opening document.

### 2.12 Other Assets — `OtherAssetsPage` (`features/accounting/other_assets_page.dart`)

- Purpose: cash, US dollar, gold, cryptocurrency assets (R-020). Own
  `Scaffold` (nested inside Accounting's IndexedStack) with an extended
  FAB ("Add", heroTag `otherAssetsAdd`).
- Elements: search `TextField` (hint "Search assets…", search prefix icon,
  clear suffix button when searching); totals Card ("Total Assets", one
  row per kind present: icon + kind label + total in that kind's own unit
  — never combined; hidden while searching); asset rows as Cards: 44 px
  `secondaryContainer` icon tile (`payments` cash / `attach_money` dollar
  / `diamond` gold / `currency_bitcoin` crypto), name (falls back to the
  kind label when empty), kind caption, amount + unit (`FittedBox`,
  `signedAmount` style), copy-amount `IconButton` (copies the formatted
  amount, snackbar "Copied: Copy amount"), overflow `PopupMenuButton`
  ("More actions": Edit, Delete in error colour).
- Empty states: no assets → `EmptyState` (pie_chart icon, "No assets
  yet.", action "Add asset"); no search results → `EmptyState`
  (search_off icon, "No results found.", action "Clear search").
- Add/edit sheet: `_OtherAssetEditSheet` (`EditBottomSheet`): kind dropdown
  (icon prefix, updates the amount label's unit), name field, amount field
  (decimal keyboard, localized-digit input parsed by
  `parseLocalizedNumber`, validator "Enter a valid amount.", negative
  rejected); amount pre-filled with localized digits when editing.
- Actions: search (filters by name or localized kind label), add, edit,
  delete (shared delete-confirm dialog), copy amount. A true zero amount
  is shown as a real zero, never as missing.

### 2.13 Notebook (list) — `DaftarchePage` (`features/daftarche/daftarche_page.dart`)

- Purpose: email profiles and their credentials (R-023, R-051, R-053).
  Own `Scaffold` with extended FAB ("Add", heroTag `notebookAddProfile`).
- Elements: `PageHeader` ("Notebook" / "دفترچه" + "Email profiles and
  their credentials"), search `TextField` (hint "Search emails,
  descriptions or titles…", clear button), migration-failed warning
  `InfoBanner` (title + "Your existing data is safe and untouched…",
  action "Try again") when the legacy migration cannot complete, loading
  spinner, profile list (max width 760 px, bottom padding includes 32 px
  for the FAB).
- `_ProfileCard`: Card + InkWell, 44 px `tertiaryContainer` circle avatar
  (first letter of the email, uppercased), email address LTR (ellipsis),
  optional description snippet (1 line), credential count row
  (vpn_key icon + "`N` credentials"), chevron_right; tooltip "Open
  profile"; tap opens the detail page (reloads the list on return).
- Empty states: no profiles → `EmptyState` (mail_outline icon, "No email
  profiles yet.", message = subtitle, action "Add profile"); no search
  results → `EmptyState` (search_off, "No results found.", "Clear search").
- Add/edit profile sheet: `_ProfileEditSheet` (`EditBottomSheet`):
  email field (LTR, email keyboard, validated format + duplicate
  normalized email → `duplicateEmail` / `invalidEmail`), password field
  (obscured, eye toggle, helper "Leave empty to keep the saved
  password." when editing a profile that has one, "Remove saved
  password" text button when applicable), description field (2 lines).
  The saved password is never shown in the form.
- Actions: search (matches email, description, or any credential title),
  open profile, add/edit profile, (delete happens on the detail page).
  Duplicate normalized emails are prevented.

### 2.14 Profile detail — `ProfileDetailPage` (`features/daftarche/profile_detail_page.dart`)

- Purpose: one profile's email password + credentials (R-053, R-054). Own
  `Scaffold` + AppBar ("Profile") with edit + delete (error-coloured)
  actions; extended FAB ("Add", heroTag `profileAddCredential`).
- Elements: identity header Card (52 px avatar, email LTR, optional
  description, copy-email `IconButton`); email-password `_SecretRow` Card
  (overline label, masked value or "··· Not registered", reveal eye +
  copy buttons when a password exists); "Credentials (`N`)" section
  header + preset-manager `IconButton` (`bookmarks_outlined`, tooltip
  "Manage presets"); credential cards (see below); loading spinner;
  profile-not-found state (`EmptyState`, help_outline, "No results
  found.", action "Cancel" pops the page).
- `_CredentialCard`: key icon + title (2 lines), edit + delete icon
  buttons, masked value row (10 bullets, capped length so the mask never
  leaks the value length) with reveal eye + copy buttons; revealed value
  shown LTR, 1 line ellipsis, or "The stored value could not be read."
  in error colour on vault failure.
- Masking rules (R-054): secrets masked by default; one value at a time
  revealed on explicit eye tap; copy reads from the vault without
  revealing on screen; revealed values re-mask on app lock, background /
  inactive lifecycle, and page reload; masked rows are announced to
  accessibility as "Hidden value", never as content.
- Actions: copy email, reveal/copy email password, add/edit/delete
  credential, edit profile (same sheet as 2.13), delete profile
  (confirm dialog with custom title/body "This deletes the profile and
  all of its credentials…", pops with `true` on success), open preset
  manager.
- Sheets/dialogs used here (see 2.15): credential sheet, preset picker
  dialog, preset manager sheet, rename preset dialog, delete confirm.

### 2.15 Notebook sheets — `notebook_sheets.dart`

- Credential sheet (`showCredentialSheet`, `EditBottomSheet`): title field
  (editable; helper "Choose from presets"; bookmarks suffix button opens
  the preset picker dialog), value field (obscured with eye toggle;
  required for new, "Leave empty to keep the saved value." when editing;
  stored value never shown). Save returns title + typed value.
- Preset picker dialog (`AlertDialog`, bookmarks icon): list of preset
  titles (key icon rows, tap to pick), empty state ("No results found.")
  when the catalog is empty, Cancel + "Manage presets" actions.
- Preset manager sheet (`showPresetManagerSheet`, modal bottom sheet,
  70% screen height, max width 560): title "Preset titles", close button,
  inline error row (error icon + message), add field (label "Preset
  title", add suffix button, submit adds), preset list rows (key icon,
  title, rename + delete icon buttons). Rename opens `_RenamePresetDialog`
  (autofocus text field, Cancel/Save). Remove opens a confirm dialog
  (error icon, title "Remove preset", body "`<title>`" + note "Credentials
  already saved with this title keep it. Only this suggestion is
  removed.", error-coloured delete button). Duplicate titles rejected
  (`presetExists`). Catalog edits never rename/delete saved Credentials.
- Seeded catalog (R-053): GitHub (PAT, SSH Private Key), Supabase
  (Publishable/Anon Key, Secret/Service Role Key, Database Password,
  Access Token, Project URL), Vercel (Access Token, Project ID, Team ID),
  Netlify (Personal Access Token, Site ID, Team ID), OpenRouter (API Key),
  generic AI Provider API Key — deduplicated across groups.

### 2.16 Authenticator — `AuthenticatorPage` (`features/authenticator/authenticator_page.dart`)

- Purpose: TOTP one-time codes (R-059). Own `Scaffold` with a circular FAB
  (add icon, heroTag `authenticatorAdd`).
- Elements: `PageHeader` ("Authenticator" + "One-time codes for your
  accounts"), account cards, privacy note at the bottom (centred caption:
  "Authenticator accounts sync with your other devices through your
  private sync." — updated for R-070), loading spinner.
- `_accountCard`: issuer as title (falls back to account name), account
  name as subtitle, countdown ring (48 px `CircularProgressIndicator`
  with remaining seconds in the centre — the countdown number follows
  locale digits), code row: code grouped ("123 456" / "1234 5678", Latin
  digits, LTR, letter-spacing 2, tap-to-copy; empty code shows "••••••"),
  copy / edit / delete icon buttons.
- Empty state: `EmptyState` (verified_user_outlined icon, "No
  authenticator accounts yet.", hint "Scan the QR code a service shows
  you, or enter its secret by hand…", action "Add account", secondary
  TextButton "Scan QR code" on Android only — scans and adds directly).
- Add/edit sheet (`showAuthenticatorSheet`, `EditBottomSheet` with
  `StatefulBuilder`): "Scan QR code" tonal button (Android only; fills
  the fields from the scanned otpauth:// URI and shows the
  "scannedQrFilled" notice), issuer, account name (required), secret
  (base32 validated, `invalidSecret`; empty keeps the saved secret when
  editing), algorithm dropdown (SHA1/SHA256/SHA512), digits dropdown
  (6/8 — labels follow locale digits, stored value stays the Latin int),
  period field (seconds, `invalidPeriod` when ≤ 0; parsed with
  `parseLocalizedInt`). Save errors: `invalidSecret` or
  `secretSaveFailed` snackbars.
- Actions: add/edit/delete account (delete via shared confirm dialog with
  custom title/body), tap code or copy button → copies the code verbatim
  ("Copied" snackbar), scan QR (Android only).
- Behaviour: codes refresh every period via a 1-second ticker that runs
  only while this tab is selected; secrets are read from the vault once
  on load and kept in memory only while the page is alive; a bad secret
  yields an empty code (no crash).

### 2.17 QR scanner — `QrScannerPage` (`features/authenticator/qr_scanner_page.dart`)

- Purpose: scan a TOTP QR code (Android only, R-059, R-069). Full-screen,
  own `Scaffold` + AppBar ("Scan QR code").
- States: not-ready (first 350 ms after the first frame — black loading
  placeholder with spinner + "Point the camera at the QR code…" hint, so
  the camera never starts during the route transition); ready (full-screen
  `MobileScanner` + bottom hint pill; invalid QR shows "This QR code is
  not a valid authenticator code. Try another one." and keeps scanning);
  camera-start failure (`errorBuilder`: black screen, videocam_off icon,
  "The camera could not be started…", FilledButton "Try again" — rebuilds
  the scanner with a fresh key — + OutlinedButton "Enter manually" pops
  back to the form); not-supported (MissingPluginException / no Windows
  implementation: qr_code_scanner icon, "QR scanning is not available on
  this device. Enter the secret by hand instead.", "Enter manually"
  button).
- Actions: point the camera; a valid otpauth:// URI pops the page with the
  parsed account (first detection wins). Camera permission is requested by
  the caller before pushing this page; denial shows a "Camera permission
  was denied…" snackbar there.

### 2.18 More — `MorePage` (`features/more/more_page.dart`)

- Purpose: app-level options container (R-056). Single Card list.
- Elements: `PageHeader` ("More" / "بیشتر" + "Settings and app options"),
  one `ListTile` Card: settings icon, "Settings" title, subtitle
  "Language, theme, lock and synchronization", chevron_right.
- Actions: tap → Settings page. (This is the only entry in More today;
  it is the designated home for future app-level items.)

### 2.19 Settings — `SettingsPage` (`features/more/settings_page.dart`)

- Purpose: language, theme, lock, sync (R-056, R-061). Own `Scaffold` +
  AppBar ("Settings"), single Card, max width 560 px.
- Rows (separated by hairline dividers): Language (language icon, title,
  trailing "FA"/"EN" — the code of the language it switches *to* — tap
  the row toggles en ↔ fa and the whole app switches at once); Dark theme
  (dark_mode icon, `Switch`, tap row or switch toggles; when no explicit
  choice is saved it follows the system theme); Lock Settings (lock icon,
  chevron → `PinSetupScreen`); Synchronization (cloud icon —
  `cloud_off_outlined` when the controller reports an error, else
  `cloud_sync_outlined` — title + subtitle, chevron → Sync page).
- Behaviour: the theme choice is saved and restored on cold start
  (explicit dark/light, otherwise system); the page keeps its own locale
  state so its labels update immediately on toggle.

### 2.20 Sync — `SyncPage` (`features/sync/sync_page.dart`, 413 lines)

- Purpose: Supabase sign-in / status / manual sync (R-026, R-057). Own
  `Scaffold` + AppBar ("Synchronization"), max width 520 px.
- Elements: `PageHeader` ("Synchronization" + "Keep your data the same on
  all your devices."); not-configured state: info `InfoBanner` ("Synchronization
  is not configured in this build."); error state: error `InfoBanner`
  with the localized error message (raw error text never shown) + "Retry"
  action; signed-in status Card: "Signed in as <email>" (email LTR),
  "Last sync: <date/time>" or "Never", "Live sync: Live / Connecting… /
  Offline — will sync when online" row (hidden when signed out),
  FilledButton.icon "Sync now" / "Syncing…" (spinner, disabled while
  syncing) + outlined sign-out `IconButton`; signed-out auth form Card:
  email field (LTR, validated), password field (obscured, eye toggle,
  ≥ 6 characters), inline error banner on failure, FilledButton "Sign in"
  / "Create account" (spinner while submitting), TextButton toggling
  between "No account yet? Create one" and "Already have an account?
  Sign in" (password field is cleared after a successful submit);
  privacy note info `InfoBanner` at the bottom (see §5 finding).
- Actions: sign in / sign up / sign out / sync now / retry. No secret
  material is ever shown on this page.

### 2.21 Shared widgets (`lib/core/widgets/`)

| Widget | File | Used by |
|---|---|---|
| `PageHeader` | `page_header.dart` (57 lines) | Every main page: `pageTitle` (28 px, w700) + optional subtitle (`bodyMedium`, onSurfaceVariant), optional trailing actions. Title appears exactly once per page; the app bar never repeats it. |
| `EmptyState` | `empty_state.dart` (108 lines) | Every screen's empty state: 88 px tonal circle icon (40 px icon), title (`sectionTitle`), optional message (max width 420, centred), optional primary FilledButton action + optional secondary TextButton. Tones: neutral (surfaceContainerHigh), primary (primaryContainer), error (errorContainer). Meaning is always carried by text too, never colour alone. |
| `InfoBanner` | `info_banner.dart` (80 lines) | Permission notices, platform limits, sync errors, migration warning: icon + message + optional compact TextButton action. Severities: info (primaryContainer, info_outline), warning (secondaryContainer, warning_amber_outlined), error (errorContainer, error_outline). Severity never by colour alone. |
| `EditBottomSheet` + `showEditSheet` + `showDeleteConfirm` | `edit_sheet.dart` (198 lines) | All add/edit forms (Other Assets, Notebook profile, Notebook credential, Authenticator account) and all delete confirmations. Bottom sheet: drag handle (32×4 pill), title (`sectionTitle`) + close button, form fields with 12 px gaps, Cancel (OutlinedButton) / Save (FilledButton) row; Save validates first. Scroll-controlled, moves with the keyboard, max width 560. Delete dialog: delete icon (28 px, error), item name (`titleMedium`), "This cannot be undone." (overridable), Cancel + error-coloured FilledButton.icon "Delete". |

### 2.22 Feature-specific reusable widgets

- `BankAccountCard` (§2.8), `DetectedSenderCard` (§2.11),
  `AssetBarChart` + `_BarChartPainter` (§2.4, custom painter, bars with
  8 px top radius, 1 px axis line), `DailyRatesCard` (§2.5),
  `_ProfileCard` (§2.13), `_SecretRow` / `_CredentialCard` /
  `maskedSecretText` / `revealedSecretText` (§2.14),
  `_BankAccountEditDialog` (§2.9). All other "widgets" in the code are
  private builder methods inside their pages (`_summaryCard`,
  `_shortcutTile`, `_heroChip`, `_valueRow`, `_numberRow`, `_assetRow`,
  `_totalsCard`, `_accountCard`, `_countdownRing`, `_statusCard`,
  `_authForm`, `_rateRow`).

---

## 3. Current design tokens (as found)

### 3.1 Colours — `lib/core/theme/app_theme.dart`

Explicit `ColorScheme`s (NOT `fromSeed` — a near-black seed gave muddy,
low-contrast roles). Brand base: charcoal `#343A40`, cream `#FEFBED`
(`AppTheme.charcoal`, `AppTheme.cream`). All checked contrast pairs are
4.5:1 or better (asserted in `test/theme_colours_test.dart`).

Light scheme (key roles): primary `#343A40` / onPrimary `#FEFBED`,
primaryContainer `#DCD7C6`, secondary `#5F656C`, secondaryContainer
`#E8E2CF`, tertiary `#6E747A`, tertiaryContainer `#E3DECB`,
error `#B3261E` (Material 3 default red), surface `#FEFBED`,
onSurface `#343A40`, onSurfaceVariant `#555B62`, surface containers
Lowest `#FFFFFF` → Low `#FDF9EA` → Container `#F7F1DC` → High
`#EFE7CC` → Highest `#E6DDBE`, outline `#757B81`, outlineVariant
`#D5CFBB`, inverseSurface `#343A40`.

Dark scheme: primary `#FEFBED` / onPrimary `#343A40`, primaryContainer
`#CFC8B2`, secondary `#D8D2BE`, secondaryContainer `#4E545A`, tertiary
`#B9B09A`, tertiaryContainer `#4E545A`, error `#F2B8B5` / onError
`#601410`, surface `#343A40` (never pure black), onSurface `#FEFBED`,
onSurfaceVariant `#C9C2AC`, surface containers Lowest `#2B3036` → Low
`#2F353B` → Container `#3A4046` → High `#42484E` → Highest `#4A5056`,
outline `#878D94`, outlineVariant `#4A5056`, inverseSurface `#FEFBED`.

Layered-surface rule (D-024): scaffold on `surface`; cards on
`surfaceContainerLowest` with a hairline `outlineVariant` border at
55% alpha and **zero elevation** (cardTheme: elevation 0, transparent
shadow); banners/hero panels on container tones. No screen hard-codes
colours — everything reads `Theme.of(context).colorScheme`, except: the
QR scanner uses hard-coded `Colors.black` / `Colors.white` for its
full-screen camera states, and the old deep-green rates colour `#14532D`
survives only as a *rejected* value in a test (see §5).

Gaps the redesign must close (R-072 asks for them): there is **no
semantic success or warning colour** (only `error` exists; warnings use
`secondaryContainer` / `warning_amber_outlined` icon) and **no module
identity colours** — every module currently uses the same charcoal/cream
roles; the chart's only colour variety is primary/secondary/tertiary +
primary at 55% alpha.

### 3.2 Typography — `lib/core/theme/app_typography.dart`

Font family `Vazirmatn` only, bundled locally as 9 TTF weights 100–900
(`pubspec.yaml`: Thin 100 … Black 900). M3 type scale (all Vazirmatn):
displayLarge 57/400, displayMedium 45/400, displaySmall 36/400,
headlineMedium 28/600, headlineSmall 24/600, titleLarge 22/600,
titleMedium 16/600, titleSmall 14/600, bodyLarge 16/400, bodyMedium
14/400, bodySmall 12/400, labelLarge 14/500, labelMedium 12/500,
labelSmall 11/500. Semantic styles: `pageTitle` 28/700 h1.2,
`sectionTitle` 18/600, `cardTitle` 16/700, `balanceHero` 40/700,
`balanceLarge` 32/700, `balanceMedium` 22/700, `balanceSmall` 20/700,
`balanceCompact` 16/700, `caption` 12/400 h1.35, `overlineLabel` 12/600
ls 0.4, `numberText` 15/500, `signedAmount` 14/700. All number styles use
`FontFeature.tabularFigures()`. No screen defines its own font size or
weight. AppBar title uses `cardTitle`.

### 3.3 Spacing, radii, elevation, layout — `lib/core/theme/app_spacing.dart`

4-point scale: xs 4, sm 8, md 12, lg 16, xl 20, xxl 24, xxxl 32.
`pagePadding` 16 (phone) / `pagePaddingWide` 24 (desktop), `cardPadding`
16, `cardGap` 12, `sectionGap` 24, `minTouchTarget` 48. Radii:
small 8, medium 12, large 16, extraLarge 24, full 999. Elevations
defined (`AppElevation` level1 1, level2 3, level3 6) but effectively
unused — cards are elevation 0 with hairline borders. Layout
(`AppLayout`): compact < 600, expanded ≥ 1024, `maxContentWidth` 760,
`maxPagerCardWidth` 560, `maxFormWidth` 560, `pagePaddingFor(width)`.

### 3.4 Component styles — `app_theme.dart` (`_buildTheme`)

AppBar: surface background, elevation 0, `centerTitle: false`,
`titleSpacing` 16. Card: surfaceContainerLowest, elevation 0, hairline
border, radius 16, margin 0. NavigationBar: height 72, surfaceContainer
background, indicator primaryContainer, labels always shown, selected
label w700. NavigationRail: surface background, indicator
primaryContainer, `groupAlignment: -1.0`. TabBar: label primary,
indicator primary. SegmentedButton: outlineVariant border, radius 12,
selected label w700. Inputs: filled, fill surfaceContainerHighest 55%,
radius 12, no border; focused border primary 2 px; error border error
2 px; content padding 16/12. Buttons (Filled/Elevated/Outlined/Text):
min size 48×48, radius 12, `labelLarge` text. FAB: primaryContainer
background, radius 16. IconButton: min 48×48. BottomSheet:
surfaceContainerHigh, top radius 24, no drag handle (the sheet draws its
own 32×4 handle). Dialog: surfaceContainerHigh, radius 24. PopupMenu:
surfaceContainerHigh + hairline border, radius 12. Tooltip: inverseSurface,
radius 8, 400 ms wait. SnackBar: floating, inverseSurface, radius 12.
Chip: surfaceContainerHigh, no border, radius 8. Progress indicators:
primary on surfaceContainerHighest track. Divider: hairline, 1 px.
ListTile: horizontal padding 16, min vertical padding 8. Selection:
cursor/selection primary (25% alpha). Icons: Material `Icons.*` only,
outlined/filled pairs; most-used: `delete_outline` (8), `account_balance`
(7), `vpn_key_outlined` (6), `error_outline` (6), `edit_outlined` (5),
`copy_outlined` (5), `chevron_right` (5 — already RTL-mirroring via
`matchTextDirection`), `add` (5). No custom icon set, no illustrations,
no imagery anywhere in the UI; the only image asset is the logo SVG.

---

## 4. "Must not lose" list

Behaviour and security properties the redesign must preserve. Each item
names its requirement/decision so the implementing phase can verify it.

### 4.1 Language, direction, numbers (R-055, R-064, D-031, D-038, D-040)

- Single locale source of truth (`'en'`/`'fa'`) flowing from `MyApp`
  through `AppShell`; switching updates the whole UI immediately, no
  restart; choice persisted across cold starts.
- Persian mode: whole app RTL, Persian digits, `٬`/`٫` separators,
  "تومان". English mode: LTR, Latin digits, `,`/`.` separators, "Toman".
  Dates stay Gregorian in both locales; only digits localize.
- All user-facing numbers go through `lib/core/utils/format.dart`;
  formatting is presentation only, never stored.
- Every number the owner enters (Latin or Persian digits) is stored as
  Latin digits (`parseLocalizedNumber` / `toLatinDigits`).
- Technical identifiers stay Latin + LTR everywhere: emails, URLs, IBANs
  (except display grouping on the bank card), API keys, tokens, UUIDs.
  The bank card is the one sanctioned exception (R-060): card/account
  numbers and IBAN show Persian digits + Persian bank name ("بانک تجارت")
  in fa mode, Latin + English name in en mode; stored values unchanged.
- TOTP codes stay Latin digits, LTR, in both locales (standard); only
  the countdown number follows locale digits. Authenticator digits
  dropdown labels follow locale digits; stored value stays the Latin int.
- Bank-account pager stays `reverse: true` (always RTL, R-030).
- `Icons.chevron_right` / `Icons.arrow_back` already mirror in RTL; no
  icon swap needed.
- Vazirmatn is the only font; Persian and Latin digits both render in it.

### 4.2 Bank accounts, ledger, SMS (R-013–R-016, R-027–R-039, R-062, D-016, D-020, D-039)

- Accounts are created ONLY through SMS detection + owner confirmation;
  there is no manual "new account" button.
- No sender is monitored before the owner confirms it; ignored senders are
  never shown again; a second account for an already-monitored sender is
  creatable when a new account clue appears; confirming again links to the
  same account (bank + clue), never a duplicate.
- Balance is the ledger sum, never editable anywhere — no form, button or
  API sets it; it changes only via a bank SMS and its automatic
  transaction. Opening balance = newest stated balance in that account's
  own messages; older transactions are never recorded; a late-arriving
  older message cannot drag the balance back (`lastSmsDateMillis` guard);
  bank balance wins via an automatic adjustment document; Rial messages
  convert to Toman at parse time (10x guard); deterministic document ids
  make retries idempotent; SMS applies are serialized through one queue;
  a failed save never marks an SMS processed; OTP/ad messages are ignored
  (strong OTP markers checked before the transaction gate).
- History reads only from the account's ledger documents; card and history
  show the same documents.
- Card shows balance, card number, account number, CVV2, expiry, IBAN —
  full, no mask, no eye toggle (R-063 supersedes R-027/R-028 masking);
  every value is tap-to-copy as Latin digits (balance copies the raw
  number); edit screen changes the five values but never the bank name;
  IBAN must be exactly "IR" + 24 digits; missing values show "··· Not
  registered", never zero/dash/removed row; card has no deposit /
  withdrawal / edit-balance button.
- 24 banks in the registry (`bank_detector.dart`); detection also matches
  a first line that is exactly the bank's name (Blu) and the Mellat
  300033 sender; "RighTel" is deliberately NOT a Refah keyword.
- SMS is Android-only; Windows shows the explanation, never a fake state.
  Background listening is best-effort; the reliable path is the inbox
  re-scan when Bank Accounts opens.

### 4.3 Notebook secrets (R-053, R-054, D-027)

- Email-only profiles: required email, optional email password, optional
  description; credentials are title + value only; duplicate titles
  allowed; duplicate normalized emails prevented.
- Secrets live ONLY in flutter_secure_storage, never in the JSON store,
  never logged; vault writes are verified by read-back and fail closed
  (nothing saved with a plaintext fallback).
- Masked by default with a capped-length mask (10 bullets, never leaks
  length); one-at-a-time reveal on explicit eye tap; copy-without-reveal;
  re-mask on app lock, background/inactive lifecycle, and page reload;
  masked rows announce "Hidden value" to accessibility.
- Preset catalog is editable (add/rename/remove, duplicates rejected) and
  catalog edits never rename/delete saved Credentials.
- Legacy `daftarche_entries` migration is verified step by step (verbatim
  backup, secret write + read-back, structure reload + count check) and
  aborts with legacy data untouched on any failure, showing the retry
  banner.

### 4.4 Authenticator (R-059, D-037)

- RFC 6238 exactly: SHA1/SHA256/SHA512, otpauth:// parsing (secret,
  issuer, account, algorithm, digits 6/8, any period), base32
  case-insensitive ignoring spaces; verified against RFC Appendix B
  vectors.
- QR scan on Android only (mobile_scanner, no Windows implementation);
  manual entry on both platforms; camera permission requested before the
  scanner opens; scanner starts only 350 ms after the first frame and a
  camera failure shows a retry screen instead of crashing (R-069).
- Countdown ring + 1-second ticker only while the tab is selected.

### 4.5 PIN / biometric lock (R-024, D-029, D-035)

- PIN 4–6 digits, salted iterated HMAC-SHA-256 (v2, 10,000 iterations,
  16-byte salt, constant-time compare); legacy bare hashes verify once
  and upgrade; storage failure fails closed (app stays locked, never
  opens unlocked).
- Lockout after 5 wrong PINs: 30 s first, doubling up to 5 minutes;
  correct PIN resets the counter; lockout seconds are localized.
- Fingerprint is Android-only via native BiometricPrompt, PIN always the
  fallback; removing the PIN also clears the fingerprint preference;
  Windows never offers fingerprint.
- Re-lock on leaving the foreground (Android at inactive/hidden/paused;
  desktop only when the window is actually hidden) so the lock frame
  renders before the OS recents snapshot.

### 4.6 Sync (R-026, R-057, R-070, D-030, D-033, D-045)

- Offline-first: the app works without internet and syncs later; full
  pull per run; last-write-wins per row (ties keep local); tombstones
  propagate deletions and are never resurrected; a corrupt local JSON
  list aborts the run instead of tombstoning everything; the mirror is
  written only after each step succeeds; interrupted runs retry exactly
  the unfinished work.
- Secrets DO sync now (R-070 supersedes the old never-sync rule):
  Authenticator accounts + TOTP secrets and Notebook secret values sync
  as separate secret rows with per-secret timestamps; a structure row
  that claims a secret the vault cannot read fails the run instead of
  tombstoning it everywhere; secret writes are verified by read-back.
- Balances are never synced directly — they are recomputed from the
  replicated ledger documents. Ledger documents are append-only with
  deterministic ids.
- Realtime: private `locket-sync` channel, user_id filter, debounced
  batch apply through the same merge path, echo guard, full-sync
  fallback; live status (Live / Connecting… / Offline) on the sync page.
- Sync errors are shown localized; raw error text is never shown.
- The sync page shows no secret material ever.

### 4.7 Rates, theme, misc

- Daily rates: fetch at most once per app open + per refresh tap, never
  on a timer; 10 s timeout; all-or-nothing (any unreadable rate fails
  the whole fetch); failure keeps the cached rates with a note, or an
  empty state with retry; never crashes or blocks the Dashboard; cache
  is device-local, never synced; Rial prices / 10 to Toman, crypto in USD.
- Theme switch (R-061): dark/light choice persisted across restarts;
  unset means follow the system theme.
- Dashboard total scope: bank balances + cash only, stated on the hero;
  dollars/gold/crypto are never merged into the total; chart bars each
  carry their own unit.
- Navigation order is fixed: Dashboard / Accounting / Notebook /
  Authenticator / More. Labels: "دفترچه"/"Notebook" exactly (R-051).
- Logo (`assets/brand/locket-logo.svg`, cream `#FEFBED` rounded square,
  dark `#343A40` "L" + dot) stays with geometry and character unchanged
  (R-072); it is the Android launcher + adaptive icon and the Windows
  app icon (D-042).
- No version bump, tag or release from redesign work unless the owner
  asks (R-049); repo stays private except for brief owner-requested
  public windows; GitHub Actions budget rules apply (D-036).

---

## 5. Test map

44 test files under `test/` + 3 helpers (`fake_rates_service.dart`,
`memory_backend.dart` — in-memory `LedgerBackend`, `notebook_fakes.dart`
— in-memory `SecretVault`). The suite passes at 580 tests (STATUS.md,
2026-12-03). Classification below is by what each file asserts; files
marked UI assert colours, layout, strings or rendered widgets and will
need updating when the Design System / screens change. Files marked
Logic assert pure behaviour and must keep passing unchanged.

### 5.1 UI-asserting tests (will need updating in the redesign)

| File | What it asserts (UI surface) |
|---|---|
| `widget_test.dart` | App boots to Dashboard; bottom nav switches to Accounting |
| `dashboard_widget_test.dart` | Dashboard hero, summary cards, shortcuts, chart rendering |
| `bank_account_card_test.dart` | Bank card rows, copy, edit dialog |
| `bank_accounts_page_test.dart` | Bank Accounts page states, pager |
| `bank_card_persian_test.dart` | Persian digits + Persian bank name on the card (R-060) |
| `bank_card_r063_test.dart` | Full numbers, tap-to-copy as Latin, no mask/eye, CVV2/expiry edit (R-063) |
| `bank_pager_rtl_test.dart` | Pager is reversed (R-030) |
| `detected_senders_widget_test.dart` | Detected senders page states and cards |
| `daftarche_other_assets_widget_test.dart` | Notebook list + Other Assets widget rendering |
| `notebook_widget_test.dart` | Notebook profile list/detail rendering |
| `notebook_masking_test.dart` | Secret masking, one-at-a-time reveal, copy-without-reveal |
| `authenticator_widget_test.dart` | Authenticator list, codes, countdown ring |
| `authenticator_navigation_test.dart` | Authenticator as fifth destination, order |
| `navigation_labels_test.dart` | "دفترچه"/"Notebook" labels, never "Daftarche" |
| `more_page_test.dart` | More page + Settings entries |
| `theme_test.dart` | Charcoal/cream constants, light/dark brightness + primary roles |
| `theme_colours_test.dart` | Every checked contrast pair ≥ 4.5:1; rates card is NOT primary and NOT `#14532D` (R-071) |
| `theme_switch_test.dart` | Theme switch in Settings, persisted choice, cold-start restore |
| `theme_locale_matrix_test.dart` | 6 screens × locale × theme × width render without exceptions (Dashboard, Bank Accounts, Other Assets, Notebook, Lock screen, Detected senders) |
| `screenshots_test.dart` | Renders the same 6 screens to PNG goldens in `test/goldens/` — only when `LOCKET_SCREENSHOTS=1` is set; goldens are intentionally not committed, so a redesign changes the expected renders, not the test |
| `locale_format_test.dart` | Locale switching updates direction/digits immediately (mirrors `main.dart`) |
| `number_localization_r064_test.dart` | Global number rule: entered numbers stored Latin, displayed per locale |
| `pin_lock_widget_test.dart` | Lock screen keypad, dots, wrong-PIN and lockout states |
| `pin_lock_test.dart` | Mostly logic (hash/verify/lockout) + one widget test: PIN-check failure screen ("The lock could not be checked…", "Try again", no Dashboard shown) |
| `qr_scanner_r069_test.dart` | Scanner delayed start, retry screen on camera failure (mocked mobile_scanner channel) |
| `daily_rates_test.dart` | Rates card states (loading / cached / stale / empty) + fetch rules |
| `form_keyboard_test.dart` | Hardware keyboard input on PIN/forms (Windows) |
| `sync_controller_test.dart` | Mostly logic + one widget pump of the sync page status |
| `ui_audit_fixes_test.dart` | 17 tests for the R-058 audit fixes incl. overflow protection, Accounting wide-screen cap, two-line chart labels |
| `biometric_test.dart` | Mostly logic (decode capability/attempt, `shouldRelockOnLifecycle`) + widget pumps of the lock screen's fingerprint path |
| `icon_assets_test.dart` | See §5.3 — counts as UI-adjacent (see below) |

### 5.2 Logic-only tests (must keep passing unchanged)

`authenticator_store_test.dart`, `bank_detector_test.dart`,
`format_test.dart`, `iban_format_test.dart`, `ledger_store_test.dart`,
`ledger_reliability_test.dart`, `notebook_store_test.dart`,
`realtime_sync_test.dart`, `sms_parser_test.dart`,
`sms_r062_samples_test.dart` (synthetic samples only — the owner's 15 real
screenshots in `~/workspace/goals/locket/sms-samples/` are never committed),
`sync_engine_test.dart`, `sync_secrets_r070_test.dart`, `totp_test.dart`
(includes the RFC 6238 Appendix B vectors). These assert parsing, ledger
rules, sync merge/tombstones, TOTP vectors and formatting — the redesign
must not touch the code they cover, and they must stay green.

### 5.3 Notes for the redesign phases

- `theme_colours_test.dart` hard-codes the current charcoal/cream scheme
  and asserts specific contrast pairs and that the rates card is not the
  primary colour. The new Design System (Electric Cobalt `#536DFE`
  primary, module colours, semantic colours) will need this file
  rewritten, not just updated — keep the *contrast ≥ 4.5:1* property, not
  the old hex values.
- `theme_locale_matrix_test.dart` and `screenshots_test.dart` render 6
  screens; after the redesign they should render the same 6 screens (plus
  Authenticator / More / Settings / Sync / History / Profile detail,
  which the matrix does not cover today — a coverage gap worth closing).
- `icon_assets_test.dart` asserts the L logo asset exists and the launcher
  icons are generated from it; it does not assert any in-app UI, so it
  should pass unchanged as long as `assets/brand/locket-logo.svg` stays.
- Any test that asserts a literal string (e.g. "Total Balance", "Try
  again", "Enter PIN") will break if the redesign rewords UI copy — the
  strings live in one place (`app_strings.dart`, ~238 keys/locale), so
  rewording is a single-file change, but the tests must be updated with it.
- `widget_test.dart` asserts the Dashboard title and "Total Balance"
  exist on boot; if the Dashboard hero is restructured, this test needs
  its expectations revisited.

---

## 6. Findings: surprises, gaps, and doc/code mismatches

Found by reading the code against REQUIREMENTS.md / DECISIONS.md /
STATUS.md. None of these is a redesign blocker; the implementing phases
should decide each one (fix, keep, or ask the owner).

1. **Stale privacy note on the Sync page (R-070 not fully applied to UI
   text).** `app_strings.dart` `syncPrivacyNote` still says, in both
   languages, "Your accounting data is synchronized. Notebook secret
   values never leave this device." That was true before R-070, but since
   D-045 Notebook secret values and Authenticator secrets DO sync through
   Supabase. The Authenticator page's own note
   (`authenticatorPrivacyNote`) was updated for R-070; the sync page note
   was not. The redesign should reword it (the owner explicitly chose
   exact sync after hearing the trade-off).
2. **Related wording:** `deleteAccountBody` says the account and its
   secret are deleted "from this device" — since R-070 the deletion
   propagates as a tombstone to the other device too. Minor; same fix
   pass as (1).
3. **Authenticator page doc comment is stale in the same direction:**
   `authenticator_page.dart` says codes are generated "from secrets that
   live only in the secret vault" — still true per device, but the
   never-sync implication of the surrounding comment no longer holds.
   Comment-only.
4. **Dashboard shortcuts cover only 2 of 5 destinations.** The shortcut
   tiles navigate to Accounting (1) and Notebook (2) only; there is no
   shortcut to Authenticator or More. Nothing in the requirements asks
   for more shortcuts (R-021 leaves the items undefined), but the
   redesign should decide the shortcut set deliberately rather than
   inheriting it by accident.
5. **History header still masks the card number** (`maskNumber`) while
   the bank card itself shows full numbers (R-063). This is intentional
   per D-040 ("Masking stays… the account-history header still masks
   numbers"), but it is an inconsistency a redesign could easily
   introduce by accident in either direction — keep it deliberate.
6. **No semantic success/warning colours and no module colours exist
   today** (§3.1). R-072 explicitly asks for both, so the Design System
   phase is adding new token categories, not restyling existing ones.
   The only "success-like" colouring today is `scheme.primary` on
   positive amounts; warnings reuse `secondaryContainer`.
7. **The chart is the only custom-painted UI** (`AssetBarChart`,
   `_BarChartPainter`, 150 px). Everything else is stock Material 3
   widgets. A redesign that replaces the chart with a chart package
   would be a new dependency (D-024 rejected one for the R-052 redesign);
   keeping the painter keeps the dependency list unchanged.
8. **Hard-coded colours outside the theme:** the QR scanner's black
   camera background / white hint text (`qr_scanner_page.dart`) and the
   `Colors.black` loading placeholder. A theme-aware redesign should
   route these through the Design System.
9. **`formatToman` defaults to `'fa'`** when no locale is passed
   (`format.dart`). Every screen passes its locale explicitly, so this
   is a legacy default, not a live bug — but any new screen that forgets
   the locale argument silently gets Persian output in English mode.
10. **Screens not covered by the render matrix:** Authenticator, More,
    Settings, Sync, Account History, Profile Detail, QR Scanner and the
    PIN setup screen are not in `theme_locale_matrix_test.dart` (only 6
    screens are). The redesign phases should extend the matrix rather
    than assume those screens render cleanly in both locales/themes.
11. **FAB hero tags are already unique** (`otherAssetsAdd`,
    `authenticatorAdd`, `notebookAddProfile`, `profileAddCredential`) —
    the D-032 duplicate-hero-tag bug is fixed; a redesign adding a new
    FAB must keep tags unique.
12. **No screen or behaviour was found that has no requirement row**,
    except the small deliberate extras already recorded in decisions:
    the Dashboard chart's per-unit note, the pager dot windowing (max 7
    visible), and the 350 ms scanner delay. Conversely, two requirement
    rows have no visible UI of their own and must not be "designed away":
    R-006 (must-have features, still undefined by the owner) and R-038
    (IBAN validation — enforced only inside the edit dialog's validator).

---

## 7. File inventory (for the implementing phases)

### 7.1 lib/ — 51 files

- `lib/main.dart`, `lib/app_shell.dart`
- `lib/core/l10n/app_strings.dart`
- `lib/core/security/biometric_service.dart`, `pin_lock.dart`
- `lib/core/storage/local_store.dart`
- `lib/core/sync/realtime_source.dart`, `supabase_transport.dart`,
  `sync_controller.dart`, `sync_engine.dart`, `sync_models.dart`,
  `sync_repository.dart`, `sync_transport.dart`
- `lib/core/theme/app_spacing.dart`, `app_theme.dart`, `app_typography.dart`
- `lib/core/utils/format.dart`, `ids.dart`
- `lib/core/widgets/edit_sheet.dart`, `empty_state.dart`, `info_banner.dart`,
  `page_header.dart`
- `lib/features/accounting/account_history_page.dart`,
  `accounting_page.dart`, `bank_account_card.dart`,
  `bank_accounts_page.dart`, `cvv_store.dart`, `detected_senders_page.dart`,
  `ledger_store.dart`, `other_assets_page.dart`
- `lib/features/authenticator/authenticator_models.dart`,
  `authenticator_page.dart`, `authenticator_store.dart`,
  `qr_scanner_page.dart`, `totp.dart`
- `lib/features/daftarche/daftarche_page.dart`, `notebook_models.dart`,
  `notebook_sheets.dart`, `notebook_store.dart`, `profile_detail_page.dart`,
  `secret_vault.dart`
- `lib/features/dashboard/daily_rates_card.dart`, `dashboard_page.dart`
- `lib/features/more/more_page.dart`, `settings_page.dart`
- `lib/features/rates/daily_rates.dart`
- `lib/features/sms/bank_detector.dart`, `sms_models.dart`, `sms_parser.dart`,
  `sms_service.dart`
- `lib/features/sync/sync_page.dart`

### 7.2 Dependencies (pubspec.yaml) — relevant to UI

`material_ui ^1.1.0` (Material 3 widgets — the redesign stays on it per
R-010), `cupertino_ui ^1.0.0` + `cupertino_icons`, `flutter_localizations`,
`shared_preferences`, `flutter_secure_storage ^11.2.0`, `crypto`,
`another_telephony ^0.4.1`, `permission_handler ^12.0.1`, `supabase
^2.6.7`, `connectivity_plus ^6.1.0`, `mobile_scanner ^7.5.0` (Android
only). No chart, icon or UI package. Assets: `assets/brand/locket-logo.svg`
only; fonts: 9 local Vazirmatn TTFs (weights 100–900).

### 7.3 test/ — 44 files + 3 helpers

Listed in §5. Helpers: `fake_rates_service.dart`,
`memory_backend.dart`, `notebook_fakes.dart`.

---

## 8. Audit method and limits

- Read-only: every `lib/` file above was read in full (except
  `pin_lock.dart`, read in full for lines 1–320 and by targeted grep for
  the LockScreen/PinSetupScreen bodies), plus `AGENTS.md`,
  `REQUIREMENTS.md`, `STATUS.md`, `DECISIONS.md`, `ROADMAP.md`,
  `pubspec.yaml` (dependencies, fonts, assets). No code was changed, no
  test or analyze run was executed, nothing was pushed.
- Not verified: anything that needs a running app or device — real-phone
  SMS parsing, QR scanning, fingerprint, two-device sync, TGJU fetching
  from the app, and the actual on-screen look of the charcoal/cream
  theme. STATUS.md records all of these as unverified on a real device.
- No real secrets, bank numbers or SMS text appear in this document;
  examples use synthetic values only (e.g. "بانک تجارت" / "Tejarat" as
  the bank-name example already used in the requirements).
