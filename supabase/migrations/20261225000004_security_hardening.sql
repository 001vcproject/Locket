-- Locket step 8.6: security review gate hardening (SECURITY.md,
-- decision D-023). Fixes from the adversarial review of phase 8:
--
--  1. Invites become a secret, not just an email allow-list: each
--     invite carries a token hash; sign-up must present the token
--     (in user metadata) for the invited email, so knowing the
--     owner's email is no longer enough to squat/pre-hijack the
--     account. The token is scrubbed from auth metadata after use.
--     Invites expire by default after 30 days.
--  2. A revoked (or never-registered) session can no longer manage
--     devices: device UPDATE requires an active device session;
--     SELECT shows other devices only to active sessions (a revoked
--     session still sees its own row so the app can detect it).
--  3. Clients cannot hard-delete sync_records / key_wraps /
--     profiles (tombstones and wrap rotation are the designed
--     paths), and every key-wrap overwrite is archived to a
--     service-role-only history so a hijacked session cannot make
--     the data key unrecoverable.
--  4. Server timestamps are forced on INSERT (a forged
--     server_updated_at could poison pull watermarks forever);
--     client stamps and versions are sanity-bounded.
--  5. Storage quotas and payload shape checks bound abuse of the
--     shared free-tier database.
--  6. Grant/function hygiene: Supabase default privileges had
--     granted authenticated full table rights (including on
--     invites); revoke everything and grant the minimum verbs.
--     Helper functions get search_path='' and no anon EXECUTE.
--
-- Apply migrations in filename order, once. This file re-asserts
-- the final policy set, so re-running the whole chain in order is
-- safe; re-running 0001 alone is not (it predates revocation).

-- ---------------------------------------------------------------------------
-- 1. Tokenized invites.
alter table public.invites
  add column if not exists token_hash text
    check (token_hash is null or token_hash ~ '^[0-9a-f]{64}$');

alter table public.invites
  alter column expires_at set default (now() + interval '30 days');

-- Stronger email shape (fail closed on malformed invites instead of
-- silently never matching). Existing rows: none at gate time; the
-- constraint is added not-valid then validated so a stray legacy
-- row cannot block the migration -- it just can never match.
do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'invites_email_shape'
      and conrelid = 'public.invites'::regclass
  ) then
    alter table public.invites
      add constraint invites_email_shape check (
        email = lower(btrim(email))
        and email ~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$'
      ) not valid;
  end if;
end;
$$;

-- Normalize a presented invite token the same way the app formats
-- it (grouped base32, case-insensitive, separators ignored), then
-- hash. Only the hash is ever stored.
create or replace function public.invite_token_hash(candidate text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case
    when candidate is null then null
    else encode(
      sha256(convert_to(
        upper(regexp_replace(candidate, '[^A-Za-z0-9]', '', 'g')),
        'UTF8')),
      'hex')
  end;
$$;

revoke all on function public.invite_token_hash(text)
  from public, anon, authenticated;

-- An open invite now requires email AND token. Invites without a
-- token hash (legacy rows) never match: fail closed.
create or replace function public.has_open_invite(
  candidate_email text,
  candidate_token text default null
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select candidate_email is not null
     and candidate_token is not null
     and exists (
       select 1
       from public.invites
       where email = lower(candidate_email)
         and token_hash is not null
         and token_hash = public.invite_token_hash(candidate_token)
         and used_at is null
         and (expires_at is null or expires_at > now())
     );
$$;

revoke all on function public.has_open_invite(text, text)
  from public, anon, authenticated;

-- Drop the old one-argument form so no caller can use the
-- email-only check by accident.
drop function if exists public.has_open_invite(text);

create or replace function public.before_user_created_hook(event jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  candidate_email text := event -> 'user' ->> 'email';
  candidate_token text :=
    event -> 'user' -> 'user_metadata' ->> 'invite_token';
begin
  if public.has_open_invite(candidate_email, candidate_token) then
    return '{}'::jsonb;
  end if;
  return jsonb_build_object(
    'error', jsonb_build_object(
      'http_code', 403,
      'message', 'invite_required'
    )
  );
end;
$$;

revoke all on function public.before_user_created_hook(jsonb)
  from public, anon, authenticated;
grant execute on function public.before_user_created_hook(jsonb)
  to supabase_auth_admin;

create or replace function public.enforce_invite_only_signup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_open_invite(
       new.email,
       new.raw_user_meta_data ->> 'invite_token') then
    raise exception 'invite_required'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function public.enforce_invite_only_signup()
  from public, anon, authenticated;

-- Consume exactly one invite (asserted, expiry rechecked: if this
-- fails the whole user creation rolls back), create the profile,
-- and scrub the invite token out of the stored user metadata.
create or replace function public.after_auth_user_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  consumed integer;
begin
  update public.invites
     set used_at = now(),
         used_by = new.id
   where email = lower(new.email)
     and token_hash = public.invite_token_hash(
           new.raw_user_meta_data ->> 'invite_token')
     and used_at is null
     and (expires_at is null or expires_at > now());
  get diagnostics consumed = row_count;
  if consumed <> 1 then
    raise exception 'invite_required'
      using errcode = 'P0001';
  end if;
  insert into public.profiles (id)
  values (new.id)
  on conflict (id) do nothing;
  if new.raw_user_meta_data ? 'invite_token' then
    update auth.users
       set raw_user_meta_data = raw_user_meta_data - 'invite_token'
     where id = new.id;
  end if;
  return new;
end;
$$;

revoke all on function public.after_auth_user_created()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 2. Helper-function hygiene + device/profile policy tightening.
create or replace function public.current_session_id()
returns uuid
language plpgsql
stable
set search_path = ''
as $$
begin
  return nullif(auth.jwt() ->> 'session_id', '')::uuid;
exception when others then
  return null;
end;
$$;

-- SECURITY DEFINER is load-bearing: the devices SELECT policy
-- itself calls this function, so a plain invoker-rights query
-- inside it would recurse through that policy forever (stack
-- depth). As definer it reads devices without RLS but only ever
-- answers for the caller's own uid + session.
create or replace function public.device_session_active()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.devices d
    where d.user_id = (select auth.uid())
      and d.session_id = public.current_session_id()
      and d.revoked_at is null
  );
$$;

revoke all on function public.current_session_id()
  from public, anon;
revoke all on function public.device_session_active()
  from public, anon;
grant execute on function public.current_session_id()
  to authenticated;
grant execute on function public.device_session_active()
  to authenticated;

-- Devices: an active session sees/manages all of the owner's
-- devices; a revoked or unregistered session sees only its own
-- row (so the app can detect revocation) and can change nothing.
drop policy if exists devices_select_owner on public.devices;
create policy devices_select_owner on public.devices
  for select to authenticated
  using (
    user_id = (select auth.uid())
    and (
      (select public.device_session_active())
      or session_id = public.current_session_id()
    )
  );

drop policy if exists devices_update_owner on public.devices;
create policy devices_update_owner on public.devices
  for update to authenticated
  using (
    user_id = (select auth.uid())
    and (select public.device_session_active())
  )
  with check (
    user_id = (select auth.uid())
    and (select public.device_session_active())
  );

-- Sync data / key wraps keep the active-device requirement, with
-- the initplan-friendly (select ...) wrapper.
drop policy if exists sync_records_owner on public.sync_records;
create policy sync_records_owner on public.sync_records
  for all to authenticated
  using (
    user_id = (select auth.uid())
    and (select public.device_session_active())
  )
  with check (
    user_id = (select auth.uid())
    and (select public.device_session_active())
  );

drop policy if exists key_wraps_owner on public.key_wraps;
create policy key_wraps_owner on public.key_wraps
  for all to authenticated
  using (
    user_id = (select auth.uid())
    and (select public.device_session_active())
  )
  with check (
    user_id = (select auth.uid())
    and (select public.device_session_active())
  );

-- Profiles: content-free, trigger-created. Clients may read their
-- own row and insert it if missing; never update or delete.
drop policy if exists profiles_owner on public.profiles;
drop policy if exists profiles_select_owner on public.profiles;
create policy profiles_select_owner on public.profiles
  for select to authenticated
  using (id = (select auth.uid()));
drop policy if exists profiles_insert_owner on public.profiles;
create policy profiles_insert_owner on public.profiles
  for insert to authenticated
  with check (id = (select auth.uid()));

-- ---------------------------------------------------------------------------
-- 3. Minimal grants. Supabase default privileges grant ALL on new
-- public tables to anon/authenticated/service_role; the 8.1
-- migration only revoked from public/anon, so authenticated kept
-- full rights (including TRUNCATE and rights on invites, contained
-- only by RLS). Revoke everything, grant the minimum verbs.
revoke all on public.profiles, public.sync_records,
  public.key_wraps, public.devices, public.invites
  from public, anon, authenticated;

grant select, insert on public.profiles to authenticated;
-- No DELETE: tombstones are the deletion path (D-021).
grant select, insert, update on public.sync_records to authenticated;
-- No DELETE: wrap rotation is by update, history is archived.
grant select, insert, update on public.key_wraps to authenticated;
-- No DELETE: a revoked device must not erase its row (D-022).
grant select, insert, update on public.devices to authenticated;
-- invites: no client grant at all; service role only.

-- Future tables/functions in public start closed for clients.
alter default privileges in schema public
  revoke all on tables from anon, authenticated;
alter default privileges in schema public
  revoke execute on functions from public, anon, authenticated;

-- Trigger/helper functions: no client EXECUTE.
revoke all on function public.touch_server_updated_at()
  from public, anon, authenticated;
revoke all on function public.touch_updated_at()
  from public, anon, authenticated;
revoke all on function public.guard_device_row()
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 4. Key-wrap history: every overwrite/delete archives the old
-- wrap where only the service role can read it, so a hijacked
-- session overwriting wraps cannot make the data key
-- unrecoverable (owner/admin can restore from history).
create table if not exists public.key_wrap_history (
  id bigint generated always as identity primary key,
  user_id uuid not null,
  kind text not null,
  salt text not null,
  kdf_params jsonb not null,
  wrapped_key text not null,
  archived_at timestamptz not null default now()
);

alter table public.key_wrap_history enable row level security;
revoke all on public.key_wrap_history
  from public, anon, authenticated;
-- No client policy: service role only.

create or replace function public.archive_key_wrap()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.key_wrap_history
    (user_id, kind, salt, kdf_params, wrapped_key)
  values (old.user_id, old.kind, old.salt, old.kdf_params,
          old.wrapped_key);
  if tg_op = 'DELETE' then
    return old;
  end if;
  return new;
end;
$$;

revoke all on function public.archive_key_wrap()
  from public, anon, authenticated;

drop trigger if exists key_wraps_archive on public.key_wraps;
create trigger key_wraps_archive
  before update or delete on public.key_wraps
  for each row execute function public.archive_key_wrap();

-- ---------------------------------------------------------------------------
-- 5. Server timestamps forced; client stamps/versions bounded.
create or replace function public.force_server_stamps()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_table_name = 'sync_records' then
    new.created_at := now();
    new.server_updated_at := now();
  elsif tg_table_name = 'key_wraps' then
    new.created_at := now();
    new.updated_at := now();
  elsif tg_table_name = 'devices' then
    new.created_at := now();
    new.last_seen_at := now();
  elsif tg_table_name = 'profiles' then
    new.created_at := now();
  end if;
  return new;
end;
$$;

revoke all on function public.force_server_stamps()
  from public, anon, authenticated;

drop trigger if exists sync_records_force_stamps on public.sync_records;
create trigger sync_records_force_stamps
  before insert on public.sync_records
  for each row execute function public.force_server_stamps();

drop trigger if exists key_wraps_force_stamps on public.key_wraps;
create trigger key_wraps_force_stamps
  before insert on public.key_wraps
  for each row execute function public.force_server_stamps();

drop trigger if exists devices_force_stamps on public.devices;
create trigger devices_force_stamps
  before insert on public.devices
  for each row execute function public.force_server_stamps();

drop trigger if exists profiles_force_stamps on public.profiles;
create trigger profiles_force_stamps
  before insert on public.profiles
  for each row execute function public.force_server_stamps();

-- Identity columns of a sync record are immutable; client stamps
-- must be plausible (a year-9999 stamp would poison last-writer-
-- wins forever, a forged deleted_at could tombstone at will).
create or replace function public.guard_sync_record()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' and (
       new.user_id <> old.user_id
       or new.collection <> old.collection
       or new.id <> old.id
       or new.created_at <> old.created_at) then
    raise exception 'sync_record_immutable' using errcode = '42501';
  end if;
  if new.client_updated_at < timestamptz '2000-01-01'
     or new.client_updated_at > now() + interval '1 day' then
    raise exception 'sync_record_stamp' using errcode = '22023';
  end if;
  if new.deleted_at is not null and (
       new.deleted_at < timestamptz '2000-01-01'
       or new.deleted_at > now() + interval '1 day') then
    raise exception 'sync_record_stamp' using errcode = '22023';
  end if;
  return new;
end;
$$;

revoke all on function public.guard_sync_record()
  from public, anon, authenticated;

drop trigger if exists sync_records_guard on public.sync_records;
create trigger sync_records_guard
  before insert or update on public.sync_records
  for each row execute function public.guard_sync_record();

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname = 'sync_records_version_bound'
      and conrelid = 'public.sync_records'::regclass
  ) then
    alter table public.sync_records
      add constraint sync_records_version_bound
      check (version between 1 and 1000000000);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'sync_records_ciphertext_bytes'
      and conrelid = 'public.sync_records'::regclass
  ) then
    alter table public.sync_records
      add constraint sync_records_ciphertext_bytes
      check (octet_length(ciphertext) <= 4194304);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname = 'key_wraps_shape'
      and conrelid = 'public.key_wraps'::regclass
  ) then
    alter table public.key_wraps
      add constraint key_wraps_shape check (
        char_length(salt) between 16 and 512
        and char_length(wrapped_key) between 40 and 8192
        and jsonb_typeof(kdf_params) = 'object'
        and pg_column_size(kdf_params) <= 4096
      );
  end if;
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Per-user quotas (shared free-tier database). Generous for a
-- personal dataset (hundreds of thousands of records), finite
-- against a runaway or compromised account.
create or replace function public.enforce_sync_quota()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  target uuid;
  rows_now bigint;
  bytes_now bigint;
begin
  -- Statement-level: a 100-row batch upsert pays the quota scan
  -- once, not once per row.
  for target in select distinct user_id from new_rows loop
    select count(*), coalesce(sum(octet_length(ciphertext)), 0)
      into rows_now, bytes_now
      from public.sync_records
     where user_id = target;
    if rows_now > 500000 or bytes_now > 402653184 then
      raise exception 'sync_quota_exceeded' using errcode = '54000';
    end if;
  end loop;
  return null;
end;
$$;

revoke all on function public.enforce_sync_quota()
  from public, anon, authenticated;

drop trigger if exists sync_records_quota on public.sync_records;
-- AFTER + transition table: raising here rolls the whole batch
-- back, so the quota is still a hard bound.
create trigger sync_records_quota
  after insert on public.sync_records
  referencing new table as new_rows
  for each statement execute function public.enforce_sync_quota();

-- Device rows: prune long-revoked rows so repeated sign-ins can
-- never lock the owner out, and cap total rows per user.
create or replace function public.enforce_device_quota()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  rows_now bigint;
begin
  delete from public.devices
   where user_id = new.user_id
     and revoked_at is not null
     and revoked_at < now() - interval '90 days';
  select count(*) into rows_now
    from public.devices
   where user_id = new.user_id;
  if rows_now >= 100 then
    raise exception 'device_quota_exceeded' using errcode = '54000';
  end if;
  return new;
end;
$$;

revoke all on function public.enforce_device_quota()
  from public, anon, authenticated;

drop trigger if exists devices_quota on public.devices;
create trigger devices_quota
  before insert on public.devices
  for each row execute function public.enforce_device_quota();

-- Pull ordering index (filter/order by server_updated_at across
-- collections; the 8.1 index leads with collection).
create index if not exists sync_records_pull_time_idx
  on public.sync_records (user_id, server_updated_at, id);

-- Older trigger helpers predate the search_path pinning above.
alter function public.guard_device_row() set search_path = '';
alter function public.touch_server_updated_at() set search_path = '';
alter function public.touch_updated_at() set search_path = '';
