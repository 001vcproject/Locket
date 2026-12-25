-- Locket owner beta (R-073): first account ever is the main admin,
-- the admin invites everyone after that.
--
-- Changes on top of the 8.2/8.6 invite-only registration:
--   1. profiles.role ('admin' | 'member', default 'member'). Clients
--      can never assign a role: a guard trigger rejects any client
--      insert/update that tries to set or change it (only the
--      security-definer sign-up trigger and the service role can).
--   2. Bootstrap: while zero auth users (and zero profiles) exist,
--      registration without an invite is allowed and that first
--      account becomes admin. The BEFORE INSERT trigger on
--      auth.users takes a transaction-scoped advisory lock before
--      counting, so two concurrent first registrations serialize:
--      exactly one commits as admin, the other then sees a user
--      exists and is rejected with invite_required. The GoTrue
--      hook mirrors the rule for a clean 403 in the common case,
--      but the trigger is the atomic gate (the hook runs in its
--      own transaction, so a lock there would not span the insert).
--      A first account that happens to present a valid invite also
--      becomes admin (first account ever = admin) and consumes it;
--      otherwise a seeded invite could strand the project with no
--      admin at all. Everyone after the first still needs a valid
--      invite code exactly as in 8.6 and joins as member.
--   3. Admin invite RPCs: public.create_invite(email) generates a
--      high-entropy code server-side, stores only its SHA-256 hash
--      (same scheme as 8.6), and returns the plaintext code once.
--      public.list_my_invites() lists invites (email, expiry, used)
--      for the admin UI. Both are security definer, check
--      profiles.role = 'admin' for auth.uid(), and are not
--      executable by anon/public.
--
-- Email confirmation is turned off in the auth config alongside
-- this migration (mailer_autoconfirm=true, see
-- config.snapshot.toml): the built-in mailer only delivers to
-- project-team addresses, which would strand the owner (not a team
-- member) at the very first registration. Registration stays gated
-- by the bootstrap rule + invite codes; the trade-off is that an
-- account's email ownership is not verified, and password-reset
-- mail still needs custom SMTP (built-in mailer is team-only,
-- 2/hour) before it can reach real users.

-- ---------------------------------------------------------------------------
-- 1. Role column. No rows exist at apply time (verified live), so
-- the default backfills nothing; any future row starts as member.
alter table public.profiles
  add column if not exists role text not null default 'member'
    check (role in ('admin', 'member'));

-- Clients must never self-assign or change a role. The sign-up
-- trigger runs as the function owner (postgres) and the service
-- role is trusted; anon/authenticated inserts may only ever carry
-- the default 'member', and role changes by clients are refused
-- outright (authenticated also has no UPDATE grant on profiles --
-- this is the belt to that braces).
create or replace function public.guard_profile_role()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if current_user in ('anon', 'authenticated') then
    if tg_op = 'INSERT' and new.role <> 'member' then
      raise exception 'role_not_assignable' using errcode = '42501';
    end if;
    if tg_op = 'UPDATE' and new.role <> old.role then
      raise exception 'role_not_assignable' using errcode = '42501';
    end if;
  end if;
  return new;
end;
$$;

revoke all on function public.guard_profile_role()
  from public, anon, authenticated;

drop trigger if exists profiles_guard_role on public.profiles;
create trigger profiles_guard_role
  before insert or update on public.profiles
  for each row execute function public.guard_profile_role();

-- ---------------------------------------------------------------------------
-- 2. Bootstrap-aware sign-up gate.
--
-- Shared "is this the first account ever" check. Callers that need
-- it atomically (the auth.users trigger) hold the advisory lock
-- first; the hook uses it as a best-effort pre-check only.
create or replace function public.no_accounts_yet()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select not exists (select 1 from auth.users)
     and not exists (select 1 from public.profiles);
$$;

revoke all on function public.no_accounts_yet()
  from public, anon, authenticated;

-- Layer 1: GoTrue before-user-created hook. Allows the bootstrap
-- registration (no accounts yet) or a valid invite; clean 403
-- invite_required otherwise.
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
  if public.no_accounts_yet()
     or public.has_open_invite(candidate_email, candidate_token) then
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

-- Layer 2: trigger backstop on auth.users. The advisory lock is
-- held to the end of the sign-up transaction, so concurrent first
-- registrations serialize here even though both passed the hook:
-- the loser re-counts after the winner commits, sees an account
-- exists, and is rejected. Sign-ups are rare, so serializing all
-- of them on one lock costs nothing.
create or replace function public.enforce_invite_only_signup()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform pg_advisory_xact_lock(
    hashtextextended('locket_admin_bootstrap', 0));
  if public.no_accounts_yet() then
    return new;  -- bootstrap: first account ever, no invite needed
  end if;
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

drop trigger if exists locket_invite_only_signup on auth.users;
create trigger locket_invite_only_signup
  before insert on auth.users
  for each row execute function public.enforce_invite_only_signup();

-- After insert: consume the invite if one was presented (asserted
-- for everyone except the bootstrap account, which may have none),
-- create the profile with its role -- admin iff this is the only
-- account, which under the advisory lock means the first ever --
-- and scrub the invite token out of the stored user metadata.
create or replace function public.after_auth_user_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  consumed integer;
  account_count bigint;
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

  select count(*) into account_count from auth.users;

  if consumed <> 1 and account_count > 1 then
    raise exception 'invite_required'
      using errcode = 'P0001';
  end if;

  insert into public.profiles (id, role)
  values (new.id,
          case when account_count = 1 then 'admin' else 'member' end)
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

drop trigger if exists locket_after_auth_user_created on auth.users;
create trigger locket_after_auth_user_created
  after insert on auth.users
  for each row execute function public.after_auth_user_created();

-- ---------------------------------------------------------------------------
-- 3. Admin invite RPCs.
--
-- Code format (the app displays it verbatim and the invitee types
-- it back): 32 uppercase hex characters (128 bits from
-- gen_random_bytes) in four groups of eight separated by '-',
-- e.g. 0123ABCD-4567EF89-... Only the SHA-256 hash of the
-- normalized form (uppercase alphanumerics, separators stripped --
-- public.invite_token_hash from 8.6) is stored, so entry is
-- case-insensitive and separators are ignored. Invites expire in
-- 30 days and work once; creating a new invite for the same email
-- rotates the code (the old code stops working) and resets the
-- expiry, which is also how an expired invite is re-issued.
create or replace function public.create_invite(email text)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text := lower(btrim(coalesce(email, '')));
  v_hex text;
  v_code text;
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles p
     where p.id = auth.uid() and p.role = 'admin'
  ) then
    raise exception 'admin_required' using errcode = '42501';
  end if;

  if v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'invalid_email' using errcode = '22023';
  end if;

  if exists (
    select 1 from auth.users u where lower(u.email) = v_email
  ) then
    raise exception 'already_registered' using errcode = '23505';
  end if;

  v_hex := upper(encode(extensions.gen_random_bytes(16), 'hex'));
  v_code := substr(v_hex, 1, 8) || '-' || substr(v_hex, 9, 8)
         || '-' || substr(v_hex, 17, 8) || '-' || substr(v_hex, 25, 8);

  insert into public.invites
    (email, token_hash, invited_by, created_at, expires_at,
     used_at, used_by)
  values
    (v_email, public.invite_token_hash(v_code), auth.uid(), now(),
     now() + interval '30 days', null, null)
  -- Constraint name, not (email): the parameter is also called
  -- email, and ON CONFLICT (email) would be ambiguous in plpgsql.
  on conflict on constraint invites_email_key do update
     set token_hash = excluded.token_hash,
         invited_by = excluded.invited_by,
         created_at = excluded.created_at,
         expires_at = excluded.expires_at,
         used_at = null,
         used_by = null;

  return v_code;
end;
$$;

revoke all on function public.create_invite(text)
  from public, anon;
grant execute on function public.create_invite(text)
  to authenticated;

-- Admin-only invite list for the app (never the hash): every
-- invite, newest first. Only admins can create invites, so this
-- is the admin's list; service-role-seeded rows show up too.
create or replace function public.list_my_invites()
returns table (
  email text,
  expires_at timestamptz,
  used boolean,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.profiles p
     where p.id = auth.uid() and p.role = 'admin'
  ) then
    raise exception 'admin_required' using errcode = '42501';
  end if;
  return query
    select i.email, i.expires_at, i.used_at is not null, i.created_at
      from public.invites i
     order by i.created_at desc;
end;
$$;

revoke all on function public.list_my_invites()
  from public, anon;
grant execute on function public.list_my_invites()
  to authenticated;
