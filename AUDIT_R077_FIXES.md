# AUDIT_R077_FIXES.md: Round 2 fix status for AUDIT_R077.md

This file records the fix status of every finding in `AUDIT_R077.md`
(Round 1 audit, main head 3ce7f23, v0.8.0). Round 2 fixed all 86
findings except the items listed under "Blocked on the owner's
decision" — those were not implemented, by the owner's explicit
instruction, and are recorded with their reasons in `DECISIONS.md`
(D-062, D-063, D-064) and here.

The audit document itself is not edited: its findings stay as written.
This file is the status record. Verified only in `flutter analyze`,
widget tests, and CI — not on a real phone or Windows.

## Must-fix (12)

| ID | Status | What changed |
| --- | --- | --- |
| C-01 | Fixed | `JsonStore.loadList` throws `CorruptStoreException` on bad JSON or wrong shape instead of returning `[]`; Dashboard, Other Assets, Bank Accounts and Account History catch it and show an error instead of empty data. |
| C-02 | Fixed | Preset removal goes through the Design System delete-confirm dialog with error handling (`saveFailed` on failure) instead of an unguarded delete. |
| C-03 | Fixed | `supabase/schema.sql` comment corrected: secrets DO reach the sync table as separate secret rows since R-070/D-045; RLS is access control only, not encryption. (Merged with S-S11.) |
| U-M1 | Fixed | QR scanner camera-error screen uses `LocketColors.darkInk` on dark paper in both themes (was Ink on Dark Paper, 1.21:1). |
| U-M2 | Fixed | Authenticator account card action buttons are 40x40 with 4 px padding, so the card fits at 320 px. |
| U-M3 | Fixed | History row trailing amount is capped at 110 px (was 180 px), so the title fits at 320 px. |
| U-M4 | Fixed | Lock-screen PIN dots are dynamic: they show exactly the digits entered so far, never empty slots implying more digits are required. PINs stay 4-6 digits (see D-056, conflict K1). |
| U-M5 | Fixed | Bank avatar initial uses the second word after "بانک" ("بانک تجارت" -> "ت") instead of "ب" for every bank. |
| U-M6 | Fixed | Other Assets rows are two lines (name/kind + menu on top, amount + unit + copy below) with no shrinking FittedBox. |
| S-M1 | Blocked on owner decision | Passphrase-based end-to-end encryption for synced secrets is NOT implemented: it conflicts with the owner's explicit R-070 choice to sync secrets as-is. See D-062. |
| S-M2 | Fixed | `MainActivity` sets `FLAG_SECURE` in `onCreate`: screenshots, screen recordings and the recents thumbnail show a blank surface. See D-057. Removed again on 2026-12-03 at the owner's request (R-084, D-083) — screenshots and recordings work again; all other R-077 security measures stay in place. |
| S-M3 | Fixed | `android:allowBackup="false"` in `AndroidManifest.xml`: no plaintext JSON backup to the Google account. See D-058. |

## Should-fix (51)

### Code and architecture

| ID | Status | What changed |
| --- | --- | --- |
| C-S01 | Fixed | `BankAccount` and `OtherAsset` moved to `lib/features/accounting/accounting_models.dart`; no core/sync file imports a widget file any more. See D-060. |
| C-S02 | Fixed | God files split: `pin_lock.dart` (990 lines) into `lock_screen.dart`, `pin_setup_screen.dart` and the service; `sync_repository.dart` (1490 lines) into the main file (593 lines) plus `sync_repository_apply.dart` (the `_apply*` methods as an extension in the same library). |
| C-S03 | Fixed | Dead Design System surface removed: `LocketBottomSheet`/`showLocketSheet` and `LocketIcons.outlinedFor`/`filledFor` deleted; `LocketChip` is now used in production (detected senders). |
| C-S04 | Fixed | 25 raw `TextFormField`/`TextField` sites converted to `LocketTextField` (extended with `autocorrect`, `enableSuggestions`, `textCapitalization`, `maxLength`, `helperMaxLines`, `inputFormatters`, `readOnly`, `onTap`, `buildCounter`). No raw text field remains outside the Design System implementation. |
| C-S05 | Fixed | `formatToman` now requires an explicit locale (was defaulting to `'fa'`). |
| C-S06 | Fixed | Preset add/rename failures report `saveFailed` ("Could not save. Please try again.") instead of the wrong "required field" message. |
| C-S07 | Fixed | Both workflows: `actions/cache` for pub and Gradle caches, `concurrency: cancel-in-progress`, Windows jobs run `flutter analyze` + `flutter test`. See D-070. (Merged with S-N7.) |
| C-S08 | Fixed | New `test/supabase_transport_test.dart`: a real `SupabaseClient` against a closed local port — config parsing, `ready`, signed-out start, `signOut` never throws, `signIn` failure maps to `SyncAuthException`. |
| C-S09 | Fixed | Windows runner opens a 432x864 portrait window (was 1280x720 landscape). See D-071. |
| C-S10 | Fixed | Render matrix covers 14 screens (was 6) and adds the 320 px width, which caught and fixed the Notebook 1.3 px overflow. |
| C-S11 | Fixed | Corrupt sync mirror throws `SyncLocalException` (fails the run, then a full resync) instead of silently resetting the diff baseline. (Merged with S-S10.) |
| C-S12 | Fixed | All 16 files that read raw `Theme.of(context).colorScheme` now use `LocketTheme.colorsOf(context)` / DS tokens. |

### UI/UX

| ID | Status | What changed |
| --- | --- | --- |
| U-S1 | Fixed | SegmentedButton selected background is now `colors.primary` with `onPrimary` text (was an invisible 1.09:1 secondaryContainer fallback). |
| U-S2 | Fixed | Theme switch is a `SegmentedButton<ThemeMode>` (System/Light/Dark); the row tap + Switch double-toggle is gone. |
| U-S3 | Fixed | "Follow system theme" is a third segment; `themeModeToSaved` round-trips `'system'`. |
| U-S4 | Fixed | `LocketCard` is a single Material with the InkWell as its child, so the press ripple is visible. |
| U-S5 | Fixed | New `LocketSpacing.fabClearance` (88 px) as list bottom padding on Other Assets, Notebook, Profile Detail and Authenticator, so the FAB never covers the last row. |
| U-S6 | Fixed | Bank-card balance label has a tappable copy icon (tooltip `copyAmount`); tapping it copies the Latin balance. |
| U-S7 | Fixed | Letter-spacing removed from `overlineLabel`, `sectionLabel`, `labelMedium` and `labelSmall` (it was applied to Persian text). |
| U-S8 | Fixed | Keypad Semantics labels are localized; the search field's clear tooltip is localized. |
| U-S9 | Fixed | Rates "could not update" note is wrapped in `Expanded`, so it cannot overflow its row. |
| U-S10 | Fixed | Bank pager reverses only in Persian; the dots follow the locale direction, are tappable, and animate to the page. |
| U-S11 | Fixed | Sync page shows a spinner while syncing, a labelled sign-out button, and the signed-in email in an explicit colour. |
| U-S12 | Fixed | More IS the Settings page now (no one-row pass-through page). |
| U-S13 | Fixed | The pager is exactly as tall as its tallest card (measured intrinsic height + margin, first frame deliberately tall), so the outer list scrolls and the nested scroll view is gone. See D-066. |
| U-S14 | Fixed | `MaterialApp.builder` clamps text scaling to 0.8-1.3 app-wide. |
| U-S15 | Fixed | Bank edit dialog is an `EditBottomSheet` with validators (no raw AlertDialog, no hidden CVV2 — CVV2 has an eye toggle, obscured by default). |
| U-S16 | Fixed | Merged into C-S03 (chip half) and C-S04 (input half): raw chips and raw inputs are gone. |
| U-S17 | Fixed | Navigation-rail lock avatar is a tappable Tooltip + InkWell that opens Settings (destination 4). |
| U-S18 | Fixed | Hardcoded widths replaced with layout tokens (`LocketLayout.maxFormWidth`, `LocketSpacing.pagePadding`, `fabClearance`). |
| U-S19 | Fixed | PIN setup fields hide the Latin "0/6" counter (`buildCounter: (...) => null`). |
| U-S20 | Fixed | Detected-sender cards use `LocketChip` and an expandable sample message (Show more / Show less); avatar initial uses `bankAvatarInitial`. |
| U-S21 | Fixed | Language row shows the CURRENT language name ("English" / "فارسی") with a check icon instead of the target code. |
| U-S22 | Fixed | QR scanner has a 240x240 viewfinder frame and a torch toggle; the frame is wrapped in `IgnorePointer` so it cannot swallow taps on the error screen's buttons (a real bug the tests caught). |
| U-S23 | Fixed | Authenticator countdown ring updates every 200 ms from the fractional remaining time instead of jumping in 1-second steps. (100 ms broke `pumpAndSettle`; 200 ms is still smooth.) |
| U-S24 | Fixed | Dashboard chart is wrapped in a `Semantics` label listing every kind with its value. |
| U-S25 | Fixed | PIN-check loading state shows a skeleton bar plus "Checking your lock..." text inside a Semantics label. |
| U-S26 | Fixed | Disabled keypad keys render at 38% opacity. |
| U-S27 | Fixed | `LocketTextButton` takes an optional `foregroundColor`; `LocketBanner` passes its content colour to its action button. |
| U-S28 | Fixed | Revealed secrets wrap (`maxLines: null`, `softWrap: true`) instead of ellipsizing with no way to see the whole value. |
| U-S29 | Fixed | Other Assets copy copies the raw Latin number, not the formatted localized string. |
| U-S30 | Fixed | Dashboard "Check SMS" opens the detected-senders scan directly (falls back to the Accounting tab). |

### Security

| ID | Status | What changed |
| --- | --- | --- |
| S-S1 | Fixed | PIN KDF is v3: 100,000 iterations of iterated HMAC-SHA-256 (was 10,000). See D-056. |
| S-S2 | Fixed | A v1 (bare SHA-256) or v2 hash verifies exactly once and is re-stored as v3 on successful unlock; no legacy hash survives a successful unlock. See D-056. |
| S-S3 | Fixed | Clipboard auto-clear via `ClipboardHelper`: values clear after 60 s, TOTP codes after 35 s; generation-guarded so a newer copy is never wiped. See D-059. |
| S-S4 | Fixed | SMS sender matching is exact against known senders: "1300033" does NOT detect Mellat, "300033" does. |
| S-S5 | Fixed (partially) | Biometric authentication requires `BIOMETRIC_STRONG` (was `BIOMETRIC_WEAK`). Full CryptoObject binding is deferred — see "Recorded, not implemented". |
| S-S6 | Blocked on owner decision | Closing Supabase self-registration is NOT done: it is a dashboard change that needs the owner. See D-062. |
| S-S7 | Fixed | On Windows, `JsonStore` encrypts every stored value with AES-256-GCM, key in the platform vault; legacy plaintext still loads and upgrades on save. If the vault is unavailable, writes fall back to plaintext instead of silently losing the data (the failure CI found on the Windows job); the vault wait is bounded at 2 seconds so a stalled vault cannot hang a save or a page. Reads of encrypted values with a dead vault still fail closed. The DPAPI user-scope half is a platform limitation with no in-app fix — see "Recorded, not implemented". See D-061. |
| S-S8 | Blocked on owner decision | CVV2 auto-hide/reveal-on-tap is NOT implemented: it conflicts with the owner's explicit R-063 choice to show CVV2 in full. See D-062. |
| S-S9 | Fixed | TGJU fetch caps the response at 256 KB (declared Content-Length and streamed bytes); oversized bodies are rejected. Reads with `fold`, not `Stream.timeout` (which stalls under fake async — see the test notes in `STATUS.md`). |
| S-S12 | Fixed | Desktop (Windows) now locks on focus loss (`inactive`), not only on `hidden`; the lock screen is set synchronously before the OS recents snapshot. |

## Nice-to-have (23)

| ID | Status | What changed |
| --- | --- | --- |
| C-N01 | Fixed | Unused `cupertino_icons` dependency removed from `pubspec.yaml`. |
| C-N02 | Fixed | All clipboard writes go through `ClipboardHelper` (awaited); no unawaited writes remain. |
| C-N03 | Fixed | Wrapper layer deleted: `core/widgets/empty_state.dart` and `core/widgets/info_banner.dart` removed; call sites use `LocketEmptyState` / `LocketBanner` directly; `showDeleteConfirm` wrapper removed in favour of `showLocketDeleteConfirm`. See D-065. |
| C-N04 | Fixed | No raw `showDialog`/`AlertDialog` remains in `lib` (only the Design System's own): preset picker and rename are bottom sheets, preset manager uses `LocketListRow`. See D-065. |
| U-N1 | Fixed | Every delete offers Undo from a 5-second snackbar (assets, Notebook credentials, Notebook profiles with all credentials, Authenticator accounts); delete-confirm copy no longer says "cannot be undone". See D-069. |
| U-N2 | Fixed | Dashboard hero has a visible refresh button (tooltip `refresh`) next to "Check SMS", sharing the reload with pull-to-refresh, with a spinner and re-entry guard while refreshing. |
| U-N3 | Fixed | Static skeleton loaders (`LocketSkeleton` / `LocketSkeletonList`) on page loading states; no shimmer. See D-068. |
| U-N4 | Fixed | Rates card empty state has a `trending_up_outlined` icon above the texts. |
| U-N5 | Fixed | Search/filter on Authenticator accounts (issuer/account name) and detected senders (bank name/sender), with a `noResults` empty state. |
| U-N6 | Fixed | Dashboard chart has a colour-dot legend under the bars (one swatch per kind). |
| U-N7 | Recorded, not implemented | No "forgot PIN" path — see below. |
| U-N8 | Fixed | The app bar brand mark and the lock screen show the L logo SVG (28 px / 72 px) instead of text only / a generic lock icon. |
| U-N9 | Fixed | Settings shows the app version footer ("Locket 0.8.0 (1)") from `package_info_plus`; hidden if the platform call fails. |
| U-N10 | Fixed | The decorative "Active" pill is removed from the Dashboard hero (the counts are already shown as chips); the `active` strings are removed. |
| U-N11 | Fixed | The realtime status pill is always shown on the Sync page (was only shown when connected). |
| U-N12 | Fixed | Tapping the active navigation destination rebuilds it (scroll resets, data reloads). See D-067. |
| S-N1 | Fixed | All release builds use `--obfuscate --split-debug-info`. See D-070. |
| S-N2 | Fixed | All GitHub Actions pinned to commit SHAs (verified 2026-12-03) instead of tags. See D-070. |
| S-N3 | Fixed | `parseOtpauthUri` rejects a TOTP period over 86400 seconds (1 day). |
| S-N4 | Fixed | `_cleanupOrphanSecrets` holds `readAll()` in a local and clears it in `finally`, so the full secret map is not left in memory. |
| S-N5 | Fixed | `deleteProfile` saves the structure first and deletes vault secrets last, so a failure cannot lose secrets before the structure is saved. |
| S-N6 | Fixed | Profile detail re-masks secrets on navigation away (`deactivate` clears the revealed state directly, without `setState` during build). |
| S-N8 | Fixed | Dead `PinLock.clearPin()` deleted (no PIN-removal API by design; the `removePin` strings are removed too). |

## Blocked on the owner's decision (not implemented)

| ID | Reason | Where recorded |
| --- | --- | --- |
| S-M1 | Passphrase-based end-to-end encryption for synced secrets conflicts with the owner's explicit R-070 choice to sync secrets as-is. | D-062 |
| S-S8 | CVV2 auto-hide/reveal-on-tap conflicts with the owner's explicit R-063 choice to show CVV2 in full. | D-062 |
| S-S6 | Closing Supabase self-registration is a dashboard change that needs the owner. | D-062 |
| Live two-account RLS probe | Needs owner approval, a second account, and real exploit traffic against the live Supabase project. | D-055, D-062 |
| LLM-keyed Strix pentesting / CI scanning | Needs owner approval, an LLM key, Docker, and runner minutes against the D-036 free-plan budget. | D-055, D-062 |

## Recorded, not implemented (not owner-blocked, but deliberately deferred)

| ID | Reason | Where recorded |
| --- | --- | --- |
| U-N7 | No "forgot PIN" path. Any recovery design (recovery phrase, security question, wipe-and-reset) is a security trade-off the owner has to choose; the audit itself flags this for Round 3 discussion, not as a defect. | D-063 |
| S-S5 (CryptoObject half) | Biometric is now `BIOMETRIC_STRONG`, but full CryptoObject binding (Keystore cipher released only by a fresh biometric) needs custom native BiometricPrompt + Keystore code that cannot be verified on a real device in this round; implementing it untested risks breaking the owner's working fingerprint unlock. | D-064 |
| S-S7 (DPAPI scope half) | The Windows vault key is user-scoped (DPAPI): any process running as the same Windows user can decrypt it. That is a platform limitation with no in-app fix; the JSON encryption in this round raises the bar to the platform's own credential store. | D-061 |

## Merge aliases (not findings of their own)

- S-S10 is the security-pass twin of C-S11 (corrupt sync mirror) — fixed with C-S11.
- S-S11 is the security-pass twin of C-03 (schema comment) — fixed with C-03.
- S-N7 is the security-pass twin of C-S07 (workflows) — fixed with C-S07.
- U-S16 is the UI-pass twin of C-S03 (chip half) and C-S04 (input half) — fixed with both.
