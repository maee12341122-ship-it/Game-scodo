-- Maydan follow-up hardening: helper grants, pre-existing accounts, answer-key coverage.
grant usage on schema maydan_private to anon, authenticated;
grant execute on function maydan_private.is_admin() to anon, authenticated;
grant execute on function maydan_private.is_room_member(uuid) to authenticated;

insert into public.quiz_player_profiles(user_id,username,display_name)
select
  u.id,
  'player_' || substr(replace(u.id::text,'-',''),1,12),
  left(coalesce(nullif(trim(u.raw_user_meta_data ->> 'display_name'),''),'لاعب ميدان'),24)
from auth.users u
on conflict(user_id) do nothing;

insert into public.quiz_player_stats(user_id)
select u.id from auth.users u
on conflict(user_id) do nothing;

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

  return jsonb_build_object(
    'session_id',v_session_id,
    'question_count',jsonb_array_length(v_questions),
    'questions',v_questions
  );
end;
$$;

revoke all on function maydan_private.is_admin() from public;
revoke all on function maydan_private.is_room_member(uuid) from public;
revoke all on function maydan_private.start_solo_quiz(text,integer,uuid)
  from public,anon,authenticated;
grant execute on function maydan_private.start_solo_quiz(text,integer,uuid)
  to postgres;
