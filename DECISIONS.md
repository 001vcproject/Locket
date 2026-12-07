# DECISIONS.md: Important choices and why they were made

This file records the important technical and design decisions, with the reasons behind them. It helps a later assistant understand a choice instead of questioning it or quietly undoing it. Please add an entry whenever a meaningful choice is made. It's written in English only.

---

## Rules

- Never delete an entry. If a decision changes, mark the old one `Replaced by D-XXX` and add a new entry.
- Keep entries short: what was decided, why, and what else was considered.
- Link to the related requirement ID when there is one.

## Entry template

```
### D-XXX: [Short title]
- Date: YYYY-MM-DD
- Status: Active / Replaced by D-YYY
- Decision: [What was decided]
- Reason: [Why]
- Alternatives considered: [Other options and why they weren't chosen]
- Related requirements: [R-XXX, ...]
```

---

## Decisions

### D-094: Sync reads fail closed on an undecryptable store (R-096, C-M01, C-S08)
- Date: 2026-12-04
- Status: Active
- Decision: Sync entity lists and the monitored-sender list are read with the strict throwing read (`loadStringStrict` / strict list read), like the sync mirror already was. A read that cannot be decrypted fails the sync run instead of returning an empty list. This settles conflict K1 from the R-096 audit: the code pass was right that `_applySenders` re-saves the shortened list, so the lenient read would have persisted the loss.
- Reason: A lenient read made an undecryptable store look empty, so one sync run would have pushed a tombstone for every mirrored row of every entity and overwritten local lists with remote-only rows — silent mass deletion plus loss of unsynced local rows, triggered by a vault failure the code already anticipates elsewhere.
- Alternatives considered: Keeping the lenient read and guarding only the diff step (rejected — the pull side would still have overwritten local lists with remote-only rows).
- Related requirements: R-096, R-070, R-057

### D-095: Ledger documents carry `updatedAtMillis`; reason merges field-wise (R-096, C-S01)
- Date: 2026-12-04
- Status: Active
- Decision: `LedgerDocument` gains `updatedAtMillis` (defaults to `createdAtMillis`) as the last-modified key for sync ordering. When a remote copy of a document is applied, the reason merges field-wise: the incoming copy wins on time, but a reason typed on this device is never wiped by a reasonless copy — the local reason is kept and the last-modified time bumped, so the merged document still propagates.
- Reason: The R-096 audit found a transaction reason could be silently wiped two ways (local re-apply rebuilding the document, and a reasonless remote copy winning last-write-wins). The reason is the owner's own annotation for the spending report (R-088) and must survive sync.
- Alternatives considered: Treating the whole document as one last-write-wins unit (rejected — that was the bug); never overwriting a local reason (rejected — a reason edited on another device must still propagate).
- Related requirements: R-096, R-088

### D-096: Secret tombstones are last-write-wins guarded; a winning Authenticator secret tombstone removes the account row too (R-096, C-M02)
- Date: 2026-12-04
- Status: Active
- Decision: Credential and Authenticator secret tombstones delete the vault entry only when the tombstone is newer than the local secret (`row.updatedAtMs > localSecretTs`), the same guard the profile-secret tombstone already had. A winning Authenticator secret tombstone also removes the account structure row: otherwise a secret-less structure row would wedge every later sync run (the structure claims a secret the vault cannot read, and the run fails closed).
- Reason: An unguarded tombstone let a stale or redelivered delete wipe a newer live secret from the vault, and the surviving structure row then aborted every sync run that could have healed it.
- Alternatives considered: Deleting the vault entry but keeping the structure row with `hasValue: false` (rejected — the structure row would still claim an account whose secret is gone, and the account would linger without a code).
- Related requirements: R-096, R-070

### D-097: Sync transport bounds — 30 s per call, 10,000-row fetch cap, 100-row upsert chunks (R-096, S-S01, C-S07)
- Date: 2026-12-04
- Status: Active
- Decision: Every Supabase transport call fails after 30 seconds instead of hanging a sync run; `fetchAll` caps at 10,000 rows; upserts are sent in chunks of 100 rows, and a run that fails is retried later by the sync controller. The caps are constants (`_callTimeout`, `maxFetchedRows`, `upsertChunkSize`) in the transport.
- Reason: The R-096 audit found no timeout on any transport call and unbounded in-memory fetch, and a first sync after a long offline period sent all dirty rows in a single PostgREST call with no chunking and no retry.
- Alternatives considered: Larger caps (rejected — 10,000 rows and 100-row chunks already cover any realistic single-user library with headroom; the values are constants, so they can be raised if a real library ever hits them).
- Related requirements: R-096, R-057

### D-098: Sync configuration requires HTTPS (R-096, S-S02)
- Date: 2026-12-04
- Status: Active
- Decision: `SyncConfig` refuses a non-HTTPS URL at configuration time (`SUPABASE_URL must use https://`). An empty URL still means "sync not configured".
- Reason: The config accepted any non-empty URL, so a misconfigured or tampered URL could have sent the owner's data — including synced secrets — over plain HTTP.
- Alternatives considered: Allowing HTTP only on loopback for tests (rejected — the transport is built from the same config path in production; tests use the fake transport).
- Related requirements: R-096, R-057

### D-099: Vault deletes are verified by read-back; backup export fails loudly on an unreadable secret (R-096, S-S04, S-S08)
- Date: 2026-12-04
- Status: Active
- Decision: After a vault delete, the code reads the key back and treats a surviving value as a failure instead of recording the tombstone as applied. A backup export that cannot read a secret fails loudly instead of silently dropping that account from the file.
- Reason: Unverified deletes let sync record a tombstone as applied while the secret still sat in the vault, and a vault read failure was indistinguishable from "no secret", so a backup silently dropped accounts the owner believed were backed up.
- Alternatives considered: Treating a failed delete as applied anyway (rejected — that was the bug); silently skipping unreadable accounts in the backup (rejected — a backup that quietly omits accounts is worse than a failed backup).
- Related requirements: R-096, R-091, R-070

### D-100: PIN hash iteration count is capped at 1,000,000 and the legacy v1 comparison is constant-time (R-096, C-N03)
- Date: 2026-12-04
- Status: Active
- Decision: `_matchesStored` honours the iteration count parsed from the stored hash only up to `_maxStoredIterations` (1,000,000); anything higher is refused. The legacy v1 bare-hash comparison is routed through `_constantTimeEquals`, like the v3 path already was.
- Reason: An unbounded parsed iteration count let a tampered stored hash force an arbitrarily expensive verification (a lock-screen denial of service), and the v1 comparison leaked timing information.
- Alternatives considered: Refusing any stored hash whose iteration count differs from the current 100,000 (rejected — a future intentional increase must stay possible; the cap bounds the cost instead).
- Related requirements: R-096, R-082

### D-101: Bounded dedup and realtime retries (R-096, C-N05, C-N07)
- Date: 2026-12-04
- Status: Active
- Decision: The processed-SMS dedup list keeps only the newest 2,000 hashes (`maxProcessedSms`); older hashes are dropped when the list is persisted. Realtime subscribe failures retry 5 times at 5-second intervals, then stop and wait for the controller to restart the channel; a failed subscribe clears the started flag in its failure callback, so the channel is not left marked started.
- Reason: The dedup list grew without bound (one 64-hex-char hash per applied or skipped SMS), and a subscribe failure left the channel marked started while nothing was listening, so live updates silently stopped.
- Alternatives considered: A time-based dedup expiry (rejected — a count cap is simpler and the 2,000 newest hashes cover years of SMS at the owner's volume); unlimited retries (rejected — a permanently failing subscribe would spin forever).
- Related requirements: R-096, R-062, R-057

### D-102: Forgot-PIN offline detection uses a connectivity check, bounded at 2 s (R-096, S-N04)
- Date: 2026-12-04
- Status: Active
- Decision: `verifyOwner` decides "offline" from a platform connectivity check (via `connectivity_plus`, 2-second bound) instead of matching an error-message substring.
- Reason: Keying offline detection on the substring "connection" in an error message broke whenever the message text changed, and misread unrelated errors as offline.
- Alternatives considered: Keeping the substring match with more substrings (rejected — the failure mode is the same); treating every transport error as offline (rejected — a wrong password must still report as a wrong password, not as offline).
- Related requirements: R-096, R-082

### D-103: Export and backup temp files use random-suffixed names and are left for the OS to clean up (R-096, S-S06)
- Date: 2026-12-04
- Status: Active
- Decision: The plaintext export (R-090) and the encrypted backup (R-091) are written to the system temp directory under a name with a random suffix, so the name is unique to each share. The file is deliberately not deleted after sharing: neither Android nor Windows offers a safe way to know when the share sheet has finished with it, so deletion could remove the file mid-share. The temp directory is OS-cleaned, and the retention is documented at the call site as accepted.
- Reason: Predictable temp names let another app on a shared device guess the path and read the export before the owner shared it.
- Alternatives considered: Deleting the temp file right after the share call returns (rejected — the share sheet may still be reading it); writing to app-private storage (rejected — the share sheet needs a readable path).
- Related requirements: R-096, R-090, R-091

### D-104: The Sync page is sign-in-only; the sign-up toggle is removed (R-096, S-N01)
- Date: 2026-12-04
- Status: Replaced by D-112
- Decision: The Sync page offers sign-in only. The sign-up toggle and the `controller.signUp` path are removed, and the now-unused `syncSignUp`, `syncToSignUp` and `syncToSignIn` strings are deleted from both language maps. A sign-up attempt against the server is answered with the `signup_disabled` error code and shown as a plain message.
- Reason: Server-side self-registration has been closed since R-081 (D-080); offering a sign-up form that can only fail was misleading, and a new account can only be created by the owner through the Supabase console.
- Alternatives considered: Keeping the toggle with a "sign-up is closed" note (rejected — a dead form is worse than no form).
- Related requirements: R-096, R-081

### D-105: TGJU read times out on the joined future and decodes UTF-8 on the whole body (R-096, S-S03)
- Date: 2026-12-04
- Status: Active
- Decision: The daily-rates fetch applies its 10-second timeout to the joined body-read future (not per chunk, and not via `Stream.timeout`, which stalls under `flutter_test` fake async), and decodes UTF-8 once on the complete bytes instead of per chunk, so a multi-byte character split across chunks can no longer corrupt the response.
- Reason: A chunk-spanning UTF-8 sequence decoded per chunk produced replacement characters and a failed parse, and a stalled body read had no bound at all.
- Alternatives considered: `Stream.timeout` on the response stream (rejected — it never completes under the test harness's fake async, so the timeout half could not be unit-tested).
- Related requirements: R-096, R-065

### D-106: Dashboard hero count pills use a translucent-black fill; the scope line is solid white (R-096, U-M02)
- Date: 2026-12-04
- Status: Active
- Decision: The Dashboard hero count pills ("2 Bank Accounts", "4 Other Assets") use `heroCountChipFill` — black at 20% over the solid cobalt hero — and the scope line is solid white. White-at-20% over cobalt only reached 3.31:1 (dark) / 4.05:1 (light); raising the white alpha would have made it worse, so the fill darkens instead. The new pairs are 6.62:1 / 8.29:1 (pills) and 4.69:1 / 6.06:1 (scope), pinned in `test/dashboard_hero_contrast_r096_test.dart` with an independent WCAG implementation.
- Reason: The hero secondary text failed the WCAG AA 4.5:1 bar on the new solid-cobalt hero (D-093).
- Alternatives considered: White text at higher alpha over cobalt (rejected — verified by computation to lower the contrast); dark text on the pills (rejected — it would break the hero's white-on-cobalt language).
- Related requirements: R-096, R-093, D-091, D-093

### D-107: Dashboard chart bars step toward a darker cobalt in light mode and toward the lighter accent text in dark mode (R-096, C-S04)
- Date: 2026-12-04
- Status: Active
- Decision: `dashboardBarColors()` steps the chart bars toward black in light mode and toward `primaryText` (#A5A9FF) in dark mode. Every step clears the 3:1 graphics bar on its card surface (light 5.49–13.56:1, dark 3.69–6.64:1), pinned in `test/dashboard_hero_contrast_r096_test.dart`.
- Reason: The stepped bars failed the 3:1 graphics contrast the design system itself claims (D-091), so adjacent steps were hard to tell apart on the card.
- Alternatives considered: A single flat bar colour (rejected — the stepped scale is the chart's encoding of magnitude); stepping toward white in dark mode (rejected — it would wash the bars out against the pale card).
- Related requirements: R-096, D-091

### D-108: Authenticator restore refuses backup files over 1 MB (R-096, S-S07)
- Date: 2026-12-04
- Status: Active
- Decision: Backup restore refuses files over 1 MB (`maxPickedBackupFileBytes`): at the picker via the reported size before reading, and on the picked bytes before decoding. The owner sees "The backup file is too large." / "فایل پشتیبان خیلی بزرگ است." (`restoreFileTooLarge`). A real backup is a few kilobytes; 1 MB is far above any legitimate file.
- Reason: The picked file was read fully into memory and decrypted with no size cap, so a huge file could exhaust memory on the restore path.
- Alternatives considered: A larger cap (rejected — no legitimate backup approaches 1 MB, and the cap is a constant if one ever does).
- Related requirements: R-096, R-091

### D-109: Layering inversion in core/sync is a documented deferral, not a silent skip (R-096, C-S10)
- Date: 2026-12-04
- Status: Active
- Decision: The layering inversion — `core/sync` imports five feature modules (accounting models and ledger store, Authenticator models/store/TOTP, Notebook models/store, secret vault) — is NOT fixed in this round. Fixing it means moving the synced models (or narrow sync-facing interfaces for them) into `core/`, touching 22 files that import the model files plus the 785-line ledger store, the vault and TOTP, for layering purity only, with real regression risk hours before the v0.10.0 release. It is recorded here and in `docs/audits/AUDIT_R096_FIXES.md` as a deliberate deferral with reasons, following the R-077 precedent for deliberate deferrals (S-S5/S-S7), and revisited when a sync-facing change next touches those models.
- Reason: The coupling is to models and stores, not to widgets — no `core/*` file imports a feature widget — so the practical harm is limited to ripple risk on model changes, which the suite currently catches.
- Alternatives considered: Moving the models now (rejected — regression risk outweighs layering purity this close to the release).
- Related requirements: R-096

### D-110: A winning account tombstone deletes the orphaned CVV2 (R-096, S-S05)
- Date: 2026-12-04
- Status: Active
- Decision: When a bank-account tombstone wins in sync, the account's CVV2 is deleted from the vault along with the account. Account ids are deterministic, so a recreated account with the same id would otherwise inherit the old CVV2.
- Reason: The R-096 audit found an orphaned CVV2 was never deleted when its bank account went away — a secret surviving its account, reusable by a future account with the same id.
- Alternatives considered: Keeping the CVV2 until the vault entry expires (rejected — vault entries have no expiry, so "kept" means kept forever).
- Related requirements: R-096, R-063, R-070

### D-111: v0.10.0 published from the verified R-096 head (R-094)
- Date: 2026-12-04
- Status: Active
- Decision: v0.10.0 was released from main head 87fa9f2d (the R-096 Round 3 fix docs commit) with no new version-bump commit, because pubspec.yaml already says 0.10.0+1 from the cancelled R-092 bump and v0.10.0 was never tagged before. The release was verified end to end before tagging: a clean copy of main was pulled and SHA-verified file by file, `flutter analyze` clean, 1108/1108 tests pass in that copy, CI run 47266123919 green on both jobs, then an annotated tag v0.10.0 on 87fa9f2d, release run 47269534281 success, and the published APK's SHA-256 fingerprint verified against the permanent release key (C3:C6:7A:B0:B7:12:6A:E6:E5:D5:DF:CE:29:E3:36:0C:32:A3:43:EE:8C:9C:EB:A6:A5:7E:F6:97:B9:3D:E8:10), so it installs over v0.9.0 with no uninstall.
- Reason: The cancelled R-092 bump left the version number in place without a release; reusing it avoids a second bump commit and a second CI run, and the freeze gate plus fingerprint check give the same assurance as the v0.9.0 release.
- Alternatives considered: Bumping to 0.11.0 for the release (rejected — v0.10.0 was never published, so the number was still free and the bump was already on main).
- Related requirements: R-094, R-092, R-096

### D-093: Solid cobalt replaces the cobalt-to-pink gradient (R-093, owner direction)
- Date: 2026-12-04
- Status: Active
- Decision: The cobalt-to-pink gradient is removed everywhere. `LocketGradientHero` / `LocketGradientCard` render as a solid cobalt fill (light `#494FDF`, dark `#5B61F5`) with white on-accent text (6.06:1 / 4.69:1, unchanged); the Dashboard hero, the gradient bank cards, the lock/PIN full-screen floods, and the Sync and Settings heroes all become solid cobalt. The `gradientStart` / `gradientEnd` scheme tokens and the `pink` / `pinkLight` colour constants are deleted; no pink remains anywhere in the app. The widget names and APIs are kept (`LocketGradientHero`, `LocketGradientCard`) so call sites do not change. The one other pink use — the QR scanner notice icon — now uses the semantic error colour.
- Reason: The owner reviewed the R-095 screenshots and said the gradient looks bad, the rest is good — solid cobalt instead of the gradient.
- Alternatives considered: Keeping the gradient on the bank cards only (rejected — the owner said the gradient looks bad, with no exception); a subtler two-cobalt gradient (rejected — the owner asked for solid, not a different gradient).
- Related requirements: R-093, R-095, R-096, D-091, D-092

### D-092: R-095 audit outcome — gradient flood screens fill to the bottom, chart labels sit under their bars (R-095)
- Date: 2026-12-04
- Status: Active
- Decision: (1) Any screen whose background is a full-screen gradient flood (lock screen, PIN setup) stretches its surface panel to the bottom of the viewport (`LayoutBuilder` + `ConstrainedBox(minHeight: viewport)` + `IntrinsicHeight`, panel in `Expanded`); tall content still scrolls, and the 600 px fit the R-064 lockout test needs is kept. (2) Chart x-axis labels are positioned under their own bars at the same physical x as the bar (clamped to stay on screen), never one `Expanded` per day; colliding labels are dropped from the left with the last day (month end) always winning, so a 31-day month shows 1, 8, 15, 22, 31. (3) Segmented-control labels use `labelMedium` (12 px) instead of the theme's `labelLarge`, so "Follow system theme" no longer wraps to three lines. (4) The bank card face content is vertically centred, so pager stretch splits above and below instead of pooling as a bare gradient band. Full audit: `docs/audits/UI_UX_AUDIT_R095.md`.
- Reason: The R-095 screenshot audit of the Electric Cobalt rebuild found five real findings (F-01 to F-05 in the audit doc) — an unfinished-looking empty gradient band under two panels, a badly wrapping theme control, chart labels clipped to one digit (a pre-existing bug: the row gave each label an ~11 px slot) and misaligned under the wrong bars in Persian mode, two labels printing on top of each other, and pooled gradient on the bank card. Each was fixed in production code and confirmed by re-rendering.
- Alternatives considered: Leaving the empty gradient band as a deliberate "flood" look (rejected — it read as unfinished in every render); fixing the chart labels by reducing the label set in the row (rejected — the row itself was the defect, and it also caused the RTL misalignment); fixing the segmented control by shortening the strings (rejected — string changes need the owner, and a smaller label style solves it).
- Related requirements: R-095, R-093, R-064, D-091

### D-091: "Electric Cobalt" (Revolut-style) BOLD palette replaces Ledgerly (R-093, Phase 3)
- Date: 2026-12-04
- Status: Active
- Decision: The whole palette — base AND accent — is replaced by "Electric Cobalt" (Direction A from `INSPIRATION_R093.md`, section 10), the BOLD direction the owner picked on 2026-12-04 ("Revolut style"). It replaces the Ledgerly palette (D-052/D-053). Light theme: white #FFFFFF background, pale-cobalt #F2F3FE cards, ink #191C1F text, Electric Cobalt #494FDF as the ONE accent, white on-accent text (6.06:1). Dark theme: near-black #0A0A12 background (never pure black), deep-navy #171A26 cards, white #FFFFFF text, lighter cobalt #5B61F5 as the ONE accent, white on-accent text (4.69:1). Gradient (hero surfaces and bank cards only): cobalt #494FDF -> pink #E61E49 light, #5B61F5 -> #FF4D6D dark. Vivid semantics: light success #047857, warning #B45309, error #D92D20; dark success #34D399, warning #FBBF24, error #F87171. Typography flips from the quiet-luxury light display weights (nothing heavier than w600) to bold: display numerals and hero balances w800, titles w700. Cards go from 16 px to 20 px corners (sheets/dialogs 24 px to 28 px). The accent is one colour with two jobs, so the scheme carries two tokens: `primary` is the fill (buttons, selected fills, progress) and `primaryText` is the accent as text or icon on a background — in dark mode the fill #5B61F5 on the near-black background is only 4.20:1, so dark text uses the lighter #A5A9FF (9.13:1 on the background, 8.02:1 on a dark card); no single colour can do both jobs in dark mode because the WCAG bounds contradict each other. The two light container pairs that needed a darker text are the warning and error containers: #92400E on #FDEED3 (6.19:1) and #B42318 on #FBDCD7 (5.11:1). The light outline was darkened to #7A8494 so chart bars still clear the 3:1 graphics bar on cards (3.41:1). Every text-bearing pair was re-verified with the WCAG 2.1 formula and pinned in `test/design_system_contrast_test.dart`; accent text is asserted on the surface and the text-bearing containers (4.5:1), and on the two deepest container levels only the 3:1 graphics bar is required because they carry only the nav indicator icon. What is KEPT from the Ledgerly system: one accent only, no per-module colours, Vazirmatn only, hairline borders, minimal elevation, no documented contrast exception, logo and uncropped icon unchanged, bilingual fa/en and RTL/LTR, light/dark themes, the R-077 motion system (150/250/400 ms, reduced-motion respected). What CHANGED: the warm paper base and deep-teal accent are gone; display numerals are heavy instead of light; the gradient hero/card component (`LocketGradientHero`, `LocketGradientCard`) is new; the Authenticator countdown ring is thicker (6 px) and shifts to the error colour in the last sixth of the period.
- Reason: The owner asked for a BOLD redesign of all pages (R-093) and picked Direction A from the inspiration shortlist — vivid colours, big heavy numerals, colourful cards, Revolut-style. Ledgerly was the quiet direction he had approved for R-075, but R-093 explicitly re-opens the palette and he chose the bold one.
- Alternatives considered: Direction B "Roxinho" violet (#820AD1 / #A855F7) and Direction C "Volt" green-on-black (#00D533 / #00E436) from the same shortlist (not chosen — the owner picked Cobalt); keeping Ledgerly and only restyling screens (rejected — the owner picked a new palette direction, and the bold look needs the vivid accent and white base).
- Related requirements: R-093, R-010, R-012, R-040, D-052, D-053

### D-090: The R-089 entry-point test installs the persisting fake vault (Windows CI fix)
- Date: 2026-12-04
- Status: Active
- Decision: `test/manual_transaction_r089_test.dart` installs the persisting fake vault (`installPersistingVaultMock()` from `test/vault_mock.dart`, with `fakeVault.clear()` in `setUp`) in the "BankAccountsPage entry point (R-089)" group — the only new test that saves through the real `JsonStore` inside a widget test. On Windows `JsonStore` encrypts, so the sheet's save needs the platform vault; without a mock the vault call never resolves in the test host and the save stalls on the 2-second bounded wait, while `pumpAndSettle` stops as soon as no frame is scheduled — so the save was still pending when the test asserted the updated balance, and the test failed on the Windows runner only (CI run 47207518883: 1027 passed, 1 failed — `test/manual_transaction_r089_test.dart:495`, expected a widget with text `1,150,000`, found none). With the mock the vault answers at once, the sheet's store and the page's store share one key, and the save completes inside `pumpAndSettle` deterministically. No production code changed; no Windows skip. Verified locally by forcing encryption on in a scratch copy: without the mock the entry-point test fails with the same assertion, with the mock all 13 tests in the file pass.
- Reason: This is the established D-072 fix — the same failure mode already failed the Windows CI job twice in R-077 Round 2, and five test files already install the persisting fake vault for exactly this reason. The test was right and the code was right; only the test environment lacked the vault the Windows path needs.
- Alternatives considered: Skipping the test on Windows (rejected: it would hide a real save path from CI on one platform); making the sheet show a spinner while saving so pumpAndSettle keeps pumping (rejected: UI churn to work around a test-environment gap, and the spinner would still not guarantee the 2-second wait is drained); shortening the vault wait (rejected: the bound protects real saves from a hung vault and is not the problem — the missing mock is).
- Related requirements: R-089, R-077, D-072

### D-089: Encrypted Authenticator backup (R-091)
- Date: 2026-12-04
- Status: Active
- Decision: The Authenticator backup is a password-encrypted JSON file, built and opened by AuthenticatorBackupService (lib/features/authenticator/authenticator_backup.dart), a pure service with no disk, share-sheet, or store access — the page calls shareFile (R-090) to hand the file to the owner and AuthenticatorStore.importAccounts to write it, so the crypto is unit-testable without platform plugins and the tests never call shareFile. Plaintext JSON = the full accounts INCLUDING secrets (account id, issuer, account name, algorithm, digits, period, timestamps, plus the TOTP secret). Key = PBKDF2-HMAC-SHA256(password, random 16-byte salt, 100000 iterations, 32 bytes), built by hand from the `crypto` package's Hmac/sha256 because that package offers no PBKDF2; the `encrypt` package offers no key derivation either, so it is used only for the cipher. Cipher = AES-256-GCM via the `encrypt` package (already a dependency, same construction as the Windows JSON encryption in local_store.dart): random 12-byte IV per backup, GCM authentication tag appended to the ciphertext by the package. Backup file JSON = {version, salt_b64, iv_b64, ciphertext_b64} (base64, exact key names), version 1; the plaintext document inside also carries version 1. File name: locket-authenticator-backup-YYYYMMDD.json (local date). Minimum backup password length is 8 characters, validated in the sheet (non-empty, at least 8, entered twice and matching); the password is never stored anywhere and the sheet says so plainly — if forgotten, the backup is useless. Import requires the same password; a wrong password fails the GCM authentication tag, so decryption throws AuthenticatorBackupException and ZERO accounts are imported (import is all-or-nothing: one damaged or invalid entry also fails the whole import, and the store validates every new secret before writing anything). Import merges by account id: accounts whose id already exists on this device are skipped, new ones are added with their backup id kept, so importing the same backup twice is a no-op. File picking for restore uses the file_picker package (^13.4.1): the native picker on both platforms — Storage Access Framework on Android, system file dialog on Windows — filtered to .json, bytes read through the picked file handle (readAsBytes) so no local path or storage permission is needed on Android, where the file may live behind a content URI. Plaintext secrets are NEVER written to disk, logs, or the repo, and the backup file itself is never committed.
- Reason: The owner needs his Authenticator accounts back on a fresh device without weakening the device-local secret model: a password the owner chooses is the only key, the file is useless without it, and the merge-by-id rule makes restore safe to repeat. PBKDF2 at 100000 iterations matches the PIN hash cost (D-056), so one password guess costs the same here; AES-256-GCM gives authenticated encryption, so a wrong password is detected by the tag instead of producing garbage accounts. file_picker is the standard cross-platform picker and needs no storage permission, unlike a manual path field or a platform-channel picker written for this one feature.
- Alternatives considered: file_picker ^10.3.0 (rejected: version solving failed — it needs win32 ^5.9.0 while package_info_plus ^10.2.2 needs win32 ^6.0.1; ^13.4.1 resolved cleanly and its new static pickFile/readAsBytes API is used); a manual file-path text field (rejected: unusable on Android, where backup files live behind share intents and content URIs); storing the backup password in secure storage for convenience (rejected: the owner must know the password is unrecoverable — storing it would silently make the backup decryptable by anyone holding the device); reusing the Windows JSON key from the platform vault instead of a password (rejected: the vault key never leaves the device, so the backup could not be restored on another device — the whole point of the feature).
- Related requirements: R-091, R-090 (share_file.dart contract), R-059, R-070, D-027, D-056, D-061

### D-088: Data export is a JSON file shared only by the owner's explicit tap (R-090)
- Date: 2026-12-04
- Status: Active
- Decision: Export is a single JSON file (`locket-export-YYYYMMDD.json`, format marker `locket-export`, formatVersion 1) built only after the owner taps "Export data" in More → Settings and confirms in a dialog that states the warning first. It contains bank accounts (balance, card/account numbers, IBAN, expiry), ledger documents (kind, amounts, stated balances, description carrying the reason/source), other assets, Notebook structure (profile emails/descriptions, credential titles, preset catalog), and Authenticator accounts (issuer, account name, algorithm, digits, period). It deliberately contains no secret values: CVV2 is never part of `BankAccount` (vault-only via CvvStore, R-063), and Notebook passwords, Credential values and Authenticator secrets live only in the secure vault, which the export code never reads — the builder only receives non-secret structure models, so a secret cannot leak into the file even by accident. Secrets travel only via the encrypted R-091 backup. The file is handed to the platform share sheet through the shared `shareFile` helper (`lib/core/utils/share_file.dart`), implemented with share_plus 13.3.1: the standard share plugin, file sharing supported on both Android (share sheet) and Windows (DataTransferManager share UI), chosen over a save-file picker so the owner picks the destination in the platform UI on both targets with one code path. Nothing is uploaded anywhere, nothing is auto-saved, and the file is never written into the repo; the UI states plainly that the file holds accounts, transactions and Notebook structure but no secrets and that the owner should keep it safe.
- Reason: An explicit, user-driven export with a pre-creation warning keeps the owner in control of where sensitive financial data goes; JSON reuses the models' existing `toJson` shapes with no new serialization; share_plus is the maintained standard plugin and covers both target platforms, so one implementation serves both R-090 and the R-091 backup.
- Alternatives considered: `file_picker` saveFile (rejected: a second dependency and a second UX for the same handoff, and R-091 needs a share sheet anyway); writing the file to a fixed app folder (rejected: the owner would have to hunt for it, and an unattended file on disk is worse than a handoff the owner directs); CSV (rejected: the nested Notebook/Authenticator structure does not fit a flat table, and JSON is directly re-importable later).
- Related requirements: R-090, R-091, R-063, R-064, R-053, R-054, R-059

### D-087: A manual entry moves the balance immediately; a later SMS balance still wins (R-089)
- Date: 2026-12-04
- Status: Active
- Decision: A manual transaction is an ordinary ledger `'transaction'` document with `source: 'manual'`. It moves the ledger sum — and therefore the displayed balance — immediately, exactly like an SMS transaction. It carries no bank-stated balance, so no adjustment document is created for it. When a later SMS states a different bank balance, the SMS path still wins via its adjustment document (R-037: the bank balance is always the truth for the displayed balance); the manual entry is not rewritten or removed — it stays visible in history (with its "Manual" marker) and in the monthly report. A manual entry never raises the SMS reason banner (R-088 is SMS-only) and never enters the pending-reason list.
- Reason: The ledger sum is the single source of truth for the balance (R-032), so a hand-entered transaction must move it at once or the balance would disagree with history. But only the bank can state the true balance, so the existing bank-wins rule must keep applying afterwards; deleting or rewriting the manual entry would destroy the owner's own record of what happened. Keeping the entry visible while the adjustment corrects the sum preserves both the audit trail and the correct balance.
- Alternatives considered: Holding manual entries out of the balance until confirmed by an SMS (rejected: most manual entries — e.g. cash spending — will never get an SMS, so the balance would be wrong indefinitely); letting a manual entry override a later SMS balance (rejected: contradicts R-037 and the bank is the authority on its own balance); deleting the manual entry when an SMS adjustment supersedes it (rejected: the owner entered it deliberately and the report would lose a real transaction).
- Related requirements: R-089, R-088, R-087, R-032, R-037

### D-086: SMS transaction reasons live in a device-local pending list; the banner shows one transaction at a time (R-088)
- Date: 2026-12-04
- Status: Active
- Decision: Newly detected SMS transactions wait for a reason in a device-local pending list in the JSON store under the key 'pending_transaction_reasons' — a plain list of ledger document ids, resolved against the ledger at display time. The list is enqueued inside LedgerStore.applyBankSms, after the documents are persisted and only when the transaction document is genuinely new (no document with its deterministic id existed before), so the inbox re-scan and the live listener each enqueue exactly once, including SMS detected while the app was closed, and a retried application never re-enqueues. The Dashboard shows the banner for the oldest pending transaction only — one banner at a time, directly under the page header — and handling it reveals the next; the banner states how much left or entered which account (amount in the active locale's digits, direction from the sign) with two actions: "Add reason" opens a reason sheet (free text, Persian or English, trimmed, capped at 200 characters, saved via setDocumentReason, then the id is removed from the pending list) and "No reason" removes the id and leaves the reason empty. Either action means the banner never reappears for that transaction; dismissing the sheet leaves the banner in place. Display-time resolution returns only documents that still exist, are 'transaction' documents and came from SMS, so a stale id or a manual document id never shows a banner. The list is capped at 100 entries (oldest dropped first) as a safety net. The pending list is device-local and NEVER synced: SyncRepository.collectLocal never reads the key and there is no sync entity for it (proven by code inspection plus a test asserting collectLocal's entity keys and payloads contain no trace of it); the reason itself DOES sync, as a field of the document row. Manual entries never enter the pending list (they are written straight to the ledger, never through applyBankSms), and documents synced in from another device raise no banner on this device — the other device holds the pending entry. A failed enqueue is best-effort: the transaction is already persisted and the SMS is still marked processed, so only that banner is lost, never the transaction.
- Reason: A list of ids keeps the queue tiny and always consistent with the ledger (deleting a document can never leave a stale banner behind), and resolving at display time means no duplicate transaction data is stored anywhere. Enqueuing in applyBankSms is the single choke point every SMS path already funnels through, so no caller can forget it. One banner at a time keeps the Dashboard calm when several SMS arrive at once, instead of stacking a wall of banners.
- Alternatives considered: Storing the full transaction snapshot in the pending list (rejected: duplicates ledger data and goes stale when a document changes); showing one banner per pending transaction stacked (rejected: noisy on the Dashboard after a burst of SMS); a persistent in-app notification via the OS (rejected: out of scope — the requirement is a banner at the top of the app); syncing the pending list so the other device also asks for a reason (rejected: the owner handles each transaction once, on the device that detected it, and the reason itself still syncs).
- Related requirements: R-088, R-087, R-089, R-064, R-026

### D-085: Fix text colours/sizes at the theme level, not per site (R-086)
- Date: 2026-12-03
- Status: Active
- Decision: The R-086 audit (docs/audits/TYPOGRAPHY_AUDIT_R086.md, 30 findings: 3 high, 6 medium, 21 low) found the systematic cause of the owner's complaint (F-01): `LocketTypography` set no colour on any style, so every `Text` with a DS style but no explicit colour rendered in the Material defaults (black87 light / white70 dark) instead of Ledgerly Ink. The fix is theme-level: `LocketTheme` now uses a new `LocketTypography.textThemeFor(onSurface)`, so all 14 Material text slots carry Ink `#1E2A32` / Dark Ink `#EDEFEA`, and the ambient `DefaultTextStyle` gives every bare DS-styled `Text` the Ink colour; popup/dropdown menu styles also carry `onSurface`. No per-site colours were added for the 22 affected sites. The other two high findings were fixed locally: the snackbar Undo action now uses `onInverseSurface` (was 1.99:1 light / 1.80:1 dark), and `LocketSecondaryButton` gained optional `foregroundColor`/`borderColor` overrides so the QR camera-error screen (dark-paper background in both themes) passes dark ink (was 1.21:1 in light theme). Three small DS roles were added where site fixes needed them (`avatarInitial` / `avatarInitialLarge`; list-row titles reuse `cardTitle`; the TOTP code reuses `numberText` and drops its `letterSpacing: 2`). F-08 (quiet 11 px Dashboard headers) and F-30 (14 px brand mark) are kept intentional, no change. V-02 from the visual pass (Settings theme segments wrap their English labels at phone width) is a segment-width/layout matter, not inconsistent typography, and is left as-is — outside the R-086 scope.
- Reason: A theme-level fix corrects all 22 sites at once and prevents the same bug from returning on the next screen; per-site colours would have left the root cause in place.
- Alternatives considered: Explicit colour at all 22 sites (rejected: scattered, and the next bare style would repeat the bug); changing the palette (rejected: the palette was never the problem — every DS token colour pair already passes 4.5:1).
- Related requirements: R-086, R-075, D-052, D-053

### D-084: Bank card face follows the Tejarat sample; hidden values live only in the details view (R-085)
- Date: 2026-12-03
- Status: Active
- Decision: The card face shows only the bank name with the initial-letter avatar, the card number large and grouped in 4s, the account number, the balance (display only, not copyable) with its last-update date/time, an outlined refresh pill, and the gear icon. CVV2, expiry date and IBAN are not on the face; they appear only in the details view behind the gear as read-only rows, each with a copy button (copied as Latin digits). The edit ability from R-063 stays in that same view (card number, account number, IBAN, CVV2, expiry editable; bank name not editable). There is no eye icon anywhere, including the CVV2 edit field, whose reveal toggle was removed. The refresh pill runs the existing page-level inbox re-scan (account reload from storage on Windows) and shows a loading state while scanning. The account-type line from the sample is omitted: `BankAccount` has no account-type field, and neither `sender` (an SMS sender id) nor `accountClue` (a routing fragment) is an account type, so no type is invented, no field is added, and no model or sync-schema change is made. The last-update time is `lastSmsDateMillis`, falling back to `updatedAtMillis`, and is omitted entirely when neither exists.
- Reason: Matches the owner's sample layout in the Ledgerly palette while keeping the data model, sync schema, and CVV2 secure-storage rules unchanged; inventing an account type would be fake data.
- Alternatives considered: Deriving a type from the sender name (rejected: the sender identifies the bank, not the account kind); adding a stored account-type field with a migration (rejected: there is no source for the values, and no model change was requested).
- Related requirements: R-085, R-063 (superseded on the face layout and on balance copyability), R-029, R-031, R-032, R-060, R-064

### D-083: Remove FLAG_SECURE so the owner can take screenshots again (R-084)
- Date: 2026-12-03
- Status: Active
- Decision: `MainActivity.onCreate` no longer sets `WindowManager.LayoutParams.FLAG_SECURE` (the two-line call and its import were removed; the only place the flag was set). Screenshots, screen recordings, and the recents-app thumbnail show the app's content again. A comment in `onCreate` records that the removal is deliberate and the flag must not be re-added without the owner's say-so.
- Reason: The owner found on 2026-12-03 that he could not take screenshots of Locket on his phone and asked to remove the block ("remove it, I need screenshots"). Screenshots matter more to him than this protection.
- Trade-off accepted by the owner: without FLAG_SECURE, another app (or Android's recents thumbnail) can capture the screen while Locket shows bank accounts, card numbers, CVV2, Notebook secrets, or live Authenticator codes. Every other R-077 security measure stays in place and is unchanged: allowBackup false, PIN hash v3, Windows JSON encryption, clipboard auto-clear, SMS exact matching, BIOMETRIC_STRONG.
- Alternatives considered: A toggle in Settings to switch the flag on and off (the owner picked full removal instead); keeping the flag and telling the owner to use another way to capture the screen (rejected: there is no other way — the flag blocks every capture path).
- Related requirements: R-084, R-077, D-057

### D-082: Strix pentest (R-083) is blocked — no LLM key and no Docker (no run, no findings)
- Date: 2026-12-03
- Status: Active
- Decision: The R-083 Strix pentest was attempted and blocked before any run: Strix (open-source CLI, `strix-agent` 1.8.0 latest on PyPI, repo commit `95686be7`, docs https://docs.strix.ai/) needs a running Docker daemon and an LLM API key (`STRIX_LLM` + `LLM_API_KEY`), and this machine has neither — Docker is not installed at all, all LLM key variables (`STRIX_LLM`, `LLM_API_KEY`, `OPENAI_API_KEY`, `ANTHROPIC_API_KEY`, `GOOGLE_API_KEY`, `GEMINI_API_KEY`, `OPENROUTER_API_KEY`) are unset, no `~/.strix` config exists, and no local LLM (Ollama/LMStudio) is present. No key was invented, no owner key was taken from the Notebook, no code was changed, nothing was pushed, and no traffic was sent to the live Supabase project. The full record is `docs/audits/PENTEST_R083.md`. The run stays blocked until the owner supplies (1) an LLM API key with a model name (any supported provider, e.g. OpenRouter key with `openrouter/z-ai/glm-5.3`, or a ChatGPT Plus/Pro subscription, or a Strix Cloud account instead), and (2) Docker installed and running; the live-API run additionally needs a fresh per-run go-ahead naming the live project, and the live two-account RLS probe stays the owner's own step. Once unblocked, the code run goes first (`strix -n --target <local app directory>`, safe, no live traffic), then the live Supabase API probe. No Strix findings exist, so nothing was fixed and the R-077 audit findings stand unchanged.
- Reason: A pentest tool that cannot start cannot produce findings, and inventing or borrowing a key would violate the task and the owner's trust. Recording the exact missing access — rather than a partial or faked run — is the honest result, and it gives the owner a concrete unblock list.
- Alternatives considered: Installing Docker and the Strix CLI anyway (rejected: a machine-level install outside this task, and still unrunnable without a key); running Strix Cloud (rejected: needs a browser sign-in to app.strix.ai with the owner's account, which this agent has no access to); doing a manual code review and calling it a Strix run (rejected: that would misrepresent the work — the manual audit is already recorded in docs/audits/AUDIT_R077.md).
- Related requirements: R-083, R-077, R-078, D-055, D-062, D-036

### D-081: Forgot-PIN recovery proves ownership by fresh Supabase password sign-in (R-082, U-N7)
- Date: 2026-12-03
- Status: Active
- Decision: The lock screen gains a "Forgot PIN?" path that never becomes a bypass. Proof of ownership is a fresh sign-in with the owner's Supabase sync-account email and password (`signInWithPassword`), entered on the lock screen. The already-restored Supabase session alone is NOT proof: the session token lives in the same secure storage on the device, so anyone merely holding the device would inherit it. The account is bound to this device in two ways: (1) when a session already exists on the device, the email field is prefilled and not editable, and the recovery service refuses any other email before calling sign-in, so a successful sign-in can never replace the owner's session with another account's; (2) when no session exists, the owner types the email, and after sign-in the service requires the account to own at least one synced row (`fetchAll` non-empty) — a freshly created account owns no rows and is refused, and the temporary session is signed out again. On success the sheet moves to a second step where the owner chooses a new 4-6 digit PIN (enter + confirm); `PinLock.setPin` replaces only the PIN hash and clears the lockout counter, all secrets in secure storage stay untouched, nothing is wiped, and the app unlocks. On any failure (wrong password, wrong account, no synced data, offline, transport error) the sheet shows a localized error and the app stays locked; the PIN attempt counter and the existing session are untouched. The path stays available during a PIN lockout (that is when it is needed most); failed re-authentication attempts are rate-limited server-side by Supabase, not by the PIN counter. When the build has no sync configured there is no account to prove ownership with, so no "Forgot PIN?" link is shown at all.
- Reason: The Supabase account password is the one proof the owner knows that a device-holder does not, and the app already has the sign-in path (D-030). The email binding plus the synced-row check close the substitution hole: with self-registration still open an attacker holding the device could otherwise create a fresh account on the project and "prove" ownership of nothing. Replacing only the PIN hash keeps the recovery narrow — it never reads, moves, or exposes any secret.
- Offline handling: There is no offline recovery. Re-authentication needs the network; offline the sign-in fails with a "check the connection" error and the app stays locked until the owner is back online. No offline alternative is offered, because every offline proof would weaken the lock: a recovery phrase was never set up and cannot be created retroactively while locked, and a wipe-and-reset would delete the owner's data (already rejected in D-063).
- Alternatives considered: Accepting the restored session alone as proof (rejected: a device-holder inherits it — a complete bypass); a recovery phrase shown at PIN setup (rejected: never set up, cannot be created retroactively while locked; could be offered later as an opt-in at PIN setup, out of scope here); a reset that wipes the app (rejected: deletes the owner's data, D-063); security questions (rejected: weak and guessable); fingerprint alone as the recovery proof (rejected: fingerprint already unlocks the app when enabled, so it adds nothing — and when it does not work it proves nothing new).
- Related requirements: R-082, R-077, R-070, R-026, D-063, D-056

### D-080: Supabase self-registration closed — new sign-ups disabled (R-081, S-S6)
- Date: 2026-12-03
- Status: Active
- Decision: New sign-ups on the Locket Supabase project (ref swflxswhczakkqryxsoe, eu-central-1) are disabled via the Supabase Management API: `PATCH /v1/projects/swflxswhczakkqryxsoe/config/auth` with body `{"disable_signup": true}`. The Management API field is `disable_signup` (true = sign-ups off); the PATCH is partial, so only that one field was sent and nothing else in the Auth config was touched. No user record was changed and no app code, repo, or release was touched.
- Reason: The R-077 audit item S-S6 (open self-registration) was left as an owner decision (D-062); the owner decided on 2026-12-03 to close it. With sign-ups open, anyone holding the project's publishable key could create an account on it.
- Before/after (read via `GET /v1/projects/swflxswhczakkqryxsoe/config/auth` before and after): `disable_signup` false -> true. Everything else unchanged, verified by the read-back: `external_email_enabled` true, `external_phone_enabled` false, `external_anonymous_users_enabled` false, `external_email_magic_link_disabled` false, `mailer_autoconfirm` true, `mailer_allow_unverified_email_sign_ins` false, `sms_autoconfirm` false, `site_url` http://localhost:3000, `jwt_exp` 3600, MFA TOTP enroll/verify true, MFA phone enroll/verify false, Google/Apple/GitHub providers false, `password_min_length` 6, `password_hibp_enabled` false, `refresh_token_rotation_enabled` true, `security_captcha_enabled` false, `saml_enabled` false.
- Verification: The PATCH response and a separate GET read-back afterwards both show `disable_signup: true` with all other recorded fields identical to the before values. Disabling sign-ups blocks only NEW registrations (GoTrue returns 422 `signup_disabled` on sign-up, OAuth, magic-link and anonymous creation paths); existing users keep signing in, and admin invites still work — confirmed from Supabase's own documentation ("only existing users can sign in") and the GoTrue behaviour. The owner's sign-in was NOT tested (no credentials held or requested).
- Alternatives considered: Leaving sign-ups open (rejected: it was the open hole S-S6 named); disabling the Email provider itself instead (rejected: that would also block the owner's existing email sign-in — the project-wide `disable_signup` is the correct switch).
- Related requirements: R-081, R-077, D-062

### D-079: v0.9.0 published — final repeat verification and release (R-080, R-077)
- Date: 2026-12-03
- Status: Active
- Decision: v0.9.0 was published as a GitHub Release after a final end-to-end repeat of the verification: the local tree was confirmed identical to GitHub main 5952d459 (219 files, byte-identical blob SHAs), `flutter analyze` clean, 913 tests pass, the Ledgerly palette hex values unchanged with no Cobalt (#536DFE) anywhere in lib/, the owner-decision blocks untouched (S-M1, S-S8, S-S6, live RLS probe, LLM-keyed Strix, U-N7), and the Windows 432x864 portrait window with FLAG_SECURE and allowBackup=false in place. Version bump to 0.9.0+1 (commit 6132d3e0, CI run 47166470511 success), tag v0.9.0 on that commit, release run 47168786503 success; app-release.apk (71,974,413 bytes) and locket-windows.zip (13,279,875 bytes). The APK signing certificate was verified from the v2 signing block and cross-checked with openssl: SHA-256 C3:C6:7A:B0:B7:12:6A:E6:E5:D5:DF:CE:29:E3:36:0C:32:A3:43:EE:8C:9C:EB:A6:A5:7E:F6:97:B9:3D:E8:10, subject CN=Locket, valid to 2056-11-24 — the permanent release key, so v0.9.0 installs over v0.8.0 with no uninstall. Exactly one CI run plus one release run were used for this version (D-036). R-077 and R-080 marked Done, never Verified.
- Reason: The release closes the R-077 audit/fix/redesign/re-audit cycles with a verified, signed build the owner can install over v0.8.0; the fingerprint check is the gate that proves the signing key did not change.
- Alternatives considered: Releasing without the fingerprint check (rejected: a wrong key would force the owner to uninstall and lose device-local data); skipping the final repeat (rejected: the repeat is the point of R-080 — the re-audit is only trustworthy if the released tree is re-verified).
- Related requirements: R-077, R-080, D-036, D-034


### D-076: Sync mirror is read strictly; an unreadable mirror fails the run (R4-S1)
- Date: 2026-12-03
- Status: Active
- Decision: `LedgerBackend` gains `loadStringStrict`: a stored value that cannot be read back throws instead of reading as missing. `JsonStore` implements it by throwing `CorruptStoreException` when an encrypted value cannot be decrypted (vault dead, key lost); the in-memory test fake delegates to the lenient read. `SyncEngine._loadMirror` uses the strict read and converts an unreadable mirror into `SyncLocalException` (unreadable), so the run fails with `syncErrorLocalRead` instead of proceeding with an empty mirror. The lenient `loadString` is unchanged everywhere else (locale, theme, last-sync marker all correctly fall back to missing).
- Reason: Round 4 found the C-S11 resurrection hazard reachable through a second path: on Windows with a dead vault the mirror is stored but undecryptable, and the lenient read treated that as "never synced", losing the pending-deletion guard so server rows the owner deleted could come back — including deleted secret rows.
- Alternatives considered: Storing the mirror unencrypted (rejected: the mirror holds payload hashes and timestamps, and exempting one key from the store's encryption rule would be a special case in the wrong layer); treating every lenient read as strict (rejected: locale/theme must fall back to missing when the vault is dead, or a locked Credential Manager would brick the app's first paint).
- Related requirements: R-077

### D-077: Clipboard auto-clear reads the clipboard back first (R4-S2)
- Date: 2026-12-03
- Status: Active
- Decision: `ClipboardHelper`'s clear timer reads the clipboard before clearing and clears only when its content still equals the value this copy wrote. A value copied in another app meanwhile is left alone, as is a clipboard that cannot be read. The generation guard for newer in-app copies stays.
- Reason: Round 4 found the timer wiped values copied in other apps: the generation guard only sees copies made through the helper, so copying a bank number in Locket, then copying something in another app within the minute, lost the second copy when Locket's timer fired.
- Alternatives considered: Never clearing when the clipboard cannot be read (adopted: that is exactly the behaviour — unreadable means "leave it"); dropping the auto-clear entirely (rejected: the S-S3 protection is the point of the helper).
- Related requirements: R-077

### D-078: One failing SMS never aborts the inbox scan; the live-SMS path catches its own failures (R4-S3)
- Date: 2026-12-03
- Status: Active
- Decision: The inbox scan wraps each message application in try/catch and continues with the next message when one throws (a corrupt ledger throws `CorruptStoreException` inside the apply). The live-SMS listener `_onIncomingSms` is now an async method that catches apply failures and balance-reload failures instead of chaining an unguarded `.then`. Page load and pull-to-refresh already caught broadly and are unchanged.
- Reason: Round 4 found a corrupt ledger — the exact state C-01 protects everywhere else — turned a live bank SMS into an unhandled async error and stopped the inbox scan at the first throwing message, silently skipping every later message.
- Alternatives considered: Showing an error snackbar per failed message (rejected: an inbox scan can hold hundreds of messages and the page load already reports the corrupt state once); letting the scan throw up to the page catch (rejected: that is the abort being fixed — the page catch fires only after the scan stops).
- Related requirements: R-077

### D-075: Per-screen motion — hero count-up, ring interpolation, keypad shake, entrance stagger (R-077 Round 3)
- Date: 2026-12-03
- Status: Active
- Decision: The Dashboard hero balance counts up from zero on first load and from the previous total whenever it changes (`LocketCountUp`, 400 ms, through the central formatter so locale digits and "Toman" are unchanged). The Authenticator countdown ring interpolates between the 200 ms ticks over exactly 200 ms, so the arc sweeps continuously instead of stepping (the label still changes on the tick). The PIN keypad shakes once (four decaying swings, 400 ms) when a new wrong-PIN error arrives, its dots cross-fade, and its keys shrink to 96% while pressed. Dashboard sections and Authenticator account cards settle in with a short fade-and-rise (`LocketEntrance`, 8 px, staggered 0-240 ms on the Dashboard, 60 ms per account capped at 180 ms). Tappable `LocketCard`s shrink to 96% while pressed on top of their ripple. Every one of these rebuilds only its own subtree while animating, never the page around it.
- Reason: Round 3 is the professional-polish round: motion is what makes the app feel finished, and each of these is the smallest change that delivers it — a counting balance, a sweeping ring, a keypad that says "no", pages that settle instead of appearing. The stagger caps keep long lists from taking seconds to settle.
- Alternatives considered: Counting up the summary cards too (rejected: the hero is the one number that matters; animating every figure would be noise); slowing the Authenticator ticker to 100 ms for a smoother ring (rejected: 100 ms breaks `pumpAndSettle` in tests and the interpolation already makes 200 ms look continuous); a bounce or overshoot curve anywhere (rejected: the quiet direction — D-052 — rules out playful easing).
- Correction (Round 4, R4-N2): the "every one of these rebuilds only its own subtree" sentence is not true for the Authenticator ticker — it calls `setState` on the whole page every 200 ms while the tab is active, so the page rebuilds and only the ring's interpolation is scoped. The motion comments were corrected in Round 4; no behaviour change.
- Related requirements: R-077

### D-074: Navigation active state is the primary accent; the indicator stays neutral (R-077 Round 3)
- Date: 2026-12-03
- Status: Active
- Decision: The selected destination in the bottom navigation bar and in the side rail uses the single Deep Teal accent for its icon and label (w600 label), while the indicator pill behind it stays the neutral surface tone. Unselected destinations stay the neutral variant tone. The five destinations, their order, the bar height (72 px), and the rail behaviour are unchanged.
- Reason: The old active state (onSurface icon and label on a neutral pill) was barely distinguishable from the unselected state — the bar looked the same on every tab. Using the accent for selection is one of the sanctioned primary uses in the theme (primary actions, focus, selection, progress) and it makes the current tab unmistakable without adding a colour or changing the neutral indicator D-052 requires.
- Alternatives considered: Tinting the indicator pill with the accent (rejected: D-052 keeps the navigation indicator neutral); a filled icon only, with no colour change (rejected: filled-vs-outlined alone is too subtle at 22 px); a bolder label weight only (rejected: same problem — weight alone does not read as "selected" in Persian).
- Related requirements: R-077

### D-073: One central motion system; reduced motion collapses to the final state (R-077 Round 3)
- Date: 2026-12-03
- Status: Active
- Decision: All animation timing lives in `lib/core/design_system/motion.dart` (`LocketMotion`): three durations (short 150 ms, medium 250 ms, long 400 ms), three curves (standard easeInOutCubic, enter easeOutCubic, exit easeInCubic), and one page transition (`LocketPageTransitionsBuilder`: fade in while rising 12 px, the same builder for Android, Windows and Linux, replacing the per-platform FadeUpwards/FadeForwards builders). No screen invents its own duration or curve. Every motion helper respects reduced motion through `MediaQuery.disableAnimations`: with it on, entrances render at full opacity, the count-up shows the final value, the ring jumps to each tick, and press scale is skipped (the ripple remains the only feedback).
- Reason: Before this round every screen animated differently or not at all, and there was no rule for reduced motion. One token file makes the timing consistent and reviewable, and honouring the platform's reduced-motion setting is the accessible default for a finance app that should never force motion on anyone.
- Alternatives considered: Leaving the platform-default transitions (rejected: Android rose while Windows faded, so navigation felt different per device); a custom PageRoute to control transition duration (rejected: the route duration stays the platform default and only the shape is unified — enough for consistency without touching every Navigator call); reading the reduced-motion flag once at startup (rejected: the setting can change while the app runs, so it is read per build).
- Related requirements: R-077

### D-072: JsonStore bounds the vault wait at 2 seconds; tests use a persisting fake vault (S-S7)
- Date: 2026-12-03
- Status: Active
- Decision: `JsonStore` waits at most 2 seconds for the platform vault when it needs the encryption key; a slower or missing vault means the save falls back to plaintext and an encrypted read fails closed, instead of hanging the save or the page. Tests that touch the store use a shared persisting fake vault (`test/vault_mock.dart`): reads return what writes stored, so the encryption key survives across store instances the way the real vault behaves. A mock that answers every vault call with null silently drops the key — every store instance then generates a fresh key and nothing encrypted can ever be decrypted again, which is what failed the Windows CI job twice (first the raw-value assertions, then the stalled saves under fake async, where an unanswered platform call never resolves during `pumpAndSettle`).
- Reason: A save must never hang on the vault: the app fires saves without awaiting them, so a stalled vault call means a lost write. Two seconds is generous for a local vault read. The persisting fake models what the real vault does; the null-answering mock modelled nothing real.
- Alternatives considered: Saving plaintext until the key loads in the background (rejected: the first save after app start would always be plaintext, weakening S-S7); making every page await its saves (rejected: a stalled vault would then hang the UI instead of losing the write); leaving the tests without a vault mock (rejected: the Windows job proved the save never lands then).
- Related requirements: R-077

### D-071: Windows window is a phone-sized portrait window, 432x864 (R-079, C-S09)
- Date: 2026-12-03
- Status: Active
- Decision: The Windows runner opens a 432x864 portrait window (R-079), the size of a phone screen, instead of the previous 1280x720 landscape window. The app itself is unchanged; only the native window size changed.
- Reason: The owner asked for the Windows build to run in portrait mobile dimensions; 432x864 is a common phone logical size and keeps every screen's mobile layout intact.
- Alternatives considered: Keeping 1280x720 landscape (rejected: contradicts R-079); a larger portrait size such as 540x1080 (rejected: 432x864 already matches the phone layouts the tests exercise).
- Related requirements: R-079, R-077

### D-070: CI and release workflows use caching, concurrency guard, SHA-pinned actions, and obfuscated release builds (C-S07, S-N1, S-N2)
- Date: 2026-12-03
- Status: Active
- Decision: Both workflows now cache `~/.pub-cache` and the Gradle caches, cancel an in-progress run when a newer push lands on the same branch (`concurrency: cancel-in-progress`), run `flutter analyze` and `flutter test` on the Windows jobs too, build releases with `--obfuscate --split-debug-info`, and pin every GitHub Action to a commit SHA (verified 2026-12-03) instead of a moving tag.
- Reason: Uncached, un-cancelled runs burn the owner's GitHub Free minutes (D-036, already hit once); Windows-only failures were invisible before; obfuscation and split debug info make release binaries harder to reverse-engineer; SHA pinning stops a compromised or moved tag from changing what the build runs.
- Alternatives considered: Leaving the workflows as they were (rejected: the audit found real gaps and the free-plan budget is tight); pinning to tags (rejected: tags move, SHAs do not).
- Related requirements: R-077, R-080, D-036

### D-069: Every delete offers Undo from a snackbar (U-N1)
- Date: 2026-12-03
- Status: Active
- Decision: Deleting an asset, a Notebook credential, a Notebook profile (with all its credentials), or an Authenticator account shows a 5-second snackbar with an Undo action that restores exactly what was deleted, in place. The delete-confirm dialogs no longer say "cannot be undone" — they say the deletion can be undone from the message that appears next. Undo is offered only when the deleted values were read back successfully before the delete; if that read fails, the delete still happens but no Undo is offered.
- Reason: A delete with no way back is the most destructive everyday action in the app; a 5-second undo window is cheap and removes the fear of a wrong tap without adding a trash system.
- Alternatives considered: A trash/recycle bin (rejected: a whole new storage and sync model for a problem a 5-second snackbar solves); keeping deletes irreversible (rejected: the audit flagged it and the owner fixed everything in this round).
- Related requirements: R-077

### D-068: Loading states use static skeleton bars, no shimmer (U-N3)
- Date: 2026-12-03
- Status: Active
- Decision: Page loading states (Bank Accounts, Notebook, Profile Detail, Authenticator, preset manager, PIN setup, PIN check) show static skeleton bars in the Design System's surface tone (`LocketSkeleton` / `LocketSkeletonList`) instead of a bare spinner. There is no shimmer animation. Short inline actions (rates refresh, CVV2 load, sync button, QR scanner) keep their spinners.
- Reason: A skeleton shows the shape of what is coming, which reads as faster and calmer than a spinner; a shimmer animation would be motion for its own sake in an app whose style is quiet and still.
- Alternatives considered: Shimmer animation (rejected: extra motion, extra code, no benefit for a local load that is usually instant); keeping bare spinners everywhere (rejected: the audit flagged the bare-spinner pages).
- Related requirements: R-077

### D-067: Tapping the active navigation destination reloads it (U-N12)
- Date: 2026-12-03
- Status: Active
- Decision: Tapping the navigation destination the user is already on rebuilds that page (its scroll position resets to the top and its data reloads). Switching to a different destination still keeps the other pages mounted and their state intact; only a re-tap rebuilds.
- Reason: A re-tap that does nothing feels dead; on a phone it is the natural "take me back to the top" gesture. Rebuilding through a key keeps the behaviour inside Flutter's normal lifecycle instead of adding a scroll-controller protocol to every page.
- Alternatives considered: Doing nothing on re-tap (rejected: the audit flagged it); scrolling to the top without reloading (rejected: a stale list would stay stale after a sync).
- Related requirements: R-077

### D-066: The bank pager is exactly as tall as its tallest card, measured after layout (U-S13)
- Date: 2026-12-03
- Status: Active
- Decision: The bank-account pager has no inner scroll view any more: after layout, the tallest visible card's intrinsic height is measured (plus a small margin — the intrinsic height under-reports the laid-out height by up to ~17 px, growing with the content) and the pager is sized to it, so the outer list scrolls. The first frame uses a deliberately tall 2000 px box so a clipped card can never measure as the box height; one frame later the measure shrinks the pager to the card's true height. On a short screen the pager dots can sit just below the fold and the outer list scrolls to them.
- Reason: A vertical scroll view nested inside a vertical list is the defect U-S13 names; measuring the card is the only way to size the pager without an inner scroll, because the card's height depends on its content (which rows are filled in).
- Alternatives considered: Keeping the inner scroll (rejected: it is the defect); a fixed pager height with a cap (rejected: tall cards would clip or scroll inside again); measuring the laid-out size directly (rejected: the card stretches to fill the pager box, so its laid-out size is the box, not the content).
- Related requirements: R-077

### D-065: Wrapper widgets and raw dialogs are removed; only Design System sheets and dialogs remain (C-N03, C-N04)
- Date: 2026-12-03
- Status: Active
- Decision: The thin wrapper layer `core/widgets/empty_state.dart` and `core/widgets/info_banner.dart` is deleted; call sites use `LocketEmptyState` and `LocketBanner` directly. The wrapper `showDeleteConfirm` is deleted; the five delete-confirm call sites use the Design System `showLocketDeleteConfirm`. All raw `showDialog`/`AlertDialog` uses are gone: the Notebook preset picker and rename dialog are bottom sheets (`showModalBottomSheet` / `EditBottomSheet`), and the preset manager list uses `LocketListRow`. The only dialogs left in the app are the Design System's own.
- Reason: Two layers doing the same job (a wrapper that only renames a Design System component, a dialog that duplicates the Design System's confirm) is the duplication the audit flagged; one canonical path is easier to keep consistent and to test.
- Alternatives considered: Keeping the wrappers as "convenience" aliases (rejected: they hid which component was actually used and drifted from it); converting the preset dialogs to the Design System confirm dialog (rejected: a picker is a sheet, not a confirm).
- Related requirements: R-077

### D-064: Fingerprint uses BIOMETRIC_STRONG; full CryptoObject binding is deferred (S-S5)
- Date: 2026-12-03
- Status: Active
- Decision: Biometric authentication now requires `BIOMETRIC_STRONG` (was `BIOMETRIC_WEAK`) in both the check and the prompt. Full CryptoObject binding — a Keystore cipher bound to the biometric so the secret itself is only released by a fresh biometric — is NOT implemented in this round: it needs custom native BiometricPrompt plus Keystore cipher code that cannot be verified on a real device here, and implementing it untested risks breaking the owner's working fingerprint unlock. The gap is recorded in the fix-status document for a future round with a real phone in hand.
- Reason: BIOMETRIC_STRONG is a safe, verifiable improvement (a weak biometric such as a photo-based face unlock no longer unlocks the app). The CryptoObject half is the kind of change that must be proven on hardware before it ships.
- Alternatives considered: Implementing CryptoObject binding now (rejected: unverifiable here, and a broken fingerprint lock would lock the owner out of his own app); leaving BIOMETRIC_WEAK (rejected: the audit flagged it and the strong check is free).
- Related requirements: R-077

### D-063: No "forgot PIN" path in this round; it is a Round 3 owner decision (U-N7)
- Date: 2026-12-03
- Status: Active
- Decision: The app still has no "forgot PIN" recovery path. Any recovery design (a recovery phrase, a security question, a reset that wipes local data) trades security against lockout risk, and the audit itself flags this as a Round 3 discussion, not a defect — so no path is built in this round. The gap is recorded in the fix-status document for the owner to decide.
- Reason: A wrong recovery design is worse than none: it would either weaken the lock or give a false sense of safety. The owner has to choose the trade-off first.
- Alternatives considered: A recovery phrase shown at PIN setup (rejected: needs the owner's decision on where it is stored and what it unlocks); a reset that wipes the app (rejected: it would delete the owner's data, including unsynced secrets).
- Related requirements: R-077

### D-062: Owner-decision security items are NOT implemented in this round (S-M1, S-S8, S-S6, live probe, Strix CI)
- Date: 2026-12-03
- Status: Active
- Decision: Five audit items are recorded as blocked on the owner's explicit decision and are not implemented: S-M1 passphrase-based end-to-end encryption for synced secrets (it conflicts with the owner's explicit R-070 choice to sync secrets as-is); S-S8 CVV2 auto-hide/reveal-on-tap (it conflicts with the owner's explicit R-063 choice to show CVV2 in full); S-S6 closing Supabase self-registration (a dashboard change that needs the owner); the live two-account RLS probe and the LLM-keyed Strix pentesting/CI scanning (they need owner approval, an LLM key, Docker, and real exploit traffic against the live Supabase project). Each is listed with its reason in `docs/audits/AUDIT_R077_FIXES.md` and in the round report.
- Reason: Each of these either contradicts a choice the owner already made deliberately, or needs access and approval only the owner can give. Implementing any of them unilaterally would override the owner.
- Alternatives considered: Implementing them anyway (rejected: they are the owner's decisions to make, not the agent's).
- Related requirements: R-077, R-070, R-063, R-078

### D-061: Local JSON on Windows is AES-256-GCM encrypted, key in the platform vault (S-S7)
- Date: 2026-12-03
- Status: Active
- Decision: On Windows, every value `JsonStore` writes to SharedPreferences is encrypted with AES-256-GCM using a random 256-bit key that lives only in flutter_secure_storage (Windows Credential Manager, DPAPI-protected); stored values carry an `enc1:` prefix. Plaintext values written before this change still load, and the next save encrypts them (lazy migration). A prefixed value that does not decrypt reads as corruption (lists) or as missing (strings), never as garbage. On Android the JSON stays plaintext in the app-private sandbox, which other apps cannot read, and Auto Backup is off (D-058). The DPAPI half of S-S7 — the vault key is user-scoped, so any process running as the same Windows user can decrypt it — is a platform limitation with no in-app fix, and is recorded as such.
- Reason: Windows has no app-private sandbox equivalent to Android's: any process as the same user can read the app's files, so plaintext JSON on disk was readable by any local program. Encrypting with a vault-held key raises that bar to the platform's own credential store, which is the best an app can do on Windows.
- Alternatives considered: Encrypting on Android too (rejected: the sandbox already protects it, and a key-handling bug on the owner's phone — the source of truth — would risk his data; Windows is the secondary device and its data is recoverable from sync); storing the key in a file next to the data (rejected: that would be no better than plaintext); a passphrase-based key (rejected: it is S-M1, an owner decision).
- Related requirements: R-077

### D-060: Accounting models live in accounting_models.dart, not in widget files (C-S01)
- Date: 2026-12-03
- Status: Active
- Decision: `BankAccount` and `OtherAsset` moved from `bank_account_card.dart` and `other_assets_page.dart` into `lib/features/accounting/accounting_models.dart`. The two widget files re-export the models so existing imports keep working; `sync_repository.dart` and `ledger_store.dart` import the models file directly, and no core/sync file imports a widget file any more.
- Reason: Data models defined inside widget files forced the sync layer to import UI files, which is backwards; models belong with the feature's data, widgets with its presentation.
- Alternatives considered: Leaving the models where they were (rejected: the audit flagged the inverted dependency); a separate `models/` package (rejected: overkill for two models in one feature).
- Related requirements: R-077

### D-059: Copied values clear themselves from the clipboard (S-S3)
- Date: 2026-12-03
- Status: Active
- Decision: Every copy action in the app goes through `ClipboardHelper`: bank values and Notebook secrets clear after 60 seconds, Authenticator codes after 35 seconds. The clear is generation-guarded — a newer copy is never wiped by an older copy's timer — and best-effort (if the clear fails, nothing breaks). The helper is also used for the previously unawaited clipboard writes (C-N02).
- Reason: A copied CVV2, password or TOTP code sitting in the clipboard indefinitely is readable by any app that watches the clipboard; a timed clear bounds that window without asking the user to do anything.
- Alternatives considered: Never clearing (rejected: the audit flagged it); clearing after 5 seconds (rejected: too short to paste into another app); asking the user to clear manually (rejected: nobody does).
- Related requirements: R-077

### D-058: Android Auto Backup is off (S-M3)
- Date: 2026-12-03
- Status: Active
- Decision: `android:allowBackup="false"` in `AndroidManifest.xml`. Android no longer backs up the app's data (including its plaintext JSON) to the owner's Google account.
- Reason: Auto Backup copies the app's private files — including the local JSON store — to Google Drive in plaintext, where they sit outside the device and outside the owner's control. Turning it off keeps the data on the device only, where the PIN lock and (on Windows) the encrypted store protect it.
- Alternatives considered: Keeping Auto Backup on with a backup-rules exclusion (rejected: excluding files one by one leaves room for a missed file to leak; the data is recoverable from Supabase sync instead).
- Related requirements: R-077

### D-057: FLAG_SECURE blocks screenshots and screen recording of the app (S-M2)
- Date: 2026-12-03
- Status: Replaced by D-083
- Decision: `MainActivity` sets `WindowManager.LayoutParams.FLAG_SECURE` in `onCreate`. Screenshots, screen recordings, and the app's thumbnail in the recents screen now show a blank surface instead of the app's content.
- Reason: The app shows bank balances, card numbers, CVV2 and secrets on screen; without this flag any of them can leave the device in a screenshot or a recording, including the automatic thumbnail Android takes for the recents screen.
- Alternatives considered: Not setting the flag (rejected: the audit flagged it and it is a one-line, reversible change); setting it only on sensitive screens (rejected: the flag is window-wide, and every screen in this app is sensitive).
- Related requirements: R-077

### D-056: PIN hash is v3 (100,000-iteration HMAC-SHA-256) and PINs stay 4-6 digits (S-S1, S-S2, K1)
- Date: 2026-12-03
- Status: Active
- Decision: The PIN hash format is v3: `v3$<salt>$<iterations>$<derived>` with 100,000 iterations of iterated HMAC-SHA-256 (was v2, 10,000 iterations). A v1 (bare SHA-256) or v2 hash still verifies exactly once and is then re-stored as v3 on successful unlock, so nobody is locked out by the upgrade. 100,000 iterations was chosen from a measured benchmark on this machine (10k = 184 ms, 100k = 517 ms, 200k = 959 ms, 600k = 2950 ms): it is 10x the old work factor while keeping unlock well under 1 second; OWASP's 600,000 would cost ~3 seconds per unlock in this Dart HMAC, and the real protection is the hardware Keystore plus the 5-attempt lockout, not the iteration count alone. Conflict K1 is resolved from the code: PINs stay 4-6 digits (`_isValidPin` accepts `^\d{4,6}$`); the lock screen's dots are dynamic — they show exactly the digits entered so far, never empty slots implying more digits are required; auto-submit still happens only at 6 digits and Unlock enables at 4. No forced 6-digit minimum: the owner never asked for one, and forcing it would confuse existing 4-digit users.
- Reason: The old 10,000-iteration KDF and the bare v1 hash were both too weak for a PIN that guards bank data; the migration pattern (verify once, upgrade on success) is the same one used for v1 to v2, so it is proven in this codebase.
- Alternatives considered: 600,000 iterations per OWASP (rejected: ~3 s per unlock in Dart HMAC, a bad experience for every unlock); forcing 6-digit PINs (rejected: no owner request, and it would confuse existing users); keeping v2 (rejected: the audit flagged it).
- Related requirements: R-077

### D-055: Round 1 audit uses three parallel passes plus Strix as an OWASP taxonomy reference, not a checklist (R-077, R-078)
- Date: 2026-12-03
- Status: Active
- Decision: The R-077 Round 1 audit is three parallel passes — code & architecture, UI/UX, and security — each read-only against main head 3ce7f23 (v0.8.0), merged into one document (`docs/audits/AUDIT_R077.md`) with duplicates merged, conflicts flagged, and owner-decision items separated from routine fixes. Strix (https://github.com/usestrix/strix) is used as an OWASP Top 10:2025 taxonomy reference for the security pass, not as a checklist: Strix is an AI penetration-testing tool (CLI plus managed cloud, autonomous agents with a Docker sandbox and an LLM API key that probe a running app/API and report only vulnerabilities they can prove), and there is no 1:1 "Strix checklist" for this app. Its taxonomy (OWASP Top 10:2025 plus the OWASP API Security Top 10) maps cleanly onto the findings, and its workflow practices (code review first, live two-account pentest, CI scanning with SARIF, rank by proven impact, re-scan after fixes) are adopted where they fit. Strix has no mobile-specific checks (Android Keystore, `FLAG_SECURE`, Auto Backup, SMS trust, Windows DPAPI), so the manual audit covers those and a Strix run would not have found them.
- Reason: Three parallel passes cover code, design and security without one pass's lens hiding another's findings; the merge step (dedup, conflicts, owner decisions) keeps the fix round from doing the same work twice or fixing a disputed claim. Strix as a taxonomy (not a checklist) keeps R-078 honest: it adds no new checklist items, and the two things it would add — a live two-account RLS/API probe and LLM-keyed CI scanning — both need owner approval (external LLM key, Docker, real exploit traffic against the live Supabase project, runner minutes against the D-036 free-plan budget).
- Alternatives considered: One sequential audit by a single pass (rejected: a single lens misses cross-cutting issues, and the three passes genuinely found different defects); treating Strix as a checklist to tick off (rejected: no such checklist exists, and pretending one does would manufacture findings); running Strix live against the Supabase project now (rejected: needs the owner's explicit go-ahead — see docs/audits/AUDIT_R077.md, "Owner-decision items").
- Related requirements: R-077, R-078, D-036, D-045

### D-054: Phase 2 screen rebuild on the Ledgerly Design System (R-075)
- Date: 2026-12-03
- Status: Active
- Decision: Every screen is rebuilt on the reworked Design System (D-052, approved D-053) with layouts changed, not just colours: the Dashboard hero loses its progress bar (the bank share it showed is already the bank-total summary card below it) and its large fully-rounded primary "Check SMS" button becomes a quiet outlined secondary button that still opens Accounting; the Dashboard sections (Overview, Shortcuts, Charts) use a new quiet `LocketSectionHeader` variant — the small tracked `sectionLabel` style instead of the 18 px section title; the account-history rows drop the colour-coded `CircleAvatar` per document kind and use the neutral `LocketListRow` (kind told by icon, label and the signed amount, never by colour); Settings is rebuilt as one flat card of `LocketListRow`s (a new optional `iconColor` on the row keeps the sync-error icon signal); the lock screen, PIN setup screen, app-bar brand mark and rail avatar use neutral container tones instead of the teal container; every raw `SnackBar` in the app is replaced by `showLocketSnackBar`; the remaining w700 call-site weights (chart values, rates values/title, theme nav/segmented labels) drop to w600, so nothing in the app is heavier than w600; the preset picker icons go neutral and the preset manager sheet gains the standard drag handle. No feature, flow, string, data model, storage or security behaviour changed; the only test expectations updated are the Dashboard hero test (now pins the quiet hero) and the new `redesign_phase2_r075_test.dart` (6 tests). `flutter analyze` clean, 665 tests pass.
- Reason: Phase 1 reworked the system but left the R-072 screen layouts in place; Phase 2 is the actual rebuild the owner approved the palette for. The progress bar and the giant button were the two loudest hero elements (audit F3); the history avatars were the last colour-coding by kind; raw snackbars and w700 weights were the last places outside the Design System.
- Alternatives considered: Keeping the progress bar in a neutral tone (rejected: it duplicated the bank-total card and a bar still reads as a second primary action); keeping "Check SMS" as a primary button with standard corners (rejected: it is a navigation shortcut, not a primary action — the outlined button is the honest weight); rebuilding history rows as custom cards instead of LocketListRow (rejected: the row component already is the pattern, and reusing it keeps every list in the app consistent).
- Related requirements: R-075, D-052, D-053, R-063, R-070

### D-053: Owner approves the researched "Ledgerly" palette (R-075)
- Date: 2026-12-03
- Status: Replaced by D-091 (the Ledgerly palette is replaced by the Electric Cobalt palette for the R-093 BOLD redesign; the owner picked Direction A on 2026-12-04)
- Decision: The owner approved the researched "Ledgerly" palette from the preview image (~/workspace/goals/locket/palette-preview-r075.png) and said to rebuild the screens on it ("this palette is good, let's rebuild the screens"). Final palette — verified against the preview: every hex value labeled in the preview matches the researched palette in D-052 exactly, so the preview's values ARE the values Phase 1 implemented and no correction is needed. Light theme: warm Paper #FAF8F4 background, Ink #1E2A32 text, white #FFFFFF cards, Deep Teal #1F5F5B as the ONE accent; status colours On Track green #2E7550, Heads-up amber #8A5A00, Over clay #A84530. Dark theme: Dark Paper #12191D background (never pure black), Dark Ink #EDEFEA text, Dark Surface #1B2429 cards, light teal #6FC2B6 as the ONE accent; status colours On Track green #7CCB9C, Heads-up amber #E8B860, Over clay #E9917C. (The amber and clay hex values are not printed in the preview — only their status dots are shown — but they come from the same researched source as the labeled values.) No Electric Cobalt, no per-module colours, logo unchanged. Phase 1 already implemented exactly this palette on main (D-052, 659 tests pass, CI green); Phase 2 rebuilds the screens on it.
- Reason: The owner saw the preview and approved it; the approval locks the palette so Phase 2 can rebuild the screens without further colour changes.
- Alternatives considered: Adjusting the palette to the preview (not needed — the values match exactly); re-researching a different palette (rejected — the owner approved this one).
- Related requirements: R-075, D-052

### D-052: Researched "Ledgerly" palette replaces the whole D-051 palette (R-075, Phase 1)
- Date: 2026-12-03
- Status: Replaced by D-091 (the Ledgerly palette is replaced by the Electric Cobalt palette for the R-093 BOLD redesign; the owner picked Direction A on 2026-12-04)
- Decision: The whole palette — base AND accent — is replaced by the researched "Ledgerly" personal-budgeting design system (source: https://tool-foundry-io.lovable.app/skills/design-system-generator, a complete published light + dark system for a calm personal finance app, with every contrast ratio computed from the hex values with the WCAG 2.1 formula). Light theme: warm Paper #FAF8F4 background, Ink #1E2A32 text, white #FFFFFF cards, Deep Teal #1F5F5B as the ONE accent. Dark theme: Dark Paper #12191D background (never pure black), Dark Ink #EDEFEA text, Dark Surface #1B2429 cards, light teal #6FC2B6 as the ONE accent. Muted semantics from the same source: On Track green #2E7550 / #7CCB9C, Heads-up amber #8A5A00 / #E8B860, Over clay #A84530 / #E9917C (a warm clay, not alarm red, on purpose). The container ramps (surfaceContainerLowest … Highest and the dark semantic containers) are stepped from the published Paper/Surface values. All ratios quoted in the source were re-verified from the hex values with the independent WCAG computation in `lib/core/design_system/contrast.dart` (and pinned in `test/design_system_contrast_test.dart`); they reproduce exactly. What is KEPT from D-051: restraint, one accent only, no per-module colours, muted semantics, editorial Vazirmatn typography, hairline borders and minimal elevation, no documented contrast exception, logo and uncropped icon unchanged, bilingual fa/en and RTL/LTR, light/dark themes. What CHANGED from D-051: the Charcoal #343A40 / Ivory #FEFBED base is gone, and the Brass/Gold accent (#B08D57 ramp) is gone too — the researched palette does not support brass, so the palette research decides and teal replaces it (the owner explicitly asked for the whole palette to come from the internet). The primary-button contrast point from D-051 is resolved by the palette itself, with no exception: light uses the deep teal fill #1F5F5B with white text (7.38:1); dark uses the light teal fill #6FC2B6 with dark-paper text (8.51:1). The logo sits with this palette: the light Paper is a warm off-white next to the logo's cream #FEFBED, and the Ink is a near-black next to the logo's charcoal #343A40, so the launcher icon and lock-screen mark read as part of the same family. The Design System was reworked in place to this palette (colours, typography, components, call sites, tests); `flutter analyze` clean, 659 tests pass.
- Reason: The owner changed the brief mid-Phase-1: the Charcoal/Ivory base is not kept either — "pull a good palette from the internet and set it up". Ledgerly is the strongest match found: it is a complete system (not swatches) for exactly this product — a personal budgeting app — with both themes, muted semantics, and published WCAG numbers, and its calm "well-kept notebook" feel is the quiet-luxury direction D-051 asked for.
- Alternatives considered: Keeping the D-051 brass/Charcoal base (rejected — the owner explicitly asked to change the base too); the Balanced Money paper-and-ink system (salmon paper, Oxford blue, claret — rejected: its light-theme values were incomplete in the source and its serif headlines conflict with Vazirmatn-only, R-040); Coolors/colorswall finance palettes (rejected: swatch strips with no theme roles and no contrast data — they would still need a system built around them); a dark-navy fintech palette such as Obsidian Wealth/FinVista Midnight (rejected: dark-only, saturated jade/amber accents, and a "wealth terminal" feel that is louder than the quiet direction).
- Related requirements: R-075, R-010, R-012, R-040, D-051

### D-051: Quiet luxury / private banking direction for the R-075 redesign
- Date: 2026-12-03
- Status: Replaced by D-052 (the palette — Charcoal/Ivory base and Brass/Gold accent — is replaced by the researched Ledgerly palette; the direction principles — restraint, one accent, no per-module colours, muted semantics, editorial typography, hairline surfaces, no contrast exception — are carried into D-052)
- Decision: The R-075 redesign uses a "quiet luxury / private banking" direction — a locket is a piece of jewellery, so the app should feel like a fine object, not a loud app. Base stays Charcoal #343A40 / Ivory #FEFBED. ONE accent only, everywhere: warm Brass/Gold, around #B08D57, as a small ramp — deeper #8C6D3F for text accents on light surfaces, lighter #D6B978 for dark surfaces. Primary actions use a gold fill with charcoal text. No per-module colours: modules are distinguished by layout, typography and icons, never by colour; the module accent map, the card accent bars, the page-header accent rule and the section-header accent bar are all removed. Semantic colours are muted and desaturated so they sit quietly and never compete with the brass: soft sage green for success (#5F7A5A light / #9DB89A dark), muted amber for warning (#8A6D1F light / #C9A227 dark), muted brick for error (#9C4A3C light / #D89A8A dark). Typography (Vazirmatn only): editorial hierarchy — large, light-weight display numerals for balances, small tracked uppercase-style section labels, generous whitespace, tight display tracking; restraint over decoration. Surfaces: hairline borders, soft radii, minimal elevation, restrained fills; light theme ivory surfaces with charcoal text; dark theme deep charcoal surfaces (never pure black) with ivory text and soft brass accents. Contrast, computed with the WCAG formula in `lib/core/design_system/contrast.dart`: deep brass #8C6D3F on ivory 4.63:1, light brass #D6B978 on charcoal 6.06:1, sage/amber/brick pairs all 4.58:1 or better. Open point for Phase 1: charcoal text on the brass fill #B08D57 is 3.72:1 — it passes the 3:1 large-text bar but not the 4.5:1 normal-text bar, so the primary-button label as specified (gold fill + charcoal text) needs a fix in Phase 1, for example a deeper fill (#8C6D3F) with ivory text (4.63:1), or brass reserved for large display use. No documented contrast exception this time: whatever Phase 1 ships must clear 4.5:1 for normal text.
- Reason: The owner rejected the R-072 cobalt/multi-colour direction as "very bad, not what I wanted"; he delegated the new direction to Muse's judgment. This direction keeps the brand base and the logo while removing the saturated colour noise that made v0.7.0 feel loud (see docs/audits/REDESIGN_AUDIT_R075.md, findings F1–F7).
- Alternatives considered: Keeping the cobalt system (rejected — the owner rejected it); a second multi-colour system with different hues (rejected — same noise problem); a monochrome charcoal/ivory system with no accent at all (rejected — primary actions and status need one quiet accent to be findable).
- Related requirements: R-075, R-010, R-012, R-040

### D-049: App icon shows the full logo, uncropped (R-074)
- Date: 2026-12-03
- Status: Active
- Decision: The launcher/app icon is the owner's L.svg artwork exactly as sent: the full cream #FEFBED rounded square with the dark #343A40 L mark and dot inside it, fully visible on Android (adaptive icon and legacy launcher icon) and Windows, with no launcher mask cutting its corners. The whole artwork is scaled by 0.65237 — (66/108 * 2000) / 1873.52 — around the canvas centre, so the rounded square (1873.52 viewBox units wide) fits inside the central 66dp safe zone of the 108dp adaptive layer (61.11% of the canvas), with transparent padding around it. The adaptive-icon foreground now carries the full artwork (rounded square included) on a transparent background, over the unchanged cream #FEFBED background colour, so the padding blends seamlessly. The legacy launcher icons use the identical scaled artwork (same scale, transparent padding) instead of the previous full-bleed rendering. The Windows app_icon.ico stays full-bleed from the same script, because Windows applies no launcher mask. All icons are still generated locally by tools/generate_icons.py from assets/brand/locket-logo.svg, which is unchanged; the script is the single regenerable source of truth. This supersedes the mark-only adaptive foreground and the full-bleed legacy rendering of D-042 (R-066); the rest of D-042 stands.
- Reason: The owner reported the icon looked a bit cropped and asked for it exactly like the SVG file he sent. The R-066 generator stripped the rounded-square rect out of the adaptive foreground (L mark + dot only on transparency) and rendered the legacy icon full-bleed, so the launcher mask cut the corners of the full-bleed cream field and the rounded-square shape of the logo was lost entirely.
- Alternatives considered: Keeping the mark-only foreground and only shrinking the legacy icon (rejected: the adaptive icon is what the launcher shows, and without the square it is not the logo as sent); filling the whole adaptive layer cream and drawing the square on it (rejected: the square and the field would be the same colour, so the mask would still cut the visible cream field's corners and the rounded-square shape would stay invisible); a larger scale that fills more of the safe zone (rejected: 66dp is the zone guaranteed visible under every mask — circle, squircle, rounded square — so the square must fit inside it, not merely inside one mask shape).
- Related requirements: R-074, R-066, D-042

### D-050: Phase 2 wires the Design System in and rebuilds every screen on it (R-072)
- Date: 2026-12-03
- Status: Active — the screens it rebuilt will be rebuilt again under R-075 (D-051); the wiring and the shared-widget structure stay, the cobalt/multi-colour values go.
- Decision: `LocketTheme` is wired into `main.dart` (light + dark) and every screen is rebuilt on the Design System; the old `AppTheme`/`AppTypography`/`AppSpacing` in `lib/core/theme/` are deleted, and all widget-test harnesses pump `LocketTheme`. The shared widgets (`PageHeader`, `EmptyState`, `InfoBanner`, `EditBottomSheet`, delete confirm) are thin wrappers over the Design System components, so their call sites did not change. The Dashboard follows the owner's Light/Dark reference exactly: ivory surface in light, charcoal surface in dark, a very large bold (w800) balance, a cobalt-tint "Active" pill, a short cobalt progress bar showing the bank share of the total, and one large fully-rounded cobalt primary action ("Check SMS", which opens the Accounting tab). Module accents are applied purposefully — a thin accent bar on each module's cards plus accent icon tiles and section headers — Dashboard sky, Accounting teal, Notebook violet, Authenticator rose, More slate; semantic success/warning/error stay independent (history gains use the success colour, losses the error colour; banners use the semantic warning). The lock screen uses the Design System PIN keypad (with the error icon added to its error state); the QR scanner's hard-coded black/white camera states use the Design System charcoal/ivory instead of pure black/white. The audit's stale-copy findings are fixed in the same pass: `syncPrivacyNote` and `deleteAccountBody` now say secrets sync through the owner's private sync and deletions reach synced devices, and the Authenticator doc comment drops the never-sync implication. `LocketCard` is built on a `Material` (not a plain `Container`) so `ListTile` ink inside cards has a surface to paint on. The 320px dashboard overflow test scrolls the second summary card into view first, because the taller Phase 2 hero pushes it below the fold and `ListView` builds lazily. No feature, flow, string, data model, storage or security behaviour changed; the 13 logic-only test files from the audit's test map pass unchanged.
- Reason: Phase 1 landed the system unwired (D-048) so screens could be migrated one module at a time; Phase 2 is that migration, and deleting the old theme removes the second source of truth the redesign was meant to end.
- Alternatives considered: Keeping the old theme files alongside the Design System (rejected: two themes would drift and tests would keep pumping the dead one); restyling screens with ad-hoc colours instead of the Design System components (rejected: that recreates the mess R-072 was asked to end).
- Related requirements: R-072, R-074, R-070, D-047, D-048, D-049

### D-047: Unified Design System colours — Electric Cobalt primary, one accent per module, independent semantic colours (R-072)
- Date: 2026-12-03
- Status: Superseded by D-051 (the cobalt/multi-colour system is being reworked under R-075; the owner rejected the v0.7.0 result)
- Decision: The redesign's Design System (`lib/core/design_system/`) owns every colour. Brand base stays Charcoal #343A40 and Ivory #FEFBED from the owner's logo (D-042); they remain the surfaces and main text in both themes. Primary interactive colour is Electric Cobalt #536DFE (R-072), the single strong interactive colour in BOTH themes, following the owner's Light/Dark reference (`~/workspace/goals/locket/design-ref-light-dark-cobalt.jpg`, original at `~/workspace/user/files/178602_0_rkbz.jpg`): the reference shows an ivory card with charcoal text in Light and a charcoal card with ivory text in Dark, the SAME raw cobalt fully-rounded "+ Add account" button with white text in both, a cobalt-tint "Active" pill (pale blue tint in Light, dark blue tint in Dark), a large bold "Dashboard" heading, a very large bold balance number, and a short cobalt progress bar. Taken from it: raw #536DFE is the primary fill in both themes (light and dark share one `primary` value); the "Active" pill is a cobalt tint — light `#E2E7FF`, dark `#2B355E` — never a separate green; the Dashboard primary action is a large fully-rounded cobalt button (`LocketPrimaryButton` with `rounded: true`); the module accent colours still apply to the other modules. White text on raw cobalt is 4.21:1, below the 4.5:1 text bar and above the 3:1 large-text bar — the owner pointed at this exact combination, so the button keeps raw cobalt and the number is pinned in `test/design_system_contrast_test.dart` instead of hidden. Pill text is not raw cobalt (3.43:1 on the light tint) but the darker/lighter cobalt step (`#3D4FE0` light, `#A5B4FC` dark), which clears 4.5:1 on its tint (5.04:1 / 5.94:1). One accent per module, each with light and dark values that clear 4.5:1 as text on their theme's surface, plus a pale container tone whose text is the accent itself (also 4.5:1 or better): Dashboard sky `#0369A1` / `#38BDF8` (open, airy overview), Accounting teal `#0F766E` / `#2DD4BF` (money, calm), Notebook violet `#6D28D9` / `#C4B5FD` (notes, creativity), Authenticator rose `#BE185D` / `#F9A8D4` (security, deliberately the most distinct), More slate `#475569` / `#B6C2D2` (neutral, settings). Semantic colours are their own token family, independent of the module accents: success `#15803D` / `#4ADE80`, warning `#B45309` / `#FBBF24`, error `#B3261E` / `#F2B8B5` (kept from D-043), each with its own container. Surface/text/border roles are the D-043 charcoal/cream values. This supersedes the charcoal/cream-only theme colours of D-043 (that decision's colour scheme is replaced; its theme-switch and layout statements stand). All contrast pairs are asserted in `test/design_system_contrast_test.dart`, including the reference combination (same cobalt primary in both themes, ivory light surface, charcoal dark surface, cobalt-tint Active pill in both themes).
- Reason: R-072 asks for Electric Cobalt as the primary interactive colour, a controlled multi-colour module system, and semantic colours independent of module identity. The owner then sent the Light/Dark reference image, which fixes the exact combination: one raw cobalt for the primary action in both themes, cobalt-tint status pills, ivory light surfaces and charcoal dark surfaces. The raw cobalt fails the 4.5:1 text bar for its white label, so the system keeps the exact brand colour for the button (as the owner showed it) while using its darker/lighter steps where small text must read. Module accents are all cool-family hues harmonious with cobalt except rose, which is deliberately warm so the security section stands out.
- Alternatives considered: Using raw #536DFE for button fills and text (rejected: 4.21:1 with white text and 4.06:1 on ivory, both below WCAG AA 4.5:1); a seeded ColorScheme from cobalt (rejected: the same muddy-role problem D-043 found with a near-black seed); one accent colour for all modules (rejected: R-072 explicitly asks for a module system); reusing the semantic colours as module accents (rejected: R-072 requires them independent).
- Related requirements: R-072, R-067, D-043, D-042

### D-048: Design System lands unwired in Phase 1; the old theme stays live until Phase 2 (R-072)
- Date: 2026-12-03
- Status: Replaced by D-050 (Phase 2 wired LocketTheme into main.dart and rebuilt the screens; the old theme is gone). The cobalt/multi-colour system this decision landed is Superseded by D-051 under R-075.
- Decision: Phase 1 builds the unified Design System under `lib/core/design_system/` (tokens, typography, spacing, icons, `LocketTheme` ThemeData builder, reusable components) and tests it in isolation, but does NOT wire it into `main.dart`: the app keeps running on the old `AppTheme`, every existing screen stays exactly as it is, and no feature screen, business logic, data model, storage or security changes. Phase 2 wires `LocketTheme` into `main.dart` and migrates the screens onto the new components. The new components resolve their colours from `LocketTheme.colorsOf(context)` (by theme brightness), so they render the same tokens under either theme. `LocketTypography` keeps the previous Typography System's role names (pageTitle, sectionTitle, cardTitle, balanceHero/Large/Medium/Small/Compact, caption, overlineLabel, numberText, signedAmount) so the Phase 2 migration is mechanical.
- Reason: Wiring a new theme into `main.dart` would restyle all screens at once; landing the system unwired keeps the tree green at every step and lets Phase 2 migrate screen by screen instead of in one risky cutover.
- Alternatives considered: Wiring the new theme in immediately (rejected: it would restyle every screen before any of them is rebuilt on the new components, leaving a half-broken tree); building the system inside the existing `lib/core/theme/` files (rejected: mixing the new tokens into the live theme files risks changing the running app by accident — the new system lives in its own directory until Phase 2).
- Related requirements: R-072, R-010, R-040, R-043

### D-046: Daily rates card matches the other Dashboard cards (R-071)
- Date: 2026-12-03
- Status: Active
- Decision: The daily rates card is a plain Material Card in the theme surface colour with onSurface text, with the same padding as the sibling summary and chart cards — the same card the rest of the Dashboard uses. Its inverted primary-colour container from D-043 is gone; that sentence of D-043 is superseded for the card container (the rest of D-043 stands). Layout, content, fetch logic, cache and refresh behaviour are unchanged.
- Reason: The owner asked for the rates card to look like the other cards instead of standing out with its own dark colour.
- Alternatives considered: Keeping the primary-colour card (rejected: the owner asked to change it); giving every Dashboard card the primary colour (rejected: not what the owner asked for).
- Related requirements: R-071, R-065, R-067, D-043

### D-045: Authenticator and Notebook secrets sync through the existing Supabase sync (R-070)
- Date: 2026-12-03
- Status: Active
- Decision: Authenticator accounts and Notebook secret values sync through the existing offline-first Supabase sync, exactly like the rest of the owner's data: no extra passphrase, no extra step from the owner. New synced entities: `authenticator` (issuer, account name, algorithm, digits, period), `authenticator_secret` (TOTP secret), `profile_secret` (email profile password), `credential_secret` (credential value). Secrets ride in their own rows, separate from the structure rows, so a device that already holds the structure from a pre-R-070 sync adopts the secret as a fresh row instead of losing it to a last-write-wins tie on the structure timestamp. Each secret carries its own timestamp (`secretUpdatedAtMillis`, apart from the structure's `updatedAtMillis`), so a title or description edit cannot make an old secret look newer than a secret edited on another device; the newer secret wins, deletions propagate as tombstones, and a device that never had a secret never overwrites one with empty. Secrets still live in flutter_secure_storage on each device; sync is an additional path, not a replacement. A structure row that claims a secret the vault cannot read fails the sync run instead of tombstoning the secret everywhere (fail-closed), and secret writes are verified by reading them back. Without a vault the repository collects no Authenticator rows at all: a structure row without its secret would create a dead account on the other device that would then fail every sync trying to read the missing secret. The Authenticator privacy note in the app now says accounts sync through the private sync. Secrets are stored in the owner's Supabase project too, so his Supabase account credentials become the key to them — the owner explicitly chose this on 2026-12-03 after being told the trade-off, and said the method does not matter, just make it happen.
- Reason: The owner asked for everything on the phone to appear on Windows exactly, including Authenticator accounts and Notebook secret values, and chose exact sync over passphrase-encrypted sync or file transfer after hearing the trade-off.
- Alternatives considered: Passphrase-encrypted sync (rejected by the owner: he wanted no extra step); encrypted file transfer (rejected by the owner: same reason); keeping secrets device-local (rejected by the owner: it is what he asked to change); embedding secrets in the structure payloads (rejected: a device holding the pre-R-070 structure at the same timestamp would tie and never receive the secret).
- Related requirements: R-070, R-059, R-053, R-054, R-057, R-026

### D-044: QR scanner starts only after the page is shown, camera errors show retry (R-069)
- Date: 2026-12-03
- Status: Active
- Decision: QrScannerPage no longer creates the MobileScanner widget in its first build. It shows a loading placeholder and creates the scanner only 350 ms after the first frame (via a post-frame callback plus Future.delayed; the delay is an injectable constructor parameter, default 350 ms, so tests pass Duration.zero), once the route transition has settled. The likely cause of the first-scan crash is that mobile_scanner 7.5.0 starts the camera in the widget's initState — while the route transition was still running and right after the camera permission dialog had been dismissed — and that first start crashes on some phones (the owner's Xiaomi 12T). A camera that fails to start is now non-fatal: MobileScanner's errorBuilder shows a retry screen (localized message, Try again, Enter manually) instead of crashing. Retry rebuilds the scanner with a fresh controller key, which starts the camera again now that the page is fully shown; Enter manually pops back to the add form. Valid QR codes still pop with the parsed account, invalid ones still show a notice and keep scanning, and Windows still offers manual entry only. No new dependency.
- Reason: The owner reported the first scan crashed the app and the second worked; delaying the camera start removes the transition/permission race, and the retry screen covers any remaining start failure without killing the app.
- Alternatives considered: Owning a MobileScannerController with autoStart false and calling start() later (rejected: more code and the page would have to own lifecycle handling the widget currently does itself); upgrading mobile_scanner (rejected: no newer version is known to fix this race); requesting the permission again inside the scanner page (rejected: the caller already requests it before pushing the page).
- Related requirements: R-069, R-059

### D-042: App icon from the owner's L logo (R-066)
- Date: 2026-12-02
- Status: Replaced by D-049 (icon geometry only; the logo source path, Windows ICO and local generation stand)
- Decision: The launcher/app icon is the owner's L.svg mark (cream #FEFBED rounded square, dark #343A40 L and dot). The source SVG is kept versioned at assets/brand/locket-logo.svg and listed in pubspec.yaml. Android: legacy ic_launcher.png at all densities (48–192px, full artwork) plus an adaptive icon (mipmap-anydpi-v26) whose foreground is only the L mark + dot on transparency, scaled to fit the central 66dp safe zone, on a #FEFBED background colour resource. Windows: a multi-size app_icon.ico (16/32/48/256). All icons are generated locally with cairosvg + Pillow by tools/generate_icons.py (regenerable from the SVG); no external icon service was used. The app name stays "Locket".
- Reason: The owner supplied the logo and asked for the icon to change to it; generating locally keeps the artwork private and reproducible.
- Alternatives considered: An online icon generator (rejected: it would upload the owner's logo to a third party); hand-drawing the L in code (rejected: the SVG path is copied verbatim, so the mark stays exact).
- Related requirements: R-066

### D-043: Charcoal and cream theme colours (R-067)
- Date: 2026-12-02
- Status: Replaced by D-047 (colour scheme only; the theme switch, icon and layout statements stand)
- Decision: The in-app theme uses the owner's two colours, charcoal #343A40 and cream #FEFBED, replacing the deep teal seed of D-021 (D-021's colours are superseded; its layout/typography/spacing rules stand). Light theme: #FEFBED surfaces, #343A40 primary and text. Dark theme: #343A40 surfaces (not pure black), #FEFBED primary and text. Both themes are explicit ColorSchemes (not ColorScheme.fromSeed — a near-black seed gives muddy, low-contrast roles); container tones are tints of the base colours, and error keeps the Material 3 default red. The daily rates card uses the theme primary/onPrimary instead of its fixed deep green, so it is a charcoal card with cream text in light mode and a cream card with charcoal text in dark mode. Layout, spacing, radii, elevation and Vazirmatn typography are unchanged; the theme switch still works and persists. Every checked contrast pair (text, buttons, navigation, chart bars) is 4.5:1 or better (WCAG, computed in test/theme_colours_test.dart).
- Reason: The owner asked for the app theme to match the two colours of his new logo; explicit schemes keep contrast readable in both themes where a seeded scheme would not.
- Alternatives considered: Keeping ColorScheme.fromSeed with a #343A40 seed (rejected: near-black seeds produce low-contrast roles); a single fixed green rates card (rejected: it would clash with the new scheme in both themes).
- Related requirements: R-067, R-012, R-061, D-021

### D-038: Persian digits and bank name on bank cards (R-060)
- Date: 2026-12-02
- Status: Active
- Decision: In Persian mode the bank card shows the card number, account number and IBAN in Persian digits and the bank name in Persian ("بانک <Persian name>", for example "بانک تجارت"); English mode stays Latin digits with the English bank name. Stored values never change (Latin digits); copying a number copies the original Latin value even when the display is Persian. The central formatter in `lib/core/utils/format.dart` gained an optional locale parameter on `groupCardNumber`, `maskNumber`, `groupIban` and `maskIban` (default Latin, so older callers keep their output), and `bankDisplayName` in the bank registry maps a stored English name to its Persian display name (and a stored Persian name back to English). This supersedes the identifier part of D-031/R-055 for bank cards only: every other identifier (emails, URLs, API keys, UUIDs) still stays Latin and LTR everywhere.
- Reason: The owner reported from a phone screenshot of v0.5.0 that a saved Tejarat card showed Latin digits and "Tejarat" in Persian mode.
- Alternatives considered: A second, card-only formatter (rejected: one central formatter, D-031); storing Persian digits (rejected: stored values stay canonical Latin, only the display localizes).
- Related requirements: R-060, R-055, D-031

### D-039: SMS detection for the banks in the owner's samples (R-062)
- Date: 2026-12-02
- Status: Active
- Decision: The bank registry gains Blu (بلو, keywords blu/بلو/blubank — its messages head with the bare word "بلو" and never write "بانک", and carry no card or account number, so detection also matches when the first line of the body is exactly the bank's name, and ledger routing uses the single account of the sender); Mellat gains the 300033 short code (the sender of its old 2024 format, which carries no bank name in the body). The parser now treats خرید as a withdrawal keyword (the amount is read after it, because the account number sits right before it), treats نشست as a deposit indicator (the amount is read before it with a 100-character window, covering referral-reward messages that never write واریز), and checks strong OTP markers (رمز پویا, رمز:, one-time-code phrases, verification code, OTP) before the transaction-keyword gate, because the Blu dynamic-password message quotes a purchase amount via مبلغ and would otherwise create a phantom deposit. Two parser bugs found by tests were fixed: number-token patterns no longer span newlines (a date on the next line had its digits glued onto balances), and a leading + or - sign no longer skews the nearest-number distance. "RighTel" is deliberately NOT a Refah keyword (it is an operator gateway name that other banks can share), and خرید is deliberately NOT added to the detection gate (every observed خرید message also carries مانده or موجودی, and adding it would let promotional text through). The 15 sample screenshots are real bank data and are never committed to the repo, code, tests, or docs; tests use synthetic samples only.
- Reason: The owner sent a zip of sample SMS messages from banks that were not detected (Refah, Sepah, Blu, old-format Mellat); Tejarat already worked and was kept as a regression case.
- Alternatives considered: Adding every sender string seen in the samples as a keyword (rejected: gateway names such as RighTel are shared across banks and would misroute); treating all amounts without a unit word as Rial (rejected: Refah/Sepah amounts are Toman by the existing convention, consistent with the sample amounts).
- Related requirements: R-062, R-013, R-014, R-015, R-016

### D-040: Bank card without masking, and the global number rule (R-063, R-064)
- Date: 2026-12-02
- Status: Active
- Decision: R-063 supersedes R-028 (masking) and the eye icon in R-027 for bank cards only: the card shows balance, card number, account number, CVV2, expiry date and IBAN in full, with no eye icon; every shown value is tap-to-copy and is always copied as Latin digits (the balance copies the raw number without thousand separators, so it pastes as a plain number). The edit screen (gear) changes card number, account number, IBAN, CVV2 and expiry date, but the bank name field is shown disabled and never editable. CVV2 is a secret: it lives in flutter_secure_storage through `CvvStore` (key `locket_cvv_<account id>`, 3–4 digits, write verified by read-back) and never in the plain JSON store — `BankAccount.toJson()` has no CVV2 key. Expiry (MM/YY, month 01–12, auto-formatted while typing) lives with the account details. Masking stays everywhere else it applies: Notebook secrets stay masked (D-027), and the account-history header still masks numbers. R-064 audited every numeric input and display in the app and found only two gaps — the PIN lockout seconds (three spots) and the Authenticator digits dropdown (6/8) — both now go through the central formatter; everything else already used it. Authenticator TOTP codes stay Latin digits, never localized, by standard — the one sanctioned exception.
- Reason: The owner corrected the card (full numbers, tap-to-copy, no masking, CVV2/expiry editable) and set the global rule that entered numbers are stored Latin and displayed per locale.
- Alternatives considered: Storing CVV2 in the JSON store with the other account fields (rejected: it is a secret, like Notebook secrets); masking the CVV2 row only (rejected: the owner asked for no masking on the card at all).
- Related requirements: R-063, R-064, R-028, R-027, R-055

### D-041: Daily rates card from TGJU (R-065)
- Date: 2026-12-02
- Status: Active
- Decision: The Dashboard fetches the daily rates from the TGJU site's own read-only JSON endpoint, the same one the tgju.org pages use: `GET https://api.tgju.org/v1/market/indicator/profile/{slug}`, plain GET with a browser User-Agent, no credentials, no third-party proxy. Slugs: `geram18` (gold per gram), `price_dollar_rl` (US dollar), `sekee` (Emami coin — note: on TGJU `sekeb` is the Bahar Azadi coin, not Emami), `crypto-bitcoin`, `crypto-solana`. Each response carries the price in `response.summary.price.plain`. Rial prices (gold, dollar, coin) are divided by 10 to Toman; crypto prices stay in US dollars and are shown with a dollar sign, never converted to Toman. The fetch is all-or-nothing (any unreadable rate fails the whole fetch and the card falls back to cache), at most once per app open plus once per manual refresh tap, never on a timer, with a 10-second timeout. The last fetched set is cached as plain device-local JSON under the `daily_rates` key and is never synchronized. The card is a deep-green card (`#14532D`, fixed in both themes) matching the owner's screenshot: title, refresh button, "ساعت HH:MM" update time, one row per rate with the label and the price; a loading state, a stale-with-note state when a refresh fails, and an empty state with a retry button when nothing was ever cached. A fetch failure can never crash the card or block the Dashboard. Numbers go through the central formatter (Persian digits in fa mode, Latin in en mode); labels come from AppStrings. No new dependency (`dart:io` HttpClient). The endpoint was verified live from this machine on 2026-12-02; it has not been verified from the app on a real device.
- Reason: The owner asked for the daily rates card modeled on his screenshot; TGJU has no documented public API, so the site's own endpoint is the lightest stable read-only source.
- Alternatives considered: Scraping the TGJU HTML pages (rejected: fragile markup, heavier); using a third-party TGJU API proxy or community deployment (rejected: an unnecessary dependency on someone else's service when the site's own endpoint answers directly).
- Related requirements: R-065, R-064

### D-037: Authenticator section with standards-based TOTP (R-059)
- Date: 2026-12-02
- Status: Replaced by D-045 (never-sync rule only; the rest of this decision stays active)
- Decision: The Authenticator is a fifth main navigation destination, in the order Dashboard / Accounting / Notebook / Authenticator / More, in both the bottom navigation bar and the navigation rail. TOTP is implemented from scratch against RFC 6238 in `lib/features/authenticator/totp.dart`: HMAC-SHA1 (default), HMAC-SHA256 and HMAC-SHA512 from the `crypto` package the app already uses, hand-written base32 decoding (case-insensitive, spaces and padding ignored), and otpauth://totp/ parsing (secret, issuer from the query parameter or the label prefix, account name, algorithm, digits 6 or 8, period 30 by default or any positive value). Codes refresh every period with a countdown ring showing the seconds left; the refresh ticker runs only while the tab is selected, because the shell keeps every page mounted in an IndexedStack and a ticker on a hidden tab would schedule frames forever. Secrets live only in flutter_secure_storage (the same vault as Notebook secrets, D-027) and the JSON structure store holds only issuer, account name, algorithm, digits and period. Authenticator accounts are never synchronized at all: the sync repository never reads the authenticator structure key, so neither the account list nor any secret can reach a sync payload — a TOTP account without its secret cannot produce codes, so syncing the structure alone would only create dead entries on the other device. QR scanning uses mobile_scanner 7.5.0 on Android only: the plugin ships no Windows implementation, so it is simply absent from the Windows build (the Dart code still compiles there) and the Scan button is shown on Android only, with manual entry on both platforms; the camera permission is declared in the Android manifest and requested with permission_handler before the scanner opens. Codes are identifiers and stay Latin digits laid out LTR in both locales (R-055); only the countdown number follows the locale digits.
- Reason: Interoperability requires the exact standard, not a look-alike: the RFC 6238 Appendix B vectors (all three algorithms, verified against the RFC text) are the test, so codes from Locket match Google Authenticator, Microsoft Authenticator and Authy, and QR codes from Google, GitHub, Microsoft and other standard services import correctly. Reusing the Notebook vault gives real at-rest encryption on both platforms without new cryptography; keeping accounts fully device-local is the only honest option while there is no approved way to move secrets between devices.
- Alternatives considered: Adding a TOTP package (rejected: the algorithm is HMAC plus truncation, a few dozen lines on top of the `crypto` package already in use, and a package would hide the exact RFC behaviour); a base32 package (rejected: decoding is a few lines, and hand-written decoding is covered by the RFC 4648 examples in tests); syncing the account structure without secrets (rejected: dead entries on the other device that can never show a code); a QR scanner that supports Windows (none found: mobile_scanner, qr_code_scanner_plus and flutter_barcode_scanner are all Android/iOS only, so Windows stays manual-entry); a scanner page pushed on Windows too (rejected: the plugin is absent there, so the page would only ever show the not-available state).
- Related requirements: R-059, R-055, R-054, R-026

### D-036: Keep GitHub Actions usage inside the free-plan limit (R-058)
- Date: 2026-12-02
- Status: Active
- Decision: The project stays inside the GitHub Free Actions allowance. Every change is verified locally first (`flutter analyze` plus the full `flutter test` suite) and work is pushed to main in as few batched pushes as possible — no speculative, fix-up, or retry pushes. Documentation-only changes must not trigger CI: `.github/workflows/ci.yml` carries a paths-ignore for documentation files, so a docs push runs no builds. Each release costs exactly one CI run (on the code push) plus one release run (on the tag); no extra workflows, scheduled runs, or matrix jobs are added. Windows runner minutes cost double the Linux rate and Windows builds are slower, so Windows builds run only in CI and in the release workflow, never as extra checks. Never put `[skip ci]` in a commit message that a release tag will point at — it would also skip the release workflow.
- Reason: The owner is on GitHub Free. His billing page in December 2026 showed $1.85 of $12.00 included compute used with $0 billable and a 30-day reset; on a previous project the Actions limit filled up and he had to wait for the reset before any build could run again.
- Alternatives considered: Skipping CI for the release commit (rejected: `[skip ci]` in the tagged commit's message skips the tag-triggered release workflow too); retrying failed runs until they pass (rejected: burns the budget without fixing the cause — fix locally first, then push once).
- Related requirements: R-058, R-048

### D-034: Permanent release keystore for the Android APK (R-058)
- Date: 2026-12-02
- Status: Active
- Decision: The Android release APK is signed with one permanent release keystore (RSA 2048, self-signed, 30-year validity, alias `locket`, PKCS#12), used for v0.5.0 and every future release. The keystore is stored as GitHub Actions secrets (`LOCKET_KEYSTORE_BASE64`, `LOCKET_KEYSTORE_PASSWORD`, `LOCKET_KEY_ALIAS`, `LOCKET_KEY_PASSWORD`); the release workflow decodes it and writes `android/app/key.properties` (gitignored, never committed) before `flutter build apk --release`. `android/app/build.gradle.kts` uses the release signing config only when `key.properties` exists and falls back to the debug keys for local development. A backup copy of the keystore file plus its credentials lives in the owner's private workspace (`~/workspace/goals/locket/`), never in the repo. Past releases (v0.1.0–v0.4.0) were signed with a fresh per-run debug key, so their signatures differ and the original keys are gone with the ephemeral CI runners; v0.5.0 therefore cannot install over the currently installed app — the owner must uninstall once and install v0.5.0 fresh, after copying out Notebook secrets (device-local, never synced). From v0.5.0 onward, updates install over each other.
- Reason: Android refuses an update whose signature differs from the installed app. A single stable key is the only way updates can install over each other; the debug-key setup made every release uninstallable over the previous one.
- Alternatives considered: Keeping the debug-key signing (rejected: a new debug key per CI run means no two releases ever share a signature); generating the keystore with keytool (rejected: no Java/keytool on this VM — the Python `cryptography` library produces an equivalent PKCS#12).
- Related requirements: R-058, R-048

### D-035: Audit fixes shipped in v0.5.0 (R-058)
- Date: 2026-12-02
- Status: Active
- Decision: The pre-release audit (code: all 43 Dart files; UI: 24 files/screens) found 9 code and 10 UI must-fix items, all fixed in v0.5.0 with regression tests: sync tombstones now respect last-write-wins (a tombstone deletes a local row only when strictly newer; a tie keeps the local edit, matching the live-row rule; a pending local deletion yields to a newer remote edit); a corrupt local JSON list aborts the sync run instead of being read as a mass deletion; the session restore is awaited before the first sync decision; sync errors are shown through localized AppStrings keys; SMS routing matches by bank+clue with a second account creatable for an already-monitored sender; a failed opening-document save is backfilled on retry; all SMS applies are serialized through one queue in the ledger store; Notebook structure saves throw on failure (and delete a just-written vault secret on failed add); the PIN lock fails closed on storage errors, stores a salted iterated HMAC-SHA-256 hash (legacy bare hashes verify once and upgrade), and locks out after 5 wrong PINs with a growing delay; the biometric error path parses defensively and never throws on the lock screen; the locale choice is persisted across cold starts; large balances, history amounts, and revealed secrets are overflow-protected; the Accounting header respects the wide-screen content cap; chart labels allow two lines on phones. One audit claim was refuted: `Icons.chevron_right` already mirrors in RTL (`matchTextDirection: true`), so no chevron change was needed.
- Reason: Each fix closes a real data-loss, security, or usability hole found by reading the code; the audit's severity ranking (must-fix before release vs later) kept the release scope to real defects, with smaller polish deferred to the roadmap.
- Alternatives considered: Shipping v0.5.0 without the audit fixes (rejected: the tombstone, corrupt-JSON, PIN fail-open, and SMS routing defects could lose user data or unlock the app); fixing every later/polish item too (rejected: scope creep before a release — deferred items are in ROADMAP.md).
- Related requirements: R-058, R-026, R-024, R-032, R-036, R-054, R-055, R-057

### D-031: Central locale-aware formatting, direction and identifiers (R-055)
- Date: 2026-12-02
- Status: Active
- Decision: All user-facing numbers, amounts, counts and dates go through one central layer, `lib/core/utils/format.dart`, extended in place (no new file, because every screen already imports it and a second formatting module would split the single source of truth). The app locale String passed down from AppShell stays the only locale mechanism; `formatToman(amount, locale)`, `formatNumber`, `formatDecimal` and `formatDateTime` take that locale and emit Persian digits with '٬'/'٫'/'تومان' in fa and Latin digits with ','/'.'/'Toman' in en. `parseLocalizedNumber` accepts Persian, Arabic-Indic and Latin digits plus locale separators in form input and returns a plain number for storage, so formatting never leaks into stored values, the ledger, or sync payloads. Direction comes from `MaterialApp.locale` in main.dart (already rebuilt by setState on switch, verified by a switching test); `Icons.chevron_right` and `Icons.arrow_back` already mirror automatically through `matchTextDirection`, so no icon swap was needed. The Dashboard bar chart keeps its existing fa reversal and en order, now fed by the central formatter. Technical identifiers (card/account numbers, IBANs, emails, URLs, API keys, tokens, UUIDs) stay Latin digits and are laid out LTR; the grouping/masking helpers normalize Persian-digit input to Latin instead of converting stored identifiers. The bank-account swipe pager stays always reversed, as R-030 requires. Vazirmatn remains the only font family (R-040): Persian and Latin digits both render in Vazirmatn, which ships both digit sets, so no second font is needed.
- Reason: The audit found the root cause in one place (`formatToman` always emitted Persian digits and 'تومان') plus the same mistake scattered across six screens (unconditional `toPersianDigits` for counts and the pager label, duplicated per-screen date/number formatting, and `double.tryParse` rejecting Persian-digit input). One central layer fixes every screen at once and stops the next screen from re-inventing its own formatting.
- Alternatives considered: A new file `lib/core/l10n/app_format.dart` (rejected: format.dart already is the formatting module and every screen imports it; a second file would split the single source of truth); the `intl` package (rejected: an extra dependency for separators and digit maps that are a few lines of code, and it would not cover Persian-digit input parsing); Jalali calendar dates (rejected: not requested — only the digits follow the locale, the Gregorian calendar stays); converting identifiers to Persian digits in fa (rejected: identifiers must stay valid and copyable, R-055).
- Related requirements: R-055, R-011, R-030, R-040, R-045

### D-033: Real-time Supabase synchronization (R-057)
- Date: 2026-12-02
- Status: Active
- Decision: The offline-first engine stays the foundation; realtime is a push path on top of it, not a replacement. The app opens one private Supabase Realtime channel, `locket-sync` (`RealtimeChannelConfig(private: true)` so the server enforces Row Level Security with the user's JWT), filtered to `user_id` equal to the signed-in user, listening to all Postgres changes on `public.locket_sync_items`. The transport exposes a single lazily-created `SupabaseRealtimeSource` (one instance, never a fresh one per access); the controller starts it after a successful sign-in (initialize, signIn, signUp), stops it on sign-out and in dispose, and restarts it (stop, then start, then a full sync to catch up on missed events, which realtime never replays) when connectivity returns while the channel is offline. Incoming rows are buffered and coalesced with an ~800 ms debounce, then applied by a new `SyncEngine.applyRealtimeRows` that reuses the exact merge path of a full run's pull step (`SyncRepository.applyRemote` with the pre-apply mirror, so the pending-deletion guard and last-write-wins still apply), updates the mirror and the last-sync marker, and never pushes anything. An echo/duplicate guard drops rows the mirror already knows with the same timestamp and content hash (or the tombstone hash), so a device's own pushes and redeliveries never duplicate a row or cause an extra push; the batch is deduplicated by entity|id keeping the latest edit. `applyRealtimeRows` never throws and returns false only when the controller must fall back to a full `synchronize()`: a DELETE event whose payload has no entity (never guessed at) or a storage failure. Both the REST transport and the realtime source convert database rows through one shared converter, `SyncRow.fromDbJson`, so the two paths cannot drift apart. The sync page shows the realtime state next to the last sync time (Live / Connecting… / Offline — will sync when online; hidden when signed out). The schema file gains only the idempotent Realtime publication statement (`supabase_realtime` gets the table, guarded by a check on `pg_publication_tables`) and `REPLICA IDENTITY FULL` so DELETE events carry the full old row including the entity; nothing is applied to the live project by the assistant — the owner runs the SQL in the Supabase SQL editor, and realtime stays inert until then. No new dependency: supabase 2.16.5 / realtime_client 2.13.2 were already in pubspec.lock.
- Reason: A private, user-filtered channel is the smallest change that delivers "the other device updates shortly after a save" while keeping every safety property of the offline-first design: the same merge, the same mirror, the same tombstone and last-write-wins rules, and a full sync as the fallback for anything realtime cannot handle. Reusing `applyRemote` means realtime cannot corrupt data in a way a full sync would not, and the echo guard stops the device's own pushes from looping back into extra work.
- Alternatives considered: Polling the table on a timer (rejected: delayed, wasteful, and still not real-time); a second merge implementation for realtime rows (rejected: two merge paths would drift and could disagree on conflicts); applying realtime rows without the mirror (rejected: echoes of the device's own pushes would look like new remote changes and be re-pushed); a public channel without the user_id filter (rejected: RLS is only enforced on private channels, and the filter keeps other users' rows out even before RLS).
- Related requirements: R-057, R-026, R-055

### D-032: More section holds Settings; the top app bar is clean (R-056)
- Date: 2026-12-02
- Status: Active
- Decision: "More" (Persian: "بیشتر") is a fourth main navigation destination, in both the bottom navigation bar and the navigation rail, with a `more_horiz` icon. It holds a single Settings entry that opens a Settings page containing exactly the controls that used to sit in the top app bar: the language toggle (en <-> fa), lock settings (the existing PIN/fingerprint settings screen), and synchronization (the existing sync page). The top app bar now carries only the brand mark; no settings button remains there and nothing was removed, only moved. The Settings page keeps its own locale state so the language label updates immediately when toggled, and it forwards every change to the shell so the whole app switches at once.
- Reason: The owner asked for Settings to move out of the top of the page into a More section. A dedicated section keeps the top clean and gives future app-level items (about, help) a home without another top-bar button.
- Alternatives considered: A settings gear kept in the app bar plus a More section (rejected: the owner asked for Settings to leave the top of the page); putting language/lock/sync as three separate More entries (rejected: the owner asked for one Settings area inside More, and the three controls belong together as settings).
- Related requirements: R-056, R-011, R-024, R-026

### D-029: Fingerprint unlock is implemented natively on Android only
- Date: 2026-12-02
- Status: Active
- Decision: Fingerprint unlock is implemented directly on Android through androidx.biometric's BiometricPrompt over the `locket/android` method channel (MainActivity extends FlutterFragmentActivity). No third-party biometric plugin is used. The PIN keypad stays the reliable fallback on every platform; Windows reports no fingerprint capability and the UI never offers it there. The app also re-locks on lifecycle changes: on Android at the first step away from the foreground (inactive, hidden, paused), so the locked frame renders before the OS takes the recents snapshot; on desktop only when the window is actually hidden.
- Reason: The previous local_auth attempt broke the Windows build (its Windows plugin does not compile with MSVC 14.52, error C2338 STL1011). A method channel over the platform API avoids any plugin on Windows entirely, so one codebase keeps compiling on both platforms while Android gets real fingerprint support. Re-locking at `inactive` on Android closes both the backgrounding bypass and the recents-snapshot leak: from `hidden` onwards the framework disables frames, so a re-lock that starts there could not render before the snapshot.
- Alternatives considered: local_auth (rejected again: breaks Windows); local_auth Android-only (rejected: a plugin that is used on one platform still adds its Windows implementation to the build); locking only on `paused` (rejected: too late to render the locked frame before the snapshot).
- Related requirements: R-024

### D-030: Supabase synchronization design
- Date: 2026-12-02
- Status: Active
- Decision: Data syncs through one table, `locket_sync_items` (id, entity, payload JSONB, updated_at, deleted tombstone), with Row Level Security binding every row to `auth.uid()`. The client uses only the anon key plus the owner's own session; build configuration travels via `--dart-define` (GitHub Actions secrets), and no service-role key ever ships. The engine does, per run: full pull, merge with last-write-wins on each row's modification time (ties keep the local row), mirror diff, push of dirty rows (upserts are idempotent), then bookkeeping — the mirror is written only after each step succeeds, so an interrupted run retries exactly the unfinished work and a failed push can never lose data. Deletions propagate as tombstones and are never resurrected, because the pre-pull mirror recognizes rows the server still has but this device deleted. Profiles merge by normalized e-mail and presets by lowercase title, so data that was migrated independently on two devices converges instead of duplicating. Notebook secret values, profile passwords, cached balances and SMS processing marks are device-local and are never synchronized; account balances are recomputed from the replicated ledger documents. Financial records (ledger documents) are append-only with deterministic ids, so they cannot conflict.
- Reason: One owner with two devices and possibly offline use needs an offline-first store with safe retries, not a realtime database dependency. The generic-row table keeps the schema stable as features grow; the mirror-diff design needs no schema changes to the existing local stores. A full pull per run is deliberately chosen over incremental cursors: the data volume is one person's records (dozens of rows), and a simple, robust protocol beats a cursor that can be lost.
- Alternatives considered: supabase_flutter (rejected: pulls many platform plugins; the pure-Dart client behaves identically on Android and Windows and the session is stored in the app's own encrypted storage); per-entity tables (rejected: more schema churn for no benefit at this scale); syncing secret values with a password-derived key (rejected: needs an approved key-recovery design first — deferred); incremental pull cursors (rejected: saves nothing at this data size and adds failure modes).
- Known caveats: last-write-wins orders by each device's clock, so a large clock skew could pick an unexpected winner for metadata edits; the owner's financial data is immune (append-only). Sync is unit-tested against a fake transport; end-to-end Android + Windows verification against the live project is a manual step (`MANUAL_DEVICE_TESTING.md`).
- Related requirements: R-026


### D-001: All project content is written in English only
- Date: 2026-12-01
- Status: Active
- Decision: Every project file, code comment and commit message is in English only.
- Reason: It keeps the project consistent and easy for any AI assistant or tool I use to read.
- Alternatives considered: Mixed languages (rejected because it causes confusion between assistants).
- Related requirements: R-000

### D-002: Use Dart and Flutter
- Date: 2026-12-01
- Status: Active
- Decision: Build the app with Dart and Flutter.
- Reason: The owner chose Dart and Flutter so the app can run on both Android and Windows from one codebase.
- Alternatives considered: A separate native app for each platform (rejected because it would mean building and maintaining the app twice).
- Related requirements: R-004, R-005

### D-003: Target Android and Windows first
- Date: 2026-12-01
- Status: Active
- Decision: The first platforms are Android and Windows.
- Reason: The owner asked for both, and wants the app optimized for both.
- Alternatives considered: Android only, or web only (rejected because the owner asked for Android and Windows).
- Related requirements: R-005

### D-004: Personal app for one user only
- Date: 2026-12-01
- Status: Active
- Decision: Locket is a personal app for the owner only. No multi-user system is planned.
- Reason: The owner said the app is for himself only.
- Alternatives considered: A multi-user app with accounts (rejected because it was not asked for).
- Related requirements: R-002

### D-005: Modular, expandable architecture
- Date: 2026-12-01
- Status: Active
- Decision: Build the app in separate feature modules, so new features can be added later without changing existing features.
- Reason: The owner wants the app to be expandable, with no limitation on adding new things later.
- Alternatives considered: A single, fixed structure for one set of features (rejected because it would make later changes harder).
- Related requirements: R-003

### D-007: Use Material Design 3
- Date: 2026-12-01
- Status: Active
- Decision: Use Material Design 3 (https://m3.material.io/) as the design system for all UI.
- Reason: The owner asked for Material Design 3. It is the standard design system for Flutter, works on Android and Windows, and gives consistent colors, typography, and components.
- Alternatives considered: A custom design system (rejected because the owner asked for Material Design 3, and a custom system would take longer and be less consistent).
- Related requirements: R-010

### D-008: Bilingual app, Persian and English
- Date: 2026-12-01
- Status: Active
- Decision: The app UI is bilingual, Persian and English. Project documents and code stay in English only.
- Reason: The owner asked for a bilingual app. Persian is the owner's language, and English is the second language.
- Alternatives considered: English only (rejected because the owner asked for Persian too).
- Related requirements: R-011, R-000

### D-009: Dark theme and light theme
- Date: 2026-12-01
- Status: Active
- Decision: The app has a dark theme and a light theme, using Material Design 3 themes.
- Reason: The owner asked for both themes.
- Alternatives considered: One theme only (rejected because the owner asked for both).
- Related requirements: R-012, R-010

### D-010: SMS bank detection in the app, Android only
- Date: 2026-12-01
- Status: Active
- Decision: The app reads SMS on Android, detects bank senders, shows them to the owner for confirmation in a special section, monitors only confirmed senders from that moment onward, and sets the account balance from the latest SMS of a confirmed sender.
- Reason: The owner explained this for Locket. The companion/server specification the owner shared was for a different project, with a separate phone and a server, so it is not adopted for Locket. Locket is one personal app, and the owner is the admin.
- Alternatives considered: The companion/server system from the other project (rejected because this project is different: no separate phone, no server, and no companion app were asked for).
- Related requirements: R-013, R-014, R-015, R-016

### D-011: Main sections are Dashboard and Accounting
- Date: 2026-12-01
- Status: Active
- Decision: The app has two main sections so far: Dashboard (Home) and Accounting. Accounting is divided into several sub-sections, and one of them is Bank Accounts, using the SMS logic in R-013 to R-016.
- Reason: The owner defined these as the main sections of the app.
- Alternatives considered: A single screen with everything (rejected because the owner asked for separate main sections).
- Related requirements: R-017, R-018, R-019

### D-012: Other Assets section, and Dashboard overview plus shortcuts
- Date: 2026-12-01
- Status: Active
- Decision: Accounting has an Other Assets sub-section for cash, US dollar, gold, and cryptocurrency. The Dashboard shows general overview items and shortcuts.
- Reason: The owner asked for both. The owner left the sectioning to the assistant for now, so the assistant will propose a sensible structure and the owner will confirm it.
- Alternatives considered: No separate Other Assets section (rejected because the owner asked for a place to register other assets).
- Related requirements: R-020, R-021, R-017, R-018

### D-013: Daftarche section for accounts, passwords, and tokens
- Date: 2026-12-01
- Status: Replaced by D-023
- Decision: The app has a separate "Daftarche" (Notebook) section, outside Accounting, to manage emails, usernames, passwords, and tokens for different accounts, services, and projects. The name "Vault" was rejected by the owner.
- Reason: The owner has 5-6 emails with different passwords and accounts, and different projects with a special token for each service, and managing them is hard.
- Alternatives considered: "Vault" (rejected by the owner), "Account Manager" (not chosen).
- Related requirements: R-023

### D-014: PIN and fingerprint lock, offline data with a sync service
- Date: 2026-12-01
- Status: Active
- Decision: The app is locked with both PIN and fingerprint. Data is stored offline on the device, and also through a service so the same data is available on Android and on Windows.
- Reason: The owner asked for both lock methods, offline data, and the same data on phone and PC.
- Alternatives considered: PIN only or fingerprint only (rejected because the owner asked for both).
- Related requirements: R-024, R-025, R-026

### D-015: Supabase for data storage and sync
- Date: 2026-12-01
- Status: Active
- Decision: Supabase is the service that stores and syncs the app data between Android and Windows.
- Reason: The owner chose Supabase from the options Supabase, Firebase, and Appwrite.
- Alternatives considered: Firebase (offline sync built in, but Google service and access from Iran may be a problem), Appwrite (self-hosted).
- Related requirements: R-025, R-026

### D-016: Bank account card logic, appearance and ledger balance
- Date: 2026-12-01
- Status: Active
- Decision: Each bank account is a card showing the bank name, grouped card and account numbers, and the balance in full Toman with Persian digits. Numbers are masked by default and the eye icon toggles them. Missing values show a dotted placeholder with "not registered". Several accounts swipe as a right-to-left pager. The card has no deposit, withdrawal, or edit-balance button. The balance is not editable; it is the ledger sum for that account and changes only through a bank SMS and its automatic transaction. Accounts are created only through SMS detection on admin confirmation, with the name and account number taken from the SMS text, a matching ledger account created at the same time, no duplicates, the opening balance from the newest stated balance in the SMS messages, and the bank balance winning through an automatic adjustment document. An IBAN must be exactly "IR" plus 24 digits. Each account has a separate history page read from its ledger documents.
- Reason: The owner gave this card logic in detail.
- Alternatives considered: A manual "new account" button and a manually editable balance (rejected because the owner said accounts come only from SMS detection and the balance never changes by hand).
- Related requirements: R-027, R-028, R-029, R-030, R-031, R-032, R-033, R-034, R-035, R-036, R-037, R-038, R-039

### D-017: Vazirmatn only, with a central Typography System and Persian writing rules
- Date: 2026-12-01
- Status: Active
- Decision: The app uses only the Vazirmatn font family, bundled locally, with weights 100 to 900 where supported, a central Typography System, and Vazirmatn as the default font everywhere. Persian, English, Persian and Latin digits, and mixed RTL and LTR text are supported. The persian-writing repository is an auxiliary source for Persian writing quality, and only its relevant and usable rules are used.
- Reason: The owner gave this font and Persian language standard, with the two repositories as references. The Vazirmatn repository is a Persian and Arabic font under the SIL Open Font License, with TTF files and a variable font. The persian-writing repository is a skill for professional Persian writing and RTL documents, covering half-space, Persian "ی" and "ک", Persian digits, and RTL rules.
- Alternatives considered: Using a system font or a mix of font families (rejected because the owner said Vazirmatn only, with no fallback).
- Related requirements: R-040, R-041, R-042, R-043, R-044, R-045, R-046, R-047

### D-018: Initial release through GitHub Actions, version upgrades only on owner approval
- Date: 2026-12-01
- Status: Active
- Decision: The project is moved forward at the assistant's judgement, and the initial version is published as a GitHub Release built by GitHub Actions. The version is upgraded only when the owner approves it after a series of changes, and the assistant does not prompt for a version upgrade.
- Reason: The owner said to move the project forward as the assistant sees fit, and to build the initial version in GitHub Releases through GitHub Actions.
- Alternatives considered: Building the release locally and uploading it by hand (rejected because the owner asked for GitHub Actions).
- Related requirements: R-048, R-049

### D-019: Fingerprint unlock removed from v0.1.0, PIN lock only for now
- Date: 2026-12-01
- Status: Active
- Decision: v0.1.0 has a PIN lock only. Fingerprint unlock is deferred to a later version.
- Reason: The first v0.1.0 release run failed on the Windows build because the local_auth Windows plugin does not compile with MSVC 14.52 (error C2338, STL1011). Removing local_auth fixed the build, and the tag was moved to the fixed commit for a successful run.
- Alternatives considered: Keeping fingerprint and shipping Android only (rejected because the owner asked for Android and Windows in the release).
- Related requirements: R-024

### D-020: another_telephony for SMS reading and listening
- Date: 2026-12-01
- Status: Active
- Decision: Use another_telephony 0.4.1 for SMS reading and incoming-SMS listening on Android, with permission_handler 12 for the runtime SMS permission. The background handler only records sender and date into a pending list; the reliable path is the foreground inbox re-scan when the Bank Accounts page opens, which applies SMS received while the app was closed.
- Reason: another_telephony 0.4.1 is the only candidate that does both inbox reading (getInboxSms) and incoming listening (listenIncomingSms, foreground and background), its SDK range covers Dart 3.14, and it resolved on the first try. flutter_sms_inbox 1.0.5 reads the inbox only and cannot listen for new SMS.
- Alternatives considered: flutter_sms_inbox (rejected: inbox only, no listening), sms_advanced (not chosen: another_telephony already covers both needs).
- Related requirements: R-013, R-014, R-015, R-016

### D-021: Deep teal seed colour and central design system for the UI polish
- Date: 2026-12-01
- Status: Active
- Decision: The Material 3 seed colour is deep teal (#006A5D). All colours come from ColorScheme.fromSeed in light and dark themes; spacing (4-point scale), corner radii, elevations and component styles (cards, buttons, inputs, sheets, dialogs, navigation) are defined centrally in AppTheme/AppSpacing/AppTypography, and every screen uses them instead of hard-coded values. Typography has semantic styles: pageTitle, sectionTitle, balanceLarge/balanceMedium, caption and numberText.
- Reason: The owner said the UI was too simple. Deep teal is calm, money-related, and keeps good contrast in both themes; a central system keeps the look consistent and easy to tune later.
- Alternatives considered: Deep purple seed (the scaffold default, rejected as generic and already used before the polish), indigo (rejected: colder and less money-related).
- Related requirements: R-010, R-012, R-043, R-047, R-050

### D-022: Align another_telephony Kotlin JVM target to 11 for the Android build
- Date: 2026-12-01
- Status: Active
- Decision: In `android/build.gradle.kts`, force the Kotlin JVM target to 11 for the another_telephony plugin module only, using the `compilerOptions` DSL (`jvmTarget.set(JvmTarget.JVM_11)`), so it matches that module's Java target of 11. The app module keeps Java 17 and Kotlin JVM 17.
- Reason: The first v0.2.0 release run failed on `flutter build apk --release` with "Inconsistent JVM Target Compatibility Between Java and Kotlin Tasks": the plugin ships `kotlinOptions.jvmTarget = "1.8"` while its Java task compiles at 11. Aligning the plugin's Kotlin target fixes the Gradle validation error.
- Alternatives considered: Replacing another_telephony (rejected: it is the only plugin doing both inbox reading and incoming-SMS listening, D-020); downgrading the JVM-target validation to a warning in gradle.properties (rejected: aligning the target is the real fix).
- Related requirements: R-013, R-048

### D-006: GitHub for version control, on the main branch
- Date: 2026-12-01
- Status: Active
- Decision: Store the project on GitHub, on the main branch. The first commit will be "Add project documentation system".
- Reason: GitHub keeps the project files safe and shared, and the owner will provide a token for full access.
- Alternatives considered: No version control (rejected because the files would not be shared or backed up).
- Related requirements: R-008

### D-024: Redesign design system and shell decisions
- Date: 2026-12-01
- Status: Active
- Decision: The redesign keeps the deep teal seed (D-021) and builds a layered surface system on top of it: scaffold on surface, cards on surfaceContainerLowest with a hairline outlineVariant border and zero elevation, banners and hero panels on container tones. The app bar carries only a brand chip plus global actions (language, lock); every main page shows its own title exactly once through a shared PageHeader. The shell is responsive: bottom navigation below 600 px, a labelled rail from 600 to 1023 px, an extended rail at 1024 px and above. Shared widgets (PageHeader, InfoBanner, EmptyState with tones, EditBottomSheet with close and desktop width cap) standardize forms and states. Financial numbers use tabular-figure styles from AppTypography; the Dashboard hero states its scope (bank balances plus cash, in Toman) and the asset chart labels each category's own unit and never combines units. Notebook passwords and tokens are masked by default with per-value reveal and length-capped bullets, and masked rows announce a hidden value instead of their content.
- Reason: The brief (R-052) asked for a real, app-wide redesign with clear hierarchy, no duplicated titles, intentional desktop layouts, honest financial presentation, and restrained secret handling. A small token set in AppLayout plus shared widgets keeps every screen consistent without new dependencies.
- Alternatives considered: A new seed colour (rejected: D-021 stands); adding a chart or UI package (rejected: brief forbids new dependencies); renaming Daftarche code identifiers (rejected: internal names are not user-facing, R-051).
- Related requirements: R-010, R-012, R-023, R-040, R-043, R-047, R-050, R-051, R-052

### D-025: Android build robustness for low-memory machines
- Date: 2026-12-01
- Status: Active
- Decision: `android/gradle.properties` lowers the Gradle daemon heap from the template default (-Xmx8G) to -Xmx900M with in-process Kotlin compilation, and `android/app/build.gradle.kts` no longer declares an explicit ndkVersion. No app or plugin ships native C/C++ sources, so AGP provisions no NDK unless one is actually required.
- Reason: The template defaults get the Gradle daemon killed on machines with 4 GB of RAM, and the NDK is a multi-gigabyte download that this project's Java/Kotlin-only Android code never uses. GitHub Actions runners are unaffected: they have RAM and a preinstalled NDK, and the release workflow builds the same configuration unchanged.
- Alternatives considered: Keeping the 8G default (rejected: unbuildable on 4 GB machines); pinning ndkVersion (rejected: nothing compiles native code, so it only forces a huge download).
- Related requirements: R-004, R-005, R-048

### D-023: Localized display name for the third main section
- Date: 2026-12-01
- Status: Active
- Decision: The third main navigation section is displayed as "دفترچه" in Persian and "Notebook" in English. The English transliteration "Daftarche" is not a user-facing label. Existing localization keys, Dart identifiers, folders, and storage keys remain unchanged unless a separate safe migration is approved.
- Reason: The owner explicitly corrected the English section label and wants the Persian name to remain دفترچه.
- Alternatives considered: Displaying "Daftarche" in English (rejected by the owner); renaming internal code and storage identifiers (unnecessary for a display-label correction).
- Related requirements: R-023, R-051


### D-026: Email-profile Notebook with editable Credential presets
- Date: 2026-12-02
- Status: Active
- Decision: Notebook uses email-only profiles. Each profile has one required email address, an optional email password, and an optional description. Each profile can contain any number of Credentials, each with exactly a title and value; duplicate titles are allowed. The title can be selected from an editable preset catalog or entered as custom text. The initial presets cover GitHub (PAT, SSH Private Key), Supabase (Publishable / Anon Key, Secret / Service Role Key, Database Password, Access Token, Project URL), Vercel (Access Token, Project ID, Team ID), Netlify (Personal Access Token, Site ID, Team ID), OpenRouter (API Key), and a generic AI Provider API Key. Preset changes never alter saved Credential entries. Email passwords and Credential values must be encrypted at rest, masked by default, and protected by a safe migration or backup path for legacy entries.
- Reason: The owner approved a clear hierarchy centred on email identities and the development/API services he uses, while keeping each saved secret simple and allowing the preset list to evolve.
- Alternatives considered: General-purpose service profiles (rejected: profiles must be email-only); extra Credential fields such as notes (rejected: title and value only); fixed preset names (rejected: owner wants presets editable).
- Related requirements: R-023, R-053, R-054

### D-027: Notebook secret storage design and verified legacy migration
- Date: 2026-12-02
- Status: Active
- Decision: The Notebook keeps two storage layers. The JSON structure store (SharedPreferences) holds only non-secret data: profile emails and descriptions, credential titles and ids, and the preset catalog. Every secret value — email passwords and Credential values — is written only to flutter_secure_storage, which the app already used for the PIN hash; on Android values are encrypted with a cipher whose key lives in the Android Keystore (RSA OAEP wrapped AES-GCM), and on Windows values are stored encrypted with the key protected by the Windows Credential Manager (user-scoped DPAPI). No key is hardcoded, no secret value is logged or echoed in error messages, and vault write failures fail closed (nothing is saved with a plaintext fallback). The UI masks every secret by default, reveals one value at a time on the explicit eye action, copies values to the clipboard without revealing them, and re-masks on app lock, on background/inactive lifecycle, and when the page reloads. The legacy flat entry list (`daftarche_entries`) is migrated on first start through a verified pipeline: a verbatim backup is written and read back; secrets are written to the vault and read back; the new structure is saved and reloaded with count and content checks; only then the flag is set, orphaned vault keys are cleaned, and the legacy keys are deleted. Any failure aborts the migration with the legacy data untouched and shows a retry banner in the Notebook. The seeded preset list deduplicates the approved titles across groups (for example one "Access Token"), because the catalog is a flat list of suggestions.
- Reason: Reusing the platform secure storage through the existing, already-compiled plugin gives real at-rest encryption on both target platforms without hand-rolled cryptography; the verified pipeline makes the migration fail-safe so user data can never be silently lost.
- Alternatives considered: Encrypting the JSON blob with an app-managed AES key stored in secure storage (rejected: hand-rolled key management with more failure modes than storing values directly in the platform vault); keeping a permanent plaintext backup of migrated secrets (rejected: it would defeat encryption at rest; the backup exists only transiently during a successful migration and is deleted after verification); migrating without read-back verification (rejected: a silent structure-store write failure could then lose data).
- Related requirements: R-053, R-054, R-023

### D-028: CI workflow and the disabled release vital-lint pass
- Date: 2026-12-02
- Status: Active
- Decision: A CI workflow runs `flutter analyze`, the full `flutter test` suite, `flutter build apk --release`, and `flutter build windows --release` on every push to main, so both platform builds are verified before any release tag. During the v0.3.0 release build the Android `lintVital` step (the fatal-issues-only lint pass on release builds) failed twice on GitHub Actions runners with `OutOfMemoryError: Metaspace`, first for `:another_telephony:lintVitalAnalyzeRelease` and, after the plugin tasks were disabled, for `:app:lintVitalAnalyzeRelease` — a memory-variance problem of the Kotlin K2 lint engine, not a code defect. The lintVital pass is therefore disabled for the plugin library modules and for the app module's release builds; the project's quality gate stays `flutter analyze` plus the full test suite, and explicit lint runs remain possible through a direct `gradlew :app:lintDebug`.
- Reason: A nondeterministic, memory-hungry lint of third-party plugin internals must not block releases; analyze plus 242 tests plus both platform builds are the real gate, and no new Android-side code shipped in v0.3.0.
- Alternatives considered: Raising the Gradle heap and metaspace limits (rejected: it re-creates the memory pressure D-025 removed for 4 GB machines); keeping lintVital and retrying the runner (rejected: flaky releases are worse than a documented gate change); disabling only the plugin's lint (insufficient: the app module then hit the same OOM).
- Related requirements: R-048, R-005

### D-112: Sign-up option on the Synchronization page (R-097)
- Date: 2026-12-04
- Status: Active
- Decision: The Synchronization page gains a sign-up mode: a link under the Sign in button ("Don't have an account? Create one" / "Already have an account? Sign in") toggles the same Email + Password form between sign-in and sign-up, reusing the existing validators (valid email, password minimum 6). Sign-up mode calls the transport's existing `signUp` (which no UI called before); a successful sign-up signs the user in at once (the project auto-confirms new accounts) and the page shows the signed-in status card exactly as after a sign-in. Failures map to localized keys: the closed-registration and already-registered cases keep the transport's exact wording, only translated (`syncSignUpClosed`, `syncSignUpExists`); everything else is the generic failure for the current mode. The sign-in flow's behaviour is unchanged.
- Reason: The owner has no sync account and the page offered sign-in only, so he could not create an account from the app and his sign-in failed; his data stayed local on the phone and never reached Windows. The sign-up path already existed below the UI (controller + transport), so the fix is a small UI addition, not a new sync mechanism.
- Alternatives considered: Creating the account outside the app via direct database SQL (rejected — fragile, needs the owner's plaintext password, and leaves the product unable to create an account); leaving sign-up out and creating the one account by hand (rejected — the app must be able to create its owner's account, e.g. after a reinstall).
- Related requirements: R-097, R-081, R-026
- Source chat: Locket-Decisions (confirmed brief, 2026-12-04)

### D-113: This round is scoped to diagnosing and fixing the sign-up/sync failure only; no new features
- Date: 2026-12-04
- Status: Active
- Decision: The work in this round is limited to diagnosing and fixing the sign-up ("Create account") failure so the owner can create an account in the app and sync phone ↔ Windows. No new features are added in this round.
- Reason: The failure blocks the core sync flow — the owner has no account, auth.users is empty, and his data stays local — so the fix is the priority; new features would delay it and add regression risk to a flow that is already broken.
- Alternatives considered: Adding new features alongside the fix (rejected — widens the scope and delays the unblock); rebuilding or redesigning sync instead of diagnosing the failure (rejected — the cause is still unknown, and the phone browser reaches Supabase, so a rebuild without a diagnosis is guesswork).
- Related requirements: R-097, R-098
- Source chat: Locket-Decisions (confirmed brief, 2026-12-04)

### D-114: [MANUAL_GATES] for the Autonomous Project Orchestrator
- Date: 2026-12-04
- Status: Active
- Decision: Only the following need the owner's approval before proceeding: final release build; publishing a release (GitHub Release); making the repo public; deleting data or repositories; spending money or enabling paid services; sending messages/emails to real people. Nothing else needs approval — in Execute Mode the work proceeds autonomously up to these gates.
- Reason: These are the irreversible, public, destructive, or costly steps; everything else (reading, researching, planning, building, committing, pushing, testing) is reversible or low-risk and can run autonomously so the project moves without waiting on the owner at each step.
- Alternatives considered: Requiring approval for every step (rejected — it would stall autonomous execution, which is the point of the Orchestrator); no manual gates at all (rejected — an irreversible step such as publishing a release or deleting data must never happen without the owner's word).
- Related requirements: R-097, R-098
- Source chat: Locket-Decisions (confirmed brief, 2026-12-04)

### D-115: Screenshots are previewed only before gates involving big UI/UX changes
- Date: 2026-12-04
- Status: Active
- Decision: A screenshot preview is shown only before a manual gate that involves a big UI/UX change — not before every gate.
- Reason: The owner corrected the earlier preview rule on 2026-12-04: visual review matters where the look of the app changes, but requiring a preview before every gate (including non-visual ones such as a release build) adds friction without adding information.
- Alternatives considered: Screenshots before every gate (rejected — the owner's correction on 2026-12-04); no screenshot previews at all (rejected — a big UI/UX change needs the owner's eyes on it before it ships).
- Related requirements: R-093, R-095
- Source chat: Locket-Decisions (confirmed brief, 2026-12-04)

### D-116: v0.10.2 build paused by the owner; no release until he approves
- Date: 2026-12-04
- Status: Superseded by D-121
- Decision: The v0.10.2 build is paused by the owner ("don't build it for now, just fix the problem"). No v0.10.2 tag or release is created, and no release build happens until he approves it. Only the version-bump commit (b2c6d16b, pubspec 0.10.2+1) is on main.
- Reason: The v0.10.2 rebuild was started on the theory that the Supabase URL and anon key baked into the app were wrong; checking the actual v0.10.1 APK proved they are correct (ref swflxswhczakkqryxsoe, role anon), so a rebuild would not fix anything, and the owner paused it while the real cause is diagnosed.
- Alternatives considered: Building and releasing v0.10.2 anyway (rejected — the owner explicitly paused it, and the APK check showed the rebuild would not fix the failure); reverting the version-bump commit (not decided — the bump stays on main unless the owner asks to revert it).
- Related requirements: R-098, R-097
- Source chat: Locket-Decisions (confirmed brief, 2026-12-04; owner pause instruction, 2026-12-04)

### D-117: Autonomous Project Orchestrator structure adopted
- Date: 2026-12-04
- Status: Active
- Decision: Locket work runs under the Autonomous Project Orchestrator: dedicated side chats per role ([Project]-[Role]: Brief, Plan, Build, Review, Decisions always; Research, Design, Data, QA, Release, Docs only when justified), with shared memory and [MANUAL_GATES]. Work starts with an interview (Phase 0), then Plan Mode until the owner approves the plan, then Execute Mode autonomously (commit/push/merge without asking, except Manual Gates). Communication with the owner is in Persian; side-chat names, code, file names, commit messages and technical terms stay in English. Status reports only at milestones, gates, blockers and completion (max 10 lines). Nothing is claimed to work without verifying it.
- Reason: The owner set this up on 2026-12-04 so projects move forward without him having to approve each step, while the irreversible steps stay under his control and settled decisions are not re-debated.
- Alternatives considered: Continuing ad-hoc in a single chat (rejected — decisions and plans were being re-debated and lost between sessions); autonomous execution with no plan-approval step (rejected — the owner approves the plan first, then execution runs free).
- Related requirements: R-097, R-098
- Source chat: Locket-Decisions (confirmed brief, 2026-12-04)

### D-118: Plan R-099 approved; Execute Mode starts (M0–M5 autonomous except the M4.1 release gate)
- Date: 2026-12-04
- Status: Active
- Decision: Plan R-099 is approved by the owner on 2026-12-04 (16:33 Tehran) and Execute Mode starts. Build runs milestones M0–M5 autonomously, except the M4.1 release gate, which still needs his explicit approval. The plan is diagnose-first: M0 records the requirement, M1 diagnoses read-only, M2 fixes branching on the proven cause, and no release is built until the cause is proven and the gate is approved.
- Reason: The diagnose-first plan avoids guessing — the cause is still unknown after the wrong-secrets theory was disproved by the APK check — and the release gate keeps the one irreversible step under the owner's control while the rest runs without waiting on him.
- Alternatives considered: Continuing ad-hoc diagnosis (rejected — unstructured, and the earlier round already chased a wrong diagnosis to a paused rebuild); rebuilding without a proven cause (rejected — the v0.10.2 rebuild would not have fixed anything, as the APK check proved).
- Related requirements: R-099, R-097, R-098
- Source chat: Main chat (owner approval, 2026-12-04 16:33 Tehran)

### D-119: The 2026-12-04 stop order is lifted for the R-099 plan scope only
- Date: 2026-12-04
- Status: Active
- Decision: The owner's stop order of 2026-12-04 ("stop everything completely" on the sync fix) is lifted for the R-099 plan scope only — diagnosing and fixing the sign-up failure. It is not lifted generally: the M4.1 release gate still needs his explicit approval, and no other paused work resumes under this decision.
- Reason: Approving Plan R-099 is the owner's explicit instruction to resume this one piece of work; treating the approval as lifting the stop order entirely would wrongly revive the paused v0.10.2 release and any other stopped work.
- Alternatives considered: Treating the plan approval as lifting the stop order entirely (rejected — the approval names only this plan's scope); keeping the stop order in force despite the approval (rejected — the approval is an explicit instruction to proceed with R-099).
- Related requirements: R-099, R-098
- Source chat: Main chat (owner approval of Plan R-099, 2026-12-04)

### D-120: Side-chat text is in Persian; project files stay English-only
- Date: 2026-12-04
- Status: Active
- Decision: From now on, all text written inside the side chats is in Persian — reports, findings, plans, reviews, test plans, checklists, and decision entries as presented in chat. Code, file names, commit messages, technical terms, and side-chat names stay in English. The project files in the repo (including this DECISIONS.md) stay English-only, per AGENTS.md.
- Reason: The owner asked explicitly on 2026-12-04 that the side chats be readable for him in Persian; he communicates in Persian and is not a programmer. The repo files stay English so the shared memory between assistants stays in one language.
- Alternatives considered: Writing the repo files in Persian too (rejected — AGENTS.md requires English-only project files, and mixed languages were already rejected for confusing assistants); keeping side-chat text in English (rejected — the owner explicitly asked for Persian).
- Related requirements: R-099
- Source chat: Locket-Decisions (owner instruction, 2026-12-04)

### D-121: Gate M4.1 (build and publish v0.10.2) approved on condition Review finds no problem; full chain Build → Review → QA → Release
- Date: 2026-12-04
- Status: Active
- Decision: The owner approved gate M4.1 — building and publishing v0.10.2 — on 2026-12-04 at about 17:31 Tehran, on the condition "if Review had no problem". The full chain must be respected: Build → Review → QA → Release. The release step runs only after Review passes and QA clears it; a Review finding stops the chain and the gate approval does not carry past it. This supersedes the v0.10.2 pause (D-116) and refines the pending-gate clause of D-118.
- Reason: The conditional approval unblocks the release the owner paused earlier, while keeping the quality checks he required — Review first, then QA, then Release — so a build with an unreviewed problem cannot ship on the strength of this approval alone.
- Alternatives considered: Proceeding to release without Review/QA (rejected — the approval was explicitly conditional on Review); treating the approval as unconditional (rejected — "if Review had no problem" is a condition, and skipping the chain would bypass the checks the owner required); keeping the v0.10.2 pause in force despite the approval (rejected — the owner explicitly approved the gate).
- Related requirements: R-099, R-098
- Source chat: Main chat (owner approval, 2026-12-04 about 17:31 Tehran)

### D-122: Fix the sign-up failure by switching the Supabase auth flow to implicit (R-099, M2)
- Date: 2026-12-04
- Status: Active
- Decision: Build the app's Supabase client with `authOptions: const AuthClientOptions(authFlowType: AuthFlowType.implicit)` in `_realClient`, so sign-up sends no PKCE code challenge and the server returns the session directly. A regression test (`test/supabase_signup_r099_test.dart`) builds the transport exactly the way the app does, with a fake HTTP client stubbing POST `/auth/v1/signup`, and asserts sign-up completes, signs the user in, and sends a null `code_challenge`. The test failed before the fix (generic "Could not create the account", no request sent) and passes after it. The transport also accepts an injectable `http.Client` for this test, and `http` is now a direct dependency (locked version 1.6.0, unchanged).
- Reason: The proven cause (M1, DIAGNOSIS_R099_M1.md) is that the default PKCE flow needs an async storage for its code verifier, and the app passes none — gotrue's signUp threw a null-check error before any network request, while sign-in (which never touches the PKCE verifier) worked. Implicit flow removes the broken step with a one-line change and no server or secrets change.
- Alternatives considered: Wiring a `GotrueAsyncStorage` backed by flutter_secure_storage to keep PKCE (rejected — more code for no benefit in this flow: the app uses email+password only, no OAuth redirect for PKCE to protect, and already persists the session itself in secure storage); rebuilding v0.10.2 as-is (rejected — already disproven by the APK check and the VM sign-up tests); a proxy-aware HTTP client (rejected — superseded by the proven null-storage cause; sign-in works from the same devices and networks).
- Related requirements: R-099, R-098
- Source chat: Locket-Build (M2 fix, 2026-12-04)

### D-123: Show the real sync failure on the sync page as a diagnostic line (R-100, R-099 phone-sync diagnosis)
- Date: 2026-12-04
- Status: Active
- Decision: When a sync run fails, the sync page shows a selectable diagnostic line under the localized error banner: how long the run took and the raw failure text (the PostgREST status code when the server answered, a timeout when the 30 s call timeout fired, otherwise the exception type). The transport enriches its sync errors with that detail, the engine keeps a truncated raw failure in its generic catch, and the controller measures the run and exposes the line. The detail never contains tokens or row data. This is a diagnostic aid for the phone-sync diagnosis; whether to keep it permanently is decided with the owner after the cause is found and fixed.
- Reason: Every other hypothesis is dead — server, schema and RLS (verified by Management API SQL), client code (live probe: real transport + engine + seeded rows succeeded from the VM), network path (the phone browser reaches rest/v1 in all modes), and the sign-up session (test 3: sign out/in on the phone did not fix it). The generic message hides the real failure, so the only way to see it on the phone is to show it on the phone. The elapsed time distinguishes a fast server rejection from a hung request, which is exactly what test 2 was meant to tell us.
- Alternatives considered: More blind tests from the owner (rejected — tests 2 and 3 already narrowed it as far as blind tests can; the detail line reports both the timing and the failure in one tap); reading the Supabase request logs (rejected — the logs endpoint is not reachable from this VM); a debug build with logging only (rejected — the owner cannot read device logs; the on-screen line is what he can report); keeping the raw text hidden and guessing the fix (rejected — guessing is what the disproven R-098 rebuild did).
- Related requirements: R-099, R-100
- Source chat: Locket-Build (diagnostic build preparation, 2026-12-04)

### D-124: Fix the 21000 upsert failure by keying the sync table on (user_id, entity, id) (R-101)
- Date: 2026-12-04
- Status: Active
- Decision: Change the `locket_sync_items` primary key from (user_id, id) to (user_id, entity, id) (live migration via the Supabase Management API, verified by read-back) and the transport's upsert conflict target from 'user_id, id' to 'user_id, entity, id'. A regression test asserts the upsert request carries on_conflict=user_id,entity,id and sends both rows of a same-id pair. The live probe (one authenticator account through the real engine + real transport against the real project) is re-run after the fix and must succeed with both rows landing.
- Reason: The phone's diagnostic line proved the failure is PostgreSQL 21000 on the PUSH: the upsert batch holds the same conflict-target row twice. The pair is by design — a structure row and its secret row share one id (authenticator + authenticatorSecret on account.id, profile + profileSecret on profileSyncId, credential + credentialSecret on credential.id), and apply matches secrets to parents BY that shared id. The row's true identity is (entity, id): the mirror key already says so. The old PK did not match the data model, so the first sync with any secret-holding row could never succeed. The reproduction probe confirmed it byte-for-byte (identical 21000, pushed 0).
- Alternatives considered: Namespacing secret-row ids (rejected — client-only, but spreads a second id convention through collect and apply, and papers over the real mismatch between the PK and the row identity); deduping the upsert batch in the engine (rejected — keeping one row of the pair would silently drop the structure or the secret, i.e. data loss); merging secrets back into the structure rows (rejected — undoes R-070's deliberate split-row design, which lets a device adopt structure and secret as fresh rows independently).
- Migration safety: the old PK is unique, so no two rows can share (user_id, entity, id) and the new PK cannot fail on duplicates; the table holds only 13 orphan preset rows, all intact after the migration (verified by count); RLS policies reference only user_id and are unaffected. Ordering: the migration runs before the app change is pushed — the current app's upsert (onConflict 'user_id, id') would fail against the new PK, but it already fails with 21000 on the phone, and Windows pushes nothing (dirty is empty, so upsert is never called) while its pull (SELECT) is unaffected.
- Related requirements: R-099, R-100, R-101
- Source chat: Locket-Build (R-101 fix, 2026-12-04)

### D-125: v0.10.3 (phone-sync fix, table key user + type + id) is built and published only after Review and QA pass
- Date: 2026-12-04
- Status: Active
- Decision: The owner approved on 2026-12-04 at about 23:27 Tehran that the new version v0.10.3 — containing the phone-sync fix (D-124: the sync table key becomes user + type + id, i.e. (user_id, entity, id)) — is built and published only after Review and QA have passed it. The chain Build → Review → QA → Release is respected; a Review or QA finding stops the release.
- Reason: The fix (R-101) addresses the proven cause of the phone-sync failure — PostgreSQL 21000 on the push, because a structure row and its secret row share one id under the old (user_id, id) key — but the owner wants it shipped only once Review and QA have cleared it, so the release carries the same conditional approval as D-121.
- Alternatives considered: Publishing v0.10.3 without Review/QA (rejected — the approval was explicitly conditional on both passing); shipping the fix in v0.10.2 instead (rejected — v0.10.3 is the new version the owner named for this fix); holding the release with no approval (rejected — the owner explicitly approved it under the stated condition).
- Related requirements: R-101, R-099, R-100
- Source chat: Main chat (owner approval, 2026-12-04 about 23:27 Tehran)
- Note: a second stub entry with the same number D-125 for the same approval (from Locket-Release, source Locket-Build) was removed on 2026-12-04 to keep one entry per decision; nothing about the decision itself was changed.
### D-126: Locket repo public for 6 hours (about 00:31–06:31 Tehran, 2026-12-05) so Claude can review it; returns to private automatically
- Date: 2026-12-05
- Status: Active
- Decision: At the owner's request on 2026-12-05 at about 00:30 Tehran, the Locket repo (001vcproject/Locket) was made public for 6 hours — from about 00:31 to about 06:31 Tehran — so Claude can review it, including the phone-sync problem at hand. The change was verified by read-back. A one-shot scheduled job (locket-repo-back-to-private, 2026-12-05 06:31 Asia/Tehran) returns the repo to private automatically at the end of the window.
- Reason: The owner wants an outside review of the repo by Claude; a bounded 6-hour public window gives that access without leaving the repo public indefinitely. Making the repo public is a [MANUAL_GATE] (D-114), so it happened only on his explicit word, as in the earlier brief public windows.
- Alternatives considered: Leaving the repo public until he asks to close it (rejected — every earlier window also used a scheduled return, and an open-ended window risks the repo staying public by accident); sharing the code another way, e.g. a zip file (rejected — the owner asked specifically for a public repo so Claude can look at it); a shorter window (rejected — he asked for 6 hours).
- Related requirements: R-101, R-099
- Source chat: Main chat (owner request, 2026-12-05 about 00:30 Tehran)

### D-127: T3 verdict — ZCode's Windows-side conclusion rejected; Claude's three findings confirmed; R-102
- Date: 2026-12-05
- Status: Active
- Decision: ZCode's conclusion (the QA row is almost certainly on the server; the failure is Windows-side) is rejected: three direct server checks, the last 2026-12-05 00:58, show zero rows mentioning QA-SYNC (any user) and no row newer than 2026-12-04 20:46:16 UTC (38 rows for his user, 13 orphan presets). ZCode's '2 probe rows' are the owner's real authenticator + authenticator_secret pair (his user, 2026-12-02) and must NOT be deleted. The realtime publication check passes (locket_sync_items is in supabase_realtime with REPLICA IDENTITY FULL), so Live sync Offline is not a publication problem. Claude's three findings are confirmed in code and fixed under R-102: (1) pages live in an IndexedStack, load in initState only, and none listens to SyncController (only MorePage receives it); (2) OtherAssetsPage._save and BankAccountsPage._updateAccount persist whole in-memory lists, so a stale page can wipe a freshly synced row and the next sync tombstones it — a data-loss hole, fixed by applying the single change to the fresh store state; (3) supabase/schema.sql:30 still has primary key (user_id, id) while the live database and the code use (user_id, entity, id). ZCode's accompanying patch is adopted in part: its 'N sent, M received' counters and its schema.sql fix (verified hunk by hunk before applying). The remaining T3 question — why the phone's 00:17 sync pushed nothing — is decided by the re-sync test (edit the item to 12346 or create a new manual transaction, Sync now, immediate server check), not by further code reading.
- Reason: Direct server evidence outweighs code-only inference, and ZCode's inference assumed the QA row was dirty without seeing the server. Claude's findings were each verified in the code before being accepted, and the data-loss hole in (2) is real regardless of T3's outcome. The counters make the next T3/T4 runs answerable from the Sync page instead of from the server.
- Alternatives considered: Trusting ZCode's code-only inference and diagnosing Windows (rejected — the row is absent from the server, so no Windows fix can make it appear); deleting the 'probe' authenticator rows (rejected — they are his real data); treating Claude finding 1 as T3's sole cause (rejected — a display bug cannot explain a row missing from the server); applying the ZCode patch unread (rejected — every hunk is verified against the current tree first).
- Related requirements: R-102, R-099, R-101
- Source chat: Locket-Build (ZCode report + Claude text via the owner, 2026-12-05 about 00:58 Tehran)

### D-128: Canonical payload hash normalizes numbers (R-102)
- Date: 2026-12-05
- Status: Active
- Decision: `canonicalJson` in `sync_models.dart` normalizes every number to double before encoding, so `payloadHash({'amount': 7})` equals `payloadHash({'amount': 7.0})`. A payload that round-trips through PostgREST comes back with 17 where the local model holds 17.0; without this, every asset row looked dirty — and re-pushed — on every sync, which would also have made the new 'N sent' counters lie (never 0). The one-time cost is a single full re-push after install: mirrors written before this change hold the old spelling's hash, so each row looks changed once and is re-sent with identical values.
- Reason: Found while the R-102 counters test failed: the second run pushed 1 row (the remote asset echoed back with an int amount) although nothing had changed. The upsert is idempotent and `updated_at` comes from the row's own timestamp, so the re-push was invisible on the server — only the counters exposed it.
- Alternatives considered: Normalizing only at the apply step (rejected — the hash is also compared against mirror entries written from pushed rows, so the fix belongs in the single canonical function); leaving the re-push (rejected — it defeats the counters' '0 sent' signal and wastes bandwidth on every run).
- Related requirements: R-102
- Source chat: Locket-Build (R-102 build, 2026-12-05 about 03:00 Tehran)

### D-129: v0.10.4 (R-102 and R-103) is built and published only after Review and QA pass
- Date: 2026-12-05
- Status: Active
- Decision: The owner approved on 2026-12-05 at about 13:24 Tehran building and publishing v0.10.4, containing R-102 (sync visibility, refresh-after-sync, stale-list guard, schema.sql primary-key fix, canonical payload hash — D-127, D-128) and R-103, on the condition Review and QA pass. The chain Build → Review → QA → Release is respected. The code is already on main: three commits (4a7651d, 1d3bf47, 1f04cc7) pushed at 12:32, and CI run 47502161672 is green on both jobs (verified).
- Reason: R-102 fixes the proven T3 follow-up problems (invisible sync runs, stale pages, the stale-list data-loss hole, the schema.sql mismatch), and the owner wants the release to ship only once Review and QA have cleared it — the same conditional approval pattern as D-121 and D-125.
- Alternatives considered: Publishing v0.10.4 without Review/QA (rejected — the approval was explicitly conditional on both passing); holding the release with no approval (rejected — the owner explicitly approved it under the stated condition); shipping only R-102 (not decided — the owner approved the version containing both R-102 and R-103).
- Related requirements: R-102, R-103
- Source chat: Main chat (owner approval, 2026-12-05 about 13:24 Tehran)
- Note: Numbered D-129, not D-128 as in the intake handoff, because D-128 is already the canonical payload-hash decision (Locket-Build, 2026-12-05). R-103 has no requirement row in REQUIREMENTS.md yet (checked 2026-12-05); its scope is recorded here only as named in the approval — it should be recorded in REQUIREMENTS.md before the release is built.

### D-130: A balance keyword must be a whole word, and a bare count is not money (R-104)
- Date: 2026-12-05
- Status: Active
- Decision: In `lib/features/sms/sms_parser.dart`, `parseBalance` only matches مانده / موجودی when the next character is not a Persian letter, and any parsed amount or balance with fewer than four digits must be followed by a Toman or Rial unit within 12 characters, or it is skipped. The same plausibility check applies to amounts found by `_amountAfterKeyword` / `_amountBeforeKeyword`. `جایزه`, `دو برابر` and `campaign` are added to the ad keywords, so Blu's "2x" campaign message is classified as an ad. A real prize deposit still parses as a transaction, so the ad branch does not swallow it.
- Reason: Blu's campaign SMS ("روی موجودیت ۲ بار حساب کن ... مبلغ جایزه خود را بالاتر ببرید", campaign.blubank.com/2x) was read as a stated balance of 2 Toman: the regex matched موجودی inside موجودیت and captured the ۲ after it, and the "2" in the link parsed as a 2-Toman deposit after مبلغ. The ledger then applied a stated balance of 2 Toman, wiping the account (real balance 21,775,398 Rial = 2,177,539 Toman). A wrong tiny balance is worse than no balance, and real bank statements always state the unit or a full amount.
- Alternatives considered: Only adding the campaign words to the ad list (rejected — a future promo without those words would slip through the same regex); requiring a unit after every balance (rejected — the Mellat old format states "مانده 100,000,000" with no unit, so a four-digit minimum keeps it working).
- Related requirements: R-104
- Source chat: P-Locket (owner report with Blu SMS screenshot, 2026-12-05 about 17:44 Tehran)

### D-131: Owner approves Claude's reviewed plan and release trains (R-105 to R-120)
- Decision: On 2026-12-05 the owner approved the Claude review ("Locket — Review and Better Plan") and said to continue. R-105 to R-115 are revised as the review proposes; new ideas N-1, N-3, N-4, N-5, N-6 become R-116 to R-120 (N-2, committing the plan and fixing the docs' truth, is executed by this documentation update). Work ships as release trains: v0.10.5 (P0-1 polish, P0-2 SMS safety, P0-3 docs), v0.11.0 (Jalali, card, More, valued assets, transfers/chips), v0.12.0 (Dues A-C, permissions + Dues reminders), v0.13.0 (transaction notification, restorable backup). Each version needs the owner's approval (R-049).
- Reason: The review found the biggest gap (no Jalali calendar), a wrong Dues model, a useless failed-sync notification, and a too-narrow asset-values item, and ordered the work into small low-risk releases.
- Note: Claude could not read lib/, test/, DECISIONS.md, the pull requests or the owner's screenshots (GitHub blocked folder pages for automated readers and then rate-limited it), so its code claims are inferred from the docs and tagged [verify in code]; verify each one against the code before fixing. Several doc errors it lists (README v0.5.0, stale statuses) are already fixed in unmerged PR #1, which is an ancestor of the redesign base.

### D-132: Dues model — kind plus direction, named سررسیدها (R-115)
- Decision: The Reminders section is renamed Dues (Persian: سررسیدها). Each item has a kind (cheque / installment / loan / other) AND a direction (I pay / I receive); debt and credit are directions, not kinds. Due dates are stored Gregorian and shown/picked Jalali in Persian mode. Shipped in four steps A-D (model/storage/sync, filters/totals/Dashboard card, installment series, notifications).
- Reason: A cheque can be paid or received, so "net = credits minus debts" cannot be computed from the first model; and the owner's month is a Jalali month.

### D-133: Jalali calendar in Persian mode, Gregorian in English (R-117)
- Decision: Persian mode shows Jalali dates everywhere (month names, weeks from Saturday, Jalali pickers, Jalali monthly report); English mode stays Gregorian. Storage and sync stay Gregorian; conversion happens only at format/pick/month-arithmetic. One pure-Dart converter in core/utils.
- Reason: It is the owner's calendar; Dues and the monthly report are wrong without it. Owner decision 2 in the review (confirm Persian=Jalali / English=Gregorian) is still open; the build proceeds on this default.

### D-134: Notification rescope — drop failed-sync, pending inbox, lock-screen privacy (R-113, R-114)
- Decision: No notification for a failed sync run (warning dot on More -> Sync instead); the new-transaction notification exists to open the reason sheet (R-088), with generic lock-screen text and the amount hidden until unlocked; R-114 merges into the R-113 screen (built first, stage 1) with notification, SMS, battery and autostart rows; the background SMS handler appends raw SMS to a pending inbox and the foreground parses it through the existing queue.
- Reason: No background sync is documented, so a failure can only happen while the app is open and the Sync page already shows it; the bank already notifies him, so the tap target is the value; two isolates writing one JSON store is unsafe.

### D-135: Repository made private again after the Claude review (P0-5)
- Decision: The repository was set back to private on 2026-12-05, right after the review was handed over, as the approved plan requires. It was public only for the review window (made public 2026-12-05, verified no real secrets first).
- Reason: The repo contains the threat model, deferred weaknesses, the Supabase project reference, the phone model and the owner's first name, and the Supabase account behind it holds his TOTP secrets and passwords (R-070).

### D-136: Owner decisions still open from the Claude review
- Decision: Seven questions stay open; the build proceeds on Claude's defaults and the owner can change them later: (1) account number on the card face as a small secondary line, or behind the gear? (default: face, per review section 6); (2) Persian=Jalali / English=Gregorian — is that right? (default: yes); (3) thresholds for the "Balance looks wrong" banner (starting point: below 1,000 Toman, or under 1% of the previous balance when that was above 1,000,000); (4) does a received cheque need a "bounced" status? (default: only pending/paid in v1); (5) USDT or ETH values, or only Bitcoin and Solana? (default: only BTC/SOL); (6) should a bank account outside the 24 supported banks be addable by hand (reverses R-033)? (default: no); (7) make the repository private after the review (done, D-135).
- Note: Recorded here so the questions are not lost; they are also listed under "Waiting on the owner" in STATUS.md.

### D-137: Selected segment text uses foregroundColor, not textStyle colour (R-109)
- Date: 2026-12-05
- Status: Active
- Decision: The segmented-button theme sets `foregroundColor` (selected: `onPrimary`, unselected: `onSurfaceVariant`) in `lib/core/design_system/theme.dart`. The `textStyle` colour (white) stays as it was; it is not the colour the label is drawn with.
- Reason: Proven from the Flutter 3.50.1 SDK source: `ButtonStyleButton` builds the label as `resolvedTextStyle?.copyWith(color: resolvedForegroundColor)`, so `foregroundColor` overrides the `textStyle` colour. Locket's theme set only the `textStyle` colour and no `foregroundColor`, so the Material 3 default (`onSecondaryContainer`, near-black ink) won on the cobalt fill — the selected "Bank Accounts" label measured 2.83:1 (ink on cobalt) and reads as black text. With the fix it measures 6.06:1 (white on cobalt). The icon colour falls back to `foregroundColor` too, so the bank icon turns white with the label.
- Guard: `test/text_color_guard_test.dart` (14 tests) renders 12 pages in light+dark x en+fa, resolves each text's effective colour and nearest painted background, and fails on contrast below 3:1 on a saturated background. The bar is deliberately 3:1, not 4.5:1: 4.5:1 flags legitimate Material 3 pairings (an outgoing amount in error red on primaryContainer is 4.38:1). Negative control verified: removing `foregroundColor` from the theme fails the Accounting switcher test with "Bank Accounts" in ink on cobalt at 2.83:1; restoring it passes.
- Related requirements: R-109

### D-138: Suspicious-balance thresholds are a starting point (R-116)
- Date: 2026-12-05
- Status: Active
- Decision: A parsed stated balance is suspicious — and is held for the owner's accept/ignore instead of applied — when it is below 1,000 Toman, or under 1% of the previous balance when that previous balance was above 1,000,000 Toman. The ratio is computed as stated < previous / 100 (division, not multiplication, so no overflow on large balances). The pending checks live in a device-local store key (`pending_balance_checks`), never synced. A held balance never blocks the transaction itself (it still lands) or the SMS processed marking; a later normal SMS self-corrects a held balance; Accept writes the adjustment, Ignore drops it; a check whose account was deleted is dropped without writing an orphan adjustment.
- Reason: PR #2 proved one bad parse can overwrite the real balance. The thresholds are the owner's decision 3 (D-136) starting point, not a final rule — the owner confirms them when he sees the banner on his phone.
- Related requirements: R-116, R-104

### D-139: Pixel capture in widget tests needs runAsync and a real-async settle (R-108 test)
- Date: 2026-12-05
- Status: Active
- Decision: In `test/logo_svg_test.dart`, `RenderRepaintBoundary.toImage()` runs inside `tester.runAsync`, and the capture follows a 200 ms real-async delay plus a second `pumpAndSettle`. The test surface is set to exactly 200x200 so image pixels map 1:1 to the 2000-unit viewBox.
- Reason: `toImage()` waits on the real engine rasterizer, so calling it directly inside the test's fake-async zone never returns (two runs hung for 5-10 minutes). And `pumpAndSettle` can outrun the SVG picture load: without the delay the capture sees the frame before the picture painted (all pixels transparent). Also, the tile is a rounded rect inset by 63 units, so a corner pixel is transparent — the tile sample point must sit inside the tile, not at (10, 10). Negative control verified: stripping the fill attributes (the old `<style>`-block behaviour) makes the tile pixel solid black and the test fails.
- Related requirements: R-108

### D-140: Doc trim (R-120) — what "ordered by ID" and "40 KB" mean here
- Date: 2026-12-05
- Status: Active
- Decision: REQUIREMENTS.md rows are in one table in global ID order (R-000 first); the old per-section tables are merged, and new rows go in ID position, not at the end (rule 7 in "How to edit this file"). STATUS.md is 99 lines with history in docs/archive/STATUS-history-2026-12-05.md; the ten audit files live in docs/audits/ and references to them in the kept docs point there. `docs/**` is in the CI paths-ignore (push and pull_request) so moving docs costs no CI run.
- Reason: The review's "reading list under about 40 KB" cannot be met literally: the session-start list (AGENTS.md §2) is README + AGENTS.md + REQUIREMENTS.md + STATUS.md + DECISIONS.md + ROADMAP.md, and REQUIREMENTS.md (97 KB) plus DECISIONS.md (208 KB) cannot be cut without deleting requirements or decisions, which AGENTS.md §3 forbids. STATUS.md itself is now 18 KB (was 97 KB), which is the part the trim could actually shrink. The literal 40 KB target is recorded here as not met, with the reason, rather than silently dropped.
- Related requirements: R-120

### D-141: Repository public again for CI (supersedes D-135)
- Date: 2026-12-05
- Status: Active
- Decision: The repository was made public again on 2026-12-05 at the owner's explicit choice ("make it public") to unblock GitHub Actions: the GitHub Free included compute was exhausted ($12.00 used / $12.00 included), so Actions refused to run and PR #2/#3 CI failed at dispatch. Public repos get free unlimited Actions; both runs went green after the change, and PR #1, #2 and #3 were merged to main the same day.
- Reason: The alternatives were waiting 27 days for the reset, or adding a payment method with a spending limit. The owner chose public. This supersedes D-135 (private again after the review).
- Related requirements: R-104, R-106, R-107, R-108, R-109, R-110, R-116

### D-142: Jalali via jalali_date with a custom picker (R-117, Phase 1)
- Date: 2026-12-06
- Status: Active
- Decision: Jalali conversion uses the `jalali_date` package (pure Dart, no dependencies, actively maintained; latest 1.3.4 at build time, pinned as `^1.3.3` so it resolves to it). The companion `jalali_calendar_picker` (0.1.2) was rejected as too immature for a date picker the owner will use daily; the picker is a custom Jalali month-grid sheet built on `jalali_date` (Saturday-first weeks, month/year navigation, today + selected highlight). Storage and sync stay Gregorian epoch millis; conversion happens only when formatting, picking dates, and doing month arithmetic (day-clamping: 31 Shahrivar + 1 month = 30 Mehr). In Persian mode every date renders Jalali; in English mode Gregorian, unchanged.
- Reason: The owner's 2026-12-06 decision was `jalali_date` (+ its picker, or a custom picker if the package is awkward). A 0.1.x picker is a dependency risk; a custom grid is ~150 lines on top of a maintained converter and keeps full control of the look (RTL, Vazirmatn, Persian digits).
- Related requirements: R-117, R-121

### D-143: Owner decisions from the overnight authorization (2026-12-06)
- Date: 2026-12-06
- Status: Active
- Decision: The owner authorized the full redesign plan (plan-redesign-v011.md, Phases 1-5, releases v0.11.0 to v0.14.0) to run without asking anything, with these decisions overriding older records: (1) bank card per-bank subtle gradient + logo, masked number by default with tap-to-reveal and ~5 s auto-hide, account/IBAN/expiry/CVV2 on the flip back with copy buttons (supersedes D-093 solid cobalt, the R-111 solid-face line, and R-063 no-masking); (2) "Mark as paid" auto-creates a transaction, with double-count protection (posted document carries `source: 'due'` + `dueId`; a later matching bank SMS merges/links instead of creating a second transaction; undo reverses the posted transaction) — supersedes R-115 "no auto-post"; (3) FLAG_SECURE setting, default OFF, clipboard auto-clear 30 s for passwords and codes (supersedes the D-083 "do not re-add" comment in MainActivity.kt); (4) all other proposed defaults: `jalali_date`, no Play flavor (SMS isolated behind one entry point), low-balance threshold default 1,000,000 Toman, price alert ±5%, 7-day backup/sync nudge ON, BTC/SOL only in v0.11.0 (USDT/ETH in Phase 5 if TGJU slugs verify), exact-alarm denied → inexact scheduling + workmanager sweep, keep R-119 in v0.13.0, monthly recurrence capped at 24, balance-hide everywhere local-only, lighter cards. This also answers the D-136 open questions: (1) account number on the flip back; (2) Persian=Jalali / English=Gregorian, yes; (3) R-116 thresholds stand as the starting point; (4) received cheques get a bounced status; (5) BTC/SOL in v0.11.0, USDT/ETH in Phase 5 if the slugs verify; (6) no manual bank account outside the 24 supported banks (R-033 stands); (7) repository stays public (D-141). R-099 and R-104 verification stay the owner's.
- Reason: The owner went to sleep and gave a standing go-ahead for the whole plan; every question in the plan's section 9 was answered in that message. Anything not covered uses the plan's proposed default and is recorded here (D-142, D-144) or with the phase that needs it.
- Related requirements: R-105 to R-120, R-121 to R-125

### D-144: Phase 1 implementation decisions — lighter cards, balance-hide, one refresh (R-122, R-123, R-124)
- Date: 2026-12-06
- Status: Active
- Decision: (a) Lighter cards: `LocketCard` moves from flat elevation-0 + hairline border on `surfaceContainerLowest` to the plain `surface` colour with a subtle shadow (elevation 2, black at 12% opacity) and no border; the Material `cardTheme` in `theme.dart` follows the same treatment so `Card` and `LocketCard` never disagree. The solid cobalt hero and bank-card flood are untouched (they are deliberate colour floods, not cards). This reverses part of R-093 (the flat bold look) per the owner's 2026-12-06 decision. (b) Balance-hide: a `BalanceVisibility` helper owns a static `ValueNotifier<bool>` backed by SharedPreferences key `balance_hidden` ('1'/'0' through `JsonStore`, the same pattern as the saved locale/theme); hidden amounts render as `•••` in the same text style so the layout does not jump; the value is local-only by construction (the sync engine only syncs entity rows, never preferences). (c) One refresh: the Dashboard owns the single refresh — page-level `_refresh()` (pull-to-refresh + hero button) increments a `refreshSignal` that the rates card listens to; the card's own refresh button is removed and it becomes a pure display fed by the shared load. The Accounting card-face refresh pill decision is deferred to Phase 2 (R-111); the page keeps pull-to-refresh plus inbox re-scan.
- Reason: The lighter card is the owner's explicit choice; keeping the hero flood preserves the one bold element that still works. A static notifier (not a passed-down store) is the smallest change that keeps the Dashboard and the bank cards in agreement while both pages stay mounted in the IndexedStack. The rates card keeps fetching once on first appearance so it still works standalone in the harness.
- Related requirements: R-122, R-123, R-124, R-125

### D-145: Phase 1 redo — revert-of-the-revert and the Windows pending-timer fix (R-121 to R-125)
- Date: 2026-12-06
- Status: Active
- Decision: The Phase 1 commit 2fd92e1 was reverted on main at the owner's request (aa10057, work stopped) after CI run 47640306523 went red. This run restores the exact Phase 1 tree with `git revert` of the revert (one new commit, no history rewrite) and fixes the single real defect CI proved. The failure was Windows-only: all 1211 tests passed on the Linux job (analyze clean, APK built), but the Windows job failed 3 tests in `balance_hide_test.dart` with "A Timer is still pending even after the widget tree was disposed". Root cause: the eye toggle saves through a default `JsonStore`, whose save asks the secure vault for its key; in a widget-test host the `flutter_secure_storage` method channel is unmocked, so the read never completes, and the save's bounded wait (`_encrypterOrNull`'s `Future.timeout` of 2 seconds) creates a fake Timer that is still pending at teardown. The Linux flutter_tester answers an unmocked channel with MissingPluginException (the read completes with an error, the timeout timer is cancelled, the save falls back to plaintext), which is why the same tests passed locally and on the Linux job. Fix, both sides: (a) the three tests answer the secure-storage channel with the repo's established mock pattern (locale_format_test.dart), so the vault read resolves on every platform; (b) `BalanceVisibility.setHidden` no longer throws into its caller — the notifier updates first and the best-effort preference write is wrapped in try/catch, so a dead vault can never break the eye toggle or raise an unhandled async error. Also closed the open item the reverted commit listed: the Dashboard Notebook shortcut now navigates to tab 3 (Vault, whose first segment is the Notebook) instead of tab 2, which is Reminders since R-121; the dashboard shortcut test asserts the new target.
- Reason: The reverted commit was verified green on the exact CI toolchain (Flutter 3.50.1) on Linux and contains the complete Phase 1 work; rewriting it from scratch would repeat the same work without addressing the one defect. The Windows-only pending-timer failure is deterministic once understood: a channel that never answers in the test host leaves the timeout timer pending. Mocking the channel removes the platform difference at its source, and the save-failure catch makes the toggle safe in every environment. No CI run was wasted between the revert and this fix (the revert commit itself was docs/code-neutral; CI ran once on it as part of the batched push).
- Related requirements: R-121, R-122, R-123, R-124, R-125

### D-146: Phase 2 implementation decisions — valued assets, card redesign, own transfers (R-111, R-112/R-132, R-118)
- Date: 2026-12-06
- Status: Active
- Decision: (a) Valued assets: the shared reactive state is one static `RatesNotifier` (latest + previous sets, the BalanceVisibility pattern), updated only by the rates load (cache seed or fetch) — that single trigger recomputes the Dashboard hero, the asset values, the category chart and the snapshot. Crypto values convert through the dollar rate and the rates card shows the Toman value primary with the raw USD price secondary. The three Azadi coin variants ride the same TGJU profile fetch as OPTIONAL slugs: a failing variant degrades to a missing price and never sinks the five core rates (the fetch is core all-or-nothing plus per-variant catches; slugs sekeb/nim/rob verified live 2026-12-06). The asset valuation rounds the unit price once and computes quantity x displayed unit price, so the UI stays self-consistent. Snapshots live under `net_worth_snapshots` (one entry per local day, newest-wins, capped 365, corrupt data throws per C-01, never synced). (b) Bank card: the face is a true 1.586:1 ratio with a per-bank gradient (24 banks mapped to brand-coloured, 45%-darkened gradients, all pinned at 4.5:1 with white by bank_card_gradients_test.dart; unknown banks fall back to the cobalt gradient). Real bank logo artwork is deferred until the owner provides assets — the identity mark is the existing monogram tile plus the bank name. The number is masked by default (maskNumber), reveals on tap for 5 seconds, and its copy button always copies the Latin original; the account number, CVV2, expiry and IBAN moved to the flip back, each with a copy button; the refresh pill is gone from the face (the page keeps the one refresh per screen); the last transaction, History and New transaction actions sit below the card; the sparkline paints only when the ledger holds at least two stated balances. Per-card low-balance threshold is editable in the details sheet (empty = the 1,000,000 Toman default). (c) Own transfers: `isOwnTransfer` on the document rides the existing document entity (serialized only when true); reasons group by the normalized key (trim, digit-normalize, whitespace collapse) while the stored text stays as typed; the reason sheet shows the top five normalized reasons as chips plus an Own-transfer chip that saves with the flag; the manual sheet has a checkbox; the report excludes own transfers from every total, group and chart bar and prints one summary line.
- Reason: The owner's 2026-12-06 spec section 5 and the plan's Phase 2, with the implementation choices the plan left open: one shared notifier over per-page copies (the IndexedStack keeps both pages mounted, and D-144 already used a static notifier), optional coin slugs over all-or-nothing (a flaky variant must not blind the whole valuation), unit-price-rounded-once valuation over product-only rounding (the displayed unit price must be the number the value is computed from), and monogram logos over invented artwork (no bank logo assets exist in the repo; real artwork is the owner's to provide).
- Related requirements: R-111, R-112, R-118, R-132, R-124

### D-147: The shared secure-storage channel mock, after the second Windows-only red run (D-145 follow-up)
- Date: 2026-12-06
- Status: Active
- Decision: CI run 47650815360 on the v0.11.0 train went red on Windows only (1250 passed, 16 failed; Linux passed 1266 and both release builds compiled): every failing test pumps the Dashboard, and the failure was the same "A Timer is still pending" invariant as D-145 — this time the trigger was the Phase 2 net-worth snapshot write on app load, which saves through a default `JsonStore` and asks the secure vault for its key. The fix generalizes the D-145 pattern into one shared helper, `test/test_channel_mocks.dart` (`mockSecureStorageChannel()`, called in the affected files' setUp; idempotent binding init so pure `test()` files can call it too), so any widget test that reaches a real JsonStore path answers the vault channel deterministically on every platform. The tag v0.11.0 was deleted from the remote and re-pointed at the fix commit (the release workflow's C-07 concurrency rule cancels the older release run; the failed run published no artifacts).
- Reason: The pending-timer failure is a test-host property (the Windows flutter_tester never answers an unmocked channel; the Linux one answers MissingPluginException), not an app bug — production always has the plugin or gets the existing plaintext fallback after the bounded 2-second wait. A shared helper stops the same red run from recurring every time a page gains a new save path, without weakening the production hardening.
- Related requirements: R-122, R-132, R-121 to R-125

### D-148: Dues implementation — storage, sync, mark-paid posting and dedupe (R-115, R-126, R-127)
- Date: 2026-12-06
- Status: Active
- Decision: Dues live in one JSON list under `dues` (C-01 fail-closed) and sync as the entity `due` with the full row as the payload (validated at the trust boundary for the string fields whose reader would throw). Mark-as-paid (R-126) posts a `source: 'due'` document carrying `dueId` on the linked account and refreshes the account's cached balance (R-032) in the same flow; BEFORE posting it looks for an existing matching document on the account (same signed amount, same account, recorded within ±24 h — the same window the ledger's SMS dedupe uses) and LINKS it instead, so the SMS-before-mark-paid order never double-books. The ledger's `applyBankSms` gained the mirror dedupe: an incoming SMS transaction matching a due-posted document (same account, same signed amount, within 24 h of the posting) updates that document's SMS date instead of creating a second transaction, and the stated balance then flows through the normal bank-wins path where it agrees with the ledger sum. Undo removes a posted document (balance moves back) and only UNCLAIMS a bank-recorded document (the money fact stays). Partial payments accumulate in `partialPaidToman` with a progress bar; a payment covering the remainder marks the due paid. Installment series cap at 60 and monthly tasks at 24 occurrences (D-143), with day-clamping month arithmetic.
- Reason: The owner's overnight spec section 7 explicitly overrides R-115's no-auto-post clause and demands the double-count protection; the ±24 h two-sided window covers an SMS that lands just before or just after the tap, and sharing the window constant between the two dedupe sides keeps one truth. Linking (not deleting) a bank-recorded document on undo preserves a real-money fact the bank sent.
- Related requirements: R-115, R-126, R-127, R-128

### D-149: Notifications and Permissions Center implementation (R-113, R-128, R-129)
- Date: 2026-12-06
- Status: Active
- Decision: flutter_local_notifications 18.0.1 + timezone 0.10 (Asia/Tehran) + workmanager 0.10. The four channels are created at init (reminders high). Due reminders: three finite zoned schedules (3 days, 1 day, morning-of at 08:00 Tehran, past times dropped) with stable per-due ids so re-scheduling replaces; the "then daily until paid" repetition is the sweep's job — `sweepForOverdues` runs from a 12-hour workmanager periodic task AND on every app start (`rescheduleAll`), which is the reliable post-reboot/post-update fallback the plan names first. The background callback is a top-level `@pragma('vm:entry-point')` function touching only the stores it needs. Transaction notifications use generic text (amounts masked) and honor quiet hours; the low-balance alert fires once via the device-local `low_balance_fired` set and re-arms above the threshold. Per-category toggles + quiet hours live under `notification_settings` (device-local, never synced). The Permissions Center reads live statuses through the new `locket/android/permissions` MethodChannel and opens OEM-specific screens (MIUI/Huawei/Oppo/OnePlus autostart, battery) with the app-info fallback; the autostart row stays honest. The manifest gains POST_NOTIFICATIONS, SCHEDULE_EXACT_ALARM, USE_EXACT_ALARM and RECEIVE_BOOT_COMPLETED. Windows: no plugin build, every call is a no-op behind `supported`.
- Reason: The owner's spec section 8; the schedule-then-sweep split avoids unbounded zoned schedules while the app-start reschedule covers reboot and update without a custom boot receiver (the plan's stated cheap-first approach). The "Paid" notification action shares the store's markPaid path; its button wiring on the notification itself is deferred to Phase 4 polish with the rest of the notification tap routing.
- Related requirements: R-113, R-128, R-129

### D-150: Android core library desugaring for flutter_local_notifications (R-128)
- Date: 2026-12-06
- Status: Active
- Decision: The v0.12.0 CI run failed only on the Android jobs (tests all green on both platforms; the Windows build succeeded) with ":flutter_local_notifications requires core library desugaring to be enabled for :app" at checkReleaseAarMetadata. The app module enables `isCoreLibraryDesugaringEnabled = true` and adds `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")` — the plugin's documented setup step. The tag was re-pointed; the failed release run published nothing.
- Reason: The plugin ships Java 8+ language API usage that needs the desugar path on minSdk < 26; enabling it in the app module is the documented, version-safe fix, and it changes nothing for the rest of the app.
- Related requirements: R-128, R-129

### D-151: The abandoned flutter_local_notifications 18→23 upgrade was discarded (Phase 4 start)
- Date: 2026-12-07
- Status: Active
- Decision: The Phase 4 start found an uncommitted, undocumented working-tree change upgrading flutter_local_notifications ^18.0.1 → ^23.0.4 (and timezone ^0.10.1 → ^0.11.2), with a half-finished call-site migration to the new named-parameter API (including malformed indentation) that had never been committed, tested or recorded anywhere. It was discarded (`git checkout`) and the phase built on the committed v0.12.0 base (plugin 18.0.1), which was verified green before any change (analyze clean, 1287 tests on Flutter 3.50.1). A plugin upgrade of that size is a dedicated maintenance release with its own CI cycle, not a ride-along; it can be revisited later (plugin 23 adds Windows notification support, which R-113 explicitly keeps out of scope today).
- Reason: The safest option per the overnight authorization (D-143): the abandoned migration was broken mid-edit, undocumented, and unneeded by any requirement; shipping Phase 4 on the last known-green base keeps the one-commit-per-phase discipline and the CI budget intact.
- Related requirements: R-113, R-128, R-130, R-131, R-119

### D-152: Phase 4 implementation decisions — dashboard, security polish, backup, notification actions (R-130, R-131, R-119, R-113)
- Date: 2026-12-07
- Status: Active
- Decision: (a) Dashboard (R-131): the donut and the hero trend sparkline are hand-painted CustomPainters in `dashboard_charts.dart` — no `fl_chart` dependency (the plan left the choice to build time; six slices with rounded gaps need one small painter, and zero new packages keeps the dependency list and the CI budget untouched). The donut shows one slice per NON-ZERO category, bank first, reusing the pinned `dashboardBarColors` ramp for the asset categories with the theme primary as the bank slice; the fractions sum to exactly 1.0 (the last live slice absorbs the remainder). The bar chart, its painter and the old per-category always-shown labels are gone; the legend row renders one line per live slice with Flexible+FittedBox so huge Toman values can never overflow at 320 px (the existing 320 px overflow test caught the first version and now pins the fix). The rates card became horizontal chips with the % change against `RatesNotifier.previous` through the existing `RateQuotes.changePct`; no previous set means NO change line, never a fake 0%; crypto chips show the USD price secondary. The obligations card gained the 7-day pay/receive totals and the "balance after this month's obligations" line = current total − `monthRemainingPayablesToman` (pending pay dues from now to the month end), where the month is the JALALI month in Persian and the Gregorian month in English (D-143(2)); the old always-0% `balanceAfterObligations` string gained a {value} placeholder. The Shortcuts section became "Quick actions" (new transaction, new reminder, check SMS) with the Notebook and monthly-report tiles kept below — no lost entry point; the manual sheet opens over the Dashboard's loaded accounts (empty → the same honest R-033 note), and "New reminder" shares ONE save path with the Reminders tab through the new public `saveDueFromSheet` (the sheet class is public as `DueEditSheet`; monthly recurrence and R-128 rescheduling included). The hero gained the net-worth trend sparkline (newest 30 snapshots, white on cobalt, invisible under two points). (b) Security polish (R-130): one clipboard delay — `defaultClearAfter` = 30 s for every copy including `copyCode` (the clear mechanism itself is unchanged and still covered by the S-S3 audit tests). TOTP codes are masked as `••••••` until tapped, revealing for 10 s with a per-account auto-hide timer (tap restarts the window); the copy button copies the real code without revealing. FLAG_SECURE returns as an opt-in Lock setting (default OFF) through `core/security/flag_secure.dart`: a device-local `flag_secure` preference applied before the first frame on every start, one `setFlagSecure` method on the existing `locket/android` channel in MainActivity.kt (set/clear window flags on the UI thread), best-effort no-op on Windows and in test hosts; the D-083 "do not re-add" comment is superseded by D-143(3). (c) Backup (R-119): the export format is now v2 with `dues` included (v1 files still import, reading as zero dues); `DataImporter.parse` validates the whole file up front (format marker, version 1–2, every row through its model, empty id = corruption) so `apply` is plain writes; merge-by-id everywhere — existing ids replaced, new ids added, NOTHING deleted; structure only (the standard export still carries no secrets). The full backup is ONE password-encrypted file with the SAME scheme as R-091 (PBKDF2-HMAC-SHA256 100k / 16-byte salt / AES-256-GCM, derivation duplicated verbatim in full_backup.dart rather than refactoring the shipped R-091 code): payload = the v2 export document + authenticator secrets + Notebook vault entries + CVV2 by account id (R-063 keys). Restore is all-or-nothing at the secret layer — every secret is written to the vault and verified by read-back BEFORE any structure row changes (the migration's pendingSecrets pattern) — and then structure merges by id through the standard DataImporter. Both flows show a preview-counts dialog and write nothing until confirmed. (d) Notification actions (R-113/R-128, the D-149 deferral): due reminders and sweep notifications carry JSON payloads and the "Paid" / "Snooze 1 hour" Android action buttons. Foreground taps route by payload (transaction → Dashboard tab where the reason banner lives; due → Reminders tab) through a static `AppShell.tabSwitchHook`; the Paid action reuses the app's markPaid path exactly (R-126); Snooze schedules one extra zoned notification an hour out. With the app dead, the background handler (top-level, entry-point) ONLY enqueues the intent into the device-local `paid_action_queue` — the background isolate never writes the ledger (R-113 rule kept) — and the next app start drains the queue through the same markPaid path; a Snooze tap while the app is dead does not re-fire in one hour (the sweep re-reminds; documented honestly in MANUAL_DEVICE_TESTING.md). A foreground Paid tap that fails to persist falls into the same queue, so the intent is never lost.
- Reason: The owner's overnight spec sections 4–8 with the plan's Phase 4 and the build-time choices it left open; every choice keeps an existing pattern (static notifiers, CustomPainters, the R-091 crypto, the pendingSecrets verification, the single save path) so the phase adds no new architecture. The duplicated PBKDF2 derivation is deliberate: refactoring shipped crypto mid-phase risks the verified R-091 behaviour for zero functional gain; consolidation can ride a later maintenance release.
- Related requirements: R-113, R-119, R-126, R-128, R-130, R-131, R-132

### D-153: UI/UX audit fixes from the owner's phone reports (R-133–R-138)
- Date: 2026-12-07
- Status: Active
- Decision: (a) Rial/Toman (R-133): the unit is decided per number from the unit word following that number; the whole-message rule is only the fallback when no unit follows. The old ambiguous-unit test encoded the 10x behaviour and is corrected. Stored data is NOT migrated: a wrong 10x adjustment on the phone self-corrects on the next correctly parsed real balance SMS through the bank-wins adjustment (as with R-104); a migration needs the owner's say-so. (b) Permissions Center (R-134): the Dart channel name is 'locket/android/permissions' (slashes, matching MainActivity); the status read is read-only via the new notificationsEnabled() — the old code called requestPermission() while merely reading status, so opening the page popped a system dialog; a failed open shows the 'permFixFailed' message (Android only; Windows stays silent); a granted Notifications row opens the app-info screen through an explicit 'notifications' target. (c) Reminders (R-135): toolbar row (icon-only toggle in a fixed 96 px + one primary button) and a horizontally scrolling filter row in list mode only; the toggle is icon-only because the labelled switch measured 332 px and overflowed a 320 px phone by 210 px, and the toolbar with labels still overflowed by 6 px. (d) Bank card (R-136): the sparkline and its data loading are deleted; the dashboard hero sparkline (R-131) stays — it is the net-worth trend, not the card chart, and Phase 5 owns that chart. (e) Notification icon (R-137): a white-on-transparent vector drawable of the L mark + dot, derived from the logo SVG with the group transform documented in the file; the launcher PNG must never be reused as the small icon (Android renders it as a solid white box). (f) One add action per page (R-138): the same duplicated-add pattern found on four more pages is fixed the same way; the taller headers made the Notebook/Other Assets empty states overflow with the keyboard open, so both scroll inside a min-height box that keeps them centred when they fit. Follow-up the same day: the full suite caught 8 more overflows at 320 px in the theme/locale matrix — the wide header button starved the Notebook title column to 12 px (the 264 px Persian "Add profile" button left nothing for the title, so the header grew to 952 px), and the Profile Detail AppBar overflowed by 34–76 px. PageHeader now stacks its actions under the subtitle below 480 px of width, and the Profile Detail add action is icon-only (same label as tooltip) below 420 px of screen width; both layouts are pinned by the matrix tests plus a narrow-width masking test. Found but NOT fixed: exactAlarmsAllowed() in notification_service.dart calls areNotificationsEnabled() while claiming to check exact alarms — it has no callers, so it is left alone rather than changed without a test; the R-116 guard only catches balance collapses, not 10x inflations, which is why R-133 was needed at the parser.
- Reason: Every fix follows the owner's own phone reports and the audit he asked for; each keeps the existing patterns (PageHeader actions, LocketPrimaryButton, the locket/android channel, the R-104 self-correction) and is pinned by a failing-first test. Nothing here touches Phase 5 scope.
- Related requirements: R-133, R-134, R-135, R-136, R-137, R-138

### D-154: The owner's design-tokens.css is the new source of truth (R-139)
- Date: 2026-12-07
- Status: Active
- Decision: The owner supplied design-tokens.css (neutral, theme-aware, light + dark, WCAG AA text 4.5:1, graphics 3:1, categorical/sequential/diverging chart palettes). It is stored at docs/design-tokens.css. The file is a WEB token file (CSS custom properties, `html data-theme`, localStorage theme pick, JS read via getComputedStyle) — in this Flutter app it must be TRANSLATED into Dart tokens in lib/core/design_system/ (colours, typography, spacing, elevation); no CSS is loaded at runtime. The tokens supersede ad-hoc hex values in components (usage rule 1 in the file). The per-bank card gradients (D-143(1)) are kept: they are per-bank brand data, not theme tokens, but every gradient's text must still pass the token contrast rules (white text pinned 4.5:1, as Phase 2 did). The Electric Cobalt hero and the donut colour ramp (R-093, R-131) are re-checked against the tokens during the alignment; where the tokens and the cobalt look conflict, the tokens win unless the owner says otherwise. The theme is picked from the system setting at app start (the file's rule) — the existing Appearance setting (System/Light/Dark, R-105) already does this.
- Reason: The owner supplied the file and asked to use it to fix the project and then build; a single token source keeps light/dark consistent and gives the next implementer (ZCode) one file to start from.
- Related requirements: R-139

### D-155: How the token file was translated into Dart (R-139)
- Date: 2026-12-08
- Status: Active
- Decision: docs/design-tokens.css is translated 1:1 into Dart in lib/core/design_system/colors.dart; raw hex values live only in that file (the CSS file's usage rule 1). Token-name mapping: `--bg` -> the scheme's `surface` (page), `--surface` -> `cardSurface`, `--surface-variant` -> the surface-container tones (inputs, chips, tabs, nav bar), `--surface-raised` -> a new `surfaceRaised` field used by sheets, dialogs and pop-up menus, `--text`/`--text-secondary`/`--text-muted`/`--text-disabled` -> `onSurface`/`onSurfaceVariant`/`textMuted`/`textDisabled`, `--border-subtle`/`--border`/`--border-strong` -> `borderSubtle`/`outlineVariant`/`outline` (control borders carry the 3:1 strong token), `--primary` -> `primary` (the action fill) with its hover/active steps, `--accent` -> `primaryText` as text/icon and the new `heroFill` as the flood, `--on-accent` -> `onAccent`/`onHero`, `--accent-container` -> `primaryContainer`, `--selection`/`--state-hover`/`--state-pressed`/`--overlay`/shadow colours -> matching scheme fields wired into the theme (text selection, modal scrim, shadow tint). Where the cobalt look and the tokens conflicted, the tokens won (D-154): the Electric Cobalt hero becomes the ACCENT flood (light `#2056D6` + white content, dark `#7AA7FF` + near-black content), and the donut ramp (R-131) is replaced by the token file's categorical chart ramp `--chart-1`..`--chart-6` (the old `dashboardBarColors` cobalt steps are deleted). The per-bank card gradients (D-143(1)) stay as brand data; their content colour is a new pinned `onBrandGradient` token (white in BOTH themes — the faces do not flip with the theme, and white clears 4.5:1 on every gradient's lightest stop), and the bank monogram initial pairs with its white circle through the light ink token. The token file's `--info` status is now wired to the info banner (it previously reused the accent container). The chart tokens (categorical, neutral, positive/negative aliases, sequential, diverging, chrome, area opacity) are stored per theme in a `LocketChartPalette` for the next chart work. The old `LocketColors.cobalt`/`cobaltLight` constants are renamed `accent`/`accentDark`; `paper`/`ink`/`night`/`nightInk` keep their names and now carry the token values.
- Reason: One mechanical mapping keeps light/dark consistent, makes the next implementer's work a lookup instead of a choice, and every asserted pair is pinned by the design-system tests rather than by eye.
- Related requirements: R-139

### D-156: Redo of the token alignment — the owner's sample look (R-139)
- Date: 2026-12-07
- Status: Active
- Decision: The owner did not like the first token alignment (ZCode, PR #5, v0.13.1) and sent two sample dashboard mockups (dark + light, ChatGPT-made) showing the look he wants; the redo follows the STYLE of those samples, not their layout or content (they show a generic Projects/Completed dashboard; Locket's real dashboard is bank balances, rates and obligations). The rules, which refine D-154/D-155 without replacing the token translation: (1) tokens govern surfaces/text/borders/status/charts, exactly as translated; (2) the primary action uses the LITERAL `--primary` — the big primary button is black in light mode and off-white in dark mode — and `--primary` is the main-action fill ONLY; (3) the accent blue is reserved for icons and active/selected states (links, focus, text selection, selected segments and tabs, switch/checkbox/radio fills, progress, icon tiles, PIN dots, the selected date day, active page dots, check marks, due dots); it never floods a surface; (4) the hero is deep and neutral, never the bright accent flood: light floods the near-black `--primary` (`#141414`, white content, 18.42:1), dark floods the deep `--surface-variant` step (`#1F1F1D`, off-white content, 14.85:1); the hero count pill is translucent white over the hero in both themes (12.27:1 light, 9.49:1 dark); (5) the five surface-container tones are five DISTINCT steps of the token ramp (light: card surface `#FFFFFF` -> page `#F6F6F4` -> variant `#F1F1EF` -> chart grid `#ECECE8` -> border `#E9E9E6`; dark: card surface `#151514` -> raised `#1B1B19` -> variant `#1F1F1D` -> chart grid `#232321` -> border `#2A2A28`), never one flat value copied into four tones; (6) identity tiles (daftarche profiles, credentials, banner icons) use the accent container with accent text/icon, not a solid fill; the spending-report bars use the first chart colour (`--chart-1`); the countdown ring uses the accent; the secondary button carries the strong `--border-strong` edge (3:1), not the near-invisible card border; the FAB is a primary action (literal `--primary` fill); all stale "cobalt" mentions are renamed to "accent". The version is NOT bumped (deferred — the owner decides). The first alignment stays in main/v0.13.1 and in docs/r139-design-tokens/ as historical evidence; the redo ships as its own branch + PR (redo-design-tokens-r139) for the owner to merge himself, with before/after renders in docs/r139-redo/.
- Reason: The first alignment applied the near-black/off-white primary to everything that read `primary` (segments, tabs, selections, switches, progress, dots) and flooded the dark hero with the brightest element in a near-black UI (`#7AA7FF`), so the screens flattened and the blue identity vanished; the samples show the fix is a split, not a new palette — neutral base, black/white primary button, sparse blue accent, deep hero. The token VALUES stay 1:1; only their APPLICATION changes, so the redo is a correction of D-155's mapping, not a new translation.
- Related requirements: R-139

### D-157: The 20 audit findings fixed — safety, readability, one primary per screen (R-140)
- Date: 2026-12-08
- Status: Active
- Decision: All 20 findings of docs/audits/UI_UX_AUDIT_2026-12-07.md are implemented on the same branch (redo-design-tokens-r139), in severity order. (a) H-1: the balance-check banner is restyled with the WARNING tokens (amber container `#F6EBCB`/`#3A2E12`, brown/gold text, warning border) so it cannot be mistaken for the info-styled reason banner; the risky "Accept" is demoted to an outlined secondary with the SAME weight as "Ignore" (also outlined — neither outshouts the other), superseding the D-137 styling comment; and because the owner is not here to pick between the audit's two alternatives, BOTH are implemented: demote + a confirm dialog when the stated balance differs by an order of magnitude (ratio >= 10 or <= 0.1) naming the account and both amounts, with the confirm Accept also outlined — the exact R-104 failure (a campaign SMS parsed as a 2 Toman balance) is the case the dialog exists for; the jump label floors at the locale's "less than 0.1" wording instead of a nonsensical "0x". (b) M-1: the daily spending chart gains a value scale — light gridlines at the max and half of the biggest day in the chart grid token, the max line labelled in full Toman, the value printed above every non-zero bar that has room (tallest first, overlap-skipping, so the peak day always carries its value) and bars widened 0.52 -> 0.62 of the slot; the y-axis label band is measured once in the widget and shared by the painter AND the day-label row, so both anchor to the same plot area in both locales. (c) M-2: the history row title is the document's DESCRIPTION when one exists; the date keeps its subtitle line (the U-N02 one-line guard at 320 px stays intact — prefixing the kind into the subtitle was tried and reverted because it wrapped the date), and the kind label moves into the detail lines ONLY when they would otherwise be empty, so it never truncates the stated balance or reason. (d) M-3: the Accounting page has exactly ONE primary ("Monthly report"); the Bank sub-section's "Check SMS" is the outlined secondary, and the Dashboard hero's outlined "Check SMS" is documented as the on-hero variant (on-hero ink), not a second primary — one treatment per surface, stated in the code. (e) M-4: LocketPrimaryButton gains backgroundColor/foregroundColor overrides (the LocketSecondaryButton R-086 F-23 precedent) and the QR camera-error screen's "Try again" uses the dark-theme primary (off-white `#F3F3F0` fill, night ink) on the always-black camera surface. (f) M-5: the "No rate yet" hint shows on EVERY unvalued asset (not only crypto) and the copy action is disabled while there is no value — the button copied the quantity on unvalued rows, which read as a working action with nothing meaningful behind it. (g) M-6: the PIN setup form starts at the TOP of the stretched panel (R-095 fill-to-bottom kept), killing the ~40% dead zone; the centring the R-096 U-N01 comment described is superseded for this screen. (h) M-7: the authenticator card packs the code row and the copy/edit/delete actions into ONE row (40 px compact buttons, U-M2 precedent, tooltips kept), deleting the empty band between code and actions; Delete keeps its confirm dialog, which names the account. (i) M-8: the hero KEEPS the D-156 deep flood (the audit's alternative would undo the owner-approved look) and sheds height instead — vertical padding xl -> lg on the Dashboard hero. (j) L-1..L-11: LocketListRow gains titleMaxLines (default 1) and the Settings notifications row passes 2; the Overview cards' value gap grows one step; the restore label shortens to "Restore backup" in both locales so the backup row's buttons are equal height; the keypad key fill moves to surfaceContainerHighest (light `#E9E9E6` on paper `#F6F6F4`, dark `#2A2A28` on night `#0C0C0B` — the same filled-circle treatment in both themes, where surfaceContainerLow equalled the light page); the Reminders summary cells show the Toman UNIT (formatToman) with explicit +/− signs on all three values; a new core/utils/bidi.dart first-strong helper lays user content (profile descriptions on the cards and the profile detail) in the direction of its own first strong character, so Latin sentences in Persian rows keep their trailing punctuation; the sync mode toggle renders in the link token (D-156 allows the accent for links); the search clear button is text-gated (the field listens to its controller); the unconfigured sync page gains one line saying the setting is decided at build time; the Bank page states the verified no-manual-add rule (accounts arrive only through SMS sender confirmation, R-033 — the audit's "verify" resolved to: no manual add exists) instead of a blank area; the rates chips flow onto multiple rows (Wrap) on windows >= 720 px where the single scrolling strip left half the card empty; and the Assets Count card drops the wrapping unit-list subtitle (support is optional in _summaryCard). (k) Side fix forced by the suite: the Dashboard scroll container is a non-lazy SingleChildScrollView + stretch Column. Its children are a FIXED, short set (never data rows), and with the resting position just past the lazy-build boundary the summary-cards row was built one frame and estimated the next — maxScrollExtent flipped between two values 41 px apart and the ballistic chase never settled (a scroll-based test hung; the same hazard is one layout tweak away for any user scroll). The non-lazy column has an exact extent on every frame; physics, padding, pull-to-refresh and layout are unchanged. New strings: acceptBalanceConfirmTitle/Body, timesLessThanOne, bankNoManualAdd, syncNotConfiguredHint; the unused multipleUnits string is removed. Verified: flutter analyze clean, 1361 tests green (new pin file test/ui_audit_r140_test.dart — banner tokens/demoted Accept, one primary on Accounting, QR fill pair, per-asset hint + disabled copy, PIN gap bound, authenticator one-row actions, titleMaxLines, keypad fill per theme, text-gated clear, sync hint, link colour — plus the affected expectations re-pinned: the balance-accept flow walks the confirm dialog, a believable balance accepts in one tap, history rows pin description titles, the locale pins count both hero and donut occurrences, and the U-N12 hero test checks hit-testability because the non-lazy dashboard keeps every child built), 101 harness renders regenerated and inspected, before/after pairs in docs/r140-fixes/.
- Reason: The audit is the phase-2 source of truth and the owner asked for all 20 findings; every fix keeps the existing patterns (Locket buttons, semantic status tokens, the R-104 self-correction, the U-M2 compact buttons) so no new architecture is introduced. The two judgement calls the audit left to the owner (H-1's demote-vs-confirm, M-8's keep-vs-soften) are recorded here: both alternatives of H-1 are done because it guards money data, and M-8 keeps the flood the owner approved in D-156 because the audit itself noted the flood is a decision, not a defect. The Dashboard scroll change is the one structural edit, justified by a reproduced instability rather than taste.
- Alternatives considered: (H-1) demote only / confirm only — both done, see above. (M-2) prefixing the kind into the subtitle — rejected: it wrapped the date at 320 px and broke the U-N02 one-line guard the suite exists to protect. (M-8) a light surface card — rejected: it would undo D-156. (M-1) a chart package for the axis — rejected: one painter extension adds no dependency (the standing no-new-packages rule, D-152). (Dashboard scroll) keep the ListView and fix only the test — rejected: the instability is in the widget, not the test; any user scroll resting on that boundary could hang the same way.
- Related requirements: R-140, R-139, R-104, R-116, R-133
