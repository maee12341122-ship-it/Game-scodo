-- Server-only badge awards and in-app inbox regression.
-- Run on the isolated Maydan database after the badge migration.
begin;

do $$
declare
  v_user uuid := gen_random_uuid();
  v_other_user uuid := gen_random_uuid();
  v_email text := 'maydan-badges-' || gen_random_uuid()::text || '@example.invalid';
  v_other_email text := 'maydan-badges-other-' || gen_random_uuid()::text || '@example.invalid';
  v_team_room uuid := gen_random_uuid();
  v_tie_room uuid := gen_random_uuid();
  v_team_wins integer;
  v_categories text[] := array['arab_world','culture','geography','history','islamic'];
  v_badges integer;
  v_notifications integer;
  v_notification_id uuid;
  v_read_at timestamptz;
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values (
    v_user,'authenticated','authenticated',v_email,'test-only',now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Maydan Badge Test'),
    now(),now()
  );

  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values (
    v_other_user,'authenticated','authenticated',v_other_email,'test-only',now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Maydan Badge Test Other'),
    now(),now()
  );

  if not exists (
    select 1 from public.quiz_player_profiles where user_id=v_user
  ) or not exists (
    select 1 from public.quiz_player_stats where user_id=v_user
  ) then
    raise exception 'Maydan player provisioning did not create profile and stats';
  end if;

  for i in 1..5 loop
    insert into public.quiz_sessions(
      user_id,category_id,mode,status,question_count,current_question_number,
      score,correct_count,idempotency_key,started_at,completed_at
    ) values (
      v_user,v_categories[i],'solo','completed',20,21,2000,20,
      gen_random_uuid(),now()-interval '5 minutes',now()
    );
  end loop;

  update public.quiz_player_stats
  set total_xp=1200,
      total_quizzes=5,
      total_answers=100,
      correct_answers=100,
  where user_id=v_user;

  select count(*) into v_badges
  from public.quiz_player_badges
  where user_id=v_user;

  if v_badges <> 6 then
    raise exception 'Expected six verified badges before a team win, got %',v_badges;
  end if;

  if not exists (select 1 from public.quiz_player_badges where user_id=v_user and badge_code='first_quiz')
     or not exists (select 1 from public.quiz_player_badges where user_id=v_user and badge_code='five_quizzes')
     or not exists (select 1 from public.quiz_player_badges where user_id=v_user and badge_code='perfect_quiz')
     or not exists (select 1 from public.quiz_player_badges where user_id=v_user and badge_code='category_explorer')
     or not exists (select 1 from public.quiz_player_badges where user_id=v_user and badge_code='hundred_correct')
     or not exists (select 1 from public.quiz_player_badges where user_id=v_user and badge_code='xp_1000') then
    raise exception 'One or more expected verified badges were not awarded';
  end if;

  if exists (
    select 1 from public.quiz_player_badges
    where user_id=v_user and badge_code in ('twenty_quizzes','daily_regular','team_victory','tournament_champion')
  ) then
    raise exception 'A badge was awarded without meeting its criteria';
  end if;

  select count(*) into v_notifications
  from public.quiz_in_app_notifications
  where user_id=v_user and notification_type='badge_unlocked';
  if v_notifications <> v_badges then
    raise exception 'Badge notifications do not match earned badge count: badges %, notifications %',
      v_badges,v_notifications;
  end if;

  -- A completed, non-tied server teams room awards only its winning team.
  insert into public.quiz_rooms(
    room_id,room_code,host_user_id,title,mode,status,max_players,started_at
  ) values (
    v_team_room,'TEAM01',v_user,'اختبار وسام الفريق','teams','in_progress',4,now()-interval '2 minutes'
  );
  insert into public.quiz_room_members(room_id,user_id,display_name,team_number,score,is_host)
  values
    (v_team_room,v_user,'فريق الاختبار الأول',1,700,true),
    (v_team_room,v_other_user,'فريق الاختبار الثاني',2,400,false);
  update public.quiz_rooms
  set status='completed',completed_at=now()
  where room_id=v_team_room;

  if not exists (
    select 1 from public.quiz_player_badges
    where user_id=v_user and badge_code='team_victory'
  ) then
    raise exception 'A verified winning team member did not receive team_victory';
  end if;
  if exists (
    select 1 from public.quiz_player_badges
    where user_id=v_other_user and badge_code='team_victory'
  ) then
    raise exception 'The losing team received a team victory badge';
  end if;
  select team_wins into v_team_wins
  from public.quiz_player_stats where user_id=v_user;
  if v_team_wins <> 1 then
    raise exception 'Expected one server-recorded team win, got %',v_team_wins;
  end if;

  select count(*) into v_badges
  from public.quiz_player_badges where user_id=v_user;
  select count(*) into v_notifications
  from public.quiz_in_app_notifications
  where user_id=v_user and notification_type='badge_unlocked';
  if v_badges <> 7 or v_notifications <> 7 then
    raise exception 'The winning team badge and its notification were not recorded once: %, %',v_badges,v_notifications;
  end if;

  -- A tied team room must not award an official win or duplicate a badge.
  insert into public.quiz_rooms(
    room_id,room_code,host_user_id,title,mode,status,max_players,started_at
  ) values (
    v_tie_room,'TIE001',v_user,'اختبار تعادل الفريقين','teams','in_progress',4,now()-interval '2 minutes'
  );
  insert into public.quiz_room_members(room_id,user_id,display_name,team_number,score,is_host)
  values
    (v_tie_room,v_user,'فريق التعادل الأول',1,500,true),
    (v_tie_room,v_other_user,'فريق التعادل الثاني',2,500,false);
  update public.quiz_rooms
  set status='completed',completed_at=now()
  where room_id=v_tie_room;

  select team_wins into v_team_wins
  from public.quiz_player_stats where user_id=v_user;
  if v_team_wins <> 1
     or (select count(*) from public.quiz_player_badges where user_id=v_user and badge_code='team_victory') <> 1 then
    raise exception 'A tied room incorrectly awarded a team win or duplicate badge';
  end if;

  -- Re-evaluating the same aggregates must not duplicate badge rows or inbox events.
  update public.quiz_player_stats
  set total_xp=1200,total_quizzes=5,total_answers=100,correct_answers=100
  where user_id=v_user;

  if (select count(*) from public.quiz_player_badges where user_id=v_user) <> v_badges
     or (select count(*) from public.quiz_in_app_notifications where user_id=v_user and notification_type='badge_unlocked') <> v_notifications then
    raise exception 'Badge or notification evaluation is not idempotent';
  end if;

  if has_table_privilege('anon','public.quiz_player_badges','INSERT')
     or has_table_privilege('authenticated','public.quiz_player_badges','INSERT')
     or has_table_privilege('anon','public.quiz_in_app_notifications','INSERT')
     or has_table_privilege('authenticated','public.quiz_in_app_notifications','INSERT') then
    raise exception 'Client roles must not be able to mint badges or inbox notifications';
  end if;

  if has_function_privilege('anon','private.evaluate_quiz_badges(uuid)','EXECUTE')
     or has_function_privilege('authenticated','private.evaluate_quiz_badges(uuid)','EXECUTE') then
    raise exception 'Client roles must not be able to invoke badge evaluation directly';
  end if;

  if not has_function_privilege('authenticated','public.mark_quiz_notification_read(uuid)','EXECUTE') then
    raise exception 'Authenticated players need the read-only notification acknowledgement RPC';
  end if;

  select notification_id into v_notification_id
  from public.quiz_in_app_notifications
  where user_id=v_user
  order by created_at
  limit 1;
  perform set_config('request.jwt.claim.sub',v_user::text,true);
  if public.mark_quiz_notification_read(v_notification_id) is not true then
    raise exception 'Player could not mark their own badge notification as read';
  end if;
  select read_at into v_read_at
  from public.quiz_in_app_notifications
  where notification_id=v_notification_id and user_id=v_user;
  if v_read_at is null then
    raise exception 'Notification read timestamp was not saved';
  end if;
end;
$$;

rollback;
