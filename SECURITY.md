# SECURITY.md: Project Security Checklist and Response Guide

This document applies **only to this project's own source code and configuration**. Follow these checks before commits and whenever working on user data, authentication, files, payments, or external APIs. Written in English only.

> **Scope note:** Never inspect, bundle, or report files from the AI assistant's runtime, home directory, or unrelated projects. Keep all checks strictly inside this project repository.

---

## Mandatory pre-commit checklist

- [ ] **No hardcoded secrets** (API keys, passwords, tokens, private keys, database URLs) in code, docs, tests, or logs.
- [ ] **Environment variables only** for secrets; `.env` is ignored by Git and `.env.example` keeps values blank.
- [ ] **All external input validated** at system boundaries using strict rules/schemas (user forms, APIs, webhooks, file contents, external responses).
- [ ] **Database safety:** parameterized queries / ORM methods only -- never build SQL or query strings by gluing user text together.
- [ ] **Web safety:** escape/sanitize untrusted HTML to prevent XSS; protect state-changing requests against CSRF.
- [ ] **Authentication and authorization:** verify identity AND verify the user is allowed to access the requested record.
- [ ] **Rate limiting and abuse protection** on public, login, and expensive endpoints.
- [ ] **Safe file uploads:** verify real file type from content (not just filename/browser MIME type), enforce size limits, and sanitize paths.
- [ ] **Safe error messages:** show friendly messages to users; never leak stack traces, internal paths, tokens, or secrets.
- [ ] **Minimal permissions:** request only the access, scopes, and keys the project truly needs.

## Security review triggers

Perform a dedicated security review (see `docs/templates/CODE_REVIEW.md`) whenever changing:

- Login, logout, password reset, sessions, or permissions
- User input parsing or rendering
- Database queries or migrations
- File reading, writing, or uploads
- External API calls or webhooks
- Encryption, hashing, or signing
- Payment, billing, or financial logic

## Secret management rules

1. Store real secrets in local `.env` files (never committed) or the hosting provider's secret manager.
2. Validate that required environment variables exist when the app starts (fail fast with a clear message naming the missing variable, not its value).
3. Never paste real keys or passwords into AI chats, issues, PRs, screenshots, or `STATUS.md`.
4. Never print matching secret text during checks -- report file paths and line numbers only.

## Incident response guide (if a project secret leaks or a critical flaw is found)

1. **STOP** adding features immediately.
2. **Assess and isolate** the problem (mark severity `CRITICAL` in `STATUS.md`).
3. **Rotate or revoke** any exposed key, token, or password immediately in the provider's dashboard. Deleting a secret from a file or Git history alone does NOT revoke it.
4. **Fix** the vulnerability and verify with a focused test or check.
5. **Check** the rest of this project repository for similar leaks or patterns.
6. **Record** a sanitized summary (without the secret value) in `STATUS.md` or `DECISIONS.md` and tell the owner in plain words what happened and what to rotate.

## Reporting a vulnerability

[TBD: Fill in owner contact email or private security advisory link once the project is public.]

---

## Step 8.6 security review gate record (2026-12-25)

Adversarial review of account / sync / encryption / devices and the
whole trust boundary before any real data syncs. Method: three
independent read-only reviewers (server/RLS, client crypto/sync,
local app + supply chain) plus live catalog/config readback through
the Management API. No owner account was registered and no real data
was used; all live tests used synthetic users, deleted afterwards
(counts read back 0 users / invites / records / wraps / devices /
history / profiles).

### Verdict

No critical cross-user confidentiality bypass was found: owner-only
RLS, invite matching, session-bound revocation of `sync_records` /
`key_wraps`, the crypto core (AES-256-GCM with fresh nonces and AAD
binding, Argon2id 64 MiB/3 for the password wrap, 128-bit recovery
key with checksum), and secret handling (no prints/logs, enum
errors, session in secure storage, recovery key shown once) held up.
The findings below were real defects and are fixed in this step
(migration `20261225000004_security_hardening.sql`, applied live;
decision D-023).

### Findings fixed, by severity

High:

1. Encrypted backup carried the raw sync data key (cached in
   `app_meta`), phone-only SMS inbox rows, sync queue/shadow and
   owner binding. Backup now excludes all of these on export and
   strips them from old backups on restore, forcing a fresh
   password/recovery unlock after restore. Treat any backup
   exported before this step as key-bearing.
2. A revoked session could still list and revoke every other
   device (the `devices` policies did not require an active
   session). Devices SELECT/UPDATE now require an active session
   (own row stays readable so the app can explain the revocation).
   `device_session_active()` is SECURITY DEFINER — without that,
   the devices policy recursed through it (stack depth, caught by
   the new live test).
3. Invites were an email allow-list only: anyone who knew an
   invited email could register it first (squatting/pre-hijacking)
   and consume the invite. Invites are now tokenized: only the
   SHA-256 hash of a high-entropy invite code is stored, sign-up
   must present email + code, legacy tokenless invites never
   match, invites expire after 30 days, and the code is scrubbed
   from user metadata after sign-up.
4. Any active session could hard-delete all `sync_records` and
   `key_wraps` (Supabase default privileges had granted
   `authenticated` full table rights, including TRUNCATE, on every
   table — RLS contained cross-user access but not self-destruction,
   and the 8.1 migration comment claiming otherwise was wrong).
   Grants are now minimal per table, no client DELETE anywhere,
   default privileges for future objects start closed, helper
   functions lost anon/public EXECUTE and pin `search_path=''`,
   and every key-wrap overwrite/delete is archived to a
   service-role-only history table.
5. Forged `server_updated_at` could poison the pull watermark
   forever. Server stamps are now forced by trigger, identity
   columns are immutable, client stamps are bounded
   (2000-01-01..now+1day), version and ciphertext size are capped,
   and per-user row/byte quotas roll back abusive batches.
6. One poison record (undecryptable, oversize, malformed) wedged
   all sync, and pull pagination could loop forever when 500+
   rows shared the overlap window. Records are now quarantined
   individually (skipped + counted, watermark advances), stamps
   are clamped and taken from the encrypted payload, and pull
   pages by offset over a fixed lower bound.
7. Signing into a different account silently uploaded the previous
   account's local data. Sync now blocks with an explicit
   merge-or-wipe choice; server record ids include the owner.
8. Encryption setup was not atomic and could mint a fresh data key
   over existing records (orphaning them), accept a mistyped
   password, or leave a missing recovery wrap. Setup now verifies
   the account password server-side, inserts both wraps atomically
   insert-only, refuses over existing records, and repairs a
   missing recovery wrap by showing a new recovery key once.
9. Release Android manifest lacked the INTERNET permission, so
   auth/sync/realtime would have been dead in release builds.
10. CI ran repo/dependency code with the signing key and a write
    token present. Workflows now default to `contents: read`
    (write only on the release job), do not persist checkout
    credentials, pin Flutter 3.50.4, validate the version input,
    analyze/test before the signing key is restored, enforce the
    lockfile, and reject a secret/service-role key in the
    publishable-key slot.

Medium (also fixed): refresh-token single-flight across instances
with generation guard (no session resurrection after sign-out);
sign-out refreshes first so the server can kill the refresh token;
one force-refresh retry on 401 (expiry is not revocation);
`AuthConfig` requires https and rejects secret/service-role keys;
response/frame/envelope size caps; realtime wss-only with token
refresh and reconnect on phx_error/close; device rename/revoke
verify a row actually changed; sign-out-everywhere verifies no
active rows remain; auto-lock uses a monotonic clock, fires while
backgrounded (DB closes, sync stops, clipboard secret cleared),
and Windows focus loss starts the clock; Android cloud backup and
device transfer of app data are blocked (`dataExtractionRules`,
`fullBackupContent=false`); reminder notifications hide title/body
on the lock screen; main secure storage no longer wipes on
Keystore error (`resetOnError: false`); backup passphrase and
account password minimums raised to 10; magic-link sign-in
disabled and `site_url` fixed in live auth config (snapshot in
`supabase/config.snapshot.toml`).

### Residual risks (accepted for the gate, tracked for phase 10)

- No data-key rotation: password change/reset, device revoke and
  sign-out-everywhere only re-wrap/revoke sessions. Any device or
  pre-8.6 backup that ever held the data key can decrypt future
  ciphertext it obtains. No PIN change or recovery-key rotation
  yet either.
- The account session is not PIN-bound; on Windows, secure storage
  is DPAPI user-scope, decryptable by any process running as that
  Windows user (refresh token → wraps + ciphertext → offline
  password attack, slowed by Argon2id).
- `security_update_password_require_reauthentication` is still
  off: a hijacked session can change the account password/email
  via the API (it does not yield the data key; recovery is email
  reset + recovery key, then sign-out-everywhere). Enabling it
  needs a nonce-email flow in the app plus custom SMTP. Password
  reset/update also does not revoke other sessions.
- No captcha on sign-up/auth (needs provider keys); the distinct
  `invite_required` error is an invite-enumeration oracle, and
  register/sign-in errors allow account enumeration. Accepted for
  invite-only UX; revisit before inviting others.
- No custom SMTP: the built-in mailer sends 2 emails/hour and
  only to project-team addresses. Required before inviting
  non-team users (phase 10). The owner's own confirmation is
  within built-in limits.
- Metadata leakage is inherent to D-018: the server (or a database
  leak) sees collection names, per-module record counts including
  vault/transactions, ciphertext length ≈ plaintext length,
  edit/delete times, versions, device platform/session/last-seen,
  and invite emails in plaintext. No ciphertext padding.
- The PIN lockout deadline is wall-clock based; advancing the
  phone clock shortens it (Argon2id cost per guess remains).
- Clipboard: locking clears our copied secret, but the Android
  sensitive-clip flag is not set and Windows clipboard
  history/cloud may retain copies (Settings now says so on
  Windows). Secrets in memory are not zeroized. Screenshot
  blocking on Windows is SetWindowDisplayAffinity
  WDA_EXCLUDEFROMCAPTURE since step 9.3 (Windows 10 2004+;
  older Windows may refuse it silently, and a camera pointed
  at the screen is out of scope everywhere). Windows Hello
  unlock is deliberately not offered (D-024): local_auth is a
  boolean consent prompt and the DPAPI slot is readable by any
  same-user process, so it would be a fake gate; PIN only.
- CI/supply chain: actions are tag-pinned, not SHA-pinned; the
  Gradle wrapper has no distribution checksum; `Locket.exe` is an
  unsigned single-file bundle (SmartScreen, temp extraction); no
  checksums/SBOM/provenance; the APK is not obfuscated.
  Dependencies were current per `pubspec.lock` at review time; no
  advisory scan was run.
- Migrations must be applied in filename order, once; re-running
  the first migration alone is not safe. Live tests assert global
  emptiness and will false-fail once real users exist — they are
  a pre-launch gate, not a recurring check.
- Realtime revocation was not live-tested over a websocket;
  revocation is enforced by RLS on the underlying table, and the
  periodic pull is the correctness path.

### Owner go/no-go checklist for real-data sync

Go means all of these are understood and accepted:

- [ ] Registration now needs an invite code, not just the email:
      the code is given privately, entered once in the app with
      email + a password of at least 10 characters, then the
      confirmation email is clicked. The invite expires in
      30 days and works once.
- [ ] At encryption setup the recovery key is shown exactly once
      and must be saved somewhere safe (not only on the phone).
      Losing both the account password and the recovery key means
      synced data cannot be decrypted by anyone, including us.
- [ ] Any backup file exported before this step must be treated
      as containing the sync key: delete it or guard it like a
      password. New backups never contain the key, and restoring
      one requires signing in and unlocking encryption again.
- [ ] If a device is lost or a session is suspected hijacked:
      revoke the device / sign out everywhere from another device,
      change the account password, and remember revocation does
      not rotate the data key (see residual risks).
- [ ] Before inviting anyone else (phase 10): custom SMTP,
      captcha, and secure password change
      (reauthentication) must be set up first.
- [ ] Real-data sync starts only on the owner's explicit go.
      Until then: no owner account, no invite issued, no real
      data on the server (verified 0 rows at this gate).

## Beta-1 admin bootstrap (2026-12-25, R-073, D-025)

First account ever = main admin, enforced server-side (advisory-lock
serialized sign-up trigger; zero users + zero profiles only). Later
accounts need an admin-issued invite code (hash-only, 30-day,
single-use, created in-app via admin-only RPC). Role is never
client-assignable. `mailer_autoconfirm=true`: email ownership is
unverified (a typo in the admin email breaks password reset, and
reset mail cannot reach real users until custom SMTP exists);
registration remains gated by bootstrap + invite codes. Residual:
whoever registers first on the empty project becomes admin — owner
registers promptly after v1.1.1; synthetic tests cleaned back to
0 users / 0 profiles / 0 invites, re-verified before release. A
bootstrap race loser rejected by the trigger may see a generic
database error instead of clean `invite_required`.
