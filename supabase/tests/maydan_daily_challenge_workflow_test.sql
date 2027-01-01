-- Fixed daily challenge consistency, resume, scoring and one-time reward test.
-- Run only after Maydan migrations on an isolated development database.
begin;

do $$
declare
  v_user_one uuid := gen_random_uuid();
  v_user_two uuid := gen_random_uuid();
  v_today date := (timezone('UTC',clock_timestamp()))::date;
  v_source uuid;
  v_question uuid;
  v_code text;
  v_first jsonb;
  v_second jsonb;
  v_resume jsonb;
  v_answer jsonb;
  v_session_one uuid;
  v_session_two uuid;
  v_questions_one uuid[];
  v_questions_two uuid[];
  v_question_id uuid;
  v_option_key text;
  v_idempotency uuid;
  v_entry_score integer;
  v_entry_completed timestamptz;
  v_xp bigint;
  v_total_quizzes integer;
  v_rank bigint;
  v_count integer;
  v_options jsonb := jsonb_build_array(
    jsonb_build_object('key','A','label','الإجابة الصحيحة'),
    jsonb_build_object('key','B','label','خيار آخر'),
    jsonb_build_object('key','C','label','خيار ثالث'),
    jsonb_build_object('key','D','label','خيار رابع')
  );
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
    (v_user_one,'authenticated','authenticated',
      'maydan-daily-one-' || replace(v_user_one::text,'-','') || '@example.invalid',
      'test-only',now(),
      jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Daily Player One'),now(),now()),
    (v_user_two,'authenticated','authenticated',
      'maydan-daily-two-' || replace(v_user_two::text,'-','') || '@example.invalid',
      'test-only',now(),
      jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Daily Player Two'),now(),now());

  if not exists (
    select 1 from public.quiz_player_profiles p where p.user_id=v_user_one
  ) or not exists (
    select 1 from public.quiz_player_stats s where s.user_id=v_user_one
  ) then
    raise exception 'Auth provisioning did not create the daily test player's profile and stats';
  end if;

  insert into public.quiz_question_sources(
    source_title,source_url,publisher,accessed_at
  ) values (
    'Maydan daily challenge automated fixture',
    'https://example.invalid/maydan-daily-challenge-fixture',
    'Automated test only',
    now()
  ) returning source_id into v_source;

  for i in 1..5 loop
    v_question := gen_random_uuid();
    v_code := 'daily_fixture_' || replace(v_question::text,'-','');
    insert into public.quiz_questions(
      question_id,question_code,category_id,question_ar,options,
      difficulty,explanation_ar,source_id,source_label,language_code,
      content_status,content_version,created_by,reviewed_by,reviewed_at,published_at
    ) values (
      v_question,v_code,
      case when i % 2 = 0 then 'sports' else 'culture' end,
      'سؤال يومي ثابت رقم ' || i || '؟',
      v_options,1,'الخيار الأول هو الإجابة الصحيحة لهذا الاختبار.',
      v_source,'Maydan daily challenge automated fixture','ar',
      'published',1,v_user_one,v_user_two,now(),now()
    );
    insert into maydan_private.quiz_answer_keys(
      question_id,correct_option_key,explanation_ar
    ) values (
      v_question,'A','شرح الإجابة الصحيحة في الاختبار اليومي.'
    );
  end loop;

  insert into public.quiz_daily_challenges(
    challenge_date,category_id,question_count,reward_xp,is_published
  ) values (
    v_today,'mixed',5,50,true
  )
  on conflict(challenge_date) do update set
    category_id='mixed',
    question_count=5,
    reward_xp=50,
    is_published=true;

  perform set_config('request.jwt.claim.sub',v_user_one::text,true);
  v_first := public.start_daily_quiz();
  v_session_one := (v_first ->> 'session_id')::uuid;

  if v_session_one is null
     or (v_first ->> 'question_count')::integer <> 5
     or jsonb_array_length(v_first -> 'questions') <> 5
     or (v_first ->> 'current_question_number')::integer <> 1
     or (v_first ->> 'is_completed')::boolean is true then
    raise exception 'First daily attempt did not return five questions in progress: %',v_first;
  end if;

  if exists (
    select 1
    from jsonb_array_elements(v_first -> 'questions') as items(item)
    where item ? 'correct_option_key'
       or item ? 'correct_answer'
       or item ? 'answer_key'
  ) then
    raise exception 'Daily challenge question payload exposed an answer key';
  end if;

  select array_agg(a.question_id order by a.position)
  into v_questions_one
  from maydan_private.quiz_daily_question_assignments a
  where a.challenge_date=v_today;

  if cardinality(v_questions_one) <> 5 then
    raise exception 'Daily challenge did not assign exactly five shared questions';
  end if;

  -- The other player must receive the same fixed daily pack.
  perform set_config('request.jwt.claim.sub',v_user_two::text,true);
  v_second := public.start_daily_quiz();
  v_session_two := (v_second ->> 'session_id')::uuid;

  select array_agg(a.question_id order by a.position)
  into v_questions_two
  from maydan_private.quiz_daily_question_assignments a
  where a.challenge_date=v_today;

  if v_questions_two is distinct from v_questions_one then
    raise exception 'The daily question pack changed between players';
  end if;
  if v_session_two is null or v_session_two=v_session_one then
    raise exception 'Each player should have a distinct session over the same daily question pack';
  end if;

  -- Reopening the challenge returns the same existing session for this user.
  perform set_config('request.jwt.claim.sub',v_user_one::text,true);
  v_resume := public.start_daily_quiz();
  if (v_resume ->> 'session_id')::uuid <> v_session_one then
    raise exception 'Daily challenge created a second attempt for the same player';
  end if;

  -- Complete the first player's daily session using server-only answer keys.
  for i in 1..5 loop
    select sq.question_id,k.correct_option_key
    into v_question_id,v_option_key
    from maydan_private.quiz_session_questions sq
    join maydan_private.quiz_answer_keys k on k.question_id=sq.question_id
    where sq.session_id=v_session_one
      and sq.position=i;

    if v_question_id is null or v_option_key is null then
      raise exception 'Daily session lost its fixed question or private answer key at position %',i;
    end if;

    v_idempotency := gen_random_uuid();
    v_answer := public.submit_solo_quiz_answer(
      v_session_one,v_question_id,v_option_key,5000,v_idempotency
    );
    if (v_answer ->> 'is_correct')::boolean is not true
       or (v_answer ->> 'points_earned')::integer <> 100 then
      raise exception 'Daily answer was not validated by the server at position %: %',i,v_answer;
    end if;
  end loop;

  select score,completed_at into v_entry_score,v_entry_completed
  from public.quiz_daily_entries
  where challenge_date=v_today and user_id=v_user_one;

  if v_entry_completed is null or v_entry_score <> 550 then
    raise exception 'Daily result should include 500 quiz points plus one 50 XP reward; got score %, completed %',
      v_entry_score,v_entry_completed;
  end if;

  select total_xp,total_quizzes into v_xp,v_total_quizzes
  from public.quiz_player_stats
  where user_id=v_user_one;

  if v_xp <> 550 or v_total_quizzes <> 1 then
    raise exception 'Daily XP was not credited once with the quiz totals: XP %, quizzes %',
      v_xp,v_total_quizzes;
  end if;

  -- A repeated daily start and retry must not pay the 50 XP bonus again.
  v_resume := public.start_daily_quiz();
  select total_xp into v_xp
  from public.quiz_player_stats
  where user_id=v_user_one;

  if (v_resume ->> 'session_id')::uuid <> v_session_one
     or (v_resume ->> 'is_completed')::boolean is not true
     or v_xp <> 550 then
    raise exception 'Daily completion replay changed the session or paid the reward twice: % XP %',
      v_resume,v_xp;
  end if;

  select rank_position into v_rank
  from public.get_daily_challenge_leaderboard(v_today,50)
  where username=(
    select p.username
    from public.quiz_player_profiles p
    where p.user_id=v_user_one
  );

  if v_rank is null then
    raise exception 'Completed public daily player is missing from the daily leaderboard';
  end if;

  select count(*) into v_count
  from public.quiz_daily_entries
  where challenge_date=v_today
    and user_id in (v_user_one,v_user_two);

  if v_count <> 2 then
    raise exception 'Expected one daily entry per user; got %',v_count;
  end if;

  raise notice 'Maydan daily challenge smoke test passed for %',v_today;
end
$$;

rollback;
