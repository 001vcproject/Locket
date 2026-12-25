-- Step 8.6 catalog assertions: run after all migrations, in
-- filename order, against the live project (Management API
-- database/query or SQL editor). Every row must read ok = true.
-- This catches drift that behavioural tests cannot see, e.g.
-- Supabase default privileges silently re-granting table access
-- to anon/authenticated (found in the 8.6 review).

select 'rls enabled on all public tables' as check_name,
       bool_and(c.relrowsecurity) as ok
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind = 'r'

union all
select 'anon has no table grants in public',
       count(*) = 0
from information_schema.role_table_grants
where table_schema = 'public' and grantee = 'anon'

union all
select 'authenticated has no DELETE grant',
       count(*) = 0
from information_schema.role_table_grants
where table_schema = 'public' and grantee = 'authenticated'
  and privilege_type = 'DELETE'

union all
select 'authenticated has no grant on invites/key_wrap_history',
       count(*) = 0
from information_schema.role_table_grants
where table_schema = 'public' and grantee = 'authenticated'
  and table_name in ('invites', 'key_wrap_history')

union all
select 'no TRUNCATE/REFERENCES/TRIGGER grants to clients',
       count(*) = 0
from information_schema.role_table_grants
where table_schema = 'public'
  and grantee in ('anon', 'authenticated', 'PUBLIC')
  and privilege_type in ('TRUNCATE', 'REFERENCES', 'TRIGGER')

union all
select 'helper functions not executable by anon/public',
       count(*) = 0
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('before_user_created_hook', 'enforce_invite',
                    'consume_invite', 'touch_server_updated_at',
                    'guard_device_row', 'guard_sync_record',
                    'archive_key_wrap', 'enforce_sync_quota',
                    'enforce_device_quota', 'has_open_invite',
                    'invite_token_hash', 'force_created_at')
  and (has_function_privilege('anon', p.oid, 'execute')
       or has_function_privilege('authenticated', p.oid, 'execute'))

union all
select 'device_session_active is security definer',
       bool_and(p.prosecdef)
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public' and p.proname = 'device_session_active'

union all
select 'all public functions pin search_path',
       bool_and(p.proconfig is not null
                and exists (select 1 from unnest(p.proconfig) c
                            where c like 'search_path=%'))
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'

union all
select 'invite token_hash column exists',
       count(*) = 1
from information_schema.columns
where table_schema = 'public' and table_name = 'invites'
  and column_name = 'token_hash'

union all
select 'profiles.role column exists with member default',
       count(*) = 1
from information_schema.columns
where table_schema = 'public' and table_name = 'profiles'
  and column_name = 'role' and column_default like '%member%'

union all
select 'admin invite RPCs: authenticated only, security definer',
       count(*) = 2 and bool_and(p.prosecdef)
         and bool_and(has_function_privilege('authenticated', p.oid, 'execute'))
         and bool_and(not has_function_privilege('anon', p.oid, 'execute'))
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('create_invite', 'list_my_invites')

union all
select 'bootstrap helpers not executable by clients',
       count(*) = 0
from pg_proc p
join pg_namespace n on n.oid = p.pronamespace
where n.nspname = 'public'
  and p.proname in ('no_accounts_yet', 'guard_profile_role')
  and (has_function_privilege('anon', p.oid, 'execute')
       or has_function_privilege('authenticated', p.oid, 'execute'))

union all
select 'sync_records in realtime publication',
       count(*) = 1
from pg_publication_tables
where pubname = 'supabase_realtime' and schemaname = 'public'
  and tablename = 'sync_records';
