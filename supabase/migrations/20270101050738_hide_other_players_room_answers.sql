-- Hide each player's raw room answer from other room members.
-- The server-side room-state RPC returns aggregate answer counts and only the
-- current user's answer details; other players must not inspect choices.

drop policy if exists quiz_room_answers_member_read
  on public.quiz_room_answers;

create policy quiz_room_answers_self_read
on public.quiz_room_answers
for select
to authenticated
using (user_id=(select auth.uid()));

revoke insert,update,delete on public.quiz_room_answers from authenticated;
revoke insert,update,delete on public.quiz_room_members from authenticated;
revoke insert,update,delete on public.quiz_rooms from authenticated;

-- Room answer changes are not needed as direct Realtime payloads. Updates to
-- the room/member rows trigger the client to refetch the protected RPC state.
do $$
declare
  v_all_tables boolean;
begin
  select puballtables into v_all_tables
  from pg_publication
  where pubname='supabase_realtime';

  if found and not v_all_tables and exists (
    select 1 from pg_publication_tables
    where pubname='supabase_realtime'
      and schemaname='public'
      and tablename='quiz_room_answers'
  ) then
    execute 'alter publication supabase_realtime drop table public.quiz_room_answers';
  end if;
end
$$;
