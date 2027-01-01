-- Room creation, join and host-transfer regression test.
-- Run only on a dedicated Maydan development database.
begin;

do $$
declare
  v_host uuid := gen_random_uuid();
  v_member_b uuid := gen_random_uuid();
  v_member_c uuid := gen_random_uuid();
  v_room_id uuid;
  v_room_code text;
  v_result jsonb;
  v_host_id uuid;
  v_member_count integer;
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  )
  values
    (v_host,'authenticated','authenticated',
      'maydan-room-host-' || replace(v_host::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Room Host'),now(),now()),
    (v_member_b,'authenticated','authenticated',
      'maydan-room-b-' || replace(v_member_b::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Room Member B'),now(),now()),
    (v_member_c,'authenticated','authenticated',
      'maydan-room-c-' || replace(v_member_c::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Room Member C'),now(),now());

  perform set_config('request.jwt.claim.sub',v_host::text,true);
  v_result := public.create_quiz_room('teams','اختبار دورة الغرفة');
  v_room_id := (v_result ->> 'room_id')::uuid;
  v_room_code := v_result ->> 'room_code';

  if v_room_id is null or length(v_room_code) <> 6 then
    raise exception 'Room creation returned invalid identifiers: %',v_result;
  end if;

  perform set_config('request.jwt.claim.sub',v_member_b::text,true);
  v_result := public.join_quiz_room(v_room_code);
  if (v_result ->> 'room_id')::uuid <> v_room_id then
    raise exception 'Second member joined a different room';
  end if;

  perform set_config('request.jwt.claim.sub',v_member_c::text,true);
  v_result := public.join_quiz_room(v_room_code);
  if (v_result ->> 'room_id')::uuid <> v_room_id then
    raise exception 'Third member joined a different room';
  end if;

  -- now() is transaction-stable, so explicitly order the fixture members.
  update public.quiz_room_members
  set joined_at=clock_timestamp()-interval '1 minute'
  where room_id=v_room_id and user_id=v_member_b;

  select count(*) into v_member_count
  from public.quiz_room_members where room_id=v_room_id;
  if v_member_count <> 3 then
    raise exception 'Expected three room members, received %',v_member_count;
  end if;

  perform set_config('request.jwt.claim.sub',v_host::text,true);
  v_result := public.leave_quiz_room(v_room_id);
  if (v_result ->> 'host_transferred')::boolean is not true then
    raise exception 'Leaving host did not transfer room ownership: %',v_result;
  end if;

  select host_user_id into v_host_id
  from public.quiz_rooms where room_id=v_room_id;
  if v_host_id <> v_member_b then
    raise exception 'Host was not transferred to the earliest remaining member';
  end if;

  perform set_config('request.jwt.claim.sub',v_member_b::text,true);
  v_result := public.leave_quiz_room(v_room_id);
  if (v_result ->> 'host_transferred')::boolean is not true then
    raise exception 'Second host departure did not transfer ownership';
  end if;

  select host_user_id into v_host_id
  from public.quiz_rooms where room_id=v_room_id;
  if v_host_id <> v_member_c then
    raise exception 'Second host transfer selected the wrong member';
  end if;

  perform set_config('request.jwt.claim.sub',v_member_c::text,true);
  v_result := public.leave_quiz_room(v_room_id);
  if (v_result ->> 'room_deleted')::boolean is not true then
    raise exception 'Empty room was not deleted';
  end if;

  if exists (select 1 from public.quiz_rooms where room_id=v_room_id) then
    raise exception 'Empty room still exists after final member left';
  end if;

  raise notice 'Maydan room lifecycle smoke test passed for room %',v_room_id;
end
$$;

rollback;
