# AUDIT_R077_ROUND4.md: Round 4 re-audit of Locket (R-077)

Re-audit of the whole project after Rounds 2 (fixes) and 3 (redesign),
done 2026-12-03. Docs plus code fixes; no version change, no release.

- Scope: `~/workspace/goals/locket/app/locket`, repo `001vcproject/Locket`,
  main head `c6a8848` (Round 3 docs commit; code head `974c867c`),
  released version v0.8.0, 907 tests pass baseline,
  `flutter analyze` clean (per STATUS.md; this round re-runs both).
- Palette: Ledgerly (D-052/D-053), unchanged. All features, data models,
  storage and security behaviour as shipped, except where a finding below
  explicitly requires a fix.
- Method: (a) every one of the 80 Round 2 fixes from
  `AUDIT_R077_FIXES.md` was re-verified against the code with file:line
  evidence (grep plus reading the fixed code), not trusted from the doc;
  (b) the areas Rounds 2-3 touched were audited again for NEW issues —
  the motion system, the refined nav bar, the Windows JSON AES-256-GCM
  encryption, FLAG_SECURE, allowBackup=false, PIN hash v3 migration,
  clipboard auto-clear timers, SMS exact matching, BIOMETRIC_STRONG,
  the 432x864 portrait window, the split god files, the reworked
  workflows — code + UI/UX + security, same severities as Round 1
  (must/should/nice). The 320 px navigation bar was checked empirically
  with a widget test (en + fa), not just from code. Nothing was run on
  a real phone or Windows.

## Summary

| | Must-fix | Should-fix | Nice-to-have | Total |
|---|---|---|---|---|
| Round 2 fix verification | 0 regressed | 0 regressed | 0 regressed | 80 hold |
| New Round 4 findings | 0 | 3 | 2 | 5 |
| Owner-decision blocks (not findings) | — | — | — | 6 |

No must-fix items. The three should-fix items and two nice-to-have
items are all fixed in this round (see "Fixes applied" at the end of
this document); the second full pass over the changed areas came back
with zero open findings of any severity, excluding the recorded
owner-decision blocks below.

## Round 2 verification: all 80 fixes hold

Every fix below was checked in the code at the cited location. No fix
regressed and none was found missing. The two partial fixes (S-S5,
S-S7) are exactly as partial as documented — the deferred halves are
recorded, not implemented, and are not counted as regressions.

### Must-fix (12)

| ID | Result | Evidence |
| --- | --- | --- |
| C-01 | Holds | `lib/core/storage/local_store.dart:38-44,160-192` throws `CorruptStoreException` on bad JSON, wrong shape, or undecryptable value; page loads catch it and show an error instead of empty data (`lib/features/dashboard/dashboard_page.dart:78-97`, `lib/features/accounting/other_assets_page.dart:91-104`, `lib/features/accounting/bank_accounts_page.dart:114-138`). |
| C-02 | Holds | `lib/features/daftarche/notebook_sheets.dart:370-392` `_removePreset` goes through the Design System delete-confirm with `saveFailed` on failure (`:390`). |
| C-03 | Holds | `supabase/schema.sql:15-17` says secrets DO reach the sync table since R-070 and RLS is access control only, not encryption. |
| U-M1 | Holds | `lib/features/authenticator/qr_scanner_page.dart:134,144,150` camera-error screen uses `LocketColors.darkInk` on dark paper in both themes. |
| U-M2 | Holds | `lib/features/authenticator/authenticator_page.dart:422-445` three 40x40 action buttons with 4 px padding. |
| U-M3 | Holds | `lib/features/accounting/account_history_page.dart:254` trailing amount capped at 110 px. |
| U-M4 | Holds | `lib/core/security/lock_screen.dart:309-316` dots show exactly the digits entered so far (`pinLength: _pin.isEmpty ? 4 : _pin.length`); empty state shows 4 slots, which is the true 4-digit minimum. Auto-submit at 6, Unlock enables at 4, as D-056 records. |
| U-M5 | Holds | `lib/features/accounting/accounting_models.dart:16-23` `bankAvatarInitial` uses the word after "بانک" ("بانک تجارت" -> "ت"). |
| U-M6 | Holds | Other Assets rows are two lines with no shrinking `FittedBox` (`lib/features/accounting/other_assets_page.dart:244-356` area; no `FittedBox(scaleDown)` remains on the amount). |
| S-M1 | Blocked (owner decision) | Not implemented, as recorded (D-062). See "Owner-decision blocks". |
| S-M2 | Holds | `android/app/src/main/kotlin/com/locket/locket/MainActivity.kt:37-43` sets `FLAG_SECURE` in `onCreate`. |
| S-M3 | Holds | `android/app/src/main/AndroidManifest.xml:13` `android:allowBackup="false"`. |

### Should-fix — code and architecture (12)

| ID | Result | Evidence |
| --- | --- | --- |
| C-S01 | Holds | `BankAccount`/`OtherAsset` live in `lib/features/accounting/accounting_models.dart`; no file under `lib/core/` imports a widget file (grep for `Theme.of(context).colorScheme` outside the Design System returns nothing, and `core/sync` imports only the models file). |
| C-S02 | Holds | `pin_lock.dart` is 313 lines (service) plus `lock_screen.dart` (354) and `pin_setup_screen.dart` (340); `sync_repository.dart` is 593 lines plus `sync_repository_apply.dart` (the `_apply*` extension). The apply file is still 910 lines — large, but one concern (apply methods) in the split the fix doc records, so this counts as holding, not as a reopened finding. |
| C-S03 | Holds | `LocketBottomSheet`/`showLocketSheet` and `outlinedFor`/`filledFor` are gone except for comments explaining the removal (`lib/core/design_system/components/sheets.dart:20-21`, `lib/core/design_system/icons.dart:28`); `LocketChip` is used in production (`lib/features/accounting/detected_senders_page.dart:582`). |
| C-S04 | Holds | No raw `TextFormField`/`TextField(` remains outside the Design System implementation (`lib/core/design_system/components/inputs.dart`); all form sites use `LocketTextField`. |
| C-S05 | Holds | `lib/core/utils/format.dart:140` `formatToman(int amount, String locale)` — locale is required. |
| C-S06 | Holds | Preset add/rename/remove failures report `saveFailed` (`lib/features/daftarche/notebook_sheets.dart:341,366,390`). |
| C-S07 | Holds | `.github/workflows/ci.yml:27,45,50` and `release.yml:13,30,35`: `concurrency: cancel-in-progress`, `actions/cache` for pub and Gradle; the Windows job runs `flutter analyze` + `flutter test` (`ci.yml:84-85`). |
| C-S08 | Holds | `test/supabase_transport_test.dart` exercises the real `SupabaseClient` against a closed local port; its header honestly states live error mapping is not covered. |
| C-S09 | Holds | `windows/runner/main.cpp:31` `Win32Window::Size size(432, 864)`. |
| C-S10 | Holds | `test/theme_locale_matrix_test.dart` covers 14 screens and the 320 px width (`:86` `Size(320, 640)`). |
| C-S11 | Holds | `lib/core/sync/sync_engine.dart:45-66` corrupt mirror throws `SyncLocalException` instead of decoding as empty. (Its vault-failure cousin is new finding R4-S1 below.) |
| C-S12 | Holds | No `Theme.of(context)` colour-scheme use remains outside `lib/core/design_system/` (grep returns nothing). |

### Should-fix — UI/UX (30)

| ID | Result | Evidence |
| --- | --- | --- |
| U-S1 | Holds | `lib/core/design_system/theme.dart:165-176` selected segment is `colors.primary` with `onPrimary` text. |
| U-S2 | Holds | Theme is a `SegmentedButton<ThemeMode>` (`lib/features/more/settings_page.dart:176`); no row-tap + Switch double toggle. |
| U-S3 | Holds | `ThemeMode.system` is a third segment; `themeModeToSaved` round-trips `'system'` (`lib/main.dart:40-48`). |
| U-S4 | Holds | `lib/core/design_system/components/cards.dart:38-64` one Material, InkWell as child, ripple visible; tappable cards also get `LocketPressScale` (Round 3). |
| U-S5 | Holds | `LocketSpacing.fabClearance` is 88 px (`lib/core/design_system/spacing.dart:44`) and is the list bottom padding on Other Assets, Notebook, Profile Detail and Authenticator. |
| U-S6 | Holds | Bank-card balance has a copy icon with tooltip `copyAmount` (`lib/features/accounting/bank_account_card.dart:287-291`). |
| U-S7 | Holds | `overlineLabel`, `sectionLabel`, `labelMedium`, `labelSmall` carry no `letterSpacing` (`lib/core/design_system/typography.dart:113-124,216-265`); remaining `letterSpacing` values are negative display tracking, never on Persian label styles. |
| U-S8 | Holds | No hardcoded English tooltip or Semantics label remains in `lib/` (grep for `tooltip: '` returns nothing); keypad labels and the search clear tooltip are localized (`lib/core/design_system/components/inputs.dart:155`, `pin_keypad.dart:279`). |
| U-S9 | Holds | Rates stale note is wrapped in `Expanded` (`lib/features/dashboard/daily_rates_card.dart:125,158,201`). |
| U-S10 | Holds | Pager reverses only in Persian (`lib/features/accounting/bank_accounts_page.dart:461-464` `reverse: isFaLocale(locale)`); dots follow the locale direction and are tappable. |
| U-S11 | Holds | Sync page shows a spinner while syncing (`lib/features/sync/sync_page.dart:292`), a labelled sign-out button (`:296-302`), and the email in an explicit colour. |
| U-S12 | Holds | `MorePage` IS the Settings page (`lib/features/more/more_page.dart:1-10`); no one-row pass-through. |
| U-S13 | Holds | Pager is sized to the measured tallest card with no inner scroll view (`lib/features/accounting/bank_accounts_page.dart:57-100,393`); first frame uses a deliberately tall 2000 px box, then shrinks to the measured height. |
| U-S14 | Holds | `lib/main.dart:119-122` `MediaQuery.withClampedTextScaling` clamps text scale to 0.8-1.3. |
| U-S15 | Holds | Bank edit form is `EditBottomSheet` (`lib/features/accounting/bank_account_card.dart:492-496`); CVV2 has an eye toggle, obscured by default (`:539`). |
| U-S16 | Holds | Merged into C-S03 (chip half) and C-S04 (input half); both hold. |
| U-S17 | Holds | Rail lock avatar is a `Tooltip` + `InkWell` opening Settings (`lib/app_shell.dart:394-399`). |
| U-S18 | Holds | Sync page and Authenticator use the layout tokens (`LocketLayout.maxFormWidth`, `LocketSpacing.pagePadding`, `fabClearance`); no `maxWidth: 520` or 24 px body padding remains. |
| U-S19 | Holds | PIN setup fields hide the counter (`buildCounter: (...) => null`, `lib/core/security/pin_setup_screen.dart:268,285,301`). |
| U-S20 | Holds | Detected-sender cards use `LocketChip` (`:582`) and an expandable sample message (`showMore`/`showLess`, `:649`). |
| U-S21 | Holds | Language row shows the CURRENT language name with a check icon (`lib/features/more/settings_page.dart:146-157`). |
| U-S22 | Holds | QR scanner has a 240x240 viewfinder frame and a torch toggle (`lib/features/authenticator/qr_scanner_page.dart:243-287`); the frame is pointer-transparent. |
| U-S23 | Holds | Authenticator ticks every 200 ms (`lib/features/authenticator/authenticator_page.dart:111-125`) and the ring interpolates over 200 ms (`lib/core/design_system/components/countdown_ring.dart:76-85`). |
| U-S24 | Holds | Dashboard chart is wrapped in a `Semantics` label listing every kind with its value (`lib/features/dashboard/dashboard_page.dart:495`). |
| U-S25 | Holds | PIN-check loading shows a skeleton bar plus text inside a Semantics label (`lib/app_shell.dart:278`). |
| U-S26 | Holds | Disabled keypad keys render at 38% opacity (`lib/core/design_system/components/pin_keypad.dart:271-272`). |
| U-S27 | Holds | `LocketTextButton` takes `foregroundColor`; `LocketBanner` passes its content colour (`lib/core/design_system/components/banners.dart:85`). |
| U-S28 | Holds | Revealed secrets wrap (`maxLines: null`, `lib/features/daftarche/profile_detail_page.dart:630`). |
| U-S29 | Holds | Other Assets copy copies the raw Latin number via `ClipboardHelper.copyAndClear('${asset.amount}')` (`lib/features/accounting/other_assets_page.dart:135`). |
| U-S30 | Holds | Dashboard "Check SMS" opens the detected-senders scan directly, falling back to the Accounting tab (`lib/features/dashboard/dashboard_page.dart:344-345`). |

### Should-fix — security (12)

| ID | Result | Evidence |
| --- | --- | --- |
| S-S1 | Holds | `lib/core/security/pin_lock.dart:66` `_hashIterations = 100000`, v3 format (`:85-86`). |
| S-S2 | Holds | v1/v2 hashes verify once and are re-stored as v3 on successful unlock (`pin_lock.dart:235-248`). |
| S-S3 | Holds | Every copy goes through `ClipboardHelper` with 60 s / 35 s auto-clear (`lib/core/utils/clipboard.dart`); no direct `Clipboard.setData` remains in `lib/`. (Its external-copy gap is new finding R4-S2 below.) |
| S-S4 | Holds | Digit-only sender keywords must equal the whole sender (`lib/features/sms/bank_detector.dart:160`); the confirmed-sender gate is exact match. |
| S-S5 | Holds (partial, as documented) | `BIOMETRIC_STRONG` in both check and prompt (`android/app/src/main/kotlin/com/locket/locket/MainActivity.kt:63,119`). CryptoObject binding remains deferred per D-064. |
| S-S6 | Blocked (owner decision) | Not implemented (D-062). See "Owner-decision blocks". |
| S-S7 | Holds (partial, as documented) | Windows JSON is AES-256-GCM with `enc1:` prefix and a vault-held key (`lib/core/storage/local_store.dart:68,106-153`); plaintext fallback on vault failure with a 2-second vault wait bound (D-072); the DPAPI user-scope half remains a platform limitation per D-061. (Its mirror cousin is new finding R4-S1 below.) |
| S-S8 | Blocked (owner decision) | Not implemented (D-062). See "Owner-decision blocks". |
| S-S9 | Holds | TGJU responses are capped at 256 KB, declared `Content-Length` checked first (`lib/features/rates/daily_rates.dart:124-152`). |
| S-S12 | Holds | Desktop locks on `inactive` (focus loss), not only `hidden` (`lib/core/security/biometric_service.dart:165-177`); the lock is set synchronously before the async storage check (`lib/app_shell.dart:99-117`). |

### Nice-to-have (23)

| ID | Result | Evidence |
| --- | --- | --- |
| C-N01 | Holds | `pubspec.yaml` has only `cupertino_ui` (`:35`); `cupertino_icons` is gone. |
| C-N02 | Holds | All clipboard writes go through awaited `ClipboardHelper` calls (two sites use `unawaited(...)` around a call that itself awaits the write and schedules its own timer — the write is awaited inside the helper, so no write is dropped). |
| C-N03 | Holds | `core/widgets/empty_state.dart` and `info_banner.dart` are deleted; `showDeleteConfirm` is gone; call sites use the Design System directly. |
| C-N04 | Holds | No raw `showDialog`/`AlertDialog` remains outside the Design System's own `sheets.dart:38-40`. |
| U-N1 | Holds | Every delete offers a 5-second Undo snackbar (assets `:208`, Notebook profile `:165`, credential `:269`, Authenticator `:308`). |
| U-N2 | Holds | Dashboard hero has a refresh button with spinner and re-entry guard (`lib/features/dashboard/dashboard_page.dart:51-67`). |
| U-N3 | Holds | `LocketSkeleton`/`LocketSkeletonList` on page loading states; no shimmer. |
| U-N4 | Holds | Rates empty state has a `trending_up_outlined` icon (`lib/features/dashboard/daily_rates_card.dart:244`). |
| U-N5 | Holds | Search on Authenticator accounts and detected senders with a `noResults` empty state. |
| U-N6 | Holds | Dashboard chart has a colour-dot legend (`dashboard_page.dart:651`). |
| U-N7 | Recorded, not implemented | No "forgot PIN" path (D-063). See "Owner-decision blocks". |
| U-N8 | Holds | App-bar brand mark and lock screen show the L logo SVG (`lib/app_shell.dart:249-250`, `lib/core/security/lock_screen.dart:281-282`). |
| U-N9 | Holds | Settings shows the app version footer from `package_info_plus` (`lib/features/more/settings_page.dart:46`). |
| U-N10 | Holds | The decorative "Active" pill is gone from the Dashboard hero; no `'active'` string remains in `app_strings.dart`. |
| U-N11 | Holds | Realtime status pill is always shown on the Sync page (`lib/features/sync/sync_page.dart:263`). |
| U-N12 | Holds | Tapping the active destination rebuilds it via nonce keys (`lib/app_shell.dart:190-227`). |
| S-N1 | Holds | Release builds use `--obfuscate --split-debug-info` (`ci.yml:63,88`, `release.yml:57,85`). |
| S-N2 | Holds | All GitHub Actions are pinned to commit SHAs (every `uses:` line in both workflows carries a 40-hex SHA). |
| S-N3 | Holds | `parseOtpauthUri` rejects a period over 86400 s (`lib/features/authenticator/totp.dart:252`). |
| S-N4 | Holds | `_cleanupOrphanSecrets` clears the `readAll()` map in `finally` (`lib/features/daftarche/notebook_store.dart:670-685`). |
| S-N5 | Holds | `deleteProfile` saves the structure first and deletes vault secrets last. |
| S-N6 | Holds | Profile detail re-masks on navigation away via `deactivate` (`lib/features/daftarche/profile_detail_page.dart:95-115`). |
| S-N8 | Holds | `clearPin()` is deleted; no `removePin` string or API remains. |

## Round 3 areas re-audited (no new finding unless listed)

- **Motion system** (`lib/core/design_system/motion.dart`): durations and
  curves are all central; every `AnimationController` in the app is
  disposed (`motion.dart:159-161`, `pin_keypad.dart:102-104`);
  `LocketEntrance` guards its delayed start with `mounted`; reduced
  motion is read per build via `MediaQuery.disableAnimationsOf`.
  The ring sweep and the count-up genuinely animate between ticks:
  `TweenAnimationBuilder` (Flutter's `AnimatedWidgetBaseState`) restarts
  its controller from the current value when the tween changes, so the
  200 ms ring interpolation and the from-previous-total count-up are
  real sweeps, not jumps — verified against the installed Flutter 3.50.1
  source (`tween_animation_builder.dart:194-211`).
- **Keypad shake**: fires on a new wrong-PIN error because the lock
  screen clears `_error` on every digit and backspace
  (`lib/core/security/lock_screen.dart:140-157`), so each failed attempt
  is a null-to-message transition; the shake is four decaying swings
  (`pin_keypad.dart:233-243`).
- **Navigation bar**: the 320 px width risk the Round 1 audit left
  unverified was checked empirically — `MyApp` pumped at 320x640 in
  both locales renders with no overflow exception and all five labels
  present (`test/navigation_bar_320_test.dart`, new in this round).
  Selected icon/label use the single accent, the indicator stays
  neutral (`lib/core/design_system/theme.dart:111-123`).
- **Windows encryption**: key generation, `enc1:` prefix, lazy plaintext
  migration, fail-closed reads and the 2-second vault bound all read as
  documented (`local_store.dart:74-160`); the one gap is R4-S1 (mirror).
  `loadStringList` silently drops an undecryptable entry — for the
  processed-SMS list that is safe (deterministic document ids make a
  re-apply a no-op) and for monitored senders it only pauses monitoring
  until the next successful save; noted, not counted as a finding.
- **SMS exact matching**: digit short codes must equal the whole sender
  (`bank_detector.dart:160`); non-digit keywords still substring-match
  the sender, but the exact-match confirmed-sender gate
  (`bank_accounts_page.dart:195,232`) remains the real defence, and SMS
  identity is unauthenticated either way (S-S4's known residual).
- **Workflows**: SHA pins, caching, concurrency guard, Windows
  analyze+test all present (see C-S07/S-N1/S-N2 above).
- **No regressions found** in: `print`/`TODO`/`FIXME` (none in `lib/`,
  `test/`, `.github/`), raw `SnackBar` (only the Design System's own),
  hardcoded colours outside the token file (none), non-Vazirmatn
  `fontFamily` (none), hardcoded English tooltips (none).

## New findings

### Should-fix

#### R4-S1 — An unreadable sync mirror reads as "never synced" (C-S11 by another path)
- **Evidence:** `JsonStore.loadString` returns `null` when a stored
  value cannot be decrypted (`lib/core/storage/local_store.dart:249-260`:
  "An undecryptable value reads as missing, never as garbage"), and
  `SyncEngine._loadMirror` treats `null` as an empty mirror
  (`lib/core/sync/sync_engine.dart:46-50`). On Windows with a dead or
  reset vault (key lost, Credential Manager locked), the mirror value
  is stored but undecryptable, so the run proceeds with `knownMirror:
  {}`: the pending-deletion guard in `applyRemote` is lost and the
  tombstone diff cannot be computed, so server rows the owner deleted
  locally can be re-inserted — including deleted secret rows, whose
  secret payloads the server still holds. That is the exact
  resurrection hazard C-S11 fixed for corrupt JSON, reached through
  the vault-failure path instead.
- **Why it matters:** a vault failure turns a failed sync into a
  resurrection sync; the owner would see deleted accounts/secrets
  come back with no error shown.
- **Fix:** distinguish "no mirror stored" from "mirror stored but
  unreadable": a strict load that throws on an undecryptable value,
  and `_loadMirror` converts that into `SyncLocalException`
  (unreadable), failing the run like a corrupt mirror does.

#### R4-S2 — Clipboard auto-clear wipes values copied in other apps
- **Evidence:** `ClipboardHelper.copyAndClear`
  (`lib/core/utils/clipboard.dart:36-48`) clears the clipboard after
  60 s (35 s for TOTP codes) whenever no *newer in-app copy* happened
  — the generation guard only sees copies made through this helper.
  If the owner copies a bank number in Locket, switches to another
  app, and copies something there within the minute, Locket's timer
  still fires and wipes the other app's value. The helper's own
  comment admits the external copy "is not knowable from the clipboard
  API" — but it is: the clipboard can be read back before clearing.
- **Why it matters:** silent data loss of the user's own copy in
  another app, caused by an app they are no longer using.
- **Fix:** before clearing, read the clipboard and clear only when its
  content still equals the value this copy wrote; if it changed (or
  cannot be read), leave it alone.

#### R4-S3 — One corrupt-ledger throw aborts the whole inbox scan; the live-SMS path has no error handler
- **Evidence:** `LedgerStore.applyBankSms` reads the ledger through
  `loadDocuments()`, which throws `CorruptStoreException` on corrupt
  JSON (`lib/features/accounting/ledger_store.dart:128-131,456`).
  The inbox scan awaits `_applyMessage` per message with no
  per-message guard (`lib/features/accounting/bank_accounts_page.dart:200-207`),
  so the first throwing message stops the scan and later messages are
  never applied. Worse, the live path is fire-and-forget with no error
  handler at all: `_onIncomingSms` calls
  `_applyMessage(message).then(...)` (`:212-221`) and neither the
  `.then` chain nor its `loadAccounts` reload catches, so a corrupt
  ledger during a live SMS becomes an unhandled async error. The page
  load and pull-to-refresh paths do catch broadly (`:114-138`,
  `:155-163`) — only these two SMS paths are exposed.
- **Why it matters:** a corrupt ledger (the exact state C-01 protects
  everywhere else) turns an incoming bank SMS into an unhandled error
  and silently skips every later message in the inbox scan.
- **Fix:** guard each message application in the scan loop
  (skip-and-continue on failure) and guard the live-SMS future so a
  failure is swallowed after the reload attempt instead of escaping.

### Nice-to-have

#### R4-N1 — Five unused `AppStrings` keys
- **Evidence:** a scripted check of every key defined in
  `lib/core/l10n/app_strings.dart` against all of `lib/` + `test/`
  finds five keys with zero uses: `changePin` (`:80`, fa `:349`),
  `deleteLastDigit` (`:188`, fa `:458`), `moreSubtitle` (`:49`, fa
  `:316`), `settingsSubtitle` (`:51`, fa `:318`),
  `unlockWithFingerprint` (`:74`, fa `:342`). (Round 1's "all keys
  are used" claim does not hold for these five; the rest are used,
  several through variables rather than literal `AppStrings.t('key')`
  calls.)
- **Why it matters:** dead strings in both locales; a translator or a
  future reader cannot tell they are dead.
- **Fix:** remove the five keys from both language maps.

#### R4-N2 — The Authenticator ticker rebuilds the whole page every 200 ms; "only the ring rebuilds" is not true
- **Evidence:** the 200 ms ticker calls `setState` on the
  `AuthenticatorPage` state (`lib/features/authenticator/authenticator_page.dart:121-125`),
  so the whole page (search field, account list, TOTP recomputation
  per account) rebuilds five times a second while the tab is active.
  The Design System comment claims the opposite
  (`lib/core/design_system/components/countdown_ring.dart:14`: "Only
  the ring rebuilds while sweeping — never the page around it"), and
  `motion.dart:14` makes the same claim for animated widgets
  generally. For a handful of accounts the rebuild is cheap and there
  is no visual or correctness effect — this is a documentation
  inaccuracy, not a performance defect.
- **Why it matters:** a false performance claim in the code will
  mislead the next change (e.g. adding a heavy widget to the page
  assuming it never rebuilds on a tick).
- **Fix:** correct the two comments (and the D-075 wording) to say the
  page ticks and the ring interpolates; no behaviour change.

## Owner-decision blocks (not open findings)

Re-confirmed untouched in this round; none of them was implemented:

| Item | Recorded in |
| --- | --- |
| S-M1 passphrase-based end-to-end encryption for synced secrets | D-062 |
| S-S8 CVV2 auto-hide / reveal-on-tap | D-062 |
| S-S6 closing Supabase self-registration | D-062 |
| Live two-account RLS probe | D-055, D-062 |
| LLM-keyed Strix pentesting / CI scanning | D-055, D-062 |
| U-N7 "forgot PIN" path | D-063 |
| S-S5 CryptoObject binding (deferred half) | D-064 |
| S-S7 DPAPI user-scope half (platform limitation) | D-061 |

## Fixes applied (this round)

- R4-S1: `LedgerBackend.loadStringStrict` (default: delegates to
  `loadString`; `JsonStore` override throws on an undecryptable stored
  value instead of returning null) and `SyncEngine._loadMirror` uses
  it, converting an unreadable mirror to `SyncLocalException`
  (unreadable) so the run fails instead of resurrecting rows.
- R4-S2: `ClipboardHelper` reads the clipboard back before clearing
  and clears only when the content still equals the value it wrote.
- R4-S3: per-message try/catch in the inbox scan loop (a failing
  message is skipped, the scan continues) and the live-SMS future is
  guarded so a ledger failure cannot escape as an unhandled async
  error.
- R4-N1: the five unused `AppStrings` keys removed from both maps.
- R4-N2: the two inaccurate comments corrected; D-075 noted.
- New regression tests: `test/navigation_bar_320_test.dart` (nav bar at
  320x640, en + fa) and `test/audit_r077_round4_test.dart` (strict
  mirror load, engine fails closed on an unreadable mirror, clipboard
  clear only when unchanged). The R4-S3 scan guards have no dedicated
  widget test: inbox scanning runs only on Android, so the guards were
  verified by code review plus the full suite, not by a test that can
  drive the scan loop on this host.

## Second pass (after the fixes)

Re-audit of the changed areas after the fixes: the strict mirror load
and the engine failure path, the clipboard read-before-clear, the SMS
scan guards, and the string removals. Result: no must-fix, no
should-fix and no nice-to-have items open. Final counts: 0 must, 0
should, 0 nice open (excluding the owner-decision blocks above).
Verification: `flutter analyze` clean, full `flutter test` green
(913 tests pass, was 907; 6 new: 2 nav-bar, 4 round-4).

## CI follow-up (Windows job, first push)

The first Round 4 code push (commit `8f2df9d4`) ran CI run 47153379994:
the Android job passed (`analyze-test-android` success) and the
Windows job failed on exactly one test out of 913 —
`realtime_sync_test.dart`: "a realtime delete tombstone removes the
local row" (912 passed, 1 failed). The failure is a timing flake in
the test, not a Round 4 regression: the test waits a fixed 200 ms for
a debounced (10 ms) realtime flush, and the loaded two-core Windows
runner starved that window, so the assertion ran before the flush.
The Round 4 changes do not touch the apply path — `_loadMirror`
behaves identically for the test's `MemoryBackend` — and the same
test passes locally (6/6 in isolation, full suite green) and passed
Windows CI in Round 3. Fix: `settle()` in `test/realtime_sync_test.dart`
now waits one second (20x headroom over the <50 ms flush), test-only
change, no production code touched. The retry push re-ran CI with
success (run 47158149660, both jobs green); the result is recorded
in STATUS.md.

After the docs push, one more process gap surfaced: the docs push
itself triggered CI run 47161480576, because the `paths-ignore` list
in `ci.yml` did not cover the audit docs (`AUDIT_*.md`,
`REDESIGN_AUDIT*.md`) — only the standing docs. The run was
cancelled (it tested nothing new: the code was identical to the
green `f783e2b3`), and the two patterns were added to `paths-ignore`
so future audit-doc pushes stay docs-only.

## Honest limitations

Verified only in widget tests and CI, not on a real phone or Windows:
the 320 px nav bar, the mirror failure path, the clipboard clear, and
the SMS scan guards were all proven in tests, not on the owner's
devices. The vault-dead scenario behind R4-S1 was simulated with a
fake vault, not a real locked Credential Manager.
