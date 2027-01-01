-- Publish only the Maydan room state needed by the room lobby Realtime client.
do $$
declare
  v_all_tables boolean;
begin
  select puballtables into v_all_tables
  from pg_publication
  where pubname='supabase_realtime';

  if found and not v_all_tables then
    if not exists (
      select 1 from pg_publication_tables
      where pubname='supabase_realtime'
        and schemaname='public'
        and tablename='quiz_rooms'
    ) then
      execute 'alter publication supabase_realtime add table public.quiz_rooms';
    end if;

    if not exists (
      select 1 from pg_publication_tables
      where pubname='supabase_realtime'
        and schemaname='public'
        and tablename='quiz_room_members'
    ) then
      execute 'alter publication supabase_realtime add table public.quiz_room_members';
    end if;
  end if;
end
$$;
