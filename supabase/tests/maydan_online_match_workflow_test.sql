-- Server-authoritative online room match integration test.
-- Run only after all Maydan migrations on a dedicated development database.
begin;

do $$
declare
  v_host uuid := gen_random_uuid();
  v_guest uuid := gen_random_uuid();
  v_room_id uuid;
  v_room_code text;
  v_timeout_room_id uuid;
  v_timeout_room_code text;
  v_expiry jsonb;
  v_timed_out_count integer;
  v_source uuid;
  v_question uuid;
  v_payload jsonb;
  v_state jsonb;
  v_current jsonb;
  v_answer jsonb;
  v_replay jsonb;
  v_question_id uuid;
  v_idempotency uuid;
  v_host_score integer;
  v_guest_score integer;
  v_status text;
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
    (v_host,'authenticated','authenticated',
      'maydan-match-host-' || replace(v_host::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Match Host'),now(),now()),
    (v_guest,'authenticated','authenticated',
      'maydan-match-guest-' || replace(v_guest::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Match Guest'),now(),now());

  insert into public.quiz_question_sources(
    source_title,source_url,publisher,accessed_at
  ) values(
    'Maydan online match test fixture',
    'https://example.invalid/maydan-online-match-test',
    'Automated test only',
    now()
  ) returning source_id into v_source;

  for i in 1..5 loop
    v_question := gen_random_uuid();
    insert into public.quiz_questions(
      question_id,question_code,category_id,question_ar,options,difficulty,
      explanation_ar,source_id,source_label,content_status,created_by,
      reviewed_by,reviewed_at,published_at
    ) values(
      v_question,
      'room_match_' || replace(v_question::text,'-',''),
      'culture',
      'سؤال تحدي متصل رقم ' || i || '؟',
      v_options,
      1,
      'الخيار الأول هو الإجابة الصحيحة للاختبار.',
      v_source,
      'Maydan online match test fixture',
      'published',
      v_host,
      v_guest,
      now(),
      now()
    );
    insert into maydan_private.quiz_answer_keys(
      question_id,correct_option_key,explanation_ar
    ) values(
      v_question,
      'A',
      'تفسير الإجابة الصحيحة في اختبار الغرف.'
    );
  end loop;

  perform set_config('request.jwt.claim.sub',v_host::text,true);
  v_payload := public.create_quiz_room('duel','اختبار مباراة متصلة');
  v_room_id := (v_payload ->> 'room_id')::uuid;
  v_room_code := v_payload ->> 'room_code';

  perform set_config('request.jwt.claim.sub',v_guest::text,true);
  perform public.join_quiz_room(v_room_code);

  perform set_config('request.jwt.claim.sub',v_host::text,true);
  v_payload := public.start_quiz_room(v_room_id,5);
  if v_payload ->> 'status' <> 'in_progress'
     or (v_payload ->> 'total_rounds')::integer <> 5 then
    raise exception 'Online match did not start with five rounds: %',v_payload;
  end if;

  for i in 1..5 loop
    v_state := public.get_quiz_room_state(v_room_id);
    v_current := v_state -> 'current_question';
    if v_current is null or v_current = 'null'::jsonb then
      raise exception 'Current question missing for round %: %',i,v_state;
    end if;
    if v_current ? 'correct_option_key'
       or v_current ? 'correct_answer'
       or v_current ? 'answer_key' then
      raise exception 'Server exposed the answer key before submission: %',v_current;
    end if;

    v_question_id := (v_current ->> 'question_id')::uuid;
    v_idempotency := gen_random_uuid();

    v_answer := public.submit_quiz_room_answer(
      v_room_id,'A',10000,v_idempotency
    );
    if (v_answer ->> 'is_correct')::boolean is not true
       or (v_answer ->> 'points_earned')::integer <= 0 then
      raise exception 'Host answer did not receive verified points: %',v_answer;
    end if;
    if (v_answer ->> 'round_completed')::boolean is not false then
      raise exception 'Round completed before every player answered: %',v_answer;
    end if;

    v_replay := public.submit_quiz_room_answer(
      v_room_id,'A',10000,v_idempotency
    );
    if (v_replay ->> 'idempotent_replay')::boolean is not true then
      raise exception 'Repeated answer was not idempotent: %',v_replay;
    end if;

    begin
      perform public.submit_quiz_room_answer(
        v_room_id,'B',10000,gen_random_uuid()
      );
      raise exception 'Player submitted a second answer in the same round';
    exception
      when sqlstate '55000' then
        null;
    end;

    perform set_config('request.jwt.claim.sub',v_guest::text,true);
    v_state := public.get_quiz_room_state(v_room_id);
    if v_state -> 'current_question' ->> 'question_id' <> v_question_id::text then
      raise exception 'The second player received a different question in round %',i;
    end if;

    v_answer := public.submit_quiz_room_answer(
      v_room_id,'A',12000,gen_random_uuid()
    );
    if (v_answer ->> 'is_correct')::boolean is not true
       or (v_answer ->> 'round_completed')::boolean is not true then
      raise exception 'Second answer did not complete the round: %',v_answer;
    end if;

    perform set_config('request.jwt.claim.sub',v_host::text,true);
  end loop;

  v_state := public.get_quiz_room_state(v_room_id);
  v_status := v_state -> 'room' ->> 'status';
  if v_status <> 'completed' then
    raise exception 'Match did not complete after five rounds: %',v_state;
  end if;
  if v_state -> 'current_question' is not null
     and v_state -> 'current_question' <> 'null'::jsonb then
    raise exception 'Completed match unexpectedly returned an active question';
  end if;

  select score into v_host_score
  from public.quiz_room_members
  where room_id=v_room_id and user_id=v_host;

  select score into v_guest_score
  from public.quiz_room_members
  where room_id=v_room_id and user_id=v_guest;

  if v_host_score <> 1500 or v_guest_score <> 1500 then
    raise exception 'Expected equal verified scores of 1500; host %, guest %',
      v_host_score,v_guest_score;
  end if;

  -- A delayed retry after the match is completed must return the previous result.
  v_replay := public.submit_quiz_room_answer(
    v_room_id,'A',10000,v_idempotency
  );
  if (v_replay ->> 'idempotent_replay')::boolean is not true then
    raise exception 'Completed-match answer retry was not idempotent: %',v_replay;
  end if;

  -- A second game checks server-enforced round timeout and automatic advancement.
  perform set_config('request.jwt.claim.sub',v_host::text,true);
  v_payload := public.create_quiz_room('duel','اختبار انتهاء وقت الجولة');
  v_timeout_room_id := (v_payload ->> 'room_id')::uuid;
  v_timeout_room_code := v_payload ->> 'room_code';

  perform set_config('request.jwt.claim.sub',v_guest::text,true);
  perform public.join_quiz_room(v_timeout_room_code);

  perform set_config('request.jwt.claim.sub',v_host::text,true);
  perform public.start_quiz_room(v_timeout_room_id,5);

  update maydan_private.quiz_room_rounds
  set activated_at=now()-interval '90 seconds'
  where room_id=v_timeout_room_id
    and round_number=1
    and status='active';

  v_expiry := public.expire_quiz_room_round(v_timeout_room_id);
  if (v_expiry ->> 'expired')::boolean is not true
     or (v_expiry ->> 'timed_out_players')::integer <> 2
     or (v_expiry ->> 'next_round_number')::integer <> 2 then
    raise exception 'Expired round did not time out two players and advance: %',v_expiry;
  end if;

  select count(*) into v_timed_out_count
  from public.quiz_room_answers a
  where a.room_id=v_timeout_room_id
    and a.round_number=1
    and a.selected_option_key='__timeout__'
    and not a.is_correct
    and a.points_earned=0;

  if v_timed_out_count <> 2 then
    raise exception 'Expected two zero-point timeout records, received %',v_timed_out_count;
  end if;

  v_state := public.get_quiz_room_state(v_timeout_room_id);
  if (v_state -> 'current_question' ->> 'round_number')::integer <> 2 then
    raise exception 'Timed-out match did not activate round two: %',v_state;
  end if;

  raise notice 'Maydan online match and timeout smoke tests passed for rooms % and %',
    v_room_id,v_timeout_room_id;
end
$$;

rollback;
