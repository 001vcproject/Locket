# AUDIT_R096.md: Round 1 deep audit of Locket (R-096)

Merged audit of the whole Locket project, produced by combining three parallel
Round 1 passes (code & architecture, UI/UX, security) read on 2026-12-04.
Docs only; no code changed, no push, no version change.

- Scope: `~/workspace/goals/locket/app/locket` (Flutter 3.50.1, pubspec
  0.10.0+1), repo `001vcproject/Locket`, main head `7c6b6fa4` at audit start,
  1030 tests pass, `flutter analyze` clean (verified by the coordinator after
  the D-093 change: analyze clean, 1030/1030 tests pass).
- Palette: Electric Cobalt (D-091) as amended by D-093 — solid cobalt
  (light `#494FDF`, dark `#5B61F5`), no pink anywhere. The owner-directed
  D-093 change (gradient replaced with solid cobalt) landed while the audit
  ran: the code and security passes audited the pre-change tree but treated
  every gradient finding as superseded by D-093; the UI/UX pass rendered
  the new solid-cobalt state. Line numbers may drift by a few lines from
  the values below; finding locations (file + function) are stable.
- Prior audits consulted: `AUDIT_R077.md` (and its fix/round-4 docs),
  `UI_UX_AUDIT_R095.md`, `TYPOGRAPHY_AUDIT_R086.md`. Findings already fixed
  there are not re-reported; findings still open are called out explicitly
  (notably the R-095 carry-overs U-N05/U-N06, and the O-01 logo item).
- Method: each pass read the code (plus grep verification and small
  read-only scripts); the UI/UX pass rendered 81 screenshots
  (`~/workspace/goals/locket/screen-audit/r096/`, light+dark x fa+en,
  phone 390x844 @2x + desktop 1280x800 + the new R-096 set: 320 px narrow,
  SMS-banner Dashboard, short-height Dashboard, 1.3x text scaling,
  forgot-PIN sheet, QR camera-error screen, Authenticator backup/restore
  sheets, data-export dialog) and looked at every one; the security pass
  mapped findings onto the OWASP Top 10:2025 taxonomy the way R-077 did.
  The coordinator independently re-verified the three must-fix code/security
  items (C-M01, C-M02, S-M01) from the code before merging. Nothing was run
  on a real phone; every width claim is arithmetic from the code or a
  harness render, labelled as such where a live render would still be
  needed to confirm it.

## Summary

| Pass | Must-fix | Should-fix | Nice-to-have | Total |
|---|---|---|---|---|
| Code & architecture (C-) | 2 | 11 | 8 | 21 |
| UI/UX (U-) | 2 | 5 | 6 | 13 |
| Security (S-) | 1 | 8 | 6 | 15 |
| **Raw total** | **5** | **24** | **20** | **49** |
| Merged duplicates removed | 0 | 0 | 2 | 2 |
| **Final total** | **5** | **24** | **18** | **47** |

Reading the counts: the Electric Cobalt rebuild itself is in good shape
(the solid-cobalt look reads as finished in all 81 renders; the R-095
fixes hold; the R-077 security fixes hold). The problems cluster in four
places: (1) sync trust-boundary and tombstone paths that can lose secrets
or wedge sync (C-M01, C-M02, S-M01, S-S04, C-S01); (2) unvalidated or
unbounded inputs at trust boundaries (S-M01, S-S01, S-S03, S-S07, C-S02,
C-S05); (3) the new bold look's small-text contrast and narrow-width
layout (U-M02, C-S04, U-S02, U-S03, U-S05); (4) small consistency slips
on main screens (U-S01, U-S04, C-S03).

IDs keep the pass prefix: `C-` code & architecture, `U-` UI/UX, `S-`
security. Merged rows keep one primary ID and cite the folded ID; see
"Merged duplicates" below. No finding was dropped silently: anything
judged wrong or already fixed is listed under "Disputed / not findings".

## Must-fix

| ID | Finding | Evidence | Why it matters |
|---|---|---|---|
| C-M01 | Sync reads entity lists through the lenient `loadString`, so an undecryptable store reads as an empty list — the exact failure mode `_loadJsonList`'s own comment says must throw. On Windows with a dead/locked vault, one sync run would (a) push a tombstone for every mirrored row of every entity (the diff step reads "row in mirror but absent locally" as deleted), and (b) on the pull side overwrite each local list with remote-only rows, losing unsynced local rows. This is the R4-S1/C-S11 hazard through a third path: the mirror was fixed with a strict read, the entity lists were not. | `lib/core/sync/sync_repository.dart:563-566` (`_loadJsonList`: `final raw = await backend.loadString(key); if (raw == null \|\| raw.isEmpty) { return []; }`) vs its own doc comment at :555-562; `lib/core/storage/local_store.dart:257-265` (`loadString` catches decrypt failure and returns null). All seven entity loads go through it (`sync_repository.dart:148,181,203,217,242,253,277`). Coordinator re-verified. | Silent mass deletion of synced data (including secret rows) plus loss of unsynced local rows, triggered by a vault failure the code already anticipates elsewhere. Fix: read entity lists with `loadStringStrict` (or an equivalent throwing read), like the mirror. |
| C-M02 | Secret tombstones for credentials and Authenticator accounts delete the vault entry unconditionally, with no last-write-wins check — while the profile-secret tombstone right next to them IS guarded. A stale/older tombstone (redelivery, or a delete that lost LWW) wipes a newer local secret from the vault. The structure row survives with `hasValue: true`, so the next collect tries to read the now-missing secret, `_readClaimedSecret` throws, and the sync run aborts — the secret is gone locally and sync is wedged until the server copy heals it (which requires a run that first fails). | `lib/core/sync/sync_repository_apply.dart:343-347` (`_applyCredentialSecrets` tombstone: `await vault.delete(...)` before any timestamp comparison) and `:842-846` (`_applyAuthenticatorSecrets` tombstone, same shape). Contrast the guarded profile-secret tombstone at `:150-175`, which deletes only when `row.updatedAtMs > localSecretTs`. Coordinator re-verified. | Destroys a live secret on a losing tombstone and then breaks the sync run that would heal it. Fix: apply the same `updatedAtMs > localSecretTs` guard before the vault delete (keeping the deliberate delete-when-row-gone behaviour for the case where the local secret is actually older). |
| S-M01 | Remote sync rows and backup files carry unvalidated TOTP fields: one bad row wedges sync and crashes the Authenticator tab. `_applyAuthenticators` calls `TotpAlgorithm.parse()` on the server-supplied `algorithm` string, which throws `TotpException` for any unknown value, and copies `digits`/`period` from the row with no range check. The throw escapes `applyRemote`, so the engine reports the run failed, never advances the mirror, and retries the same row on every run — sync is permanently wedged until the row is removed server-side, with no in-app recovery. Separately, a row (or a crafted backup file, whose import validates only the secret) with `period: 0` makes `totpCounter` divide by zero (`~/ period`) and makes the countdown computation divide by zero (`nowMs % periodMs`); negative `digits` makes `generateTotp` do `binary % 0`. `_codeFor` catches only `TotpException`, so the `IntegerDivisionByZeroException` propagates out of the build/ticker path and the Authenticator tab crashes on every frame. | OWASP A08 Software and Data Integrity Failures. `lib/core/sync/sync_repository_apply.dart:750-790` (`_applyAuthenticators`; `TotpAlgorithm.parse` at :784, `digits` at :785, `period` at :786, no validation); `lib/features/authenticator/totp.dart:60-74` (`parse` throws), `:162-170` (`totpCounter` `~/ period`, `totpRemainingSeconds` `% period`), `:178-195` (`generateTotp` `binary % 10^digits`); `lib/features/authenticator/authenticator_page.dart:210-222` (`_codeFor` catches only `TotpException`), `:523-527` (`periodMs` / `nowMs % periodMs` / `/ periodMs` unguarded); `lib/features/authenticator/authenticator_backup.dart:250-270` (`AuthenticatorBackupAccount.fromJson` validates the secret only, never `digits`/`period`); `lib/features/authenticator/authenticator_store.dart:200-216` (`importAccounts` validates only the secret before writing). Coordinator re-verified; see Conflicts for the `digits: 0` nuance. | The sync path trusts server data as if it were local data. A single corrupt, stale, or hostile row (compromised account, dashboard edit, or a bug on another device) disables all sync and crashes a daily-use tab. Fix: validation at the trust boundary — treat an unknown algorithm as SHA1 or skip the row, and clamp/reject `digits` to {6, 8} and `period` to 1..86400 in `_applyAuthenticators`, in `AuthenticatorAccount.fromJson` or `generateTotp` (fail closed), and in backup import. |
| U-M01 | QR camera-error screen: the decorative viewfinder frame stays visible over the error content and overlaps it. The frame's bottom edge cuts straight through the "Enter manually" button label, and the message text is wider than the frame, so the frame's vertical edges cross the words ("started." / "secret" in English, the ends of the first line in Persian). The error state renders, but its recovery action looks struck through. | `screen-audit/r096/r096_qrerror_en_light.png`, `screen-audit/r096/r096_qrerror_fa_light.png` | This is the screen the owner sees when the camera fails (the R-069 first-scan crash path). The action that gets him out of it — "Enter manually" — is the element the frame defaces. Fix: hide the viewfinder overlay while the error state is shown (or move the error content clear of it). |
| U-M02 | Dashboard hero secondary text fails WCAG AA contrast. The count pills ("2 Bank Accounts", "4 Other Assets") are white 12 px w600 (`labelMedium`) on white-at-20%-alpha over cobalt: recomputed **3.31:1 in dark** (`#7C81F7` composite on `#5B61F5`) and **4.05:1 in light** (`#6D72E5` on `#494FDF`), both below the 4.5:1 AA bar for normal text. The scope line ("Bank balances and cash, in Toman") is white-at-85% on cobalt: **3.85:1 in dark** (4.87:1 in light, passes). The solid-white hero title/balance/buttons are fine (6.06:1 light / 4.69:1 dark, per D-093). | `screen-audit/r096/dashboard_en_phone_dark.png`, `screen-audit/r096/dashboard_fa_phone_dark.png`, `screen-audit/r096/dashboard_en_phone_light.png` | The Dashboard hero is the first thing on the home screen, in both themes. D-091 records "no documented contrast exception" for this palette, but these two pairs were never pinned — the dark hero is below AA for its small text. Fix: raise the chip fill alpha and/or use solid white for the scope line in dark mode. |

## Should-fix

| ID | Finding | Evidence | Why it matters |
|---|---|---|---|
| C-S01 | A transaction reason can be silently wiped two ways. (1) Local re-apply: `_applyBankSmsLocked` rebuilds the transaction document from scratch (`description: 'Bank SMS'`, no reason) and upserts it by deterministic id, so any re-application of an SMS whose processed mark was lost (e.g. the processed-list save failed) overwrites the owner's reason with ''. (2) Sync merge: document rows are ordered by `createdAtMillis` (the creation wall-clock, not a last-modified time), and `setDocumentReason` does not bump any timestamp — so a copy of the same SMS applied later on another device (later `createdAtMillis`, no reason) overwrites the reasoned copy on pull. | `lib/features/accounting/ledger_store.dart:595-612` (transaction doc rebuilt without `reason`; `isNewTransaction` at :590 only gates the banner, not the upsert); `lib/core/sync/sync_repository_apply.dart:576` (`if (row.updatedAtMs > local.createdAtMillis)` replaces the whole document); `lib/core/sync/sync_repository.dart:242-250` (document row `updatedAtMs: document.createdAtMillis`); `lib/features/accounting/ledger_store.dart:348-360` (`setDocumentReason` changes only `reason`). | The owner types a reason to make the monthly report complete (R-087/R-088); the reason is user data, and it can vanish without any error or trace. Fix: preserve the existing reason on re-apply (carry `documents[index].reason` into the rebuilt doc), and give documents a real last-modified ordering key (or merge `reason` field-wise, newer-reason-wins). |
| C-S02 | Manual transaction ids can collide: the id hashes only `account.id`, the creation millisecond and the amount (`'doc-manual-${_stableHash('${account.id}\|$now\|$amountToman')}'`). Two identical manual entries in the same millisecond — or the same millisecond with a different reason — produce the same id, and `_upsertDocById` silently overwrites the first with the second. The reason is not part of the hash, so a same-ms same-amount entry with a different reason also collides. | `lib/features/accounting/ledger_store.dart:705` (id construction), `:700-703` (`now` is `DateTime.now().millisecondsSinceEpoch`), `:731-741` (`_upsertDocById` replaces on id match). The same-ms tie was already seen in tests (STATUS.md: an R-089 test had to find the manual doc by source instead of position). | One hand-entered transaction silently replaces another. Rare (needs the same millisecond), but the sheet can be submitted twice quickly and the failure mode is silent data loss. Fix: include the reason and a random/counter component in the id, or use a UUID. |
| C-S03 | The forgot-PIN sheet calls `verifyOwner` with no try/catch. `verifyOwner` can throw: `transport.ready` and `currentUserEmail` are awaited outside any try, and `onVerified` is awaited unguarded. A throw leaves `_busy = true` forever (the sheet's buttons stay disabled) with no error shown, on the lock screen — the one place the owner is stuck if it misbehaves. | `lib/core/security/forgot_pin_sheet.dart:139-144` (`final outcome = await widget.recovery.verifyOwner(...)` with no surrounding try; `_saveNewPin` at :175-190 does wrap `setPin` in try/catch, so the pattern is known); `lib/core/security/pin_recovery.dart:78-80` (`await _transport.ready; final current = await _transport.currentUserEmail();`), `:105` (`await onVerified?.call();`). | A transport hiccup during PIN recovery bricks the recovery sheet instead of showing "check the connection". Fix: wrap the call, map a throw to the offline/generic error, and reset `_busy`. |
| C-S04 | The Dashboard chart's stepped bars fail the 3:1 graphics contrast bar the design system itself claims (D-091: "chart bars still clear the 3:1 graphics bar"). Bars are cobalt at alpha 1.0 / 0.7 / 0.5 / 0.35 over the card surface. Recomputed with the WCAG formula: light card (#F2F3FE) — 0.7 = 3.11:1 (passes), 0.5 = 2.17:1, 0.35 = 1.68:1; dark card (#171A26) — 0.7 = 2.46:1, 0.5 = 1.86:1, 0.35 = 1.50:1. The legend dots use the same colours, so the faintest categories are near-invisible in both themes and all but the first are in dark theme. | `lib/features/dashboard/dashboard_page.dart:739-744` (`barColors` with `alpha: 0.7/0.5/0.35`); card background `lib/core/design_system/components/cards.dart:40` (`surfaceContainerLowest`); WCAG recomputation done during this audit. The monthly-report bars are fine (solid primary: 5.49:1 light, 3.69:1 dark on the same cards — `lib/features/accounting/spending_report_page.dart:450-451`). | Chart data is partly unreadable, worst in dark theme, for a chart whose values are otherwise labelled. Fix: step down by a darker cobalt (or solid hues) that keeps ≥3:1 at every step, or use solid primary for all bars like the monthly report. |
| C-S05 | Corrupt-but-parseable list entries are silently dropped, then a later save persists the shortened list. `loadList` and the sync `_loadJsonList` filter with `whereType<Map>()`, discarding non-map elements without any signal; and every `fromJson` coerces missing/wrong-typed fields to defaults (`id: ''`, `amountToman: 0`), so a damaged document becomes an empty-id zero-amount row instead of an error. Multiple damaged docs collapse onto id '' and can overwrite each other by upsert. | `lib/core/storage/local_store.dart:186-192` (`whereType<Map>()` in `loadList`); `lib/core/sync/sync_repository.dart:571-575` (same in `_loadJsonList`); `lib/features/accounting/ledger_store.dart:84-100` (`LedgerDocument.fromJson` defaults). Contrast: unparseable JSON correctly throws `CorruptStoreException` (C-01 fix). | Partial corruption — the more likely real-world shape than a wholly unparseable file — silently deletes entries and can merge damaged rows. Fix: throw on a non-map element (or at least count and surface it), and reject a document with an empty id at load. |
| C-S06 | God files: ten files are over ~680 lines and three over 880, each mixing page UI, sheets/dialogs, and logic. The largest page file also holds its sheet/dialog classes, and the sync apply half is a 910-line part file. | `lib/features/authenticator/authenticator_page.dart:1232` (page + backup/restore sheets + account sheet, `showBackupPasswordSheet` at :855, `showAuthenticatorSheet` at :1013); `lib/core/sync/sync_repository_apply.dart:910`; `lib/features/dashboard/dashboard_page.dart:884`; `lib/features/daftarche/profile_detail_page.dart:864`; `lib/features/accounting/ledger_store.dart:785`; `lib/features/accounting/bank_account_card.dart:707`; `lib/features/accounting/detected_senders_page.dart:700`; `lib/features/daftarche/notebook_store.dart:689`; `lib/core/l10n/app_strings.dart:684`; `lib/features/daftarche/daftarche_page.dart:683`. | Every future change to these screens touches the same large files; review and regression risk grow with size. Fix opportunistically: extract the Authenticator sheets to their own files first (they are self-contained). |
| C-S07 | The sync upsert sends all dirty rows in a single PostgREST call with no chunking and no retry. A first sync after long offline use (hundreds of ledger documents) is one large request; if it fails, the whole run fails and retries the same large request. | `lib/core/sync/supabase_transport.dart:228-240` (`upsert` maps all rows into one `.upsert(..., onConflict: 'user_id, id')`). `fetchAll` at :201-226 does page (500 rows) — the read side is chunked, the write side is not. Related: S-S01 (no timeouts, unbounded fetch). | Large first syncs are the most likely to fail and the least able to recover by retrying identically. Fix: chunk upserts (e.g. 100-200 rows) and continue on per-chunk failure reporting. |
| C-S08 | `loadStringList` silently drops undecryptable entries instead of failing. On Windows with a dead vault, the monitored/ignored sender lists and the pending-reason list silently shrink; `_applySenders` then saves the shortened list back when any remote sender arrives, persisting the loss. | `lib/core/storage/local_store.dart:216-235` (`loadStringList`: per-item try/catch with "Skip the unreadable entry"); `lib/core/sync/sync_repository.dart:302,314` (sender lists read through it); `lib/core/sync/sync_repository_apply.dart` `_applySenders` saves the loaded list when changed. Same lenient-read family as C-M01, but the blast radius is sender/pending lists rather than tombstones. See Conflicts (the security pass disputes this). | A vault failure quietly un-monitors bank senders (SMS stops being detected for them) and drops pending reason banners, with no error anywhere. Fix: surface an unreadable string list as corruption (or keep the dropped entries and re-save them verbatim). |
| C-S09 | Three stale merge leftovers sit in `lib/`: `*.orig` copies of production files that differ from the current files. They are not Dart files so `flutter analyze` never checks them, and a future reader (or a bad merge) can mistake them for the real code. | `lib/features/accounting/ledger_store.dart.orig`, `lib/features/accounting/account_history_page.dart.orig`, `lib/features/dashboard/dashboard_page.dart.orig` — all differ from their `.dart` counterparts (verified by diff). | Dead copies of security-sensitive code (ledger, history) lying next to the live files. Fix: delete the three `.orig` files. |
| C-S10 | Layering inversion: `core/sync` depends on five feature modules (models, stores, vault, TOTP), so core cannot be built, tested or changed independently of the features it is supposed to sit under. The sync engine, repository and controller all import feature files directly. | `lib/core/sync/sync_repository.dart:6-14` (accounting models + ledger store, authenticator models + store + totp, notebook models + store, secret vault); `lib/core/sync/sync_engine.dart:3` (secret vault); `lib/core/sync/sync_controller.dart:6` (secret vault). No `core/*` file imports a feature *widget* — the coupling is to models/stores, not UI. | Documented modular structure (AGENTS.md) is inverted here; a model change in any feature ripples into core sync. Fix (structural, no rush): move the synced models — or narrow sync-facing interfaces for them — into `core/`. |
| C-S11 | Widget-test Windows risk (static scan; suite not run by the code pass — see its header). All widget tests that touch storage use the in-memory `MemoryBackend` (`test/bank_accounts_page_test.dart`, `test/notebook_widget_test.dart`, `test/authenticator_widget_test.dart`, `test/screenshots_test.dart:249,308`, `test/spending_report_page_test.dart:40`, `test/transaction_reason_r088_test.dart`), and the one group that saves through the real `JsonStore` installs the persisting fake vault per D-090 (`test/manual_transaction_r089_test.dart`). The raw `JsonStore()` uses in `test/audit_r077_fixes_test.dart:28,39`, `test/audit_r077_round4_test.dart:50,56`, `test/local_store_encryption_test.dart`, `test/theme_colours_test.dart:297` are unit tests (plain `await`, no `pumpAndSettle`), and the encryption test installs its own persisting vault mock — the 2-second vault bound makes them safe on the Windows runner. No further Windows-only failure mode was found statically. | See file:line evidence in the finding text. | Residual risk is low but unproven until the suite runs on Windows CI after D-093; the coordinator's post-change run (1030/1030 locally) is the verification. Flagged here so the fix round confirms the Windows job explicitly. |
| S-S01 | No timeout on any Supabase transport call, and `fetchAll` accumulates every row in memory with no total cap. `signIn`, `fetchAll` (paged at 500 but looped until a short page, appending everything to one list) and `upsert` await the Supabase client with no timeout, and no caller bounds them. A stalled network leaves a sync run hanging indefinitely (the UI shows "syncing" forever); a compromised or bloated account with very many rows makes the app buffer them all. | OWASP A04/A06. `lib/core/sync/supabase_transport.dart:131-145` (`signIn`, no timeout), `:200-226` (`fetchAll`, `while (true)` paging, unbounded `rows` list), `:228-245` (`upsert`, no timeout, whole dirty set in one call); no `timeout` in `lib/core/sync/sync_controller.dart` or `sync_engine.dart`. Related: C-S07 (unchunked upsert). | Sync is the owner's most anxiety-prone feature; a hang with no timeout and unbounded memory use on a hostile/bloated dataset is a denial-of-service on the app's core promise. Bound each call (e.g. 30 s) and cap total fetched rows per run. |
| S-S02 | `SyncConfig` does not enforce HTTPS. `fromEnvironment` accepts any non-empty URL, and `isConfigured` only checks non-emptiness, so a misconfigured `SUPABASE_URL` with an `http://` scheme would send the anon key, the session tokens, and (since R-070) plaintext secrets over cleartext with no warning. | OWASP A02 Security Misconfiguration. `lib/core/sync/supabase_transport.dart:16-30` (`SyncConfig.fromEnvironment`, `isConfigured`). | One wrong build secret turns the whole sync channel — including the plaintext secret rows — into cleartext. Reject non-`https://` URLs at configuration time. |
| S-S03 | TGJU read has no body-read timeout and decodes UTF-8 per chunk. `_readCappedBody` caps the body at 256 KB (good) but the read itself has no timeout — only the connect and the `close()` carry the 10 s timeout, and the code comment records the missing `Stream.timeout()` as deliberate for the test host. A stalled chunked response hangs the rates load on every Dashboard open. Separately, `utf8.decode(chunk)` is applied to each chunk, so a multi-byte character split across a chunk boundary throws `FormatException` and fails the whole fetch even though the response is valid. | OWASP A04. `lib/features/rates/daily_rates.dart:142-165` (`_readCappedBody`; `utf8.decode(chunk)` at :159; no timeout in the fold), `:172-190` (`_defaultFetcher`; `connectionTimeout` at :173, `request.close().timeout(_timeout)` at :177, body read at :178 with no timeout). | The rates card fetches on every app open (R-065); a hung or spuriously failing fetch degrades the first screen. Decode with a chunk-spanning decoder (`utf8.decoder.bind(stream)` / `ChunkedConversionSink`) and bound the read time without breaking the test host (e.g. timeout on the joined future outside fake async, or a wall-clock guard). |
| S-S04 | Vault deletes are unverified and failures are swallowed, yet sync records the tombstone as applied. `SecretVault.delete` catches everything and returns normally, and the three secret tombstone branches call it and then add the row to `mirrorUpdates` unconditionally. If the vault delete actually fails, the secret stays in secure storage while the mirror (and the server) believe it is gone; with deterministic ids it can resurface if the row is ever re-created. Writes are verified (`_writeSecretVerified`); deletes have no equivalent. | OWASP A06 Insecure Design. `lib/features/daftarche/secret_vault.dart:78-87` (`delete` swallows all errors); `lib/core/sync/sync_repository_apply.dart:165` (profile-secret tombstone), `:343` (credential-secret tombstone), `:842` (authenticator-secret tombstone) — each `await vault.delete(...)` followed by `mirrorUpdates.add(row)` with no read-back check. Related: C-M02 (tombstone LWW guard). | A delete the app believes happened but did not is the mirror image of the verified-write rule the codebase already applies. Verify deletes by reading back (or at least surface the failure so the run does not advance the mirror past an un-deleted secret). |
| S-S05 | An orphaned CVV2 is never deleted when its bank account goes away, and the account id is deterministic so it can resurrect. No caller of `CvvStore.delete` exists anywhere in `lib/`; `_applyAccounts` removes the account row on a tombstone without touching the vault, unlike the credential/authenticator secret tombstones, which explicitly delete the vault entry even when the structure row is already gone. Account ids are `acc-<hash(sender\|clue)>`, so deleting an account and later re-creating the same bank account (same sender and clue) reuses the id and the old CVV2 reappears. Latent today — the app has no in-app bank-account delete — but the tombstone path is live for rows arriving from outside the app. | OWASP A06. `lib/features/accounting/cvv_store.dart:48-51` (`delete` defined, zero callers in `lib/`); `lib/core/sync/sync_repository_apply.dart:474-545` (`_applyAccounts` tombstone branch removes the row, never touches the CVV2 vault); `lib/features/accounting/ledger_store.dart:155-158` (`accountIdForSender`, deterministic id). | A deleted card's CVV2 lingering in the vault and silently reattaching to a re-created account breaks the "delete means gone" expectation the sync tombstone rules exist to enforce. Delete the CVV2 in the account tombstone branch (and in any future account-delete path). |
| S-S06 | The plaintext export (and the encrypted backup) is written to the system temp directory under a predictable name and never deleted. `shareFile` writes the bytes to `${systemTemp}/$fileName` (e.g. `locket-export-20261204.json`, same name for every export made that day) and leaves the file for the OS to clean up, because deleting it immediately could break the receiving app. The export holds bank accounts, ledger history and Notebook structure in plaintext; on Windows `%TEMP%` is readable by any process running as the same user. | OWASP A02. `lib/core/utils/share_file.dart:43-44` (temp write, no cleanup); `lib/features/more/data_export.dart:1-25` (export contents). | The owner explicitly shares the file, but a copy that lingers indefinitely in a shared temp directory outlives that decision. Use a unique (random-suffixed) temp name and delete the temp file after the share sheet returns when the platform has finished reading it, or document the retention as accepted. |
| S-S07 | Backup restore has no file-size cap. The picked file is read fully into memory (`readAsBytes`) and `decryptBackup` then `utf8.decode`s and `jsonDecode`s the whole byte array with no length check, so a large or hostile `.json` file picked by mistake buffers unboundedly before the format check runs. | OWASP A04. `lib/features/authenticator/authenticator_page.dart:393` (`readAsBytes`, no cap); `lib/features/authenticator/authenticator_backup.dart:116-165` (`decryptBackup`, `utf8.decode(bytes)` then `jsonDecode`, no size check). | A backup file is a few KB; refusing files over a small bound (e.g. 1 MB) before decoding costs nothing and closes the trivial memory-exhaustion path. |
| S-S08 | A vault read failure is indistinguishable from "no secret", so a backup silently drops accounts. `SecretVault.read` swallows every error and returns null, and `exportAccounts` skips any account whose secret reads as null — the comment frames it as "left out", with no distinction between "this account genuinely has no readable secret" and "the vault failed". The owner then receives a backup that looks complete but is missing accounts, with no warning. | OWASP A06. `lib/features/daftarche/secret_vault.dart:67-76` (`read` returns null on any error); `lib/features/authenticator/authenticator_store.dart:178-190` (`exportAccounts` skips null secrets silently). | A backup that silently omits accounts is worse than a failed backup: the owner discovers the loss only when restoring. Fail the backup loudly (or warn listing the skipped accounts) when a secret cannot be read, rather than treating unreadable as absent. The same conflation exists in `CvvStore.read` / `AuthenticatorStore.readSecret`, where it only hides a value in the UI. |
| U-S01 | Other Assets rows show the unit twice on every row: the amount already carries its unit ("35,000,000 Toman", "850 USD", "12.5 gram", "0.42 unit") and the row adds the same unit again as a separate label next to the copy button ("Toman", "USD", "gram"). Confirmed in both locales and both themes; the summary card at the top of the same page shows each amount once, so the rows are inconsistent with it. At 320 px the duplicated label steals width and the amount itself truncates ("35,000,000 …" / "…۳۵,۰۰۰,۰۰۰"). | `screen-audit/r096/assets_en_phone_light.png`, `screen-audit/r096/assets_fa_phone_dark.png`, `screen-audit/r096/r096_narrow_assets_en_light.png`, `screen-audit/r096/r096_narrow_assets_fa_dark.png` | "35,000,000 Toman Toman" reads as a bug on a main screen, and on a narrow phone the cash amount — the one number that must never be cut — is the thing that gets cut. Removing the repeated unit label fixes both the duplication and the narrow truncation. |
| U-S02 | Settings theme segmented control wraps badly at 320 px in English: "Dark theme" breaks as "Dark / them / e" — a single "e" alone on the third line — and "Follow system theme" takes three lines. The R-095 fix (F-02, 12 px labels) holds at 390 px but not at 320 px. Persian at 320 px is fine ("تم تیره" one line, "پیروی از تم سیستم" two tidy lines). | `screen-audit/r096/r096_narrow_settings_en_dark.png` (compare `screen-audit/r096/settings_en_phone_light.png` at 390 px, where it holds) | A one-letter orphan line in a settings control looks broken on small phones. The control needs shorter labels, a smaller size at narrow widths, or a vertical layout under ~360 px. |
| U-S03 | Authenticator account email wraps mid-domain at 320 px: "meelad@example.c" on one line and "om" alone on the next, in both locales and both themes. At 390 px it fits on one line. | `screen-audit/r096/r096_narrow_authenticator_fa_light.png`, `screen-audit/r096/r096_narrow_authenticator_en_dark.png` | An email address split inside its own top-level domain reads as corrupted text. The account-name line should ellipsize (`maxLines: 1`, ellipsis) instead of breaking mid-word. |
| U-S04 | Notebook shows "1 credentials" — no singular handling ("1 credential"). English only; the Persian "۱ اعتبارنامه" is correct as-is. | `screen-audit/r096/notebook_en_phone_light.png`, `screen-audit/r096/notebook_en_desktop_light.png` | A grammar slip on a main destination, visible on phone and desktop. One plural-aware string fixes it. |
| U-S05 | Authenticator "Back up" button label wraps with an orphan letter at 320 px in Persian: "پشتیبان‌گیر" on the first line and "ی" alone on the second. The English "Back up" / "Restore" pair fits at 320 px. | `screen-audit/r096/r096_narrow_authenticator_fa_light.png` | Same family as U-S02/U-S03 — a single-letter orphan on a primary action at narrow width. The button needs a shorter label, no-wrap, or a stacked layout at 320 px. |

## Nice-to-have

| ID | Finding | Evidence | Why it matters |
|---|---|---|---|
| C-N01 | Four unused `AppStrings` keys (en and fa maps agree, 313 keys each, no en-only/fa-only drift): `date`, `monthlyReportSubtitle`, `restoreChooseFile`, `restoreNoFileChosen`. | `lib/core/l10n/app_strings.dart` (key census by script: 313 en / 313 fa); no `'<key>'` occurrence outside the strings file for those four. | Dead strings; `restoreChooseFile`/`restoreNoFileChosen` suggest a restore-file UI path that was never wired to a label (restore uses the file picker directly). Remove or wire up. |
| C-N02 | Dead design-system API: `LocketColors.nightSurface` (#171A26, duplicates `surfaceContainerLowest`'s dark value), `LocketColors.cobaltTint` (#F2F3FE, duplicates light `surfaceContainerLowest`), and the `LocketModule` enum (dashboard/accounting/notebook/authenticator/more) are defined and never used anywhere. | `lib/core/design_system/colors.dart:267` (`nightSurface`), `:290` (`cobaltTint`), `:59-66` (`LocketModule`); zero uses outside the definitions. | Two colours with the same value under different names invite divergence; a dead enum suggests an abandoned per-module identity. Remove. |
| C-N03 | PIN hash: `_matchesStored` honours the iteration count parsed from the stored hash with no upper bound (`iterations < 1` is the only check), so a crafted stored value with a huge count would spin `verifyPin` in a CPU loop; and the legacy v1 bare-hash comparison uses `==` instead of the constant-time helper used for v2/v3. (Merged with S-N02 and S-N03.) | OWASP A07. `lib/core/security/pin_lock.dart:120-135` (iteration parse, no max), `:139-141` (`stored == sha256...`), vs `_constantTimeEquals` at :102-112. | Low severity (the stored hash lives in the device's own secure storage, so an attacker who can rewrite it already owns the device), but a cap (e.g. reject > 1,000,000 iterations) is one line, and routing v1 through the same constant-time helper is consistency until v1 hashes are gone. |
| C-N04 | Manual-entry reason is not capped, while the SMS reason path caps at 200 characters — the same field, two rules. A long manual reason flows into the report grouping and the sync payload uncapped. | `lib/features/accounting/ledger_store.dart:348-360` (`setDocumentReason` caps at 200 runes) vs `lib/features/accounting/manual_transaction_sheet.dart:82-94` (trim only, no cap) and `_addManualTransactionLocked` (no cap). | Inconsistent validation on one field; a pasted paragraph becomes a report group label. Apply the same 200 cap in the sheet or the store method. |
| C-N05 | The processed-SMS dedup list grows without bound: every applied/skipped SMS appends a 64-hex-char hash and the whole list is re-saved each time. | `lib/features/accounting/ledger_store.dart:555-580` (`_applyBankSmsLocked` appends the hash in every branch) and `:640-660` (re-save); no cap, no pruning, unlike the pending-reason list which caps at 100 (`:152-157`). | Years of SMS history mean a large list rewritten on every message; a slow but real performance and storage drag. Prune hashes older than the account's `lastSmsDateMillis` window or cap the list. |
| C-N06 | Small model/DTO classes live in a widget file: `AuthenticatorSheetResult` and `PickedBackupFile` are defined in the 1232-line Authenticator page file. | `lib/features/authenticator/authenticator_page.dart:22-70`. | Minor; move with the C-S06 extraction. |
| C-N07 | Realtime: `start()` sets `_started = true` before subscribing, and a subscribe failure (`channelError`/`timedOut`) only emits `offline` — the source stays "started" with no channel until something restarts it. The controller restarts on connectivity regain, so recovery exists, but a failed first subscribe is not retried on its own. | `lib/core/sync/realtime_source.dart:78-108` (`_started = true` before `channel.subscribe`; status switch only emits states). | A transient realtime failure can leave live updates off until the next connectivity change or app restart, with the UI showing "offline" as the only signal. Retry subscribe (or clear `_started`) on `channelError`. |
| C-N08 | `sync_engine.dart` tombstone keys are built by splitting the mirror key on `'|'` (`entry.key.split('|')`); an entity or id containing `'|'` would misparse and the tombstone would be silently skipped. | `lib/core/sync/sync_engine.dart:167-172` (split, `parts.length != 2` → `continue`). | No current entity or id contains `'|'` (ids are hashes/UUIDs, entities are fixed names), so this is latent only. Store the entity/id separately in the mirror entry if the mirror format is ever revised. |
| S-N01 | The sign-up UI is still offered although server-side sign-up is closed (R-081, D-080). The Sync page still has a sign-up mode that calls `signUp`, which the server now rejects; `_authMessage` has no branch for the `signup_disabled` response, so the owner (or anyone trying it) gets the generic "Sign-in failed" message. Fails closed, but the dead path invites confusion. | OWASP A07. `lib/features/sync/sync_page.dart:30,79-80,441-459` (sign-up mode still present); `lib/core/sync/supabase_transport.dart:147-177` (`signUp`), `:196-214` (`_authMessage`, no `signup_disabled` branch). | Remove the sign-up toggle (or keep it with an honest "sign-ups are closed on this project" message) so the UI matches the server. |
| S-N04 | Forgot-PIN offline detection is keyed on an error-message substring. `verifyOwner` decides "offline" by checking whether the auth error message contains "connection"; a network failure worded differently is reported as wrong credentials instead. The app stays locked either way, so this is a messaging accuracy issue, not a bypass. | OWASP A07. `lib/core/security/pin_recovery.dart:100-118` (substring check on `error.message`). | Prefer a typed transport error (or a connectivity check) so offline is reported as offline. |
| S-N05 | `readInbox` loads the whole inbox before truncating to 500. `getInboxSms` returns every message and the loop only then stops at the limit, so a very large inbox is fully materialized first. Bounded by the plugin, but the limit does not bound the load. | OWASP A04. `lib/features/sms/sms_service.dart:59-83` (`readInbox`, `limit: 500` applied after the fetch). | Pass the limit into the plugin query if it supports one, or accept the plugin-level cost explicitly. |
| S-N06 | Stale comment in the re-lock helper contradicts the code. The doc comment says desktop re-locks "only when actually hidden (minimized)", but the code returns true for `hidden` or `inactive` — the S-S12 fix (lock on focus loss). The behaviour is correct; the comment will mislead the next reader. | OWASP A06 (documentation). `lib/core/security/biometric_service.dart:160-177` (comment vs `shouldRelockOnLifecycle` return). | Correct the comment to match the code. |
| U-N01 | PIN setup form sits at the top of the stretched panel, leaving ~45% empty panel below the Save button in both themes. The panel itself reaches the bottom (F-01 holds), but the R-095 re-render note said the form was "centred in the stretched panel" — in these renders it is not. | `screen-audit/r096/pinsetup_en_phone_light.png`, `screen-audit/r096/pinsetup_fa_phone_dark.png` | Reads as unfinished whitespace on the setup screen. One-time screen only, and the empty area is plain surface rather than a bare flood, so this is polish, not a defect. Vertically centring the form in the panel would close it. |
| U-N02 | History rows at 320 px: the "Transaction" title ellipsizes to "Transacti…" and the date wraps to two lines ("2026/10/07" / "12:00"). Nothing is clipped; the row just grows taller. | `screen-audit/r096/r096_narrow_history_en_light.png` | Cosmetic at narrow width only; the amounts stay fully visible. |
| U-N03 | Settings export subtitle truncates with "…" at 320 px in English ("…Notebook structur…") and at 1.3x text scale. The same information is repeated in the warning paragraph directly below it, so nothing is lost. | `screen-audit/r096/r096_narrow_settings_en_dark.png`, `screen-audit/r096/r096_textscale_settings_en_light.png` | Cosmetic; only worth fixing if the subtitle is given more lines. |
| U-N04 | Authenticator backup and restore sheets carry an edit-pencil title icon, though nothing on either sheet is being edited. | `screen-audit/r096/r096_backup_en_light.png`, `screen-audit/r096/r096_restore_fa_light.png` | Wrong-metaphor icon on two sheets; the forgot-PIN sheet shows the right kind of icon (a lock), so this looks like the shared sheet header default leaking through. |
| U-N05 | Dashboard "Assets Count" card subtitle ("Toman · USD · gram · unit") still wraps with "unit" alone on the second line at phone width. Carried over from R-095 (N-01), unchanged. | `screen-audit/r096/dashboard_en_phone_light.png`, `screen-audit/r096/dashboard_en_phone_dark.png` | Cosmetic; shortening the subtitle needs a string decision, so it stays with the owner. |
| U-N06 | Daily rates empty state still shows the trend icon twice (the card header tile and the empty-state illustration). Carried over from R-095 (N-03), unchanged. | `screen-audit/r096/dashboard_fa_phone_light.png`, `screen-audit/r096/dashboard_en_phone_dark.png` | Cosmetic; the normal empty-state pattern, left as-is before. |

## Merged duplicates

The same issue appeared in more than one pass. Each was merged into a single
row citing both passes; no finding was lost.

| Merged row | Sources merged | What was folded |
|---|---|---|
| C-N03 (nice-to-have) | Code C-N03 + Security S-N02 + Security S-N03 | PIN hash iteration count unbounded (S-N02) and the legacy v1 bare-hash comparison not constant-time (S-N03) are one fix in `_matchesStored`: cap the parsed iteration count and route the v1 comparison through `_constantTimeEquals`. |

Related but deliberately kept separate (different defects, cross-referenced):
C-M02 (tombstone LWW guard) vs S-S04 (vault delete verification); C-S07
(unchunked upsert) vs S-S01 (no transport timeouts, unbounded fetch);
C-S04 (Dashboard chart bars graphics contrast) vs U-M02 (hero pill text
contrast); C-S08 (lenient string-list reads) vs the security pass's
disputed note (see Conflicts).

## Conflicts

The passes disagree here. The fix round must resolve each from the code; no
side was picked in this document.

### K1. `loadStringList` dropping undecryptable entries (C-S08)

- Code pass (C-S08, should-fix): the monitored/ignored sender lists and the
  pending-reason list silently shrink on a vault failure, and `_applySenders`
  saves the shortened list back when any remote sender arrives, persisting
  the loss — so the drop is not self-healing.
- Security pass (disputed): Round 4 assessed this as safe for the
  processed-SMS list (deterministic ids make re-apply a no-op) and for
  monitored senders (monitoring pauses until the next save).
- What must be decided from the code: whether `_applySenders` (and the
  pending-list write path) re-saves a list that was shortened by a failed
  decrypt, and whether the processed-SMS list is the only list where the
  Round 4 reasoning holds. The fix round must read `_applySenders` and the
  pending-list save before changing `loadStringList`.

### K2. S-M01 `digits: 0` wording

- Security pass (S-M01): "`digits: 0` (or negative) makes `generateTotp`
  do `binary % 0`".
- Coordinator verification: `10^0 = 1`, so `digits: 0` gives `binary % 1`
  (= 0, then `padLeft(0, '0')` gives `"0"`); it is *negative* digits
  (`10^-1 = 0.1`, `.toInt() = 0`) that divides by zero, and `period: 0`
  that divides by zero in `totpCounter`/`totpRemainingSeconds`. The fix
  (reject anything but 6/8 digits and 1..86400 period at the trust
  boundary) covers both, and the finding stands as written in S-M01
  with this correction noted.

## Owner-decision items

These are not routine code fixes. They need the owner's decision before the
fix round touches them.

| Item | What it needs | Why it is a decision, not a fix |
|---|---|---|
| O-01 — L logo renders as a solid black square | Confirm on the phone whether the lock-screen logo is a black square or the cream square with the dark L; if black, approve the logo-file fix (below) | The fix changes `assets/brand/locket-logo.svg`, which the task forbids changing without the owner's approval. The harness and the phone use the same library and the same file, so the phone almost certainly shows the same black square — but only the owner can confirm. Exact proposed fix (from the UI/UX pass, verified against the SVG): delete the `<defs><style>.cls-1{fill:#fefbed;}.cls-2{fill:#343a40;}</style></defs>` block, and put the fills on the shapes as presentation attributes — `fill="#fefbed"` on the `<rect>`, `fill="#343a40"` on the `<path>` and on the `<circle>` — removing the `class` attributes. Nothing else changes (same `viewBox`, same geometry, same `rx`, same title and group ids). |
| U-N05 — "Assets Count" subtitle shortening | A string decision: shorten "Toman · USD · gram · unit" so "unit" does not orphan | Shortening user-facing text needs the owner's say-so; the subtitle is otherwise correct. |

## Disputed / not findings

- **Gradient (cobalt-to-pink) contrast:** the dark gradient end (#FF4D6D,
  white text 3.21:1) fails 4.5:1 and the file comment "the gradient is never
  used behind text" contradicts the hero component ("content on the gradient
  is always white"). NOT reported as a finding: D-093 replaces the gradient
  with solid cobalt, which supersedes it. (White on solid cobalt is 6.06:1
  light / 4.69:1 dark — verified.)
- **Forgot-PIN "any account with synced rows" residual:** when no session
  exists, any account owning ≥1 synced row can prove ownership. This is the
  D-081 design, not a bug: with self-registration closed (R-081) and a
  single-owner project, the only such account is the owner's. No change
  proposed.
- **PIN KDF is a chained HMAC, not PBKDF2:** `PinLock._derive` chains
  HMAC-SHA-256 100,000 times rather than the PBKDF2 construction the backup
  uses. It is salted, iterated and constant-time compared, and the
  5-attempt lockout plus the hardware vault are the real protections for a
  4-6 digit PIN (documented in the file). Not a finding; only the uncapped
  iteration parse is noted (C-N03).
- **`core/widgets` vs Design System:** not a duplicate layer.
  `EditBottomSheet` (`lib/core/widgets/edit_sheet.dart`) is the shared
  implementation the Design System's `showEditSheet` delegates to, and
  `PageHeader` vs `LocketSectionHeader` are different components (page title
  vs section title). The two files in `core/widgets/` are thin shared
  widgets, not a rival system.
- **Sync importing feature code:** reported as C-S10 (layering), not as a
  correctness issue — no wrong behaviour follows from it.
- **Dashboard chart bars at alpha 0.35/0.5 in light theme:** reported as
  C-S04 (graphics contrast), not as a data error — the values are also
  labelled in text above each bar.
- **Realtime echo/duplicate guard, tombstone tie-keeps-local, sender
  tombstone LWW absence:** the echo guard and tie rule were verified in the
  engine and apply code; sender rows carry no timestamps by design, so their
  tombstones cannot do LWW — noted as a known limitation of the sender
  model, not raised as a separate finding beyond C-S08's list-shrink path.
- **`SyncRow.fromDbJson` maps an unparseable `updated_at` to 0:** checked,
  safe direction (the row is treated as oldest, so a local newer edit wins).
- **`SecretVault.read` returning null on error in UI paths (CVV2,
  Authenticator codes)** only hides a value; the backup silent-drop is the
  real issue and is reported as S-S08.
- **`_restoreSession` discarding a corrupt stored session:** safe — the
  owner signs in again.
- **The `another_telephony` background handler** writes only sender and
  date to SharedPreferences — no message body, no ledger write; the
  foreground re-scan is the reliable path.
- **`TotpAlgorithm.parse` throwing on an unknown algorithm in local
  `fromJson` / backup paths** fails closed (whole import refused, page
  shows an error); only the sync-apply path turns it into a wedged run,
  reported as S-M01.
- **The Authenticator countdown ring recomputes from `account.period`
  each tick;** the same unvalidated period is the S-M01 crash vector, not a
  separate finding.
- **No `usesCleartextTraffic`, no `badCertificateCallback`, no `http://`
  URL in the app code;** the only `http://` string in the manifest is the
  Android XML namespace.
- **The R-077 Round 4 note that the Authenticator ticker rebuilds the whole
  page every 200 ms** is a performance/doc matter, not a security finding.
- **Bank name in Persian in English-mode renders (first UI/UX run):**
  harness seed artifact, not an app bug — fixed in the harness (seeds now
  store `"Mellat"` / `"Tejarat"`, the values the real app stores).
- **Sync page shows only the "not configured" banner:** harness limitation
  (no Supabase in the test environment), not an app finding (R-095 N-04).
- **Detected Senders shows the Windows empty state:** harness limitation
  (the test host is not Android), not an app finding.
- **Monthly-report chart time axis runs left-to-right in Persian mode
  (day 1 at the left):** by design — the painted bars are not mirrored and
  the labels sit under their own bars in both locales (the R-095 F-03 fix).
  Consistent, not a defect.
- **Persian digit groups render with wide gaps around the commas in the
  w800 hero numerals:** Vazirmatn rendering, same as R-095 ("Persian digits
  render correctly"); the numbers are correct and readable, not a finding.
- **Disabled "Unlock" button is grey-on-grey:** disabled state, exempt
  from contrast requirements.
- **Pager reads "۲/۱" in Persian mode:** correct RTL reading
  (right-to-left it is 1/2), not a defect.
- **FLAG_SECURE removal (R-084) is intentional:** not a finding.
- **O-02 (FAB black ring):** harness artifact (test rasterizer drawing FAB
  elevation as a solid outline), no action.

## Verified holding (prior fixes confirmed still good)

- **R-077 Round 2/4 fixes:** C-01 (corrupt JSON in feature stores throws),
  C-02 (preset remove error handling), C-03 (schema.sql secrets wording),
  C-S11 (corrupt sync mirror fails the run), R4-S1 (strict mirror read),
  R4-S2 (clipboard read-before-clear), R4-S3 (SMS scan guards) — all hold.
  Security: PIN hash v3 100k + legacy upgrade, Windows AES-256-GCM,
  clipboard auto-clear with read-before-clear, allowBackup=false,
  BIOMETRIC_STRONG, TGJU 256 KB cap, SMS whole-sender digit match +
  exact-match gate + scan guards, tombstone/LWW + corrupt/unreadable-mirror
  abort, secret read-back verification, structure-first delete ordering,
  re-mask on deactivate, `clearPin` deleted, SHA-pinned actions +
  obfuscation, TOTP period cap, export with no secrets, backup format
  exactly `{version, salt_b64, iv_b64, ciphertext_b64}` with password never
  stored. S-S5/S-S7 hold partially as documented (D-064 CryptoObject
  deferred, D-061 DPAPI user-scope).
- **R-070 secrets sync:** per-secret timestamps hold; structure edits do
  not reset them; an unreadable claimed secret aborts the run instead of
  tombstoning.
- **R-087 monthly report:** only `'transaction'` docs count;
  opening/adjustment excluded; `daysInMonth` handles month/year rollover
  and leap years; reason groups sort by |net| with a reason tiebreak;
  daily chart counts money-out only, sized to the month's day count.
- **R-088 pending list device-local, never synced:** `SyncRepository`
  never reads `pending_transaction_reasons`; the list is a plain id list
  capped at 100, resolved at display time, only SMS transactions enqueue.
- **R-090 export contains no secret values:** holds by construction — the
  builder only receives structure models; `BankAccount` has no CVV2 field;
  `toJson` shapes carry only `hasPassword`/`hasValue` flags.
- **R-091 backup crypto:** PBKDF2-HMAC-SHA256, 100,000 iterations, random
  16-byte salt, 32-byte key, AES-256-GCM with random 12-byte IV, version-1
  envelope; wrong password fails the GCM tag; import is all-or-nothing
  with pre-write secret validation and rollback; merge by id.
- **R-082 forgot-PIN (no bypass):** fresh password sign-in is the only
  proof; the restored session alone is never accepted; email is bound to
  the existing session when one exists and an account with no synced rows
  is refused and signed out again; no offline recovery by design.
- **R-062 SMS exact-match gating:** digit-only keywords must equal the
  whole sender; bank detection needs a transaction keyword plus
  sender/body/header match; OTP/ad messages are gated before the
  transaction gate.
- **R-095 fixes F-01–F-05:** all verified holding at 390 px in the new
  renders (panels fill to the bottom, Settings theme labels, chart labels
  1/8/15/22/31 in both locales with no overlap, centred bank card). F-02
  regresses at 320 px in English — see U-S02.
- **Solid-cobalt look (D-093):** confirmed finished in all 81 renders —
  Dashboard hero, bank cards, lock/PIN floods, Sync and Settings heroes
  are solid cobalt with white on-accent text; no bare, banded, or
  half-filled areas anywhere. The bank card keeps the R-085 layout exactly.
- **Design-system contrast (non-gradient pairs):** white on light cobalt
  6.06:1, white on dark cobalt 4.69:1, dark `primaryText` #A5A9FF 9.13:1 on
  background / 8.02:1 on card, light warning/error containers 6.19:1 /
  5.11:1, all semantic pairs ≥4.5:1, solid spending-report bars 5.49:1 /
  3.69:1. No raw `Theme.of(context).colorScheme` use outside the design
  system. (Hero pill/scope pairs are the exception — see U-M02; Dashboard
  chart stepped bars are the exception — see C-S04.)
- **Sync transport error mapping:** auth failures map to
  `SyncAuthException` with message-keyed user text, network/storage
  failures to `SyncTransportException`/`SyncLocalException`; the engine
  maps each to a distinct `errorKey`. Realtime DELETEs without an entity
  fall back to a full sync instead of guessing.
- **Lockout state:** NOT verified visually — the harness has no render for
  the lockout state (5 wrong PINs). Coverage gap, not a finding.

## Standing owner-accepted risks (recorded, not re-reported)

- Plaintext secret sync (S-M1, R-070, D-045, D-062): Authenticator secrets,
  Notebook passwords and credential values sync to Supabase as plaintext
  `*_secret` rows, protected only by RLS. The owner explicitly chose exact
  sync over a passphrase on 2026-12-03 and the E2E-passphrase option was
  decided "not needed". Recorded, not re-reported as a fix.
- No `FLAG_SECURE` (R-084, D-083): the owner asked for it removed so he can
  take screenshots; recents thumbnails and screen capture can show bank
  cards, CVV2, Notebook secrets and live TOTP codes. All other R-077
  measures stay.
- CVV2 shown in full with no auto-hide (R-063, D-040; S-S8, D-062):
  owner-chosen; no mask, no eye toggle, held in card widget state for the
  card's lifetime.
- PIN: 4-digit minimum still allowed and the KDF is 100,000 iterations of
  a custom iterated HMAC rather than OWASP's 600,000-iteration PBKDF2
  guidance. Documented in `pin_lock.dart:30-46` with measured timings
  (600k ≈ 3 s per unlock in this app's Dart HMAC); the real protection is
  the hardware Keystore holding the hash plus the 5-attempt lockout.
- Windows DPAPI user-scope (D-061) plus the plaintext save fallback when
  the vault is unavailable (D-072): any process as the same Windows user
  can decrypt the vault file, and a dead vault silently saves plaintext
  until it recovers.
- SMS sender spoofing residual (S-S4): SMS identity is unauthenticated;
  the exact-match confirmed-sender gate and owner confirmation are the
  only defences, and neither can distinguish a real bank short code from
  a spoofed one.
- Biometric CryptoObject binding deferred (D-064): success is a boolean
  from the platform channel, not a key release; implementing it untested
  risks breaking the owner's working fingerprint unlock.
- Live two-account RLS probe never run (owner to do it himself); no live
  pentest / Strix (R-083 cancelled by the owner).

## Counts

- Must-fix: **5** (C-M01, C-M02, S-M01, U-M01, U-M02)
- Should-fix: **24** (C-S01 – C-S11, S-S01 – S-S08, U-S01 – U-S05)
- Nice-to-have: **18** (C-N01, C-N02, C-N03 merged, C-N04 – C-N08, S-N01,
  S-N04 – S-N06, U-N01 – U-N06)
- **Total new findings: 47**
- Renders inspected: **81** (49 baseline + 32 new R-096)
- Per-pass reports: `~/workspace/goals/locket/audit-r096/code-pass.md`,
  `security-pass.md`, `uiux-pass.md` (scratch, not in the repo)
- Next: Round 2 — fix ALL 47 findings in production code (owner-decision
  items O-01 and U-N05 excepted), with tests where the fix is behavioural;
  then Round 3 — re-audit to zero open.
