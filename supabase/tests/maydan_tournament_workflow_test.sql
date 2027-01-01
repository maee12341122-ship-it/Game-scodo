-- End-to-end scheduled tournament workflow.
-- Run on a dedicated Maydan development database after the tournament migration.
begin;

do $$
declare
  v_user uuid := gen_random_uuid();
  v_email text := 'maydan-tournament-smoke-' || gen_random_uuid()::text || '@example.invalid';
  v_source uuid;
  v_question uuid;
  v_tournament uuid;
  v_session uuid;
  v_payload jsonb;
  v_answer jsonb;
  v_replay jsonb;
  v_options jsonb := jsonb_build_array(
    jsonb_build_object('key','A','label','الإجابة الصحيحة'),
    jsonb_build_object('key','B','label','خيار ثان'),
    jsonb_build_object('key','C','label','خيار ثالث'),
    jsonb_build_object('key','D','label','خيار رابع')
  );
  v_score bigint;
  v_players bigint;
  v_completed boolean;
  v_is_listed boolean;
  v_status text;
  v_answer_key uuid;
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values (
    v_user,'authenticated','authenticated',v_email,'test-only',now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Maydan Tournament Test'),
    now(),now()
  );

  insert into public.quiz_admin_roles(user_id,role,granted_by)
  values(v_user,'tournament_manager',v_user);

  perform set_config('request.jwt.claim.sub',v_user::text,true);

  insert into public.quiz_question_sources(source_title,source_url,publisher,accessed_at)
  values(
    'Maydan tournament automated test',
    'https://example.invalid/maydan-tournament-fixture',
    'Automated test only',
    now()
  ) returning source_id into v_source;

  for i in 1..5 loop
    v_question := gen_random_uuid();
    insert into public.quiz_questions(
      question_id,question_code,category_id,question_ar,options,
      difficulty,explanation_ar,source_id,source_label,language_code,
      content_status,content_version,created_by,reviewed_by,reviewed_at,published_at
    ) values (
      v_question,
      'tournament_' || replace(v_question::text,'-',''),
      'culture',
      'سؤال البطولة رقم ' || i || '؟',
      v_options,
      1,
      'شرح سؤال البطولة للاختبار.',
      v_source,
      'Maydan tournament automated test',
      'ar',
      'published',
      1,
      v_user,
      v_user,
      now(),
      now()
    );
    insert into maydan_private.quiz_answer_keys(question_id,correct_option_key,explanation_ar)
    values(v_question,'A','إجابة صحيحة للاختبار الآلي.');
  end loop;

  v_tournament := public.admin_create_quiz_tournament(
    'بطولة اختبار ميدان',
    'اختبار تدفق التسجيل والنتيجة.',
    'culture',
    5::smallint,
    clock_timestamp()+interval '30 minutes',
    clock_timestamp()+interval '2 hours',
    32,
    null::char(2)
  );

  v_payload := public.join_quiz_tournament(v_tournament);
  if (v_payload ->> 'joined')::boolean is not true then
    raise exception 'Tournament registration did not create an entry: %',v_payload;
  end if;

  v_replay := public.join_quiz_tournament(v_tournament);
  if (v_replay ->> 'already_joined')::boolean is not true then
    raise exception 'Tournament registration retry was not idempotent: %',v_replay;
  end if;

  select count(*) into v_players
  from public.quiz_tournament_entries e
  where e.tournament_id=v_tournament;
  if v_players<>1 then
    raise exception 'Expected one tournament entry after duplicate join, got %',v_players;
  end if;

  select exists (
    select 1
    from public.list_quiz_tournaments(20) listed
    where listed.tournament_id=v_tournament
      and listed.status='registration'
      and listed.joined_by_me
  ) into v_is_listed;
  if not v_is_listed then
    raise exception 'Scheduled tournament was not listed for registration before its start time';
  end if;

  begin
    perform public.start_quiz_tournament(v_tournament);
    raise exception 'Tournament started before its scheduled time';
  exception
    when sqlstate '55000' then
      null;
  end;

  update public.quiz_tournaments
  set starts_at=clock_timestamp()-interval '1 second'
  where tournament_id=v_tournament;

  select exists (
    select 1
    from public.list_quiz_tournaments(20) listed
    where listed.tournament_id=v_tournament
      and listed.status='active'
      and listed.joined_by_me
  ) into v_is_listed;
  if not v_is_listed then
    raise exception 'Scheduled tournament did not become active after its start time';
  end if;

  v_payload := public.start_quiz_tournament(v_tournament);
  v_session := (v_payload ->> 'session_id')::uuid;
  if v_session is null
     or jsonb_array_length(v_payload -> 'questions')<>5
     or v_payload ->> 'session_status'<>'in_progress' then
    raise exception 'Tournament session did not start correctly: %',v_payload;
  end if;

  v_replay := public.start_quiz_tournament(v_tournament);
  if (v_replay ->> 'session_id')::uuid<>v_session then
    raise exception 'Tournament resume created another session: %',v_replay;
  end if;

  for i in 1..5 loop
    select question_id into v_question
    from maydan_private.quiz_session_questions
    where session_id=v_session and position=i;
    v_answer_key := gen_random_uuid();

    v_answer := public.submit_solo_quiz_answer(
      v_session,v_question,'A',5000,v_answer_key
    );
    if (v_answer ->> 'is_correct')::boolean is not true
       or (v_answer ->> 'points_earned')::integer<>100 then
      raise exception 'Tournament answer was not verified: %',v_answer;
    end if;
    if i=1 then
      v_replay := public.submit_solo_quiz_answer(
        v_session,v_question,'A',5000,v_answer_key
      );
      if (v_replay ->> 'idempotent_replay')::boolean is not true
         or (v_replay ->> 'score')::integer<>100 then
        raise exception 'Tournament answer retry was not idempotent: %',v_replay;
      end if;
    end if;
  end loop;

  select score,completed_at is not null
  into v_score,v_completed
  from public.quiz_tournament_entries
  where tournament_id=v_tournament and user_id=v_user;

  if v_score<>500 or v_completed is not true then
    raise exception 'Tournament result was not persisted correctly: score %, completed %',v_score,v_completed;
  end if;

  select status into v_status
  from public.quiz_sessions where session_id=v_session;
  if v_status<>'completed' then
    raise exception 'Tournament session is not completed: %',v_status;
  end if;

  select count(*) into v_players
  from public.get_quiz_tournament_leaderboard(v_tournament,50);
  if v_players<>1 then
    raise exception 'Tournament leaderboard did not include the completed player';
  end if;

  select exists (
    select 1
    from public.list_quiz_tournaments(20) t
    where t.tournament_id=v_tournament
      and t.status='active'
      and t.joined_by_me
  ) into v_is_listed;
  if not v_is_listed then
    raise exception 'Tournament is not listed as active for the joined player';
  end if;

  raise notice 'Maydan tournament workflow smoke test passed for tournament %',v_tournament;
end
$$;

rollback;
