-- Tighten player-profile writes and keep duel rooms limited to two seats.
revoke update on public.quiz_player_profiles from authenticated;
grant update (username,display_name,country_code,avatar_key,is_public)
  on public.quiz_player_profiles to authenticated;

create or replace function maydan_private.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists touch_quiz_player_profile_updated_at
  on public.quiz_player_profiles;
create trigger touch_quiz_player_profile_updated_at
before update on public.quiz_player_profiles
for each row execute function maydan_private.touch_updated_at();

revoke all on function maydan_private.touch_updated_at()
  from public,anon,authenticated;

create or replace function public.create_quiz_room(
  p_mode text default 'teams',
  p_title text default 'تحدّي الأصدقاء'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room uuid;
  v_code text;
  v_name text;
  v_capacity smallint;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_mode is null or p_mode not in ('teams','duel') then
    raise exception 'invalid_room_mode' using errcode='22023';
  end if;

  v_capacity := case when p_mode='duel' then 2 else 12 end;

  loop
    v_code := upper(substr(replace(gen_random_uuid()::text,'-',''),1,6));
    exit when not exists (
      select 1 from public.quiz_rooms r where r.room_code=v_code
    );
  end loop;

  select display_name into v_name
  from public.quiz_player_profiles
  where user_id=v_user;

  insert into public.quiz_rooms(
    room_code,host_user_id,title,mode,max_players
  ) values (
    v_code,
    v_user,
    left(coalesce(nullif(trim(p_title),''),'تحدّي الأصدقاء'),60),
    p_mode,
    v_capacity
  )
  returning room_id into v_room;

  insert into public.quiz_room_members(
    room_id,user_id,display_name,team_number,is_host
  ) values (
    v_room,v_user,coalesce(v_name,'لاعب ميدان'),1,true
  );

  return jsonb_build_object(
    'room_id',v_room,
    'room_code',v_code,
    'mode',p_mode,
    'max_players',v_capacity
  );
end;
$$;

revoke all on function public.create_quiz_room(text,text) from public,anon;
grant execute on function public.create_quiz_room(text,text) to authenticated;
