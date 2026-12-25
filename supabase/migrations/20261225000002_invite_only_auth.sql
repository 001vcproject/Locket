-- Locket step 8.2: invite-only registration (R-039, R-018, R-053).
--
-- Enforcement is server-side, never client-only, in two layers:
--   1. The GoTrue "before user created" auth hook
--      (public.before_user_created_hook, enabled in the project auth
--      config) rejects sign-ups whose email has no unused, unexpired
--      invite with a clean 403 "invite_required".
--   2. A BEFORE INSERT trigger on auth.users re-checks the same rule,
--      so registration stays invite-only even if the hook config is
--      ever lost. This also covers admin-API user creation: an invite
--      row must exist before ANY account is created, including the
--      owner's first one (insert it with the service role / SQL editor).
--
-- After a user is created the invite is marked used (one account per
-- invite; re-inviting means clearing used_at/used_by or inserting a
-- fresh row after deleting the old one) and the content-free profile
-- row is created. Email verification stays required
-- (mailer_autoconfirm=false in the auth config): an invited user can
-- sign in only after confirming the email link, and the invite is
-- consumed at sign-up, not at confirmation, because the auth user
-- (and its unique email) already exists from that moment.

-- ---------------------------------------------------------------------------
-- Shared invite check.
create or replace function public.has_open_invite(candidate_email text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select candidate_email is not null and exists (
    select 1
    from public.invites
    where email = lower(candidate_email)
      and used_at is null
      and (expires_at is null or expires_at > now())
  );
$$;

revoke all on function public.has_open_invite(text)
  from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Layer 1: GoTrue before-user-created hook. Event shape:
-- {"user": {"email": "...", ...}, ...}. Returning an "error" object
-- rejects the sign-up with that HTTP code/message; '{}' allows it.
create or replace function public.before_user_created_hook(event jsonb)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  candidate_email text := event -> 'user' ->> 'email';
begin
  if public.has_open_invite(candidate_email) then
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
grant usage on schema public to supabase_auth_admin;
grant select on public.invites to supabase_auth_admin;

-- ---------------------------------------------------------------------------
-- Layer 2: trigger backstop on auth.users, plus invite consumption and
-- profile creation after insert.
create or replace function public.enforce_invite_only_signup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.has_open_invite(new.email) then
    raise exception 'invite_required'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

revoke all on function public.enforce_invite_only_signup()
  from public, anon, authenticated;

drop trigger if exists locket_invite_only_signup on auth.users;
create trigger locket_invite_only_signup
  before insert on auth.users
  for each row execute function public.enforce_invite_only_signup();

create or replace function public.after_auth_user_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.invites
     set used_at = now(),
         used_by = new.id
   where email = lower(new.email)
     and used_at is null;
  insert into public.profiles (id)
  values (new.id)
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke all on function public.after_auth_user_created()
  from public, anon, authenticated;

drop trigger if exists locket_after_auth_user_created on auth.users;
create trigger locket_after_auth_user_created
  after insert on auth.users
  for each row execute function public.after_auth_user_created();
