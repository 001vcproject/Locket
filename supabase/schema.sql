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
-- - Notebook secret VALUES never reach this table: credential and
--   profile payloads contain no secret material (values live only in
--   each device's encrypted storage).

create table if not exists public.locket_sync_items (
  id text not null,
  user_id uuid not null default auth.uid(),
  entity text not null,
  payload jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now(),
  deleted boolean not null default false,
  primary key (user_id, id)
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
