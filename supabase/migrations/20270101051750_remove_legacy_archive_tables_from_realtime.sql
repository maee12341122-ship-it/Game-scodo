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