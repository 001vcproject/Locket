-- Locket step 8.5: multi-device management + revocation (R-019,
-- R-020; decision D-022).
--
-- Each signed-in device registers one `devices` row bound to its
-- GoTrue session (the session_id claim inside the access token).
-- Row-level security on sync_records and key_wraps then requires an
-- active (non-revoked) device row for the caller's session, so
-- revoking a device stops its sync push, pull, key-wrap access and
-- realtime stream on the server side, not just in the app. The
-- revoked session's access token stays cryptographically valid
-- until it expires, but it can no longer touch synced data; its
-- refresh token is killed by sign-out-everywhere (global logout)
-- or by the app signing itself out when it next syncs.
--
-- A revoked row can never be un-revoked, edited or deleted by any
-- client, and the same session cannot register a second row, so a
-- revoked device cannot resurrect itself. Signing in again with
-- the account password creates a new session and a new device row:
-- that is the intended way back in.

alter table public.devices
  add column if not exists session_id uuid;

create unique index if not exists devices_user_session_idx
  on public.devices (user_id, session_id)
  where session_id is not null;

-- The caller's GoTrue session id from the access-token claims.
-- Null for tokens without the claim (they then match no device).
create or replace function public.current_session_id()
returns uuid
language plpgsql
stable
as $$
begin
  return nullif(auth.jwt() ->> 'session_id', '')::uuid;
exception when others then
  return null;
end;
$$;

-- True when the caller's session has a registered, non-revoked
-- device row. Used by the sync_records / key_wraps policies.
create or replace function public.device_session_active()
returns boolean
language sql
stable
as $$
  select exists (
    select 1
    from public.devices d
    where d.user_id = (select auth.uid())
      and d.session_id = public.current_session_id()
      and d.revoked_at is null
  );
$$;

-- Device rows are append/revoke only for clients: no delete grant,
-- so a revoked device cannot erase its row and re-register the
-- same session.
revoke delete on public.devices from authenticated;

drop policy if exists devices_owner on public.devices;
drop policy if exists devices_select_owner on public.devices;
create policy devices_select_owner on public.devices
  for select to authenticated
  using (user_id = (select auth.uid()));

-- A client may only register its own current session, and only as
-- an active device (revocation happens through update).
drop policy if exists devices_insert_own_session on public.devices;
create policy devices_insert_own_session on public.devices
  for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and session_id = public.current_session_id()
    and revoked_at is null
  );

drop policy if exists devices_update_owner on public.devices;
create policy devices_update_owner on public.devices
  for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Guard trigger: identity columns are immutable, a revoked row is
-- frozen forever (no un-revoke, no rename, no last-seen games).
create or replace function public.guard_device_row()
returns trigger
language plpgsql
as $$
begin
  if old.revoked_at is not null then
    raise exception 'device_revoked' using errcode = '42501';
  end if;
  if new.user_id <> old.user_id
     or new.id <> old.id
     or new.session_id is distinct from old.session_id
     or new.platform <> old.platform
     or new.created_at <> old.created_at then
    raise exception 'device_immutable' using errcode = '42501';
  end if;
  return new;
end;
$$;

drop trigger if exists devices_guard on public.devices;
create trigger devices_guard
  before update on public.devices
  for each row execute function public.guard_device_row();

-- Sync data and key wraps now additionally require an active
-- device session. This also covers realtime: subscribers whose
-- device was revoked receive no further sync_records events.
drop policy if exists sync_records_owner on public.sync_records;
create policy sync_records_owner on public.sync_records
  for all to authenticated
  using (
    user_id = (select auth.uid())
    and public.device_session_active()
  )
  with check (
    user_id = (select auth.uid())
    and public.device_session_active()
  );

drop policy if exists key_wraps_owner on public.key_wraps;
create policy key_wraps_owner on public.key_wraps
  for all to authenticated
  using (
    user_id = (select auth.uid())
    and public.device_session_active()
  )
  with check (
    user_id = (select auth.uid())
    and public.device_session_active()
  );
