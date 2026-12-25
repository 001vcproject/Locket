# Supabase backend

Project `Locket` (ref `ocnkmgpdicnhcrbuakbc`, region eu-central-1, free
plan). The server stores ciphertext only (R-040, decision D-018): every
synced local row travels as one device-side-encrypted payload in
`sync_records`, keyed by owner + collection (local table name) + client
UUID. `key_wraps` holds the data key wrapped by the account password and
by the recovery key (step 8.3), `devices` the signed-in devices (8.5),
`profiles` one content-free row per user, and `invites` the invite-only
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

## Invite-only registration (step 8.2)

Registration is enforced server-side in two layers (D-019): the
GoTrue before-user-created hook `public.before_user_created_hook`
(enabled in the project auth config) and a BEFORE INSERT trigger on
`auth.users`, both rejecting sign-ups without an unused, unexpired
row in `invites` with `invite_required`. An invite row must exist
before ANY account is created, including the owner's first and
admin-API creations; insert it with the SQL editor or service role:

```sql
insert into public.invites (email) values ('owner@example.com');
```

After sign-up the invite is marked used and a `profiles` row is
created by trigger. Email verification is required
(`mailer_autoconfirm=false`); password minimum length is 8.

The built-in Supabase mailer is capped at 2 emails/hour and only
delivers to project-team addresses. That is enough for the owner's
own confirmation, but custom SMTP must be configured before inviting
anyone else (phase 10 rollout).

The app reads its config from build-time defines (CI secrets
`SUPABASE_URL` / `SUPABASE_PUBLISHABLE_KEY`); no key is in this repo.

## Invite auth test

`tests/invite_auth_test.py` proves an uninvited and an expired-invite
email cannot register, an invited email can, sign-in waits for email
confirmation, wrong passwords fail, profile/refresh/sign-out work,
and cleans up its synthetic user and invites. Same env keys as the
RLS test. Note the 2-emails/hour built-in cap: repeated runs within
an hour fail at the invited sign-up with `email rate limit exceeded`.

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
