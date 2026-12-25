-- Locket step 8.1: Supabase sync schema + row-level security (R-006, R-018,
-- R-020, R-039, R-040, R-047, R-048; decision D-018).
--
-- The server stores ciphertext only. Every synced local row travels as one
-- device-side-encrypted payload in sync_records; the only plaintext columns
-- are routing metadata (owner, collection name, client UUID, timestamps,
-- soft-delete marker, version). No financial, notebook or vault content, no
-- raw SMS text and no full account numbers ever reach this schema (R-047):
-- sms_inbox_items and sync_outbox deliberately have no collection here.

-- ---------------------------------------------------------------------------
-- Profiles: one row per auth user, created by the app after sign-in (8.2).
-- Display name and avatar live inside encrypted sync_records (app_settings),
-- so this table stays free of personal content.
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Generic encrypted sync records: one row per synced local record.
-- id is the client-generated UUID of the local row (R-048); collection is
-- the local table name from the allow-list below. ciphertext is the opaque
-- device-side encryption envelope (base64 text; format owned by step 8.3).
-- client_updated_at is the device clock of the last edit and, with version,
-- drives conflict rules in step 8.4; server_updated_at is trigger-maintained
-- and is the pull cursor. deleted_at is the soft-delete tombstone.
create table if not exists public.sync_records (
  user_id uuid not null references auth.users (id) on delete cascade,
  collection text not null check (collection in (
    'app_settings',
    'sms_senders',
    'bank_accounts',
    'bank_transactions',
    'tx_categories',
    'category_learnings',
    'balance_discrepancies',
    'notes',
    'note_checklist_items',
    'reminders',
    'obligations',
    'obligation_payments',
    'link_rejections',
    'vault_items'
  )),
  id uuid not null,
  ciphertext text not null check (char_length(ciphertext) between 1 and 4194304),
  client_updated_at timestamptz not null,
  deleted_at timestamptz,
  version bigint not null default 1 check (version >= 1),
  created_at timestamptz not null default now(),
  server_updated_at timestamptz not null default now(),
  primary key (user_id, collection, id)
);

create index if not exists sync_records_pull_idx
  on public.sync_records (user_id, collection, server_updated_at);

-- ---------------------------------------------------------------------------
-- Wrapped data-encryption key copies (step 8.3): one wrapped by a key
-- derived from the account password, one by the one-time recovery key.
-- salt/kdf_params/wrapped_key are useless without the password/recovery key.
create table if not exists public.key_wraps (
  user_id uuid not null references auth.users (id) on delete cascade,
  kind text not null check (kind in ('password', 'recovery')),
  salt text not null check (char_length(salt) between 1 and 512),
  kdf_params jsonb not null default '{}'::jsonb,
  wrapped_key text not null check (char_length(wrapped_key) between 1 and 8192),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, kind)
);

-- ---------------------------------------------------------------------------
-- Signed-in devices (step 8.5). The human label is encrypted like any other
-- user content; platform is coarse routing metadata only.
create table if not exists public.devices (
  user_id uuid not null references auth.users (id) on delete cascade,
  id uuid not null,
  platform text not null check (platform in ('android', 'windows', 'other')),
  label_ciphertext text check (
    label_ciphertext is null or char_length(label_ciphertext) between 1 and 8192
  ),
  created_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  revoked_at timestamptz,
  primary key (user_id, id)
);

-- ---------------------------------------------------------------------------
-- Invite-only registration (R-039, step 8.2). No client policy at all:
-- only the service role (server-side invite management and the sign-up
-- check) can read or write invites, so the invited-email list never leaks
-- to signed-in or anonymous clients.
create table if not exists public.invites (
  id uuid primary key default gen_random_uuid(),
  email text not null unique check (email = lower(email) and position('@' in email) > 1),
  invited_by uuid references auth.users (id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz,
  used_at timestamptz,
  used_by uuid references auth.users (id) on delete set null
);

-- ---------------------------------------------------------------------------
-- server_updated_at / updated_at maintenance.
create or replace function public.touch_server_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.server_updated_at := now();
  return new;
end;
$$;

drop trigger if exists sync_records_touch on public.sync_records;
create trigger sync_records_touch
  before update on public.sync_records
  for each row execute function public.touch_server_updated_at();

create or replace function public.touch_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists key_wraps_touch on public.key_wraps;
create trigger key_wraps_touch
  before update on public.key_wraps
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------------
-- Row-level security: deny by default, owner-only for client tables.
-- The anon role gets nothing anywhere; authenticated users can only ever
-- touch rows whose user_id is their own auth uid, on every verb, and the
-- WITH CHECK side stops writing rows into someone else's account.
alter table public.profiles enable row level security;
alter table public.sync_records enable row level security;
alter table public.key_wraps enable row level security;
alter table public.devices enable row level security;
alter table public.invites enable row level security;

revoke all on public.profiles, public.sync_records, public.key_wraps,
  public.devices, public.invites from public, anon;
grant select, insert, update, delete
  on public.profiles, public.sync_records, public.key_wraps, public.devices
  to authenticated;
-- invites: no grant to authenticated either; service role only.

drop policy if exists profiles_owner on public.profiles;
create policy profiles_owner on public.profiles
  for all to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

drop policy if exists sync_records_owner on public.sync_records;
create policy sync_records_owner on public.sync_records
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists key_wraps_owner on public.key_wraps;
create policy key_wraps_owner on public.key_wraps
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

drop policy if exists devices_owner on public.devices;
create policy devices_owner on public.devices
  for all to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- invites intentionally has no policy: RLS denies every client row.

-- Real-time sync while online (R-020, step 8.4) streams sync_records
-- changes; RLS still applies to every subscriber.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public' and tablename = 'sync_records'
  ) then
    alter publication supabase_realtime add table public.sync_records;
  end if;
end;
$$;
