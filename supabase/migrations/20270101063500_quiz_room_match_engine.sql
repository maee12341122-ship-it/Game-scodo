-- Server-authoritative online room match engine.
-- This migration is additive and must be tested on an isolated Maydan development database.

alter table public.quiz_rooms
  add column if not exists current_round_number smallint not null default 0;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname='quiz_rooms_current_round_number_check'
      and conrelid='public.quiz_rooms'::regclass
  ) then
    alter table public.quiz_rooms
      add constraint quiz_rooms_current_round_number_check
      check (current_round_number between 0 and 100);
  end if;
end
$$;

create or replace function public.get_quiz_room_state(p_room_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room public.quiz_rooms%rowtype;
  v_room_json jsonb;
  v_members jsonb;
  v_current_question jsonb;
  v_my_answer jsonb;
  v_answered integer := 0;
  v_total integer := 0;
  v_total_rounds integer := 0;
  v_team_scores jsonb;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_room_id is null then
    raise exception 'room_id_required' using errcode='22023';
  end if;

  select * into v_room
  from public.quiz_rooms r
  where r.room_id=p_room_id;
  if not found then
    raise exception 'room_unavailable' using errcode='P0002';
  end if;
  if not exists (
    select 1 from public.quiz_room_members m
    where m.room_id=p_room_id and m.user_id=v_user
  ) then
    raise exception 'not_room_member' using errcode='42501';
  end if;

  v_room_json := jsonb_build_object(
    'room_id',v_room.room_id,
    'room_code',v_room.room_code,
    'title',v_room.title,
    'mode',v_room.mode,
    'status',v_room.status,
    'max_players',v_room.max_players,
    'host_user_id',v_room.host_user_id,
    'current_round_number',v_room.current_round_number,
    'started_at',v_room.started_at,
    'completed_at',v_room.completed_at
  );

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'user_id',m.user_id,
      'display_name',m.display_name,
      'team_number',m.team_number,
      'score',m.score,
      'is_host',m.is_host,
      'joined_at',m.joined_at
    ) order by m.joined_at,m.user_id
  ),'[]'::jsonb)
  into v_members
  from public.quiz_room_members m
  where m.room_id=p_room_id;

  select count(*) into v_total
  from public.quiz_room_members m
  where m.room_id=p_room_id;

  select count(*) into v_total_rounds
  from maydan_private.quiz_room_rounds r
  where r.room_id=p_room_id;

  if v_room.status='in_progress' and v_room.current_round_number > 0 then
    select jsonb_build_object(
      'question_id',q.question_id,
      'question_ar',q.question_ar,
      'question_en',q.question_en,
      'options',q.options,
      'difficulty',q.difficulty,
      'round_number',r.round_number,
      'points',r.points,
      'total_rounds',v_total_rounds,
      'activated_at',r.activated_at,
      'deadline_at',r.activated_at + interval '60 seconds'
    )
    into v_current_question
    from maydan_private.quiz_room_rounds r
    join public.quiz_questions q on q.question_id=r.question_id
    where r.room_id=p_room_id
      and r.round_number=v_room.current_round_number
      and r.status='active'
      and q.content_status='published';

    select count(*) into v_answered
    from public.quiz_room_answers a
    where a.room_id=p_room_id
      and a.round_number=v_room.current_round_number;

    select jsonb_build_object(
      'selected_option_key',a.selected_option_key,
      'is_correct',a.is_correct,
      'points_earned',a.points_earned,
      'answered_at',a.answered_at,
      'correct_option_key',k.correct_option_key,
      'explanation_ar',coalesce(nullif(k.explanation_ar,''),q.explanation_ar),
      'explanation_en',coalesce(nullif(k.explanation_en,''),q.explanation_en)
    )
    into v_my_answer
    from public.quiz_room_answers a
    join maydan_private.quiz_room_rounds r
      on r.room_id=a.room_id and r.round_number=a.round_number
    join public.quiz_questions q on q.question_id=r.question_id
    join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
    where a.room_id=p_room_id
      and a.round_number=v_room.current_round_number
      and a.user_id=v_user;
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object(
      'team_number',scores.team_number,
      'score',scores.team_score
    ) order by scores.team_number
  ),'[]'::jsonb)
  into v_team_scores
  from (
    select m.team_number,sum(m.score)::bigint as team_score
    from public.quiz_room_members m
    where m.room_id=p_room_id
    group by m.team_number
  ) scores;

  return jsonb_build_object(
    'room',v_room_json,
    'members',v_members,
    'current_question',v_current_question,
    'my_answer',v_my_answer,
    'answered_count',v_answered,
    'total_players',v_total,
    'total_rounds',v_total_rounds,
    'team_scores',v_team_scores
  );
end;
$$;

create or replace function public.start_quiz_room(
  p_room_id uuid,
  p_round_count integer default 10
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room public.quiz_rooms%rowtype;
  v_members integer;
  v_available integer;
  v_inserted integer;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_room_id is null then
    raise exception 'room_id_required' using errcode='22023';
  end if;
  if p_round_count is null or p_round_count not between 5 and 30 then
    raise exception 'invalid_round_count' using errcode='22023';
  end if;

  select * into v_room
  from public.quiz_rooms r
  where r.room_id=p_room_id
  for update;
  if not found then
    raise exception 'room_unavailable' using errcode='P0002';
  end if;
  if v_room.host_user_id <> v_user then
    raise exception 'room_host_required' using errcode='42501';
  end if;
  if v_room.status <> 'waiting' then
    raise exception 'room_not_waiting' using errcode='55000';
  end if;

  select count(*) into v_members
  from public.quiz_room_members m
  where m.room_id=p_room_id;
  if v_members < 2 then
    raise exception 'room_needs_two_players' using errcode='55000';
  end if;

  select count(*) into v_available
  from public.quiz_questions q
  join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
  where q.content_status='published';

  if v_available < p_round_count then
    raise exception 'not_enough_published_questions_with_answer_keys'
      using errcode='P0002';
  end if;

  delete from maydan_private.quiz_room_rounds r
  where r.room_id=p_room_id;

  with chosen as (
    select q.question_id
    from public.quiz_questions q
    join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
    where q.content_status='published'
    order by random()
    limit p_round_count
  ),
  numbered as (
    select
      c.question_id,
      row_number() over(order by random())::smallint as round_number
    from chosen c
  )
  insert into maydan_private.quiz_room_rounds(
    room_id,round_number,question_id,points,status
  )
  select
    p_room_id,
    n.round_number,
    n.question_id,
    least(500,100+(((n.round_number-1)%5)*100)),
    case when n.round_number=1 then 'active' else 'pending' end
  from numbered n;

  get diagnostics v_inserted = row_count;
  if v_inserted <> p_round_count then
    raise exception 'room_round_assignment_failed' using errcode='40001';
  end if;

  update public.quiz_room_members
  set score=0
  where room_id=p_room_id;

  update public.quiz_rooms
  set status='in_progress',
      current_round_number=1,
      started_at=now(),
      completed_at=null
  where room_id=p_room_id;

  return jsonb_build_object(
    'room_id',p_room_id,
    'status','in_progress',
    'current_round_number',1,
    'total_rounds',p_round_count
  );
end;
$$;

create or replace function public.submit_quiz_room_answer(
  p_room_id uuid,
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
  v_user uuid := (select auth.uid());
  v_room public.quiz_rooms%rowtype;
  v_round maydan_private.quiz_room_rounds%rowtype;
  v_question public.quiz_questions%rowtype;
  v_correct_key text;
  v_explanation_ar text;
  v_explanation_en text;
  v_correct boolean;
  v_points integer;
  v_existing public.quiz_room_answers%rowtype;
  v_existing_correct_key text;
  v_existing_explanation_ar text;
  v_members integer;
  v_answers integer;
  v_next_round smallint;
  v_new_status text;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_room_id is null or p_idempotency_key is null
     or nullif(trim(coalesce(p_option_key,'')),'') is null then
    raise exception 'required_argument_missing' using errcode='22023';
  end if;
  if p_elapsed_ms is null or p_elapsed_ms not between 0 and 120000 then
    raise exception 'invalid_elapsed_time' using errcode='22023';
  end if;

  select * into v_room
  from public.quiz_rooms r
  where r.room_id=p_room_id
  for update;
  if not found then
    raise exception 'room_unavailable' using errcode='P0002';
  end if;
  if not exists (
    select 1 from public.quiz_room_members m
    where m.room_id=p_room_id and m.user_id=v_user
  ) then
    raise exception 'not_room_member' using errcode='42501';
  end if;

  select * into v_existing
  from public.quiz_room_answers a
  where a.user_id=v_user and a.idempotency_key=p_idempotency_key;

  if found then
    if v_existing.room_id <> p_room_id
       or v_existing.selected_option_key <> p_option_key then
      raise exception 'idempotency_key_conflict' using errcode='22023';
    end if;

    select k.correct_option_key,coalesce(nullif(k.explanation_ar,''),q.explanation_ar)
    into v_existing_correct_key,v_existing_explanation_ar
    from maydan_private.quiz_room_rounds r
    join public.quiz_questions q on q.question_id=r.question_id
    join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
    where r.room_id=v_existing.room_id
      and r.round_number=v_existing.round_number;

    return jsonb_build_object(
      'is_correct',v_existing.is_correct,
      'points_earned',v_existing.points_earned,
      'round_number',v_existing.round_number,
      'correct_option_key',v_existing_correct_key,
      'explanation_ar',v_existing_explanation_ar,
      'idempotent_replay',true
    );
  end if;

  if v_room.status <> 'in_progress' then
    raise exception 'room_not_in_progress' using errcode='55000';
  end if;

  select * into v_round
  from maydan_private.quiz_room_rounds r
  where r.room_id=p_room_id
    and r.round_number=v_room.current_round_number
    and r.status='active'
  for update;
  if not found then
    raise exception 'active_round_not_found' using errcode='P0002';
  end if;
  if now() >= v_round.activated_at + interval '60 seconds' then
    raise exception 'round_expired' using errcode='55000';
  end if;

  if exists (
    select 1 from public.quiz_room_answers a
    where a.room_id=p_room_id
      and a.round_number=v_round.round_number
      and a.user_id=v_user
  ) then
    raise exception 'answer_already_submitted' using errcode='55000';
  end if;

  select * into v_question
  from public.quiz_questions q
  where q.question_id=v_round.question_id
    and q.content_status='published';
  if not found then
    raise exception 'round_question_unavailable' using errcode='P0002';
  end if;

  if not exists (
    select 1 from jsonb_array_elements(v_question.options) option_item
    where option_item ->> 'key'=p_option_key
  ) then
    raise exception 'invalid_option_key' using errcode='22023';
  end if;

  select k.correct_option_key,k.explanation_ar,k.explanation_en
  into v_correct_key,v_explanation_ar,v_explanation_en
  from maydan_private.quiz_answer_keys k
  where k.question_id=v_question.question_id;
  if not found then
    raise exception 'answer_key_unavailable' using errcode='P0002';
  end if;

  v_correct := p_option_key=v_correct_key;
  v_points := case when v_correct then v_round.points else 0 end;

  insert into public.quiz_room_answers(
    room_id,round_number,user_id,selected_option_key,is_correct,
    points_earned,elapsed_ms,idempotency_key
  ) values (
    p_room_id,v_round.round_number,v_user,p_option_key,v_correct,
    v_points,p_elapsed_ms,p_idempotency_key
  );

  update public.quiz_room_members
  set score=score+v_points
  where room_id=p_room_id and user_id=v_user;

  select count(*) into v_members
  from public.quiz_room_members m
  where m.room_id=p_room_id;

  select count(*) into v_answers
  from public.quiz_room_answers a
  where a.room_id=p_room_id
    and a.round_number=v_round.round_number;

  v_new_status := 'in_progress';
  v_next_round := v_round.round_number;

  if v_answers >= v_members then
    update maydan_private.quiz_room_rounds
    set status='completed'
    where room_id=p_room_id and round_number=v_round.round_number;

    select min(r.round_number) into v_next_round
    from maydan_private.quiz_room_rounds r
    where r.room_id=p_room_id and r.status='pending';

    if v_next_round is null then
      v_new_status := 'completed';
      update public.quiz_rooms
      set status='completed',
          completed_at=now(),
          current_round_number=0
      where room_id=p_room_id;
    else
      update maydan_private.quiz_room_rounds
      set status='active',activated_at=now()
      where room_id=p_room_id and round_number=v_next_round;

      update public.quiz_rooms
      set current_round_number=v_next_round
      where room_id=p_room_id;
    end if;
  end if;

  return jsonb_build_object(
    'is_correct',v_correct,
    'round_number',v_round.round_number,
    'points_earned',v_points,
    'correct_option_key',v_correct_key,
    'explanation_ar',coalesce(nullif(v_explanation_ar,''),v_question.explanation_ar),
    'explanation_en',coalesce(nullif(v_explanation_en,''),v_question.explanation_en),
    'round_completed',v_answers>=v_members,
    'next_round_number',v_next_round,
    'room_status',v_new_status,
    'idempotent_replay',false
  );
end;
$$;

create or replace function public.expire_quiz_room_round(p_room_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room public.quiz_rooms%rowtype;
  v_round maydan_private.quiz_room_rounds%rowtype;
  v_timed_out integer := 0;
  v_next_round smallint;
  v_new_status text := 'in_progress';
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_room_id is null then
    raise exception 'room_id_required' using errcode='22023';
  end if;

  select * into v_room
  from public.quiz_rooms r
  where r.room_id=p_room_id
  for update;
  if not found then
    raise exception 'room_unavailable' using errcode='P0002';
  end if;
  if not exists (
    select 1 from public.quiz_room_members m
    where m.room_id=p_room_id and m.user_id=v_user
  ) then
    raise exception 'not_room_member' using errcode='42501';
  end if;
  if v_room.status <> 'in_progress' then
    return jsonb_build_object(
      'expired',false,
      'room_status',v_room.status,
      'timed_out_players',0
    );
  end if;

  select * into v_round
  from maydan_private.quiz_room_rounds r
  where r.room_id=p_room_id
    and r.round_number=v_room.current_round_number
    and r.status='active'
  for update;
  if not found then
    return jsonb_build_object(
      'expired',false,
      'room_status',v_room.status,
      'timed_out_players',0
    );
  end if;

  if now() < v_round.activated_at + interval '60 seconds' then
    return jsonb_build_object(
      'expired',false,
      'room_status',v_room.status,
      'round_number',v_round.round_number,
      'seconds_remaining',
        greatest(0,ceil(extract(epoch from (
          v_round.activated_at + interval '60 seconds' - now()
        )))::integer),
      'timed_out_players',0
    );
  end if;

  insert into public.quiz_room_answers(
    room_id,round_number,user_id,selected_option_key,is_correct,
    points_earned,elapsed_ms,idempotency_key
  )
  select
    p_room_id,
    v_round.round_number,
    m.user_id,
    '__timeout__',
    false,
    0,
    60000,
    gen_random_uuid()
  from public.quiz_room_members m
  where m.room_id=p_room_id
    and not exists (
      select 1 from public.quiz_room_answers a
      where a.room_id=p_room_id
        and a.round_number=v_round.round_number
        and a.user_id=m.user_id
    );

  get diagnostics v_timed_out = row_count;

  update maydan_private.quiz_room_rounds
  set status='completed'
  where room_id=p_room_id and round_number=v_round.round_number;

  select min(r.round_number) into v_next_round
  from maydan_private.quiz_room_rounds r
  where r.room_id=p_room_id and r.status='pending';

  if v_next_round is null then
    v_new_status := 'completed';
    update public.quiz_rooms
    set status='completed',
        completed_at=now(),
        current_round_number=0
    where room_id=p_room_id;
  else
    update maydan_private.quiz_room_rounds
    set status='active',activated_at=now()
    where room_id=p_room_id and round_number=v_next_round;

    update public.quiz_rooms
    set current_round_number=v_next_round
    where room_id=p_room_id;
  end if;

  return jsonb_build_object(
    'expired',true,
    'timed_out_players',v_timed_out,
    'round_number',v_round.round_number,
    'next_round_number',v_next_round,
    'room_status',v_new_status
  );
end;
$$;

revoke all on function public.get_quiz_room_state(uuid) from public,anon;
revoke all on function public.start_quiz_room(uuid,integer) from public,anon;
revoke all on function public.submit_quiz_room_answer(uuid,text,integer,uuid)
  from public,anon;
revoke all on function public.expire_quiz_room_round(uuid) from public,anon;

grant execute on function public.get_quiz_room_state(uuid) to authenticated;
grant execute on function public.start_quiz_room(uuid,integer) to authenticated;
grant execute on function public.submit_quiz_room_answer(uuid,text,integer,uuid)
  to authenticated;
grant execute on function public.expire_quiz_room_round(uuid) to authenticated;

-- The client receives only room/member/answer change notifications; answer keys stay private.
do $$
declare
  v_all_tables boolean;
begin
  select puballtables into v_all_tables
  from pg_publication
  where pubname='supabase_realtime';

  if found and not v_all_tables and not exists (
    select 1 from pg_publication_tables
    where pubname='supabase_realtime'
      and schemaname='public'
      and tablename='quiz_room_answers'
  ) then
    execute 'alter publication supabase_realtime add table public.quiz_room_answers';
  end if;
end
$$;
