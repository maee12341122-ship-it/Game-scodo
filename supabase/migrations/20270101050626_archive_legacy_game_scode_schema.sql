-- Archive the previously deployed Game scode / Mind Orbit puzzle schema
-- before the Maydan quiz schema is installed. On a fresh isolated database
-- the loop is a no-op; on the selected project it preserves legacy tables in
-- a schema excluded from the Supabase Data API.

create schema if not exists maydan_legacy_archive authorization postgres;
revoke all on schema maydan_legacy_archive from public, anon, authenticated;

drop trigger if exists on_auth_user_created_mind_orbit on auth.users;

do $archive$
declare
  item record;
begin
  for item in
    select tablename
    from pg_tables
    where schemaname = 'public'
    order by tablename
  loop
    execute format(
      'alter table public.%I set schema maydan_legacy_archive',
      item.tablename
    );
  end loop;

  for item in
    select p.oid, p.prokind
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prokind in ('f','p')
    order by p.proname, p.oid
  loop
    execute format(
      'alter %s %s set schema maydan_legacy_archive',
      case when item.prokind = 'p' then 'procedure' else 'function' end,
      item.oid::regprocedure
    );
  end loop;
end
$archive$;

comment on schema maydan_legacy_archive is
  'Archived Game scode / Mind Orbit schema retained for rollback; not exposed through the Data API.';
