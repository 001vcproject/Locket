-- Locket synchronization schema (R-026, D-030).
--
-- One generic table stores every synced row of the single owner's
-- data. Rows carry a stable id (the same id the app uses locally, so
-- pushes are idempotent upserts), an entity type, the row payload as
-- JSON, a logical-delete flag (tombstone) and updated_at, which is the
-- last-write-wins ordering key.
--
-- Security model:
-- - Row Level Security is enabled; every policy checks
--   auth.uid() = user_id, so a signed-in client can only touch its
--   own rows and the anon key alone grants no access at all.
-- - The client uses only the anon key plus the owner's own
--   authenticated session. No service-role key ever ships in the app.
-- - Since R-070 (D-045) Notebook secret VALUES DO reach this table
--   as separate secret rows (authenticator_secret, profile_secret,
--   credential_secret): the owner chose exact sync of every secret
--   between his devices over passphrase-encrypted sync, so his
--   Supabase account credentials are the key to them. RLS below is
--   the only access control on those rows; there is no end-to-end
--   encryption (see AUDIT_R077.md S-M1, an owner decision).

create table if not exists public.locket_sync_items (
  id text not null,
  user_id uuid not null default auth.uid(),
  entity text not null,
  payload jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  -- R-101: the full row identity. A structure row and its secret row
  -- (authenticator, profile, credential) share one id by design, so
  -- (user_id, id) made the upsert hold the same key twice and
  -- PostgreSQL reject the batch with 21000. This file now matches the
  -- live database, where the primary key was migrated on 2026-12-04.
  primary key (user_id, entity, id)
);

create index if not exists locket_sync_items_user_entity_idx
  on public.locket_sync_items (user_id, entity);
create index if not exists locket_sync_items_user_updated_idx
  on public.locket_sync_items (user_id, updated_at);

alter table public.locket_sync_items enable row level security;

drop policy if exists "owner selects own rows" on public.locket_sync_items;
create policy "owner selects own rows" on public.locket_sync_items
  for select to authenticated
  using (auth.uid() = user_id);

drop policy if exists "owner inserts own rows" on public.locket_sync_items;
create policy "owner inserts own rows" on public.locket_sync_items
  for insert to authenticated
  with check (auth.uid() = user_id);

drop policy if exists "owner updates own rows" on public.locket_sync_items;
create policy "owner updates own rows" on public.locket_sync_items
  for update to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "owner deletes own rows" on public.locket_sync_items;
create policy "owner deletes own rows" on public.locket_sync_items
  for delete to authenticated
  using (auth.uid() = user_id);

-- Real-time updates (R-057, D-033).
--
-- The app subscribes to row changes on this table through Supabase
-- Realtime, so an edit on one device reaches the other shortly after
-- it is saved, without waiting for the next app start or manual sync.
-- The table must belong to the supabase_realtime publication; the DO
-- block adds it only when it is not there yet, so this file stays safe
-- to run more than once. Apply this file in the Supabase SQL editor;
-- the app itself never changes the database schema.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'locket_sync_items'
  ) then
    alter publication supabase_realtime
      add table public.locket_sync_items;
  end if;
end $$;

-- REPLICA IDENTITY FULL makes DELETE events carry the whole old row
-- (including the entity), so the app can turn a deletion into a
-- tombstone. Without it a DELETE event carries only the primary key
-- columns (user_id, entity, id) and the app cannot tell which row was
-- deleted.
alter table public.locket_sync_items replica identity full;

-- Realtime Authorization (R-103): the app joins the `locket-sync`
-- channel with `private: true`, and Supabase denies a private channel
-- join unless an RLS policy on realtime.messages allows it. Without
-- this policy every subscribe attempt was rejected and the app's Live
-- sync pill showed Offline on both devices, although REST sync and
-- the publication worked. The policy only gates the channel JOIN:
-- the postgres_changes events themselves are still filtered by the
-- locket_sync_items RLS policies with each user's own JWT, so a user
-- can never receive another user's rows. The DO block keeps this file
-- safe to run more than once. Applied to the live project on
-- 2026-12-05.
do $$
begin
  if not exists (
    select 1 from pg_policies
    where schemaname = 'realtime'
      and tablename = 'messages'
      and policyname = 'locket private channel join'
  ) then
    create policy "locket private channel join"
      on realtime.messages
      for select
      to authenticated
      using ( true );
  end if;
end $$;
