-- Team labels can be changed by the room host before the match starts only.
begin;

do $$
declare
  v_host uuid := gen_random_uuid();
  v_guest uuid := gen_random_uuid();
  v_room_id uuid;
  v_code text;
  v_created jsonb;
  v_state jsonb;
  v_rejected boolean := false;
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
    (v_host,'authenticated','authenticated',
      'maydan-team-host-' || replace(v_host::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Team Host'),now(),now()),
    (v_guest,'authenticated','authenticated',
      'maydan-team-guest-' || replace(v_guest::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Team Guest'),now(),now());

  perform set_config('request.jwt.claim.sub',v_host::text,true);
  v_created := public.create_quiz_room('teams','اختبار تسمية الفرق');
  v_room_id := (v_created ->> 'room_id')::uuid;
  v_code := v_created ->> 'room_code';

  v_state := public.get_quiz_room_state(v_room_id);
  if v_state -> 'room' ->> 'team_one_name' <> 'الفريق الأول'
     or v_state -> 'room' ->> 'team_two_name' <> 'الفريق الثاني' then
    raise exception 'New room did not return default team names: %',v_state;
  end if;

  perform public.update_quiz_room_team_names(
    v_room_id,'صقور مِيدان','نمور مِيدان'
  );
  v_state := public.get_quiz_room_state(v_room_id);
  if v_state -> 'room' ->> 'team_one_name' <> 'صقور مِيدان'
     or v_state -> 'room' ->> 'team_two_name' <> 'نمور مِيدان' then
    raise exception 'Host team names were not persisted: %',v_state;
  end if;

  perform set_config('request.jwt.claim.sub',v_guest::text,true);
  perform public.join_quiz_room(v_code);
  begin
    perform public.update_quiz_room_team_names(
      v_room_id,'اسم غير مخول','اسم آخر'
    );
    raise exception 'Non-host changed the team names';
  exception
    when sqlstate '42501' then
      null;
  end;

  perform set_config('request.jwt.claim.sub',v_host::text,true);
  update public.quiz_rooms
  set status='in_progress'
  where room_id=v_room_id;

  begin
    perform public.update_quiz_room_team_names(
      v_room_id,'تغيير متأخر','تغيير متأخر 2'
    );
    raise exception 'Team names changed after match start';
  exception
    when sqlstate '55000' then
      null;
  end;

  raise notice 'Maydan team-name authorization test passed for room %',v_room_id;
end
$$;

rollback;
