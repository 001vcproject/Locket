# Supabase backend

Project `Locket` (ref `ocnkmgpdicnhcrbuakbc`, region eu-central-1, free
plan). The server stores ciphertext only (R-040, decision D-018): every
synced local row travels as one device-side-encrypted payload in
`sync_records`, keyed by owner + collection (local table name) + client
UUID. `key_wraps` holds the data key wrapped by the account password and
by the recovery key (step 8.3), `devices` the signed-in devices (8.5),
`profiles` one content-free row per user (with a `role`:
`admin`/`member`, R-073), and `invites` the invite-only
registration list (R-039, step 8.2) with no client access at all.

Row-level security is deny-by-default on every table; signed-in users can
only touch their own rows, anonymous clients get nothing.

## Migrations

`migrations/` holds the SQL in apply order. Migrations are idempotent
(`create table if not exists`, policies dropped and recreated) and were
applied to the live project through the Management API
(`POST /v1/projects/{ref}/database/query`) with the owner's access token
from secure storage. No key of any kind is stored in this repo: the app
will carry only the publishable/anon key (safe with RLS), and the
service-role key must never enter the app or the repo.

## RLS test

`tests/rls_test.py` creates two synthetic users on the live project,
proves user A cannot read/update/delete user B rows (and cannot write
into B's account, anonymous sees nothing, invites are client-invisible),
then deletes both users. Keys come from the environment only:

```
SUPABASE_URL=https://ocnkmgpdicnhcrbuakbc.supabase.co \
SUPABASE_ANON_KEY=... SUPABASE_SERVICE_ROLE_KEY=... \
python3 supabase/tests/rls_test.py
```

## Registration: first account is admin, then invite-only (R-073)

The first account ever created registers without an invite and
becomes the main admin (`profiles.role = 'admin'`); everyone after
that needs an invite issued by the admin and joins as `member`.
Migration `20261225000005_admin_bootstrap.sql` enforces this
server-side in the same two layers as before (D-019): the GoTrue
before-user-created hook `public.before_user_created_hook` and a
BEFORE INSERT trigger on `auth.users`. The trigger takes a
transaction-scoped advisory lock before counting accounts, so two
concurrent first registrations serialize -- exactly one commits as
admin, the other is rejected with `invite_required`. Clients can
never assign a role (guard trigger on `profiles`); the app reads
its own `profiles.role` to decide whether to show admin UI.

The admin invites from inside the app via RPCs (security definer,
admin-only, not executable by anon):

- `POST /rest/v1/rpc/create_invite` with `{"email": "..."}`
  returns the invite code once, as text: 32 uppercase hex
  characters in four groups of eight separated by `-`
  (`0123ABCD-4567EF89-...`). Only the SHA-256 hash of the
  normalized code is stored (step 8.6 scheme: uppercase
  alphanumerics, separators ignored, so entry is
  case-insensitive). The invite expires in 30 days and works
  once; creating a new invite for the same email rotates the
  code (the old one stops working) and resets the expiry.
  Inviting an already-registered email fails with
  `already_registered`; a non-admin caller gets `admin_required`.
- `POST /rest/v1/rpc/list_my_invites` with `{}` returns
  `email, expires_at, used, created_at` for every invite,
  newest first (never the hash).

The invitee registers with email + code + password; the code goes
in sign-up user metadata as `invite_token` and is scrubbed from
the stored metadata after use. Knowing an invited email alone is
not enough (no squatting), tokenless legacy invites never match,
and the invite is consumed at sign-up. Manual seeding with the
service role still works the same way:

```sql
insert into public.invites (email, token_hash)
values ('someone@example.com',
        encode(sha256(convert_to('THECODE', 'UTF8')), 'hex'));
```

Email confirmation is OFF (`mailer_autoconfirm=true`): the
built-in Supabase mailer only delivers to project-team addresses
(2 emails/hour), which would strand the owner's own first
registration. Registration stays gated by the bootstrap rule and
invite codes, and a session is issued immediately at sign-up; the
trade-off is that email ownership is not verified, so a typo'd
admin email would also break password reset. Password-reset mail
still cannot reach real users until custom SMTP is configured
(phase 10). Password minimum length is 10.

Never confirm an unexpected sign-up. Migrations must be applied
in filename order, once; re-running the first migration alone is
not safe. `tests/catalog_assertions.sql` checks grants/RLS/
function hardening against drift, and `config.snapshot.toml`
records the expected auth config (magic link off, autoconfirm
on, hook enabled, no OAuth/phone/anonymous). Live tests assert
global emptiness, so they are a pre-launch gate and will
false-fail (by refusing to run) once real users exist.

The app reads its config from build-time defines (CI secrets
`SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY`); no key is in this repo.

## Invite auth test

`tests/invite_auth_test.py` bootstraps a synthetic admin (first
account, no invite), then proves an uninvited and an
expired-invite email cannot register, an invited email can only
with its code, wrong passwords fail, profile/refresh/sign-out
work, and cleans up to 0 users/invites/profiles.
`tests/admin_bootstrap_test.py` proves the R-073 rules: two
concurrent first registrations produce exactly one admin, the
second account without an invite is rejected, the admin RPC
creates a working invite (invitee joins as member), member and
anon RPC calls are rejected, and cleanup returns counts to zero
so the owner's registration becomes the first admin. Same env
keys as the RLS test.

## Device-side encryption (step 8.3)

One random data key per account encrypts every sync record payload
(AES-256-GCM, per-record nonce, AAD binds owner/collection/id/
version). `key_wraps` holds that key wrapped by the account
password (Argon2id 64 MiB/3) and by the one-time recovery key
(HKDF-SHA256); neither wrap opens without its secret, and the
recovery key is shown once at setup and never stored (D-020).
`tests/key_wrap_test.py` proves the app's exact REST shape live:
owner upsert/read/rotate, other user and anonymous denied,
synthetic cleanup to zero.

## Sync transport (step 8.4)

The app pushes encrypted record batches to `sync_records`
(upsert on user+collection+id, server ids are derived UUIDs),
pulls by `server_updated_at` watermark, and subscribes to
realtime changes on its own rows as a pull nudge (D-021).
`tests/sync_records_test.py` proves the exact REST shape live
with two sessions of one synthetic account: batch upload,
delta pull, tombstone propagation, watermark idempotence,
phone-only collection refused, other user and anonymous
denied, synthetic cleanup to zero.

## Devices and revocation (step 8.5)

Each sign-in registers a `devices` row bound to the GoTrue session
id in the access token. RLS on `sync_records` and `key_wraps`
requires an active device row for the caller's session
(`public.device_session_active()`), so revoking a device blocks
its push, pull, key-wrap access and realtime events immediately,
even before its access token expires. Revoked rows are frozen by
trigger (no un-revoke/edit), clients cannot delete device rows,
and the same session cannot re-register; signing in again creates
a new session and row. Sign-out-everywhere revokes all rows, then
global logout kills every refresh token. Device labels are
encrypted with the sync data key; only the platform is plaintext.
`tests/device_revocation_test.py` proves the rules live with
synthetic cleanup to zero (D-022).

## Security gate (step 8.6)

`tests/hardening_test.py` proves the D-023 fixes live: a revoked
session cannot list or revoke other devices, clients cannot
hard-delete `sync_records`/`key_wraps`, forged server stamps are
ignored, future client stamps are rejected, overwritten key wraps
are archived where only the service role can read them, and
invites/helper RPCs are not client-reachable. The full review
record, residual risks and the owner go/no-go checklist for
real-data sync live in `../SECURITY.md`.
