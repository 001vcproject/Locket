# DECISIONS.md: Important choices and why they were made

This file records important technical and design decisions (Architecture Decision Records / ADRs) and the reasons behind them. It stops later assistants from questioning settled choices or quietly undoing them. Written in English only.

---

## When to write a decision

Add an entry when a choice is:
- **Hard to reverse** (database, framework, folder structure, authentication approach, hosting).
- **A real tradeoff** (where another assistant might reasonably pick a different option).
- **Likely to confuse a future reader** without context.

Routine fixes, tiny refactors, and easily reversible tweaks belong in Git commit messages -- not here.

## Rules

- Never delete an entry. If a decision changes, mark the old one `Replaced by D-YYY` and add a new entry.
- Keep entries short: what was decided, why, what else was considered, and when to revisit it.
- Link to related requirement IDs when applicable.
- For business vocabulary definitions (what a term means), use `CONTEXT.md` instead of copying rationale here.

## Entry template

```markdown
### D-XXX: [Short title]
- Date: YYYY-MM-DD
- Status: Active / Replaced by D-YYY / Deprecated
- Decision: [What was decided]
- Reason: [Why]
- Alternatives considered: [Other options and why they weren't chosen]
- Evidence / links: [Docs, benchmark, PR, or commit if any]
- Revisit condition: [When this decision should be reconsidered]
- Related requirements: [R-XXX, ...]
```

---

## Decisions

### D-001: All project content is written in English only
- Date: 2026-12-23
- Status: Active
- Decision: Every project file, code comment, and commit message is in English only. The app's user-facing text is standard Persian (fa-IR, RTL) per R-003.
- Reason: Keeps the project consistent and easy for any AI assistant or tool to read accurately.
- Alternatives considered: Mixed languages (rejected because it causes confusion and drift across assistants).
- Evidence / links: Owner preference; `AGENTS.md`.
- Revisit condition: Only if the owner explicitly requests localized user-facing text (recorded in `REQUIREMENTS.md`).
- Related requirements: R-000

### D-002: Flutter and Dart for Android and Windows, mobile-first
- Date: 2026-12-23
- Status: Active
- Decision: Build one Flutter codebase in Dart, targeting Android first and Windows desktop second.
- Reason: Owner's explicit choice; one codebase covers both target platforms.
- Alternatives considered: Separate native apps (rejected by owner choice).
- Evidence / links: Owner instruction; R-002, R-007.
- Revisit condition: Only if a required capability proves impossible in Flutter.
- Related requirements: R-002, R-007

### D-003: Offline-first with Supabase synchronization
- Date: 2026-12-23
- Status: Active
- Decision: The app works fully offline with local data and syncs through Supabase when online so Android and Windows stay up to date.
- Reason: Owner's explicit requirement.
- Alternatives considered: Online-only app (rejected: must work offline).
- Evidence / links: Owner instruction; R-006.
- Revisit condition: Conflict-resolution and encryption details are decided during planning.
- Related requirements: R-006

### D-004: Persian RTL interface, light theme only
- Date: 2026-12-23
- Status: Active
- Decision: All user-facing text is standard Persian (fa-IR, RTL). Only a light/default theme exists; no dark theme or theme switcher.
- Reason: Owner's explicit requirement.
- Alternatives considered: Bilingual UI or theme switching (rejected by owner).
- Evidence / links: Owner instruction; R-003, R-004; `docs/templates/PERSIAN_RTL.md`.
- Revisit condition: Only on explicit owner request recorded in REQUIREMENTS.md.
- Related requirements: R-003, R-004

### D-005: Plan, then prototype, then build only after owner approval; local first
- Date: 2026-12-23
- Status: Active
- Decision: Phase order is planning, prototype, owner final approval, then application development. Work stays local; GitHub push happens later at the owner's request.
- Reason: Owner's explicit instruction.
- Alternatives considered: Building the app immediately (rejected by owner).
- Evidence / links: Owner instruction; R-005, R-008.
- Revisit condition: Owner changes the phase order.
- Related requirements: R-005, R-008

### D-006: Three initial modules: Accounting, Notebook, Vault
- Date: 2026-12-23
- Status: Active
- Decision: Locket starts with three modules (Accounting from bank SMS, smart Notebook, Vault password manager) and is designed so more modules can be added later.
- Reason: Owner's explicit definition of the product.
- Alternatives considered: Single-purpose app (rejected by owner).
- Evidence / links: Owner instruction; R-009 to R-017.
- Revisit condition: Owner adds or removes a module.
- Related requirements: R-009

### D-007: Email/password accounts with PIN and biometric app lock
- Date: 2026-12-23
- Status: Active
- Decision: Users register with email and password (Supabase Auth). Each device additionally locks app entry behind a PIN whose length the user chooses (4 or 6 digits) with fingerprint unlock where supported. Data syncs through Supabase in real time while online and queues offline (R-006).
- Reason: Owner's explicit requirement; per-user accounts also make later sharing with other people possible.
- Alternatives considered: Single-owner local-only app (rejected by owner).
- Evidence / links: Owner instruction; R-018 to R-020.
- Revisit condition: Vault key design is decided in planning.
- Related requirements: R-006, R-018, R-019, R-020

### D-008: No device-side encryption

- Status: Superseded by D-009 (2026-12-23)
- Date: 2026-12-23
- Decision: Data is stored readable on Supabase, protected by account
  sign-in and per-user row-level security. No additional device-side
  encryption and no recovery key.
- Reason: Owner chose simplicity and full recoverability after the
  trade-off with device-side encryption was explained.
- Alternatives considered: Device-side encryption with a key derived from
  the account password (recommended by Alder, declined by owner).
- Evidence / links: Owner instruction; R-037, R-038; Vault PRD section 5.
- Revisit condition: Before any public sharing of the app.
- Related requirements: R-017, R-020, R-037, R-038

### D-009: Device-side encryption for all modules

- Status: Accepted
- Date: 2026-12-23
- Decision: Accounting, Notebook, and Vault data are encrypted on the
  device before sync, with a key derived from the account password. No
  extra password or prompt in daily use: sign-in unlocks the key on a new
  device, PIN/fingerprint unlocks it locally afterwards. A one-time
  recovery key is issued at setup; without it, an email password reset
  cannot recover encrypted data.
- Reason: Owner reconsidered and chose encryption for all three modules.
- Alternatives considered: Readable server storage (D-008, superseded);
  encryption for the Vault only.
- Evidence / links: Owner instruction; R-040; Vault PRD section 5.
- Revisit condition: None planned.
- Related requirements: R-017, R-020, R-037, R-040

### D-010: Liquid Glass design system, glass for controls and opaque content
- Date: 2026-12-23
- Status: Active
- Decision: The interface follows `docs/design/DESIGN_SYSTEM.md`: modern iPhone-like Liquid Glass with soft spring motion, light theme only, implemented in Flutter for Android and Windows. Glass is used for navigation and floating controls; data-heavy content stays opaque and readable. Money always displays as integer Toman with no decimals (R-031, R-045).
- Reason: Owner requested a modern glass look; readability of transactions and secrets must not suffer for it.
- Alternatives considered: Glass everywhere (rejected: readability and performance on weaker Android phones); plain Material look (rejected by owner).
- Evidence / links: Owner instruction; R-050; `docs/design/tokens.dart` (not yet compiled).
- Revisit condition: Prototype review feedback or measured performance problems.
- Related requirements: R-003, R-004, R-050, R-051

### D-011: Original bank SMS samples stay private, outside the repo
- Date: 2026-12-23
- Status: Active
- Decision: The owner's original bank SMS screenshots are stored only in a private folder outside this project and are never committed, pushed, or copied into project files. Project documents contain sanitized format templates only (no real account numbers, amounts, or one-time codes). Raw SMS text likewise stays on the phone and is never synced (R-047).
- Reason: The samples contain private financial data; the parser design only needs the formats.
- Alternatives considered: Keeping samples in the repo for parser tests (rejected: leak risk; sanitized fixtures serve the same purpose).
- Evidence / links: Owner-provided samples; Accounting PRD Appendix A; R-047.
- Revisit condition: Never for the originals; sanitized test fixtures may be added with the parser spike (R-049).
- Related requirements: R-010, R-047, R-049

### D-012: Local storage engine is Drift (SQLite) with SQLCipher encryption
- Date: 2026-12-23
- Status: Active
- Decision: Offline local data lives in a Drift-managed SQLite database encrypted at rest with SQLCipher on Android and Windows. The database key is a random device key wrapped by Android Keystore / Windows DPAPI and unlocked by PIN/fingerprint (R-044); it is separate from the account-password-derived sync encryption key (R-040). Schema follows the sync-ready design: client-generated UUIDs, user_id, timestamps, soft delete, and an idempotent offline queue (R-048).
- Reason: Drift gives type-safe Dart queries, migrations, and reactive streams over mature SQLite; SQLCipher provides whole-database encryption on both target platforms, satisfying R-040 (device-side protection), R-044 (encrypted local storage, OS backup excluded), and R-048 (sync-ready schema, export) without hand-rolled storage code.
- Alternatives considered: Plain SQLite without encryption (rejected: violates R-044); Hive/Isar key-value stores (rejected: weaker relational querying for transactions, reconciliation, and reporting; encryption story less standard on Windows); per-record field encryption only (rejected: metadata and indexes would leak, more custom code).
- Evidence / links: Owner delegated build start on 2026-12-23 (R-059); engine choice was the recorded pre-scaffold decision in AGENTS.md section 10.
- Revisit condition: If SQLCipher proves unusable on Windows in the Phase 3 spike, fall back to Drift over SQLite with an encrypted file layer and record a replacement decision before real data is stored.
- Related requirements: R-006, R-040, R-044, R-048, R-059

### D-013: PIN wraps a random device key; Argon2id + AES-256-GCM in platform secure storage
- Date: 2026-12-24
- Status: Active
- Decision: The database passphrase is a random 32-byte device key, never derived from the PIN. The PIN (4 or 6 digits, owner-chosen) derives a key-encryption key with Argon2id (19 MiB, 2 iterations, 1 lane, OWASP baseline) and wraps the device key with AES-256-GCM. Only the wrapped record (salt, nonce, ciphertext, KDF parameters, failed-attempt counter, lockout deadline) is stored, inside platform secure storage (Android Keystore-backed ciphers, Windows DPAPI, via flutter_secure_storage). Wrong PINs fail AES-GCM authentication and trigger a persisted backoff (1s growing to a 5-minute cap) that survives restart. No plaintext fallback: unavailable secure storage fails closed. Fingerprint (step 4.3) will add a second wrap slot for the same device key.
- Reason: A 4/6-digit PIN alone is brute-forceable offline; memory-hard Argon2id plus Keystore/DPAPI protection of the wrapped blob means an attacker needs both the secure-storage contents and the PIN, while daily unlock stays a short PIN (low friction, R-040 spirit).
- Alternatives considered: PIN-derived database key directly (rejected: weak entropy, PIN change would re-encrypt the DB); device key in secure storage with a PIN hash check only (rejected: PIN not cryptographically bound, secure-storage extraction bypasses it); PBKDF2 (rejected: Argon2id is memory-hard and available in the cryptography package).
- Evidence / links: Step 4.2 implementation app/lib/core/app_lock.dart, tests app/test/app_lock_test.dart (79/79).
- Revisit condition: If Argon2id unlock feels slow on the owner's phone, tune parameters within OWASP guidance and record the change; if secure storage misbehaves on a target platform, revisit before real data.
- Related requirements: R-019, R-040, R-044, D-012

### D-014: Fingerprint slot is biometric-bound secure storage; local_auth detects enrollment
- Date: 2026-12-24
- Status: Active
- Decision: Enabling fingerprint (Settings, after PIN confirmation) copies the device-key passphrase into a second slot in flutter_secure_storage with AndroidOptions.biometric (enforceBiometrics, requireBiometricsPerOperation, strongBiometricOnly, separate storage namespace, resetOnError false). The wrapping key is Android Keystore auth-bound, so reading the slot shows the system fingerprint prompt and releases the key only on a strong-biometric match. local_auth 3.0.4 detects hardware/enrollment so the button and toggle only offer what the device can do. PIN slot (D-013) is unchanged and always remains the fallback; a vanished/invalidated slot disables the feature and falls back to PIN. Windows has no auth-bound slot in the plugin, so fingerprint is unavailable there (PIN only) rather than a Windows Hello boolean gate in front of a readable key.
- Reason: A local_auth boolean in front of a normally-readable slot would weaken D-013 (secure-storage extraction would bypass the PIN) and stacking it before the auth-bound read would show two prompts. Auth-bound storage is the cryptographically bound option and one prompt.
- Alternatives considered: local_auth gate + plain secure-storage slot (rejected: weaker, extraction bypass); local_auth then auth-bound read (rejected: double prompt); device-credential fallback in the biometric prompt (rejected: app PIN is the fallback, strong biometric only).
- Evidence / links: Step 4.3 implementation app/lib/core/biometric.dart + app_lock.dart, tests app/test/biometric_test.dart (89/89). Owner phone checkpoint pending (Xiaomi 12T, v1.0.4).
- Revisit condition: If the auth-bound slot misbehaves on the owner's phone (prompt loops, enrollment invalidation), revisit before real data; Windows Hello binding revisited in Phase 9.
- Related requirements: R-019, R-040, R-044, D-012, D-013

### D-015: Local backup is a passphrase-encrypted table export, separate from the PIN
- Date: 2026-12-24
- Status: Active
- Decision: Step 4.4 backup file format v1 is a JSON envelope (magic, version, Argon2id parameters 64 MiB/3 iterations, salt, nonce, MAC) plus AES-256-GCM ciphertext with the header bound as additional authenticated data. The backup passphrase is user-chosen for the backup only (minimum 8 characters, confirmation + strength hint in UI) and is separate from the app PIN, so a backup restores on a new device before any PIN exists. The payload is a table-level export of every user table discovered from sqlite_master (schema v1: app_meta + sync_outbox), so module tables from phases 5-7 are included automatically. Restore validates magic/version/KDF bounds/table and column match before writing, then replaces table contents in one transaction inside the current encrypted database, so restored rows are protected by the current device key; the device key and PIN/fingerprint slots are never exported or touched. Wrong passphrase, tampering and corruption fail cleanly with Persian messages and leave data untouched. Export/restore use the platform save/pick file dialogs (file_picker).
- Reason: A backup file can be attacked offline with no lockout, so it needs a real passphrase with a memory-hard KDF, not the 4/6-digit PIN (D-013). Table-level export survives schema growth without per-module backup code, and restoring into the live encrypted DB avoids re-keying complexity.
- Alternatives considered: Copying the encrypted DB file plus wrapped key (rejected: ties backup to this device's PIN/Keystore, useless on a new phone); PIN-encrypted backup (rejected: brute-forceable offline); per-module JSON serializers now (rejected: speculative before phases 5-7, table export covers them).
- Evidence / links: Step 4.4 implementation app/lib/core/backup.dart + app/lib/features/backup.dart, tests app/test/backup_test.dart (export/wipe/restore identical, wrong passphrase, tamper, corruption/version, weak passphrase, widget flow).
- Revisit condition: If table export grows too large for memory (large attachments are out of scope, R-033) or schema migrations need cross-version restore transforms, add streaming/transforms and bump the format version.
- Related requirements: R-040, R-044, R-048, D-012, D-013

### D-016: Background SMS inbox uses a dedicated Keystore key, drained after unlock
- Date: 2026-12-24
- Status: Active
- Decision: Step 5.2 Android receiver encrypts each assembled raw SMS with a dedicated non-auth-bound Android Keystore AES-256-GCM key into an on-device inbox directory while the app is locked/killed (the database key is unavailable then, D-013). Raw text is never stored in plaintext and never leaves the phone (R-047). After the next unlock Dart drains the inbox, parses with the 5.1 parser, and stores only parsed fields + masked tail + one-way fingerprint in schema v3 `sms_inbox_items` as pending-review (sender approval 5.3; unknown senders never create transactions). The background notification is silent and amount-free (parsing happens after unlock), respecting the silent-notification setting and quiet hours 23:00-07:00 mirrored to receiver prefs. SMS permission is requested only from the Persian explanation page, never on cold start.
- Reason: Background delivery must work without weakening the PIN/biometric key slots; a separate Keystore key keeps raw SMS encrypted at rest while still allowing unattended capture, and amount-free notifications cannot leak balances on a lock screen.
- Alternatives considered: Plaintext inbox file (rejected: raw bank SMS at rest); auth-bound key (rejected: cannot encrypt/decrypt in background); parsing in Kotlin for amount notifications (rejected: duplicate parser, amount leak risk); foreground service (rejected: battery/policy cost, catch-up scan 5.4 is the safety net).
- Evidence / links: app/android/.../SmsInbox.kt, app/lib/features/accounting/sms_inbox.dart, tests app/test/sms_inbox_test.dart. Real-device arrival/notification deferred to end per R-071.
- Revisit condition: If Xiaomi background limits drop broadcasts in final device testing, lean harder on the 5.4 catch-up scan and revisit receiver priority/foreground options with the owner.
- Related requirements: R-021, R-028, R-043, R-047, R-049, D-013

### D-017: Reminder alarms are native Android, Jalali math stays in Dart
- Date: 2026-12-25
- Status: Active
- Decision: Step 6.2 reminders store their anchor as Jalali fields + Tehran wall time in schema v10 `reminders`; occurrences (daily/weekly/monthly/yearly, clamping to short months and Esfand leap years) are computed in Dart, never stored. Dart mirrors the next few fire instants (advance notice applied; quiet hours 23:00-07:00 defer advance notices only, never a due-time reminder the owner set at night) to a native Android AlarmManager bridge over a method channel. Titles/bodies are stored on the native side encrypted with a dedicated Keystore AES-256-GCM key (the database key is unavailable while locked, D-013/D-016 pattern); alarms are exact when the owner grants exact-alarm access in system settings, allow-while-idle otherwise, and a boot/update receiver reschedules. Notification permission is explained and requested on the reminders page only, never on cold start. Windows has no background scheduler yet: reminders are in-app only there and the page says so honestly (phase 9 parity).
- Reason: Jalali recurrence in one tested Dart engine instead of duplicating calendar math in Kotlin; no new pub dependency for what AlarmManager already does; encrypted titles keep notebook content out of plaintext preferences.
- Alternatives considered: flutter_local_notifications package (rejected: new dependency + its own exact-alarm/boot configuration for the same native work); plaintext titles in preferences (rejected: notebook data at rest outside the encrypted DB); USE_EXACT_ALARM auto-grant (rejected for now: Play policy risk if public release happens, owner-granted SCHEDULE_EXACT_ALARM is enough for personal use).
- Evidence / links: app/lib/features/notebook/reminders.dart, reminders_page.dart, app/android/.../Reminders.kt, tests app/test/reminders_test.dart. Real-device firing deferred to end per R-071.
- Revisit condition: If final device testing shows Xiaomi battery savers delaying alarms materially, revisit exact-alarm guidance/foreground options with the owner; Windows notifications in phase 9.
- Related requirements: R-034, R-044, D-013, D-016

### D-018: Sync server stores one generic encrypted-records table, not per-module tables
- Date: 2026-12-25
- Status: Active
- Decision: Step 8.1 creates `public.sync_records` (primary key user_id + collection + client UUID; collection is the local table name from a 14-name allow-list covering every sync-ready local table except phone-only `sms_inbox_items`, `sync_outbox` and `app_meta`), holding one opaque device-side-encrypted payload per local row plus routing metadata only (client_updated_at, deleted_at tombstone, version, trigger-maintained server_updated_at pull cursor). Companion tables: `profiles` (content-free, one row per auth user), `key_wraps` (data key wrapped by account password and by recovery key, step 8.3), `devices` (platform + encrypted label, step 8.5), `invites` (R-039; RLS enabled with no client policy and no client grant, service-role only). RLS is deny-by-default everywhere; the single owner policy per client table (`user_id = auth.uid()`, both USING and WITH CHECK, all verbs) is the only client path, and the anon role has no grants. sync_records joins the supabase_realtime publication for step 8.4. Migration `supabase/migrations/20261225000001_sync_schema_rls.sql` is idempotent and was applied to the live project (eu-central-1) via the Management API; no key is stored in the repo (app will carry only the publishable/anon key; service-role never in app or repo).
- Reason: Device-side encryption for all modules (R-040) makes per-module server columns useless plaintext metadata; one generic ciphertext table keeps the server blind, makes new local tables a one-line allow-list change, and gives conflict/pull logic (8.4) a single shape. Raw SMS and full account numbers cannot sync because their tables have no collection (R-047).
- Alternatives considered: Per-module tables mirroring local schema (rejected: leaks structure/volume per module, migration churn, no query benefit over ciphertext); single JSON blob per user (rejected: whole-database rewrite per edit, conflict granularity lost); invites readable by signed-in users (rejected: leaks the invited-email list).
- Evidence / links: Migration + `supabase/tests/rls_test.py` run live 2026-12-25: 15/15 checks pass (B inserts/reads own rows; A cannot read/update/delete B sync_records, cannot insert into B account, cannot read B key_wraps/devices/profiles; anonymous sees nothing; invites client-invisible; B row unchanged), synthetic users and rows deleted after (0 users, 0 rows read back); policies and RLS flags read back from pg_policies/pg_class.
- Revisit condition: If payload size or realtime volume on the free tier becomes a problem in 8.4/8.5, split hot collections or add per-collection indexes; encryption envelope format is step 8.3.
- Related requirements: R-006, R-018, R-020, R-039, R-040, R-047, R-048

### D-019: Invite-only registration enforced server-side in two layers; hand-rolled Auth REST client
- Date: 2026-12-25
- Status: Active
- Decision: Step 8.2 enforces R-039 on the server, never in the client: (1) the GoTrue before-user-created auth hook `public.before_user_created_hook` (enabled in project auth config, pg-functions URI) rejects sign-ups without an unused, unexpired invite with 403 `invite_required`; (2) a BEFORE INSERT trigger on `auth.users` re-checks the same rule, so registration stays invite-only even if the hook config is lost, and admin-API creation is covered too — an invite row must exist before ANY account, including the owner's first (insert via SQL editor / service role). An AFTER INSERT trigger consumes the invite (one account per invite; re-invite by clearing used_at/used_by) and creates the content-free `profiles` row. Email verification stays required (`mailer_autoconfirm=false`, `disable_signup=false` so invited sign-up works, password minimum 8). The app talks to the Supabase Auth REST API with a small hand-rolled client (`lib/features/account/auth_service.dart`, dart:io, injectable transport) instead of the supabase_flutter package; the publishable key + URL are injected with `--dart-define` (CI secrets SUPABASE_URL / SUPABASE_PUBLISHABLE_KEY, set 2026-12-25), never committed, and the service-role key never enters app or repo. Sessions live only in platform secure storage; the account password is never stored. Without the defines the account page says sync is not configured and the app works fully offline.
- Reason: Client-only checks are bypassable with the publishable key; the hook gives a clean error and the trigger is the backstop. A hand-rolled client avoids a large dependency for four REST calls and keeps transport faked in tests; sync (8.4) can still adopt the official client if realtime needs it.
- Alternatives considered: `disable_signup=true` + admin-created accounts only (rejected: owner would have to create every account and set passwords by hand); hook only (rejected: config loss silently opens registration); trigger only (rejected: GoTrue surfaces it as a generic 500, poor Persian UX); supabase_flutter now (deferred: realtime in 8.4 is the deciding need).
- Evidence / links: Migration `supabase/migrations/20261225000002_invite_only_auth.sql` applied live; auth config read back (hook enabled, autoconfirm off, min length 8); live test `supabase/tests/invite_auth_test.py`; app tests `app/test/auth_test.dart`. Built-in Supabase SMTP is capped at 2 emails/hour and delivers only to project-team addresses, so invited non-team users need custom SMTP before rollout (phase 10); the owner's own confirmation mail is within the built-in limits.
- Revisit condition: Custom SMTP setup before inviting anyone beyond the owner; if 8.4 realtime adopts supabase_flutter, this client is replaced behind the same AuthService surface.
- Related requirements: R-006, R-018, R-039, R-040, R-053, D-018

### D-020: One random data key per account, wrapped by password and recovery key; cached in the PIN-protected DB
- Date: 2026-12-25
- Status: Active
- Decision: Step 8.3 creates one random 32-byte data key per account. Every synced record payload is AES-256-GCM encrypted under it with a fresh nonce and AAD binding owner + collection + record id + version (`locket.sync-record.v1|...`), stored as a versioned JSON envelope in `sync_records.ciphertext`; collections mirror the D-018 allow-list, so phone-only tables cannot encrypt-for-sync at all. The data key is stored server-side only as two `key_wraps`: password wrap (Argon2id 64 MiB/3/1, backup-strength per D-015 because the blob can be attacked offline; derivation only at sign-in/password change) and recovery wrap (128-bit recovery key + checksum byte, grouped Crockford base32 shown once at setup with a confirm-saved gate and screenshot block; KEK via HKDF-SHA256). Wrap AAD binds owner + kind; stored KDF parameters are bounds-checked before deriving (DoS guard). After sign-in the unwrapped key is cached in `app_meta` inside the PIN/fingerprint-protected encrypted database (app_meta has no sync collection), so daily use is PIN-only with no extra prompt (R-040 low friction); sign-out clears the cache. The local DB device key (D-013) stays fully separate. Forgotten password: email reset + sign-in, then recovery key unwraps and a fresh password wrap is uploaded. Password change first unwraps with the current password (a hijacked session alone cannot rotate the wrap), then updates the account password and re-wraps. Two devices racing first setup: after upload the app re-reads wraps and adopts the winning key instead of caching an orphan.
- Reason: A random data key (not password-derived) makes password change and recovery re-wraps cheap and keeps record ciphertext stable; caching inside the already-encrypted DB inherits PIN protection without a second daily secret, unlike secure-storage plaintext which would bypass the PIN.
- Alternatives considered: Deriving the data key directly from the account password (rejected: password change/recovery would re-encrypt everything, forgotten password = data loss); caching the key in platform secure storage (rejected: extraction bypasses PIN, weakens D-013); per-module keys (rejected: more wraps/recovery complexity, no requirement); showing the recovery key again later from Settings (rejected: it is never stored, by design).
- Evidence / links: `app/lib/features/account/sync_crypto.dart` + `sync_key_service.dart`, account page setup/recovery/change-password UI; Dart tests `app/test/sync_crypto_test.dart` (all-module round-trip with ciphertext marker scan, tamper/row-swap/wrong-key, recovery checksum typos, wrong password, crafted KDF bounds, setup/second-device/recovery-after-reset/password-change/offline, recovery-shown-once widget gate); live `supabase/tests/key_wrap_test.py` 12/12 (owner upsert/read/rotate wraps via the app's exact REST shape, other user and anonymous denied, cleanup 0). Screenshots 390x844 outside repo (locket-step83).
- Revisit condition: If Argon2id 64 MiB sign-in unlock feels slow on the owner's phone, tune within OWASP guidance; key rotation (new data key + re-encrypt) is a phase-10 hardening option, not built now.
- Related requirements: R-006, R-018, R-020, R-040, R-044, R-047, R-048, D-013, D-015, D-018, D-019

### D-021: Sync engine — shadow-diff change tracking, persistent offline queue, last-writer-wins with tombstones
- Date: 2026-12-25
- Status: Active
- Decision: Step 8.4 syncs the 14 D-018 collections with a diff-based engine (`lib/features/account/sync_engine.dart`), not per-write hooks. A new local `sync_shadow` table (schema v16, phone-only, no sync collection) records the payload hash/version/edit stamp last pushed or applied per record; diffing live tables against it detects offline edits, hard deletes (pushed as tombstones) and backup restores with no triggers, and remote applies never echo. Detected changes are persisted to the existing `sync_outbox` queue before any network attempt, then pushed as D-020 encrypted envelopes in batches of 100 (PostgREST upsert on user+collection+id). Server row ids are deterministic name-based UUIDs derived from collection+local id (local ids are prefixed text, server ids are uuid); the original local id travels inside the encrypted payload and is verified against the derived id on apply. Pull pages by `server_updated_at` watermark (2-second overlap, idempotent apply) and runs before push; realtime (`sync_realtime.dart`, hand-rolled Phoenix channel over dart:io WebSocket, RLS-filtered to the account) only nudges a pull — periodic (1 min), foreground and manual sync are the correctness path. Conflict rule, deterministic on every device: last writer wins by the record's client edit stamp (`updated_at`), then sync version, then tombstone over alive, then payload hash — a delete never resurrects from an older edit, a genuinely later edit/restore wins over an older tombstone, and a losing local edit re-pushes with a higher version so races converge. Seeded defaults (settings, Appendix B categories) carry a fixed 2020 stamp so a fresh second device never outranks the owner's real values. Settings gates are honored: offline simulation = no network, Wi-Fi-only waits for Wi-Fi (unknown/wired transport does not block), auto-sync off = manual button only; failures retry with backoff (15s doubling to 10 min) and queue attempts are recorded. Initial upload happens right after encryption setup/unlock; signing into a different account clears shadow/queue/watermark; backup restore clears them too so restored data re-reconciles. Remote applies are transactional per record and refresh badges, settings, reminder schedules and tab pages. Raw SMS and device-only tables have no collection and can never queue (R-047); the server allow-list also refuses them.
- Reason: Diffing against a shadow covers every write path (including raw SQL, restores and future features) with one mechanism and no missed-hook risk; last-writer-wins by edit stamp matches how the owner uses one account across his own devices, and tombstones make deletes safe. Financial records need no merge: bank transactions are immutable facts keyed by SMS fingerprint, so identical records converge and only category/reason edits can conflict, where LWW is acceptable.
- Alternatives considered: Per-write outbox hooks in every service (rejected: many write paths, easy to miss one, restores bypass them); CRDT/field-level merge (rejected: complexity far beyond single-owner multi-device); server-side conflict resolution (impossible: server sees only ciphertext); supabase_flutter for realtime (rejected: large dependency for one channel, consistent with D-019 hand-rolled client).
- Evidence / links: `app/test/sync_engine_test.dart` 8 tests (initial upload + second-device pull with ciphertext marker scan and no echo, offline queue persistence + reconnect, conflict newer-wins both directions, delete-vs-older-edit tombstone never resurrects, failed push keeps queue/attempts then retries, offline-simulation/Wi-Fi-only/auto-sync gates, raw SMS never queued, signed-out queues but uploads nothing); live `supabase/tests/sync_records_test.py` 12/12 (two sessions of one account batch-upload/pull-delta/tombstone, watermark idempotence, sms_inbox_items collection refused by server allow-list, other user + anonymous denied, cleanup 0). Screenshots 390x844 outside repo (locket-step84).
- Revisit condition: If clock skew between the owner's devices ever makes LWW pick wrong, add server-receipt ordering for ties; device revocation (8.5) must also stop the realtime subscription.
- Related requirements: R-006, R-018, R-020, R-040, R-047, R-048, D-018, D-019, D-020

### D-022: Device revocation enforced server-side by binding devices to auth sessions
- Date: 2026-12-25
- Status: Active
- Decision: Step 8.5 registers one `devices` row per sign-in, bound to the GoTrue session id inside the access token (`devices.session_id`, unique per user+session; a client may only insert its own current session). RLS on `sync_records` and `key_wraps` now additionally requires `public.device_session_active()` — an active device row for the caller's session — so revoking a device immediately blocks its sync push, pull, key-wrap access and realtime events on the server, even though its access token has not expired. A guard trigger freezes revoked rows (no un-revoke, rename or identity change), clients have no delete grant on devices, and the same session cannot re-register, so a revoked device cannot resurrect itself; signing in again with the account password (new session, new row) is the way back. Sign-out-everywhere revokes all device rows first, then calls GoTrue logout with scope=global to kill every refresh token; normal sign-out now uses scope=local (GoTrue's default is global, which would have signed out other devices). The device label is encrypted with the sync data key (AAD binds owner + device row); the server sees only the coarse platform. The sync engine registers/checks the device before any sync data moves and, on revocation, stops realtime, drops the cached data key and signs out locally with an honest Persian message; local data and the per-device PIN/fingerprint lock stay untouched (R-019). Migration `supabase/migrations/20261225000003_device_revocation.sql` is idempotent and was applied live; earlier live tests now register a device in make_user like the app does.
- Reason: Client-only revocation is bypassable with the still-valid access/refresh tokens; binding RLS to the session makes revocation immediate and covers realtime, which header-based device ids could not. Session binding needs no extra secret on the device and no daily friction.
- Alternatives considered: Custom x-device-id header checked in policies (rejected: realtime websockets cannot present it, so revoked devices would keep receiving events); deleting the device row on revoke (rejected: the device could re-register the same session); rotating the data key on revoke (deferred: a revoked device already holds the key and local data; rotation only helps future records and is a phase-10 hardening option); keeping sign-out global by default (rejected: signing out on the phone must not sign out Windows).
- Evidence / links: Live `supabase/tests/device_revocation_test.py` 20/20 (two sessions register, B pushes/pulls, A revokes B, B pull empty + push refused + key wraps unreadable, B cannot un-revoke/delete/re-register, A unaffected, sign-out-everywhere revokes all rows + access token alone reads nothing + both refresh tokens dead, cleanup 0 records/devices/invites/users); live rls/sync_records/key_wrap tests re-run green after registering devices like the app; Dart `app/test/devices_test.dart` 5 tests (register/list/rename encrypted label, revoked stops syncing + self-revoke refused, offline-revoked stops on reconnect, sign-out-everywhere + local-scope sign-out, widget list/revoke), 379/379 total, screenshots 390x844 outside repo (locket-step85).
- Revisit condition: If stale device rows from repeated sign-ins clutter the list, add owner-side pruning of long-revoked rows via a server function; data-key rotation on revoke stays a phase-10 option.
- Related requirements: R-006, R-018, R-019, R-020, R-040, R-048, D-018, D-019, D-020, D-021

### D-023: Security-gate hardening — tokenized invites, minimal grants, backup excludes sync key material
- Date: 2026-12-25
- Status: Active
- Decision: Step 8.6 adversarial review (record in SECURITY.md) fixed every high/medium finding before real data. Server (migration `20261225000004_security_hardening.sql`, applied live, plus auth config: magic link off, password minimum 10, real site_url): invites are tokenized (SHA-256 hash only, email + code required, 30-day expiry, code scrubbed from metadata, legacy tokenless invites never match); `devices` SELECT/UPDATE require an active session so a revoked session cannot manage other devices (`device_session_active()` is SECURITY DEFINER to avoid policy recursion); table grants are minimal with no client DELETE and closed default privileges (Supabase defaults had granted `authenticated` full rights incl. TRUNCATE — RLS contained it, the 8.1 comment was wrong); helper functions lose anon/public EXECUTE and pin `search_path=''`; key-wrap overwrites archive to service-role-only `key_wrap_history`; server stamps are trigger-forced, identity columns immutable, client stamps/version/ciphertext bounded, per-user quotas enforced. Client: encrypted backup excludes/strips `sms_inbox_items`, `sync_outbox`, `sync_shadow` and `sync.*`/`device.*` meta (the cached data key) and forces fresh encryption unlock after restore; account switch blocks sync until the owner chooses merge or wipe, and server record ids include the owner; poison records are quarantined instead of wedging sync, pull pagination is offset-based, stamps are clamped and read from the encrypted payload; encryption setup verifies the password server-side, inserts both wraps atomically insert-only, refuses over existing records, and repairs a missing recovery wrap; refresh is single-flight with a generation guard; realtime is wss-only with caps/reconnect/token refresh. Local/CI: release manifest gains INTERNET, Android cloud backup/transfer blocked, reminder notifications private on lock screen, auto-lock monotonic + fires backgrounded + clears clipboard secret, secure storage `resetOnError: false`, CI least-privilege with analyze/test before signing-key restore and lockfile enforcement.
- Reason: Each fix closes a concrete attack or data-loss path found by the reviewers (backup as key exfiltration, revoked-session device takeover, invite squatting, self-destruction deletes, watermark poisoning, sync wedging, silent cross-account upload, orphaned data key, dead release networking, CI key exposure). No critical cross-user bypass existed; these were the paths around an otherwise sound core.
- Alternatives considered: Data-key rotation on revoke/password change (deferred to phase 10: a revoked device already holds key + local data, rotation only protects future records); captcha + reauthentication-required password change now (blocked on provider keys / nonce-email flow + custom SMTP, phase 10 before inviting others); ciphertext padding against metadata leakage (deferred: inherent to D-018, documented honestly); SHA-pinning CI actions and signing `Locket.exe` now (phase 10 release hardening).
- Evidence / links: SECURITY.md step 8.6 record (findings, residual risks, owner go/no-go checklist); live `supabase/tests/hardening_test.py` 18/18 (revoked session cannot list/revoke others, no client hard-delete, forged server stamp ignored, future client stamp rejected, wrap archive service-only, invites/RPC unreachable, cleanup 0), prior live tests re-run green with tokenized invites (rls 15/15, invite_auth 15/15 incl. squat/wrong-token rejection, key_wrap 12/12, sync_records 12/12, device_revocation 20/20), catalog assertions `supabase/tests/catalog_assertions.sql` 10/10, auth config snapshot `supabase/config.snapshot.toml` verified live; Dart `app/test/phase8_security_test.dart` 10 new tests. No owner account registered, no real data (0 rows read back).
- Revisit condition: Owner go/no-go at this gate before real-data sync; phase 10 must add custom SMTP + captcha + reauthentication before inviting others, and should add data-key/PIN/recovery rotation, CI SHA pinning and Windows signing.
- Related requirements: R-006, R-018, R-019, R-020, R-039, R-040, R-044, R-047, R-048, D-013, D-015, D-018, D-019, D-020, D-021, D-022

### D-024: Windows lock is PIN-only (no fake Windows Hello gate); real capture exclusion in the runner
- Date: 2026-12-25
- Status: Active
- Decision: Step 9.3. The Windows app lock is the same per-device PIN (4 or 6 digits, Argon2id-wrapped random device key, D-013) with the wrapped record in flutter_secure_storage's Windows DPAPI store (CryptProtectData, user scope — verified in the pinned plugin source) and the SQLCipher database in the application-support directory. Windows Hello is NOT offered: local_auth on Windows is only the UserConsentVerifier boolean prompt and secure storage has no auth-bound slot, so a Hello prompt in front of a DPAPI-readable key copy would be a fake gate (same reasoning as D-014 on Android, where the Keystore slot is genuinely auth-bound). Settings names this honestly ("Windows Hello در این نسخه پشتیبانی نمی‌شود؛ ورود فقط با رمز قفل است", toggle disabled). Sync sign-in, encryption unlock and device registration are platform-neutral already (device platform `windows`, label رایانه ویندوز) and needed no Windows-specific code. Screenshot guard is real on Windows: the runner implements the existing `ir.locket.locket/secure_window` channel with SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE) (Windows 10 2004+), so PIN/vault/recovery screens are excluded from capture while visible. SMS reading/import are labelled phone-only on Windows (no dead permission button; transactions arrive via sync, raw SMS never leaves the phone R-047). Reminders stay in-app on Windows, now surfaced by a one-minute badge refresh while the app is open plus a refresh on resume. Auto-lock: focus loss/minimize starts the monotonic clock (immediate locks at once), closing the window best-effort stops sync and clears a copied secret; next start begins at the PIN page.
- Reason: A boolean consent prompt that any same-user process can bypass by reading the DPAPI slot directly would claim protection it does not provide; honesty over appearance (owner rule: never fake). Capture exclusion, by contrast, is a real OS facility and cheap to wire through the existing channel.
- Alternatives considered: WinRT KeyCredentialManager wrap (Hello-bound RSA key signing a fixed challenge to derive a wrapping key) — genuinely auth-bound but needs runner WinRT interop that cannot be tested without a Windows machine; deferred until real-Windows testing exists. Windows toast notifications for reminders — deferred; in-app badge refresh covers the open-app case and the page already says background alerts are phone-only.
- Evidence / links: app/test/windows_lock_test.dart (Windows availability honest + enable refused + PIN unlock works, Settings label, SMS tracking/import phone-only, focus-loss immediate auto-lock, due reminder surfaces in-app, runner channel source); DPAPI verified in flutter_secure_storage_windows 4.2.2 source (CryptProtectData), UserConsentVerifier-only verified in local_auth_windows 2.0.2 source; backup save/pick verified genuine in windows_file_picker 2.2.0 (IFileSaveDialog/IFileOpenDialog + writeAsBytes).
- Revisit condition: Real Windows machine available (final testing) — verify Hello KeyCredential feasibility, capture exclusion on the owner's Windows version, DPAPI store behaviour across portable-exe extraction, and reminder toasts.
- Related requirements: R-001, R-002, R-019, R-020, R-040, R-047, D-012, D-013, D-014, D-017, D-022

### D-025: First account is the main admin (atomic bootstrap); email autoconfirm until custom SMTP
- Date: 2026-12-25
- Status: Active
- Decision: Owner beta feedback (R-072/R-073): the app now gates entry behind onboarding (permissions, then mandatory account, then encryption/recovery, then SMS discovery/import), and the first account ever created is the main admin. Server migration `20261225000005_admin_bootstrap.sql` (applied live): `profiles.role` admin/member, role never client-assignable (guard trigger); registration without an invite is allowed only when zero auth users and zero profiles exist, serialized by a transaction advisory lock in the sign-up trigger so concurrent first registrations produce exactly one admin and the other is rejected `invite_required`; everyone after needs an admin-issued invite. Admin-only RPCs `create_invite(email)` (128-bit grouped-hex code shown once, SHA-256 hash only, 30-day single-use, re-invite rotates) and `list_my_invites()`. `mailer_autoconfirm=true` set live (supersedes the 8.6 autoconfirm-off): Supabase's built-in mailer is team-only and rate-limited, so email confirmation would strand the owner's first registration; registration stays gated by bootstrap + invite codes and sessions issue immediately.
- Reason: Owner explicitly required account-before-entry with his account as main admin who later lets others in; without autoconfirm the first registration could never complete on the built-in mailer.
- Alternatives considered: Seeding an invite for the owner by hand (rejected: first-account-admin is what he asked for and needs no manual step); keeping email confirmation (rejected: strands registration); custom SMTP now (deferred: needs a provider/domain decision; still required before password-reset mail can reach real users and before inviting others at scale).
- Evidence / links: live synthetic `supabase/tests/admin_bootstrap_test.py` 16/16 (concurrent first registrations -> exactly one admin, second without invite 403, anon/member RPC rejected, admin invite works, member cannot self-promote, cleanup 0/0/0), `invite_auth_test.py` 15/15 adapted, catalog assertions 13/13; final live state 0 users / 0 profiles / 0 invites so the owner registers first.
- Revisit condition: Custom SMTP before inviting others (password reset + email verification); anyone registering before the owner on the empty project would become admin, so he should register promptly after installing v1.1.1 and the zero-count state is re-verified before release.
- Related requirements: R-018, R-039, R-072, R-073
