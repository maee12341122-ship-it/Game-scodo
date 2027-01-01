-- Start a solo quiz deadline only when its question becomes current.
alter table maydan_private.quiz_session_questions
  alter column activated_at drop default;

alter table maydan_private.quiz_session_questions
  alter column activated_at drop not null;

update maydan_private.quiz_session_questions sq
set activated_at = case
  when sq.position=s.current_question_number
       and s.status='in_progress'
    then coalesce(sq.activated_at,clock_timestamp())
  else null
end
from public.quiz_sessions s
where s.session_id=sq.session_id;

create or replace function maydan_private.start_solo_quiz(
  p_category_id text,
  p_question_count integer,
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
  v_session_id uuid;
  v_available integer;
  v_assigned integer;
  v_questions jsonb;
  v_answers jsonb;
  v_server_now timestamptz;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_question_count is null or p_question_count not between 1 and 20 then
    raise exception 'invalid_question_count' using errcode='22023';
  end if;
  if p_idempotency_key is null then
    raise exception 'idempotency_key_required' using errcode='22023';
  end if;
  if not exists (
    select 1 from public.quiz_categories c
    where c.category_id=p_category_id and c.is_active
  ) then
    raise exception 'category_unavailable' using errcode='P0002';
  end if;

  select * into v_session
  from public.quiz_sessions s
  where s.user_id=v_user_id and s.idempotency_key=p_idempotency_key;

  if found then
    if v_session.category_id <> p_category_id
       or v_session.question_count <> p_question_count then
      raise exception 'idempotency_key_conflict' using errcode='22023';
    end if;
    v_session_id := v_session.session_id;
    if v_session.status='in_progress' then
      update maydan_private.quiz_session_questions
      set activated_at=coalesce(activated_at,clock_timestamp())
      where session_id=v_session_id
        and position=v_session.current_question_number
        and not is_answered;
    end if;
  else
    select count(*) into v_available
    from public.quiz_questions q
    join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
    where (p_category_id='mixed' or q.category_id=p_category_id)
      and q.content_status='published';

    if v_available < p_question_count then
      raise exception 'not_enough_published_questions_with_answer_keys'
        using errcode='P0002';
    end if;

    insert into public.quiz_sessions(
      user_id,category_id,mode,status,question_count,idempotency_key
    ) values(
      v_user_id,p_category_id,'solo','in_progress',p_question_count,p_idempotency_key
    ) returning session_id into v_session_id;

    with picked_questions as materialized (
      select q.question_id
      from public.quiz_questions q
      join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
      where (p_category_id='mixed' or q.category_id=p_category_id)
        and q.content_status='published'
      order by random()
      limit p_question_count
    ),
    ordered_questions as (
      select
        question_id,
        row_number() over(order by random())::smallint as position
      from picked_questions
    )
    insert into maydan_private.quiz_session_questions(
      session_id,question_id,position
    )
    select
      v_session_id,
      question_id,
      position
    from ordered_questions;

    get diagnostics v_assigned = row_count;
    if v_assigned <> p_question_count then
      raise exception 'question_assignment_failed' using errcode='40001';
    end if;

    update maydan_private.quiz_session_questions
    set activated_at = case
      when position=1 then clock_timestamp()
      else null
    end
    where session_id=v_session_id;
  end if;

  select * into v_session
  from public.quiz_sessions s
  where s.session_id=v_session_id
    and s.user_id=v_user_id;
  if not found then
    raise exception 'quiz_session_not_found' using errcode='P0002';
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'question_id',q.question_id,
      'position',sq.position,
      'question_ar',q.question_ar,
      'question_en',q.question_en,
      'options',q.options,
      'difficulty',q.difficulty,
      'activated_at',sq.activated_at
    ) order by sq.position
  ),'[]'::jsonb)
  into v_questions
  from maydan_private.quiz_session_questions sq
  join public.quiz_questions q on q.question_id=sq.question_id
  where sq.session_id=v_session_id;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'position',sq.position,
      'selected_option_key',a.selected_option_key,
      'correct_option_key',a.correct_option_key,
      'is_correct',a.is_correct,
      'points_earned',a.points_earned,
      'elapsed_ms',a.elapsed_ms,
      'explanation_ar',coalesce(nullif(k.explanation_ar,''),q.explanation_ar)
    ) order by sq.position
  ),'[]'::jsonb)
  into v_answers
  from public.quiz_answers a
  join maydan_private.quiz_session_questions sq
    on sq.session_id=a.session_id and sq.question_id=a.question_id
  join public.quiz_questions q on q.question_id=a.question_id
  left join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
  where a.session_id=v_session_id
    and a.user_id=v_user_id;

  v_server_now := clock_timestamp();

  return jsonb_build_object(
    'session_id',v_session_id,
    'question_count',jsonb_array_length(v_questions),
    'questions',v_questions,
    'answers',v_answers,
    'current_question_number',v_session.current_question_number,
    'score',v_session.score,
    'correct_count',v_session.correct_count,
    'session_status',v_session.status,
    'is_completed',v_session.status='completed',
    'reward_xp',0,
    'server_now',v_server_now
  );
end;
$$;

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
  v_next_question_activated_at timestamptz;
  v_server_now timestamptz;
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

    v_server_now := clock_timestamp();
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
      'next_question_activated_at',(
        select next_question.activated_at
        from maydan_private.quiz_session_questions next_question
        where next_question.session_id=v_existing.session_id
          and next_question.position=v_session.current_question_number
      ),
      'server_now',v_server_now,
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

      v_server_now := clock_timestamp();
      v_server_now := clock_timestamp();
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
        'next_question_activated_at',(
          select next_question.activated_at
          from maydan_private.quiz_session_questions next_question
          where next_question.session_id=v_existing.session_id
            and next_question.position=v_session.current_question_number
        ),
        'server_now',v_server_now,
        'idempotent_replay',true
      );
    end if;
    raise exception 'question_not_current' using errcode='42501';
  end if;

  select sq.activated_at into v_question_activated_at
  from maydan_private.quiz_session_questions sq
  where sq.session_id=p_session_id and sq.question_id=p_question_id;

  if v_question_activated_at is null then
    raise exception 'question_not_activated' using errcode='55000';
  end if;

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

  select sq.activated_at into v_next_question_activated_at
  from maydan_private.quiz_session_questions sq
  where sq.session_id=p_session_id
    and sq.position=v_session.current_question_number+1;

  v_server_now := clock_timestamp();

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

  select next_question.activated_at
  into v_next_question_activated_at
  from maydan_private.quiz_session_questions next_question
  where next_question.session_id=p_session_id
    and next_question.position=v_session.current_question_number+1;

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
    'next_question_activated_at',v_next_question_activated_at,
    'server_now',v_server_now,
    'idempotent_replay',false
  );
end;
$$;

revoke all on function maydan_private.start_solo_quiz(text,integer,uuid)
  from public,anon,authenticated;
grant execute on function maydan_private.start_solo_quiz(text,integer,uuid)
  to postgres;
revoke all on function maydan_private.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)
  from public,anon,authenticated;
grant execute on function maydan_private.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)
  to postgres;
