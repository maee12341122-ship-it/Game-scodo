-- Allow room hosts to name both teams before a match starts.
alter table public.quiz_rooms
  add column if not exists team_one_name text not null default 'الفريق الأول',
  add column if not exists team_two_name text not null default 'الفريق الثاني';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname='quiz_rooms_team_one_name_length_check'
      and conrelid='public.quiz_rooms'::regclass
  ) then
    alter table public.quiz_rooms
      add constraint quiz_rooms_team_one_name_length_check
      check (char_length(btrim(team_one_name)) between 2 and 24);
  end if;
  if not exists (
    select 1 from pg_constraint
    where conname='quiz_rooms_team_two_name_length_check'
      and conrelid='public.quiz_rooms'::regclass
  ) then
    alter table public.quiz_rooms
      add constraint quiz_rooms_team_two_name_length_check
      check (char_length(btrim(team_two_name)) between 2 and 24);
  end if;
end
$$;

create or replace function public.update_quiz_room_team_names(
  p_room_id uuid,
  p_team_one_name text,
  p_team_two_name text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room public.quiz_rooms%rowtype;
  v_team_one text := nullif(btrim(coalesce(p_team_one_name,'')),'');
  v_team_two text := nullif(btrim(coalesce(p_team_two_name,'')),'');
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_room_id is null then
    raise exception 'room_id_required' using errcode='22023';
  end if;
  if v_team_one is null or v_team_two is null
     or char_length(v_team_one) not between 2 and 24
     or char_length(v_team_two) not between 2 and 24 then
    raise exception 'invalid_team_name' using errcode='22023';
  end if;
  if lower(v_team_one)=lower(v_team_two) then
    raise exception 'team_names_must_differ' using errcode='22023';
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

  update public.quiz_rooms
  set team_one_name=v_team_one,
      team_two_name=v_team_two
  where room_id=p_room_id;

  return jsonb_build_object(
    'room_id',p_room_id,
    'team_one_name',v_team_one,
    'team_two_name',v_team_two
  );
end;
$$;

revoke all on function public.update_quiz_room_team_names(uuid,text,text)
  from public,anon;
grant execute on function public.update_quiz_room_team_names(uuid,text,text)
  to authenticated;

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
    'team_one_name',v_room.team_one_name,
    'team_two_name',v_room.team_two_name,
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
