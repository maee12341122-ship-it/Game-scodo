-- Room lifecycle: allow waiting-room members to leave and hand off host safely.
create or replace function public.leave_quiz_room(p_room_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room public.quiz_rooms%rowtype;
  v_was_host boolean;
  v_next_host uuid;
  v_remaining integer;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_room_id is null then
    raise exception 'room_id_required' using errcode='22023';
  end if;

  select * into v_room
  from public.quiz_rooms
  where room_id=p_room_id
  for update;

  if not found then
    raise exception 'room_unavailable' using errcode='P0002';
  end if;
  if v_room.status <> 'waiting' then
    raise exception 'room_not_waiting' using errcode='55000';
  end if;

  select is_host into v_was_host
  from public.quiz_room_members
  where room_id=p_room_id and user_id=v_user
  for update;

  if not found then
    raise exception 'not_room_member' using errcode='42501';
  end if;

  delete from public.quiz_room_members
  where room_id=p_room_id and user_id=v_user;

  select count(*) into v_remaining
  from public.quiz_room_members
  where room_id=p_room_id;

  if v_remaining=0 then
    delete from public.quiz_rooms where room_id=p_room_id;
    return jsonb_build_object(
      'room_id',p_room_id,
      'room_deleted',true,
      'host_transferred',false
    );
  end if;

  if coalesce(v_was_host,false) then
    select user_id into v_next_host
    from public.quiz_room_members
    where room_id=p_room_id
    order by joined_at,user_id
    limit 1
    for update;

    update public.quiz_rooms
    set host_user_id=v_next_host
    where room_id=p_room_id;

    update public.quiz_room_members
    set is_host=(user_id=v_next_host)
    where room_id=p_room_id;

    return jsonb_build_object(
      'room_id',p_room_id,
      'room_deleted',false,
      'host_transferred',true,
      'new_host_user_id',v_next_host
    );
  end if;

  return jsonb_build_object(
    'room_id',p_room_id,
    'room_deleted',false,
    'host_transferred',false
  );
end;
$$;

revoke all on function public.leave_quiz_room(uuid) from public,anon;
grant execute on function public.leave_quiz_room(uuid) to authenticated;
