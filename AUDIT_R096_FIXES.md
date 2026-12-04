# AUDIT_R096_FIXES.md: Round 2 fix status for AUDIT_R096.md

This file records the fix status of every finding in `AUDIT_R096.md`
(Round 1 audit, main head 7c6b6fa4, plus the D-093 solid-cobalt change).
Round 2 fixed the findings in three parallel isolated-copy workers
(A: sync/data/security-core, B: app/security-shell, C: UI/UX +
design-system + structure), merged into the main tree by the
coordinator and verified there. The audit document itself is not
edited: its findings stay as written. This file is the status record.

Verified only in `flutter analyze`, widget tests, and CI — not on a
real phone or Windows.

Round 2 verification in the merged main tree: `flutter analyze` clean,
full `flutter test` **1091/1091 pass** (baseline 1030 + 36 Worker A +
6 Worker B + 11 Worker C + 8 Worker D). All 47 findings are now fixed
except the two documented exceptions below (C-S10 deferral, U-N05
owner decision). C-S11 was closed by the green CI run on the Round 2
push (see the Round 3 section). Round 3 found three new should-fix
findings (R3-C01, R3-S01, R3-S02); their fix round is in progress.

## Must-fix (5)

| ID | Status | What changed |
| --- | --- | --- |
| C-M01 | Fixed | Sync entity lists and the monitored-sender list are read with the strict throwing read (`loadStringStrict`), like the mirror already was. An undecryptable store fails the sync run instead of reading as an empty list. Settles conflict K1 from the audit: the code pass was right that `_applySenders` re-saves the shortened list, so the lenient read would have persisted the loss. See D-094. |
| C-M02 | Fixed | Credential and Authenticator secret tombstones delete the vault entry only when the tombstone is newer than the local secret (`row.updatedAtMs > localSecretTs`), the guard the profile-secret tombstone already had. A winning Authenticator secret tombstone also removes the account structure row: a secret-less row otherwise wedged every later sync run. See D-096. |
| S-M01 | Fixed | TOTP fields are validated at the trust boundaries (`isValidTotpDigits`: 6 or 8; `isValidTotpPeriod`: 1–86400). A bad sync row or backup file no longer wedges sync (unknown algorithm used to throw out of `applyRemote`) and no longer crashes the Authenticator tab (`period: 0` divided by zero; negative `digits` did `binary % 0`). Invalid rows are rejected at apply time instead of throwing. |
| U-M01 | Fixed | The QR camera-error screen sets a `_cameraError` flag from `errorBuilder` (post-frame callback); the decorative viewfinder frame, torch button and hint pill are hidden while the error is up, so nothing overlaps the "Enter manually" button. Retry clears the flag. Confirmed by re-render in both locales. |
| U-M02 | Fixed | The Dashboard hero count pills use a translucent-black fill (`heroCountChipFill`, black at 20% over solid cobalt) and the scope line is solid white. New pairs: pills 6.62:1 / 8.29:1, scope 4.69:1 / 6.06:1 (dark / light). Pinned in `test/dashboard_hero_contrast_r096_test.dart` with an independent WCAG implementation. See D-106. |

## Should-fix (24)

### Code and architecture

| ID | Status | What changed |
| --- | --- | --- |
| C-S01 | Fixed | `LedgerDocument` gains `updatedAtMillis` (defaults to `createdAtMillis`) as the last-modified key, and the reason merges field-wise: the incoming copy wins on time, but a reason typed on this device is never wiped by a reasonless copy. See D-095. |
| C-S02 | Fixed | Manual transaction ids hash the account id, creation millisecond, amount, capped reason AND a random part (`doc-manual-<16 hex>`), so two identical manual entries for the same account, amount and millisecond no longer share one id and overwrite each other. |
| C-S03 | Fixed | The forgot-PIN sheet wraps the `verifyOwner` call in try/catch; transport and auth failures surface as a readable error instead of escaping the sheet. |
| C-S04 | Fixed | New `dashboardBarColors()`: bars step toward black in light mode and toward `primaryText` (#A5A9FF) in dark mode; every step clears 3:1 on its card surface (light 5.49–13.56:1, dark 3.69–6.64:1). Pinned in `test/dashboard_hero_contrast_r096_test.dart`. See D-107. |
| C-S05 | Fixed | Corrupt-but-parseable list entries throw `CorruptStoreException` instead of being silently dropped, so a later save can no longer persist the shortened list. The sync sender paths use the throwing read. |
| C-S06 | Fixed | Sheets extracted verbatim out of the god file: `lib/features/authenticator/authenticator_sheet.dart` (262 lines, `AuthenticatorSheetResult` + `showAuthenticatorSheet`), `backup_password_sheet.dart` (180 lines, `showBackupPasswordSheet`), `picked_backup_file.dart` (25 lines, `PickedBackupFile`). `authenticator_page.dart` shrank 1232 → 886 lines and re-exports the new files so existing imports keep working. Behaviour identical; full suite green including the existing backup-flow tests. (C-N06 folded in.) |
| C-S07 | Fixed | Upserts are sent in chunks of 100 rows; a failed run is retried later by the sync controller. See D-097. |
| C-S08 | Fixed | `loadStringList` fails (strict read) instead of silently dropping undecryptable entries. The sender-list re-save in `_applySenders` can no longer persist a loss (K1 settlement, see D-094). |
| C-S09 | Fixed | All four stale `*.orig` merge leftovers are deleted from the tree and from the repo (three Worker B found — `account_history_page.dart.orig`, `ledger_store.dart.orig`, `dashboard_page.dart.orig` — plus `app_strings.dart.orig`, found by the coordinator at merge time; the repo deletions are four separate contents-API commits on top of 7c6b6fa4). |
| C-S10 | Deferred (documented) | NOT fixed in this round: moving the synced models into `core/` would touch 22 files plus the 785-line ledger store, the vault and TOTP, for layering purity only, with real regression risk hours before the release. Recorded as a deliberate deferral with reasons in D-109, following the R-077 precedent for deliberate deferrals (S-S5/S-S7). Revisited when a sync-facing change next touches those models. |
| C-S11 | Fixed | No Windows-only failure mode was found statically (all storage-touching widget tests use the in-memory `MemoryBackend`; the one group saving through the real `JsonStore` installs the persisting fake vault per D-090; no new raw-`JsonStore` widget-test save was introduced by Round 2). **Closed by CI run 47254206776 on af5d7d0: completed success, both jobs green (`analyze-test-android`, `build-windows`).** |

### Security

| ID | Status | What changed |
| --- | --- | --- |
| S-S01 | Fixed | Every Supabase transport call fails after 30 seconds; `fetchAll` caps at 10,000 rows. See D-097. |
| S-S02 | Fixed | `SyncConfig` refuses a non-HTTPS URL at configuration time. See D-098. |
| S-S03 | Fixed | The TGJU read applies its 10-second timeout to the joined body-read future and decodes UTF-8 once on the complete bytes, so a multi-byte character split across chunks can no longer corrupt the response. See D-105. Honest limit: the timeout half is not directly unit-tested — `Stream.timeout` stalls under `flutter_test` fake async, which is why the timeout sits on the joined future. |
| S-S04 | Fixed | Vault deletes are verified by read-back; a surviving value is a failure, not a recorded tombstone. See D-099. Honest limit: a wholly dead vault still reads as "no value", which is invisible; `SecretVault.delete` was deliberately not made to throw because unguarded callers in `notebook_store` sit outside this round's file set. |
| S-S05 | Fixed | A winning bank-account tombstone deletes the account's CVV2 from the vault along with the account. See D-110. |
| S-S06 | Fixed | Export and backup temp files use random-suffixed names. Deletion after share is not safely doable on either platform, so the file is left for the OS to clean up; the retention is documented at the call site as accepted. See D-103. |
| S-S07 | Fixed | Backup restore refuses files over 1 MB, at the picker via the reported size before reading and on the picked bytes before decoding. See D-108. |
| S-S08 | Fixed | A backup export that cannot read a secret fails loudly instead of silently dropping that account from the file; import was already all-or-nothing (one bad entry fails the whole import). See D-099. |

### UI/UX

| ID | Status | What changed |
| --- | --- | --- |
| U-S01 | Fixed | The duplicate unit label is removed from Other Assets rows. Honest correction: removal alone did not fix the 320 px truncation — the re-render still showed "35,000,000 Tom…", so the amount is also wrapped in a `FittedBox` scale-down (the same pattern as the totals card in the same file). Re-render confirms the full amount shows at 320 px in en and fa. |
| U-S02 | Fixed | Below 360 px the Settings theme segments use 11 px labels and `showSelectedIcon: false`. Render: "Dark theme" / "Light theme" one line each, "Follow system theme" three tidy lines, no orphan letter. |
| U-S03 | Fixed | The Authenticator account-name line is `maxLines: 1` + ellipsis. Render: "meelad@example…" instead of breaking mid-domain. |
| U-S04 | Fixed | Notebook shows "1 credential" / "N credentials" in English (new `credentialCount` key); Persian unchanged (same word). Covered by 3 new widget tests. |
| U-S05 | Fixed | Below 360 px the Authenticator Back up / Restore buttons stack full-width. Render: "پشتیبان‌گیری" on one line at 320 px fa. |

## Nice-to-have (18)

| ID | Status | What changed |
| --- | --- | --- |
| C-N01 | Fixed | Removed the unused `AppStrings` keys `date`, `monthlyReportSubtitle`, `restoreChooseFile`, `restoreNoFileChosen` from both maps after verifying zero uses in lib/ and test/. Added `credentialCount` and `restoreFileTooLarge` (en/fa in sync). At merge time the coordinator also removed `syncSignUp`, `syncToSignUp`, `syncToSignIn` (zero uses after the S-N01 toggle removal; see D-104). |
| C-N02 | Fixed | Removed the dead design-system API `nightSurface`, `cobaltTint`, `LocketModule` (zero uses verified). |
| C-N03 | Fixed | PIN hash iteration count capped at 1,000,000 and the legacy v1 comparison routed through `_constantTimeEquals`. See D-100. |
| C-N04 | Fixed | The manual-entry reason is capped at 200 characters (runes), the same rule as the SMS reason path. |
| C-N05 | Fixed | The processed-SMS dedup list keeps only the newest 2,000 hashes (`maxProcessedSms`). See D-101. |
| C-N06 | Fixed | Folded into C-S06: `AuthenticatorSheetResult` and `PickedBackupFile` moved out of the widget file into `authenticator_sheet.dart` and `picked_backup_file.dart`. |
| C-N07 | Fixed | Realtime subscribe failures retry 5 times at 5-second intervals, then stop and wait for the controller to restart the channel; a failed subscribe clears the started flag in its failure callback, so the channel is not left marked started. See D-101. |
| C-N08 | Fixed | Sync-engine tombstone keys are split on the first `'|'` only (`indexOf`), so an id containing the separator no longer silently skips the tombstone. |
| S-N01 | Fixed | The sign-up toggle is removed from the Sync page (sign-in only); a sign-up attempt is answered with the `signup_disabled` error code and shown as a plain message. See D-104. |
| S-N04 | Fixed | Forgot-PIN offline detection uses a platform connectivity check bounded at 2 s instead of matching an error-message substring. See D-102. |
| S-N05 | Fixed | Verified no limit parameter exists in `another_telephony` 0.4.1 — the 500 cap is applied after the fetch and documented at the call site. |
| S-N06 | Fixed | The stale re-lock comment is corrected to match the code. |
| U-N01 | Fixed | The PIN setup form is centred in its panel instead of sitting at the top with ~45% empty panel below. |
| U-N02 | Fixed | History rows at 320 px now show "Transaction" in full and the date "2026/10/07 12:00" on one line; amounts stay fully visible and rows are single-height again. Two narrow-only changes, sized from measured Vazirmatn widths: `LocketListRow` drops its horizontal padding 16→12 px when the row is < 360 px wide (LayoutBuilder), and the history page's amount slot drops 110→92 px on narrow cards (< 340 px) — the amount scales down inside its FittedBox and stays fully visible. At 390 px and wider nothing changes. Persian already fit and is unchanged. |
| U-N03 | Fixed | The export subtitle now reads in full at 320 px (en + fa) and at 1.3x text scale. Deviation from the audit's "2 lines max" suggestion, flagged honestly: the subtitle measures 407 px of text in a 200 px column at 320 px, so 3 lines are required (529 px at 1.3x). `LocketListRow` gained an optional `subtitleMaxLines` parameter (default 2 — every other row unchanged) and the export row alone passes 3. If a hard 2-line cap is wanted, the subtitle text itself must be shortened — a string decision for the owner. |
| U-N04 | Fixed | `EditBottomSheet` gained an optional `titleIcon` parameter defaulting to `Icons.edit_outlined`, so all existing callers are unchanged. The backup sheet passes `Icons.backup_outlined`, the restore sheet `Icons.restore_outlined` (matching the Back up / Restore buttons). The forgot-PIN sheet is a separate custom sheet that already shows a lock — untouched. |
| U-N05 | Owner decision | NOT fixed: the Dashboard "Assets Count" subtitle ("Toman · USD · gram · unit") still wraps with "unit" alone on the second line at phone width. Shortening the subtitle needs a string decision, so it stays with the owner. Recorded in `AUDIT_R096.md` as an owner-decision item. |
| U-N06 | Fixed | The duplicate 32 px trend icon (plus its spacer) is removed from the Daily Rates empty state in `daily_rates_card.dart`. The header tile keeps the icon; the empty state now shows only "No rates yet" + explanation + Try again, and the empty card is 40 px shorter. The height change exposed a brittle pre-existing dashboard test (`scrollUntilVisible` disposing the "Bank total" card past the ListView cache extent, proved by experiment); the test-only fix adds a 100 px scroll-back after the scroll, with the stacking assertion unchanged. |

## Open items (not silent skips)

- **O-01 (owner decision, from R-095):** the L logo renders as a solid black square in the harness because its SVG uses a `<style>` block `flutter_svg` skips. The exact proposed fix (delete the `<style>` block, put `fill="#fefbed"` on the rect and `fill="#343a40"` on the path/circle) is in `UI_UX_AUDIT_R095.md` and `AUDIT_R096.md`. The logo file is unchanged — it needs the owner's approval, and he needs to check what his phone shows.
- **U-N05 (owner decision):** see the table above.
- **C-S10 (documented deferral):** see the table above and D-109.

## Screenshot re-renders

Worker C regenerated all 81 harness renders in its copy (`LOCKET_SCREENSHOTS=1`, `--update-goldens`); 35 goldens changed, all consistent with the fixes. Worker D regenerated them again after its four fixes; 43 goldens changed, including knock-on effects of the narrower `LocketListRow` padding and the shorter Daily Rates empty card. The changed goldens were copied into the main tree's `test/goldens/` (gitignored, never pushed) so a future harness run passes. The inspected renders: `r096_qrerror` en/fa light, Dashboard en dark/light + fa desktop light, `r096_narrow_assets` en light + fa dark, `r096_narrow_settings` en dark, `r096_narrow_authenticator` fa light + en dark, `notebook_en_phone_light`, `r096_narrow_history_en_light`, plus a temporary chart render (deleted afterwards); Worker D inspected `r096_narrow_history` en/fa, `history_en_phone_light` (390 px, unchanged), `r096_narrow_settings` en/fa dark/light, `r096_textscale_settings_en_light` (1.3x), `r096_backup_en_light`, `r096_restore_fa_light`, `dashboard_en_phone_light`.

## Round 3 re-audit (2026-12-04, after the Round 2 push af5d7d0)

Three parallel re-audit passes in isolated copies of the pushed tree,
each verifying every Round 2 fix in its area by reading the code (and,
for UI/UX, by re-rendering). CI run 47254206776 on af5d7d0 completed
success with both jobs green (`analyze-test-android`,
`build-windows`) — **C-S11 is closed**.

- **Code pass: all 20 code findings HOLD.** Analyze clean, 1091/1091
  tests pass in its copy. One new finding: R3-C01 (below).
- **Security pass: all findings HOLD except S-M01, which PARTIALLY
  HOLDS** (value validation holds; wrong-*typed* fields still wedge
  sync — R3-S01). Analyze clean. Its full-suite run showed 1090
  passed + 1 failed: the `pin_lock_test.dart` wall-clock bound
  ("salted PIN hash unlock stays well under a second at 100,000
  iterations", < 2000 ms) tripped once under full-suite parallel load
  on the 1.5-CPU VM; re-running the file standalone passes all 19
  tests. Timing flake, not a code regression. Standing guards
  re-confirmed: secrets only in flutter_secure_storage, no
  `print`/`debugPrint` anywhere in `lib/`, PIN hash v3, Windows JSON
  AES-256-GCM, clipboard auto-clear, `allowBackup=false`,
  `BIOMETRIC_STRONG`, TGJU 256 KB cap, no FLAG_SECURE.
- **UI/UX pass: all 12 UI findings HOLD, zero new findings, zero
  regressions.** Analyze clean, 1091/1091 tests pass. The harness
  re-render reproduces the shipped goldens byte-for-byte (81 renders,
  0 changed). D-093 solid cobalt confirmed on all screens, no pink
  anywhere. O-01 and U-N05 unchanged, as required. 34 renders
  inspected.

### New Round 3 findings — all fixed (fix round, copy work-r096-r3fix, merged to main; analyze clean, 1108/1108 tests pass)

| ID | Severity | What changed |
| --- | --- | --- |
| R3-C01 | Should-fix | Empty-id rejection extended to the non-document entities, mirroring the document path (C-S05). Local loads now throw `CorruptStoreException` on an empty id (`loadAccounts`, `loadProfiles`, `loadCredentials`, `loadPresets`, Authenticator `loadAccounts`); sync collect throws `SyncLocalException`/`unreadable` for empty-id accounts, credentials, profiles, presets and Authenticator accounts (shared `_requireRowIds` helper; the documents guard was refactored onto it); sync apply skips empty-id rows with no mirror update in `_applyAccounts`, `_applyAssets`, `_applyProfiles`, `_applyCredentials`, `_applyAuthenticators` and `_applyPresets`, with tombstones processed first as in `_applyDocuments`. Two deliberate deviations, forced by existing pinned behaviour: assets in collect do NOT throw — the pinned test `sync_engine_test.dart:143` proves a stored legacy asset with `id: ''` syncs fine (`ok: true`, nothing pushed), and throwing would wedge sync for legacy users; the engine skip already contains it. Assets in local load HEAL instead of throwing — `OtherAssetsPage._load` backfills a missing id on first load and persists it (the model comment already claimed "backfilled on load"); pure rejection would leave the page empty and the next save would persist only visible rows, silently deleting legacy assets. Four existing widget tests seeded `bank_accounts` JSON with no `id` field (production never produces that — SMS-created accounts always carry deterministic ids); the seeds now carry realistic ids, test-only, no assertions changed. |
| R3-S01 | Should-fix (OWASP A08) | TOTP values in a sync row are type-checked via the shared helper before being read; a present-but-wrong-typed `algorithm`/`digits`/`period` (e.g. `digits: "6"`) is invalid like a bad value, so the row is skipped with no mirror update instead of throwing `TypeError` and wedging the run. Regression test reproduces the Round 3 repro (string `"6"` digits + valid row, plus wrong-typed algorithm/period): both runs `ok: true`, only the valid account lands. |
| R3-S02 | Should-fix (OWASP A08) | One shared helper at the trust boundary (`_payloadField<T>` — a wrong-typed value reads as absent, never `as`-cast — plus `_payloadFieldWrongType<T>`), applied to ALL apply branches. All 27 direct `row.payload[...] as ...` reads now go through it (verified by grep: zero direct payload casts remain; the only 3 `as` casts left in the file read `known['u']`, the locally-written mirror, not a remote payload). Every branch skips a row with any present-but-wrong-typed field instead of applying it with guessed defaults, so the bad row retries next run rather than landing damaged and being recorded as synced. `_applyDocuments` is guarded by a wrong-type check over all 10 document fields before either `fromJson` call. Missing fields still apply with their defaults (absent ≠ wrong-typed), covered by a test. Regression tests: asset row with string amount, document row with string `amountToman`, account row with numeric `bankName` — all runs succeed, valid rows land, bad rows absent, second runs also succeed. |

### Windows CI failure on the Round 3 push — fixed (test-only, D-090 pattern)

CI run 47262330382 on the Round 3 push (ccea831) split: Android green,
Windows failed at `flutter test` with 1 of 1108 tests failing — the
`OtherAssetsPage heals a stored asset without an id` widget test in
`test/audit_r096_round3_test.dart`. Same failure mode as D-090: the heal
save goes through the real `JsonStore`, which encrypts on Windows and
needs the platform vault; the `flutter_secure_storage` channel call
never resolves in the test host, the save stalls on the 2-second
bounded wait, `pumpAndSettle` returns before it lands, and the
read-back still sees the unhealed empty id. Fix (test-only, no
production code changed): the test's group installs the persisting fake
vault (`fakeVault.clear()` + `installPersistingVaultMock()`, exactly the
D-090 precedent from the R-089 entry-point test), so the vault answers
immediately and the save lands before the assertion. Verified locally
(analyze clean, full suite green); the Windows CI job after this push
is the real proof.

### Known leftover (not a finding, not a vulnerability)

- **Dead `signUp` API:** `SyncController.signUp`, `SupabaseSyncTransport.signUp` and the `SyncTransport.signUp` interface method still exist with no callers in `lib/` (only test fakes implement the interface method). Unreachable from the UI (S-N01 removed the toggle) and the server rejects sign-up anyway (R-081). Removing it would mean touching the interface plus five test files' fakes for zero security benefit hours before the release, so it stays and is recorded here instead of silently left.
