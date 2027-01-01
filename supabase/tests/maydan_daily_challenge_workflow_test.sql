-- Daily challenge integration test.
-- Run after all Maydan migrations on a dedicated development database only.
begin;

do $$
declare
  v_user_a uuid := gen_random_uuid();
  v_user_b uuid := gen_random_uuid();
  v_source uuid;
  v_question uuid;
  v_date date;
  v_session_a uuid;
  v_session_b uuid;
  v_retry_session uuid;
  v_payload_a jsonb;
  v_payload_b jsonb;
  v_retry jsonb;
  v_answer jsonb;
  v_question_id uuid;
  v_correct_key text;
  v_assignment_a uuid[];
  v_assignment_b uuid[];
  v_entry_score integer;
  v_correct_count integer;
  v_xp_a bigint;
  v_xp_b bigint;
  v_total_quizzes integer;
  v_leaderboard_count integer;
  v_options jsonb := jsonb_build_array(
    jsonb_build_object('key','A','label','الخيار الأول'),
    jsonb_build_object('key','B','label','الخيار الثاني'),
    jsonb_build_object('key','C','label','الخيار الثالث'),
    jsonb_build_object('key','D','label','الخيار الرابع')
  );
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
    (v_user_a,'authenticated','authenticated',
      'maydan-daily-a-' || replace(v_user_a::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Daily Player A'),now(),now()),
    (v_user_b,'authenticated','authenticated',
      'maydan-daily-b-' || replace(v_user_b::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Daily Player B'),now(),now());

  if not exists (select 1 from public.quiz_player_profiles where user_id=v_user_a)
     or not exists (select 1 from public.quiz_player_stats where user_id=v_user_a)
     or not exists (select 1 from public.quiz_player_profiles where user_id=v_user_b)
     or not exists (select 1 from public.quiz_player_stats where user_id=v_user_b) then
    raise exception 'Auth users were not provisioned for Maydan';
  end if;

  insert into public.quiz_question_sources(
    source_title,source_url,publisher,accessed_at
  ) values(
    'Maydan daily challenge test fixture',
    'https://example.invalid/maydan-daily-test',
    'Automated test only',
    now()
  ) returning source_id into v_source;

  for i in 1..5 loop
    v_question := gen_random_uuid();
    insert into public.quiz_questions(
      question_id,question_code,category_id,question_ar,options,difficulty,
      explanation_ar,source_id,source_label,language_code,content_status,
      content_version,created_by,reviewed_by,reviewed_at,published_at
    ) values(
      v_question,
      'daily_fixture_' || replace(v_question::text,'-',''),
      'culture',
      'سؤال التحدي اليومي التجريبي رقم ' || i || '؟',
      v_options,
      1,
      'شرح موثوق للاختبار اليومي.',
      v_source,
      'Maydan daily challenge test fixture',
      'ar',
      'published',
      1,
      v_user_a,
      v_user_b,
      now(),
      now()
    );
    insert into maydan_private.quiz_answer_keys(
      question_id,correct_option_key,explanation_ar
    ) values(v_question,'A','الخيار الأول صحيح ضمن بيانات الاختبار.');
  end loop;

  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  v_payload_a := public.start_daily_quiz();
  v_session_a := (v_payload_a ->> 'session_id')::uuid;
  v_date := (v_payload_a ->> 'challenge_date')::date;

  if v_session_a is null
     or (v_payload_a ->> 'question_count')::integer <> 5
     or (v_payload_a ->> 'current_question_number')::integer <> 1
     or v_payload_a ->> 'session_status' <> 'in_progress'
     or nullif(v_payload_a ->> 'server_now','') is null then
    raise exception 'Daily challenge did not return an active session with server time: %',
      v_payload_a;
  end if;
  if exists (
    select 1
    from jsonb_array_elements(v_payload_a -> 'questions') as question_items(item)
    where item ? 'correct_option_key'
       or item ? 'correct_answer'
       or item ? 'answer_key'
  ) then
    raise exception 'Daily question payload exposed an answer key';
  end if;

  select array_agg(a.question_id order by a.position)
  into v_assignment_a
  from maydan_private.quiz_daily_question_assignments a
  where a.challenge_date=v_date;

  if cardinality(v_assignment_a) <> 5 then
    raise exception 'Expected five shared daily assignments, received %',
      cardinality(v_assignment_a);
  end if;

  perform set_config('request.jwt.claim.sub',v_user_b::text,true);
  v_payload_b := public.start_daily_quiz();
  v_session_b := (v_payload_b ->> 'session_id')::uuid;

  if v_session_b is null or v_session_b=v_session_a then
    raise exception 'Each user must receive a distinct daily attempt session';
  end if;
  if (v_payload_b ->> 'challenge_date')::date <> v_date
     or (v_payload_b ->> 'question_count')::integer <> 5 then
    raise exception 'Second user did not receive the same daily challenge date and length';
  end if;

  select array_agg(a.question_id order by a.position)
  into v_assignment_b
  from maydan_private.quiz_daily_question_assignments a
  where a.challenge_date=v_date;

  if v_assignment_b is distinct from v_assignment_a then
    raise exception 'Daily challenge question assignments changed between users';
  end if;

  -- Each user independently answers the same fixed five-question set.
  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  for i in 1..5 loop
    select a.question_id,k.correct_option_key
    into v_question_id,v_correct_key
    from maydan_private.quiz_daily_question_assignments a
    join maydan_private.quiz_answer_keys k on k.question_id=a.question_id
    where a.challenge_date=v_date and a.position=i;

    v_answer := public.submit_solo_quiz_answer(
      v_session_a,
      v_question_id,
      v_correct_key,
      3000,
      gen_random_uuid()
    );
    if (v_answer ->> 'is_correct')::boolean is not true
       or (v_answer ->> 'points_earned')::integer <> 100 then
      raise exception 'First daily player did not receive a verified correct answer at %: %',
        i,v_answer;
    end if;
  end loop;

  select score,correct_count into v_entry_score,v_correct_count
  from public.quiz_daily_entries
  where challenge_date=v_date and user_id=v_user_a;

  if v_entry_score <> 550 or v_correct_count <> 5 then
    raise exception 'First daily result did not include the one-time 50 XP reward: %, %',
      v_entry_score,v_correct_count;
  end if;

  -- Reopening a completed daily challenge returns the same completed attempt.
  v_retry := public.start_daily_quiz();
  v_retry_session := (v_retry ->> 'session_id')::uuid;
  if v_retry_session <> v_session_a
     or v_retry ->> 'is_completed' <> 'true'
     or jsonb_array_length(v_retry -> 'answers') <> 5 then
    raise exception 'Daily challenge did not resume the completed attempt: %',v_retry;
  end if;

  select total_xp,total_quizzes
  into v_xp_a,v_total_quizzes
  from public.quiz_player_stats
  where user_id=v_user_a;
  if v_xp_a <> 550 or v_total_quizzes <> 1 then
    raise exception 'First daily reward or stats were applied more than once: %, %',
      v_xp_a,v_total_quizzes;
  end if;

  perform set_config('request.jwt.claim.sub',v_user_b::text,true);
  for i in 1..5 loop
    select a.question_id,k.correct_option_key
    into v_question_id,v_correct_key
    from maydan_private.quiz_daily_question_assignments a
    join maydan_private.quiz_answer_keys k on k.question_id=a.question_id
    where a.challenge_date=v_date and a.position=i;

    v_answer := public.submit_solo_quiz_answer(
      v_session_b,
      v_question_id,
      v_correct_key,
      4000,
      gen_random_uuid()
    );
    if (v_answer ->> 'is_correct')::boolean is not true
       or (v_answer ->> 'points_earned')::integer <> 100 then
      raise exception 'Second daily player did not receive a verified correct answer at %: %',
        i,v_answer;
    end if;
  end loop;

  select total_xp into v_xp_b
  from public.quiz_player_stats
  where user_id=v_user_b;
  if v_xp_b <> 550 then
    raise exception 'Second daily reward was not granted exactly once: %',v_xp_b;
  end if;

  select count(*) into v_leaderboard_count
  from public.get_daily_challenge_leaderboard(v_date,10);

  if v_leaderboard_count <> 2 then
    raise exception 'Daily leaderboard should contain both completed players; got %',
      v_leaderboard_count;
  end if;

  raise notice 'Maydan daily challenge workflow passed for date % and sessions % / %',
    v_date,v_session_a,v_session_b;
end
$$;

rollback;
