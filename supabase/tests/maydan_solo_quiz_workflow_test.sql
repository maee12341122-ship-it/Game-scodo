-- End-to-end server-side solo quiz smoke test.
-- Run on a dedicated Maydan development database after all Maydan migrations.
-- The outer transaction rolls back the synthetic Auth user, questions and results.
begin;

do $$
declare
  v_user uuid := gen_random_uuid();
  v_email text := 'maydan-quiz-smoke-' || gen_random_uuid()::text || '@example.invalid';
  v_source uuid;
  v_question_id uuid;
  v_code text;
  v_start_key uuid := gen_random_uuid();
  v_session_id uuid;
  v_session_replay uuid;
  v_timeout_session_id uuid;
  v_timeout_question_id uuid;
  v_timeout_answer_key uuid := gen_random_uuid();
  v_timeout_payload jsonb;
  v_payload jsonb;
  v_answer jsonb;
  v_first_question uuid;
  v_first_answer_key uuid := gen_random_uuid();
  v_replay jsonb;
  v_position smallint;
  v_question uuid;
  v_count integer;
  v_active_count integer;
  v_activation timestamptz;
  v_positions smallint[];
  v_status text;
  v_score integer;
  v_correct integer;
  v_options jsonb := jsonb_build_array(
    jsonb_build_object('key','A','label','الخيار الصحيح'),
    jsonb_build_object('key','B','label','خيار آخر'),
    jsonb_build_object('key','C','label','خيار ثالث'),
    jsonb_build_object('key','D','label','خيار رابع')
  );
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values (
    v_user,
    'authenticated',
    'authenticated',
    v_email,
    'test-only',
    now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Maydan Quiz Smoke Test'),
    now(),
    now()
  );

  if not exists (
    select 1 from public.quiz_player_profiles p where p.user_id=v_user
  ) or not exists (
    select 1 from public.quiz_player_stats s where s.user_id=v_user
  ) then
    raise exception 'New Auth user was not provisioned with a Maydan profile and stats row';
  end if;

  perform set_config('request.jwt.claim.sub',v_user::text,true);

  insert into public.quiz_question_sources(
    source_title,source_url,publisher,accessed_at
  ) values (
    'Maydan automated test fixture',
    'https://example.invalid/maydan-test-fixture',
    'Automated test only',
    now()
  ) returning source_id into v_source;

  for i in 1..5 loop
    v_question_id := gen_random_uuid();
    v_code := 'smoke_' || replace(v_question_id::text,'-','');

    insert into public.quiz_questions(
        question_id,question_code,category_id,question_ar,options,
        difficulty,explanation_ar,source_id,source_label,language_code,
        content_status,content_version,created_by,reviewed_by,reviewed_at,published_at
      ) values (
        v_question_id,
        v_code,
        'culture',
        'سؤال اختبار التكامل رقم ' || i || '؟',
        v_options,
        1,
        'الإجابة الصحيحة هي الخيار الأول في بيانات هذا الاختبار.',
        v_source,
        'Maydan automated test fixture',
        'ar',
        'published',
        1,
        v_user,
        v_user,
        now(),
        now()
      );

    insert into maydan_private.quiz_answer_keys(
      question_id,correct_option_key,explanation_ar
    ) values (
      v_question_id,
      'A',
      'إجابة صحيحة للاختبار الآلي.'
    );
  end loop;

  v_payload := public.start_solo_quiz('culture',5,v_start_key);
  v_session_id := (v_payload ->> 'session_id')::uuid;

  if v_session_id is null
     or (v_payload ->> 'question_count')::integer <> 5
     or jsonb_array_length(v_payload -> 'questions') <> 5 then
    raise exception 'start_solo_quiz did not return exactly five questions: %',v_payload;
  end if;

  if exists (
    select 1
    from jsonb_array_elements(v_payload -> 'questions') as question_items(item)
    where item ? 'correct_option_key'
       or item ? 'correct_answer'
       or item ? 'answer_key'
  ) then
    raise exception 'The solo quiz payload exposed a private answer key';
  end if;

  select array_agg(sq.position order by sq.position)
  into v_positions
  from maydan_private.quiz_session_questions sq
  where sq.session_id=v_session_id;

  if v_positions <> array[1,2,3,4,5]::smallint[] then
    raise exception 'Question positions must be contiguous 1..5, got %',v_positions;
  end if;

  select count(*) into v_active_count
  from maydan_private.quiz_session_questions
  where session_id=v_session_id and activated_at is not null;
  if v_active_count <> 1 then
    raise exception 'Only the first question should have an active timer, found %',v_active_count;
  end if;

  select activated_at into v_activation
  from maydan_private.quiz_session_questions
  where session_id=v_session_id and position=1;
  if v_activation is null then
    raise exception 'The first question must have a server activation timestamp';
  end if;

  v_session_replay := (
    public.start_solo_quiz('culture',5,v_start_key) ->> 'session_id'
  )::uuid;
  if v_session_replay <> v_session_id then
    raise exception 'Replaying the same session idempotency key created another session';
  end if;

  for v_position in 1..5 loop
    select sq.question_id
    into v_question
    from maydan_private.quiz_session_questions sq
    where sq.session_id=v_session_id
      and sq.position=v_position;

    if v_question is null then
      raise exception 'Missing question at position %',v_position;
    end if;

    v_answer := public.submit_solo_quiz_answer(
      v_session_id,
      v_question,
      'A',
      5000,
      case
        when v_position=1 then v_first_answer_key
        else gen_random_uuid()
      end
    );

    if coalesce((v_answer ->> 'is_correct')::boolean,false) is not true
       or coalesce((v_answer ->> 'points_earned')::integer,0) <> 100 then
      raise exception 'Expected verified correct answer at position %, got %',v_position,v_answer;
    end if;

    if v_position < 5 then
      if nullif(v_answer ->> 'next_question_activated_at','') is null
         or nullif(v_answer ->> 'server_now','') is null then
        raise exception 'Next question activation or server clock missing after position %: %',
          v_position,v_answer;
      end if;
      select activated_at into v_activation
      from maydan_private.quiz_session_questions
      where session_id=v_session_id and position=v_position+1;
      if v_activation is null
         or v_activation <> (v_answer ->> 'next_question_activated_at')::timestamptz then
        raise exception 'Next question activation time does not match the server response: %',v_answer;
      end if;
      select count(*) into v_active_count
      from maydan_private.quiz_session_questions
      where session_id=v_session_id
        and position > v_position+1
        and activated_at is not null;
      if v_active_count <> 0 then
        raise exception 'Future question timers started before they became current';
      end if;
    elsif nullif(v_answer ->> 'next_question_activated_at','') is not null then
      raise exception 'Completed session unexpectedly returned a next activation timestamp';
    end if;

    if v_position=1 then
      v_first_question := v_question;

      v_replay := public.submit_solo_quiz_answer(
        v_session_id,
        v_question,
        'A',
        5000,
        v_first_answer_key
      );

      if coalesce((v_replay ->> 'idempotent_replay')::boolean,false) is not true
         or v_replay ->> 'next_question_activated_at' is distinct from
              v_answer ->> 'next_question_activated_at' then
        raise exception 'Identical answer replay did not preserve the next activation: %',v_replay;
      end if;

      v_replay := public.submit_solo_quiz_answer(
        v_session_id,
        v_question,
        'A',
        5000,
        gen_random_uuid()
      );
      if coalesce((v_replay ->> 'idempotent_replay')::boolean,false) is not true
         or coalesce((v_replay ->> 'is_correct')::boolean,false) is not true
         or (v_replay ->> 'points_earned')::integer <> 100
         or (v_replay ->> 'timed_out')::boolean is not false then
        raise exception 'A second request id did not preserve the already accepted answer: %',
          v_replay;
      end if;

      begin
        perform public.submit_solo_quiz_answer(
          v_session_id,
          v_question,
          'B',
          5000,
          v_first_answer_key
        );
        raise exception 'Mismatched answer replay was unexpectedly accepted';
      exception
        when sqlstate '22023' then
          null;
      end;
    end if;
  end loop;

  select status,score,correct_count
  into v_status,v_score,v_correct
  from public.quiz_sessions
  where session_id=v_session_id and user_id=v_user;

  if v_status <> 'completed'
     or v_score <> 500
     or v_correct <> 5 then
    raise exception 'Quiz session did not complete with the expected score: %, %, %',
      v_status,v_score,v_correct;
  end if;

  select count(*) into v_count
  from public.quiz_answers a
  where a.session_id=v_session_id and a.user_id=v_user;

  if v_count <> 5 then
    raise exception 'Expected exactly five stored answers, found %',v_count;
  end if;

  select total_quizzes,total_answers,correct_answers
  into v_count,v_score,v_correct
  from public.quiz_player_stats
  where user_id=v_user;

  if v_count <> 1 or v_score <> 5 or v_correct <> 5 then
    raise exception 'Player aggregate stats were not updated exactly once: %, %, %',
      v_count,v_score,v_correct;
  end if;

  -- A retry after session completion must return the final authoritative totals.
  v_replay := public.submit_solo_quiz_answer(
    v_session_id,v_first_question,'A',5000,v_first_answer_key
  );
  if (v_replay ->> 'idempotent_replay')::boolean is not true
     or (v_replay ->> 'score')::integer <> 500
     or (v_replay ->> 'correct_count')::integer <> 5
     or v_replay ->> 'session_status' <> 'completed' then
    raise exception 'Completed solo-session retry lost its final totals: %',v_replay;
  end if;

  -- A timeout cannot be submitted early.
  v_timeout_payload := public.start_solo_quiz(
    'culture',1,gen_random_uuid()
  );
  v_timeout_session_id := (v_timeout_payload ->> 'session_id')::uuid;
  select question_id into v_timeout_question_id
  from maydan_private.quiz_session_questions
  where session_id=v_timeout_session_id and position=1;

  update maydan_private.quiz_session_questions
  set activated_at=null
  where session_id=v_timeout_session_id and position=1;

  begin
    perform public.submit_solo_quiz_answer(
      v_timeout_session_id,
      v_timeout_question_id,
      'A',
      1000,
      gen_random_uuid()
    );
    raise exception 'An answer was accepted before the question activation timestamp existed';
  exception
    when sqlstate '55000' then
      null;
  end;

  update maydan_private.quiz_session_questions
  set activated_at=clock_timestamp()
  where session_id=v_timeout_session_id and position=1;

  begin
    perform public.submit_solo_quiz_answer(
      v_timeout_session_id,
      v_timeout_question_id,
      '__timeout__',
      20000,
      v_timeout_answer_key
    );
    raise exception 'Solo question timeout was unexpectedly accepted early';
  exception
    when sqlstate '55000' then
      null;
  end;

  -- Even a correct option submitted after the deadline is worth zero points.
  update maydan_private.quiz_session_questions
  set activated_at=clock_timestamp()-interval '30 seconds'
  where session_id=v_timeout_session_id and position=1;

  v_answer := public.submit_solo_quiz_answer(
    v_timeout_session_id,
    v_timeout_question_id,
    'A',
    1000,
    v_timeout_answer_key
  );
  if (v_answer ->> 'is_correct')::boolean is not false
     or (v_answer ->> 'points_earned')::integer <> 0
     or (v_answer ->> 'timed_out')::boolean is not true
     or v_answer ->> 'session_status' <> 'completed' then
    raise exception 'Expired solo answer was not closed without points: %',v_answer;
  end if;

  v_replay := public.submit_solo_quiz_answer(
    v_timeout_session_id,
    v_timeout_question_id,
    'A',
    1000,
    v_timeout_answer_key
  );
  if (v_replay ->> 'idempotent_replay')::boolean is not true
     or (v_replay ->> 'timed_out')::boolean is not true
     or (v_replay ->> 'points_earned')::integer <> 0 then
    raise exception 'Timed-out answer retry changed its result: %',v_replay;
  end if;

  select total_quizzes,total_answers,correct_answers
  into v_count,v_score,v_correct
  from public.quiz_player_stats
  where user_id=v_user;
  if v_count <> 2 or v_score <> 6 or v_correct <> 5 then
    raise exception 'Timeout changed player aggregate stats unexpectedly: %, %, %',
      v_count,v_score,v_correct;
  end if;

  raise notice 'Maydan solo quiz smoke tests passed for sessions % and %',
    v_session_id,v_timeout_session_id;
end
$$;

rollback;
