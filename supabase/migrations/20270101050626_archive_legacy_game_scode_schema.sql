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

-- Moving tables between schemas does not clear grants inherited from the
-- old application, so explicitly revoke all API-role access to the archive.
revoke all privileges on all tables in schema maydan_legacy_archive
  from public, anon, authenticated;
revoke all privileges on all sequences in schema maydan_legacy_archive
  from public, anon, authenticated;
revoke all privileges on all functions in schema maydan_legacy_archive
  from public, anon, authenticated;
revoke all privileges on all procedures in schema maydan_legacy_archive
  from public, anon, authenticated;
alter default privileges for role postgres in schema maydan_legacy_archive
  revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres in schema maydan_legacy_archive
  revoke all on sequences from public, anon, authenticated;
alter default privileges for role postgres in schema maydan_legacy_archive
  revoke execute on functions from public, anon, authenticated;

-- Remove any archived legacy tables from the Realtime publication as well.
do $realtime_archive$
declare
  item record;
begin
  if exists (select 1 from pg_publication where pubname='supabase_realtime') then
    for item in
      select schemaname, tablename
      from pg_publication_tables
      where pubname='supabase_realtime'
        and schemaname='maydan_legacy_archive'
    loop
      execute format(
        'alter publication supabase_realtime drop table %I.%I',
        item.schemaname,item.tablename
      );
    end loop;
  end if;
end
$realtime_archive$;

comment on schema maydan_legacy_archive is
  'Archived Game scode / Mind Orbit schema retained for rollback; not exposed through the Data API.';
