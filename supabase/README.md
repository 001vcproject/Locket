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
