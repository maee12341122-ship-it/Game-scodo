-- Make solo quiz timing server-authoritative and make response retries complete.
alter table maydan_private.quiz_session_questions
  add column if not exists activated_at timestamptz not null default now();

create or replace function maydan_private.submit_solo_quiz_answer(
  p_session_id uuid,
  p_question_id uuid,
  p_option_key text,
  p_elapsed_ms integer,
  p_idempotency_key uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_session public.quiz_sessions%rowtype;
  v_question public.quiz_questions%rowtype;
  v_correct_key text;
  v_explanation_ar text;
  v_explanation_en text;
  v_correct boolean;
  v_points integer;
  v_existing public.quiz_answers%rowtype;
  v_new_status text;
  v_new_score integer;
  v_new_correct integer;
  v_replay_explanation text;
  v_elapsed_authoritative integer;
  v_question_activated_at timestamptz;
  v_timed_out boolean := false;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_idempotency_key is null or p_session_id is null or p_question_id is null
     or p_option_key is null or trim(p_option_key)='' then
    raise exception 'required_argument_missing' using errcode='22023';
  end if;
  if p_elapsed_ms is null or p_elapsed_ms not between 0 and 120000 then
    raise exception 'invalid_elapsed_time' using errcode='22023';
  end if;

  select * into v_existing
  from public.quiz_answers a
  where a.user_id=v_user_id and a.idempotency_key=p_idempotency_key;
  if found then
    if v_existing.session_id is distinct from p_session_id
       or v_existing.question_id is distinct from p_question_id
       or v_existing.selected_option_key is distinct from p_option_key then
      raise exception 'idempotency_key_conflict' using errcode='22023';
    end if;
    select s.* into v_session
    from public.quiz_sessions s
    where s.session_id=v_existing.session_id
      and s.user_id=v_user_id;

    select coalesce(nullif(k.explanation_ar,''),q.explanation_ar)
    into v_replay_explanation
    from public.quiz_questions q
    left join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
    where q.question_id=v_existing.question_id;

    return jsonb_build_object(
      'is_correct',v_existing.is_correct,
      'correct_option_key',v_existing.correct_option_key,
      'points_earned',v_existing.points_earned,
      'score',v_session.score,
      'correct_count',v_session.correct_count,
      'session_status',v_session.status,
      'explanation_ar',v_replay_explanation,
      'timed_out',v_existing.elapsed_ms >= 20000
        or v_existing.selected_option_key='__timeout__',
      'idempotent_replay',true
    );
  end if;

  select * into v_session
  from public.quiz_sessions s
  where s.session_id=p_session_id and s.user_id=v_user_id
  for update;
  if not found then
    raise exception 'quiz_session_not_found' using errcode='P0002';
  end if;
  if v_session.status <> 'in_progress' then
    raise exception 'quiz_session_not_active' using errcode='55000';
  end if;

  select q.* into v_question
  from maydan_private.quiz_session_questions sq
  join public.quiz_questions q on q.question_id=sq.question_id
  where sq.session_id=p_session_id
    and sq.question_id=p_question_id
    and sq.position=v_session.current_question_number
    and not sq.is_answered
    and q.content_status='published';
  if not found then
    select * into v_existing
    from public.quiz_answers a
    where a.session_id=p_session_id and a.question_id=p_question_id;
    if found then
      select s.* into v_session
      from public.quiz_sessions s
      where s.session_id=v_existing.session_id
        and s.user_id=v_user_id;

      select coalesce(nullif(k.explanation_ar,''),q.explanation_ar)
      into v_replay_explanation
      from public.quiz_questions q
      left join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
      where q.question_id=v_existing.question_id;

      return jsonb_build_object(
        'is_correct',v_existing.is_correct,
        'correct_option_key',v_existing.correct_option_key,
        'points_earned',v_existing.points_earned,
        'score',v_session.score,
        'correct_count',v_session.correct_count,
        'session_status',v_session.status,
        'explanation_ar',v_replay_explanation,
        'idempotent_replay',true
      );
    end if;
    raise exception 'question_not_current' using errcode='42501';
  end if;

  select sq.activated_at into v_question_activated_at
  from maydan_private.quiz_session_questions sq
  where sq.session_id=p_session_id and sq.question_id=p_question_id;

  v_elapsed_authoritative := greatest(
    0,
    ceil(extract(epoch from (clock_timestamp()-v_question_activated_at))*1000)::integer
  );

  if p_option_key = '__timeout__' and v_elapsed_authoritative < 20000 then
    raise exception 'question_timeout_not_reached' using errcode='55000';
  end if;

  v_timed_out := v_elapsed_authoritative >= 20000
    or p_option_key='__timeout__';

  if p_option_key <> '__timeout__' and not exists (
    select 1 from jsonb_array_elements(v_question.options) option_item
    where option_item ->> 'key' = p_option_key
  ) then
    raise exception 'invalid_option_key' using errcode='22023';
  end if;

  select k.correct_option_key,k.explanation_ar,k.explanation_en
  into v_correct_key,v_explanation_ar,v_explanation_en
  from maydan_private.quiz_answer_keys k
  where k.question_id=p_question_id;
  if not found then
    raise exception 'answer_key_unavailable' using errcode='P0002';
  end if;

  v_correct := not v_timed_out and p_option_key=v_correct_key;
  v_points := case when v_correct then 100 else 0 end;

  insert into public.quiz_answers(
    session_id,user_id,question_id,selected_option_key,correct_option_key,
    is_correct,points_earned,elapsed_ms,idempotency_key
  ) values (
    p_session_id,v_user_id,p_question_id,p_option_key,v_correct_key,
    v_correct,v_points,v_elapsed_authoritative,p_idempotency_key
  );

  update maydan_private.quiz_session_questions
  set is_answered=true
  where session_id=p_session_id and question_id=p_question_id;

  update maydan_private.quiz_session_questions
  set activated_at=clock_timestamp()
  where session_id=p_session_id
    and position=v_session.current_question_number+1;

  v_new_score := v_session.score + v_points;
  v_new_correct := v_session.correct_count + case when v_correct then 1 else 0 end;
  v_new_status := case
    when v_session.current_question_number >= v_session.question_count
      then 'completed'
    else 'in_progress'
  end;

  update public.quiz_sessions
  set score=v_new_score,
      correct_count=v_new_correct,
      current_question_number=current_question_number+1,
      status=v_new_status,
      completed_at=case when v_new_status='completed' then now() else null end
  where session_id=p_session_id;

  if v_new_status='completed' then
    insert into public.quiz_player_stats(
      user_id,total_xp,total_quizzes,total_answers,correct_answers
    ) values (
      v_user_id,v_new_score,1,v_session.question_count,v_new_correct
    )
    on conflict(user_id) do update set
      total_xp=public.quiz_player_stats.total_xp+excluded.total_xp,
      total_quizzes=public.quiz_player_stats.total_quizzes+1,
      total_answers=public.quiz_player_stats.total_answers+excluded.total_answers,
      correct_answers=public.quiz_player_stats.correct_answers+excluded.correct_answers,
      updated_at=now();
  end if;

  return jsonb_build_object(
    'is_correct',v_correct,
    'correct_option_key',v_correct_key,
    'explanation_ar',v_explanation_ar,
    'explanation_en',v_explanation_en,
    'points_earned',v_points,
    'score',v_new_score,
    'correct_count',v_new_correct,
    'session_status',v_new_status,
    'timed_out',v_timed_out,
    'idempotent_replay',false
  );
end;
$$;


revoke all on function maydan_private.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)
  from public,anon,authenticated;
grant execute on function maydan_private.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)
  to postgres;
