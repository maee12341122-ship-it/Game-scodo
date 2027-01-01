-- First complete, server-authoritative tournament workflow for Maydan.
-- Tournaments are scheduled quiz competitions with a single verified attempt per player.

alter table public.quiz_sessions
  drop constraint if exists quiz_sessions_mode_check;
alter table public.quiz_sessions
  add constraint quiz_sessions_mode_check
  check (mode in ('solo','daily','challenge','tournament'));

alter table public.quiz_sessions
  add column if not exists tournament_id uuid
    references public.quiz_tournaments(tournament_id) on delete restrict;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conname='quiz_sessions_tournament_user_unique'
      and conrelid='public.quiz_sessions'::regclass
  ) then
    alter table public.quiz_sessions
      add constraint quiz_sessions_tournament_user_unique
      unique (tournament_id,user_id);
  end if;
end
$$;

alter table public.quiz_tournaments
  add column if not exists question_count smallint not null default 10
    check (question_count between 5 and 20);

alter table public.quiz_tournament_entries
  add column if not exists session_id uuid
    references public.quiz_sessions(session_id) on delete set null;
alter table public.quiz_tournament_entries
  add column if not exists completed_at timestamptz;

create unique index if not exists quiz_tournament_entries_session_idx
  on public.quiz_tournament_entries(session_id)
  where session_id is not null;

create or replace function public.admin_create_quiz_tournament(
  p_title_ar text,
  p_description_ar text,
  p_category_id text,
  p_question_count smallint,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_max_players integer,
  p_country_code char(2) default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_tournament uuid;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if not exists (
    select 1 from public.quiz_admin_roles r
    where r.user_id=v_user
      and r.role in ('super_admin','tournament_manager')
  ) then
    raise exception 'tournament_manager_role_required' using errcode='42501';
  end if;
  if p_title_ar is null or char_length(trim(p_title_ar)) not between 4 and 100 then
    raise exception 'invalid_tournament_title' using errcode='22023';
  end if;
  if p_description_ar is not null and char_length(p_description_ar)>1000 then
    raise exception 'tournament_description_too_long' using errcode='22023';
  end if;
  if p_question_count is null or p_question_count not between 5 and 20 then
    raise exception 'invalid_tournament_question_count' using errcode='22023';
  end if;
  if p_starts_at is null or p_ends_at is null or p_ends_at<=p_starts_at then
    raise exception 'invalid_tournament_schedule' using errcode='22023';
  end if;
  if p_max_players is null or p_max_players not between 2 and 100000 then
    raise exception 'invalid_tournament_capacity' using errcode='22023';
  end if;
  if p_category_id is not null and not exists (
    select 1 from public.quiz_categories c
    where c.category_id=p_category_id and c.is_active
  ) then
    raise exception 'tournament_category_unavailable' using errcode='P0002';
  end if;

  insert into public.quiz_tournaments(
    title_ar,description_ar,category_id,status,starts_at,ends_at,
    max_players,question_count,country_code
  ) values (
    trim(p_title_ar),coalesce(trim(p_description_ar),''),p_category_id,
    'registration',p_starts_at,p_ends_at,p_max_players,p_question_count,
    p_country_code
  )
  returning tournament_id into v_tournament;

  return v_tournament;
end;
$$;

create or replace function public.list_quiz_tournaments(
  p_limit integer default 50
)
returns table(
  tournament_id uuid,
  title_ar text,
  description_ar text,
  category_id text,
  status text,
  starts_at timestamptz,
  ends_at timestamptz,
  question_count smallint,
  max_players integer,
  player_count bigint,
  joined_by_me boolean
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    t.tournament_id,
    t.title_ar,
    t.description_ar,
    t.category_id,
    case
      when t.status in ('registration','active')
       and t.ends_at<=clock_timestamp() then 'completed'
      when t.status='registration'
       and t.starts_at is not null
       and clock_timestamp()>=t.starts_at then 'active'
      else t.status
    end as status,
    t.starts_at,
    t.ends_at,
    t.question_count,
    t.max_players,
    count(e.user_id) as player_count,
    coalesce(bool_or(e.user_id=(select auth.uid())),false) as joined_by_me
  from public.quiz_tournaments t
  left join public.quiz_tournament_entries e
    on e.tournament_id=t.tournament_id
  where t.status in ('registration','active','completed')
  group by t.tournament_id
  order by
    case t.status when 'active' then 0 when 'registration' then 1 else 2 end,
    t.starts_at desc nulls last,
    t.created_at desc
  limit greatest(1,least(coalesce(p_limit,50),100));
$$;

create or replace function public.join_quiz_tournament(
  p_tournament_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_tournament public.quiz_tournaments%rowtype;
  v_existing public.quiz_tournament_entries%rowtype;
  v_player_count integer;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_tournament_id is null then
    raise exception 'tournament_id_required' using errcode='22023';
  end if;

  select * into v_tournament
  from public.quiz_tournaments t
  where t.tournament_id=p_tournament_id
  for update;
  if not found then
    raise exception 'tournament_not_found' using errcode='P0002';
  end if;

  select * into v_existing
  from public.quiz_tournament_entries e
  where e.tournament_id=p_tournament_id and e.user_id=v_user;
  if found then
    return jsonb_build_object(
      'tournament_id',p_tournament_id,
      'joined',true,
      'already_joined',true,
      'session_id',v_existing.session_id
    );
  end if;

  if v_tournament.status<>'registration'
     or v_tournament.starts_at is null
     or clock_timestamp()>=v_tournament.starts_at
     or (v_tournament.ends_at is not null and clock_timestamp()>=v_tournament.ends_at) then
    raise exception 'tournament_registration_closed' using errcode='55000';
  end if;

  select count(*) into v_player_count
  from public.quiz_tournament_entries e
  where e.tournament_id=p_tournament_id;
  if v_player_count>=v_tournament.max_players then
    raise exception 'tournament_full' using errcode='55000';
  end if;

  insert into public.quiz_tournament_entries(tournament_id,user_id)
  values(p_tournament_id,v_user);

  return jsonb_build_object(
    'tournament_id',p_tournament_id,
    'joined',true,
    'already_joined',false
  );
end;
$$;

create or replace function public.start_quiz_tournament(
  p_tournament_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_tournament public.quiz_tournaments%rowtype;
  v_entry public.quiz_tournament_entries%rowtype;
  v_session public.quiz_sessions%rowtype;
  v_session_id uuid;
  v_idempotency uuid;
  v_available integer;
  v_assigned integer;
  v_questions jsonb;
  v_answers jsonb;
  v_server_now timestamptz;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_tournament_id is null then
    raise exception 'tournament_id_required' using errcode='22023';
  end if;

  select * into v_tournament
  from public.quiz_tournaments t
  where t.tournament_id=p_tournament_id
  for update;
  if not found then
    raise exception 'tournament_not_found' using errcode='P0002';
  end if;

  if v_tournament.status='registration'
     and v_tournament.starts_at is not null
     and clock_timestamp()>=v_tournament.starts_at then
    update public.quiz_tournaments
    set status='active'
    where tournament_id=p_tournament_id
    returning * into v_tournament;
  end if;

  if v_tournament.status not in ('active','registration')
     or v_tournament.starts_at is null
     or clock_timestamp()<v_tournament.starts_at then
    raise exception 'tournament_not_started' using errcode='55000';
  end if;
  if v_tournament.ends_at is not null
     and clock_timestamp()>=v_tournament.ends_at then
    raise exception 'tournament_ended' using errcode='55000';
  end if;

  select * into v_entry
  from public.quiz_tournament_entries e
  where e.tournament_id=p_tournament_id
    and e.user_id=v_user
  for update;
  if not found then
    raise exception 'tournament_join_required' using errcode='42501';
  end if;

  if v_entry.session_id is not null then
    v_session_id := v_entry.session_id;
    select * into v_session
    from public.quiz_sessions s
    where s.session_id=v_session_id
      and s.user_id=v_user
      and s.tournament_id=p_tournament_id;
    if not found then
      raise exception 'tournament_session_not_found' using errcode='P0002';
    end if;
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
    where q.content_status='published'
      and (v_tournament.category_id is null
        or v_tournament.category_id='mixed'
        or q.category_id=v_tournament.category_id);
    if v_available<v_tournament.question_count then
      raise exception 'tournament_question_pack_unavailable' using errcode='P0002';
    end if;

    v_idempotency := md5(
      'maydan-tournament:' || v_user::text || ':' || p_tournament_id::text
    )::uuid;

    insert into public.quiz_sessions(
      user_id,category_id,mode,status,question_count,idempotency_key,tournament_id
    ) values (
      v_user,
      coalesce(v_tournament.category_id,'mixed'),
      'tournament',
      'in_progress',
      v_tournament.question_count,
      v_idempotency,
      p_tournament_id
    )
    returning session_id into v_session_id;

    with picked as materialized (
      select q.question_id
      from public.quiz_questions q
      join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
      where q.content_status='published'
        and (v_tournament.category_id is null
          or v_tournament.category_id='mixed'
          or q.category_id=v_tournament.category_id)
      order by random()
      limit v_tournament.question_count
    ),
    numbered as (
      select
        question_id,
        row_number() over(order by random())::smallint as position
      from picked
    )
    insert into maydan_private.quiz_session_questions(
      session_id,question_id,position,activated_at
    )
    select
      v_session_id,
      n.question_id,
      n.position,
      case when n.position=1 then clock_timestamp() else null end
    from numbered n;

    get diagnostics v_assigned = row_count;
    if v_assigned<>v_tournament.question_count then
      raise exception 'tournament_question_assignment_failed' using errcode='40001';
    end if;

    update public.quiz_tournament_entries
    set session_id=v_session_id
    where tournament_id=p_tournament_id and user_id=v_user;
  end if;

  select * into v_session
  from public.quiz_sessions s
  where s.session_id=v_session_id and s.user_id=v_user;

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
  where a.session_id=v_session_id and a.user_id=v_user;

  v_server_now := clock_timestamp();
  return jsonb_build_object(
    'tournament_id',p_tournament_id,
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

create or replace function public.get_quiz_tournament_leaderboard(
  p_tournament_id uuid,
  p_limit integer default 50
)
returns table(
  rank_position bigint,
  username text,
  display_name text,
  country_code char(2),
  score bigint,
  completed_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    row_number() over (
      order by e.score desc,e.completed_at asc,p.username
    ) as rank_position,
    p.username,
    p.display_name,
    p.country_code,
    e.score,
    e.completed_at
  from public.quiz_tournament_entries e
  join public.quiz_player_profiles p on p.user_id=e.user_id
  where e.tournament_id=p_tournament_id
    and e.completed_at is not null
    and p.is_public
  order by e.score desc,e.completed_at asc,p.username
  limit greatest(1,least(coalesce(p_limit,50),100));
$$;

create or replace function maydan_private.apply_tournament_quiz_result()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tournament public.quiz_tournaments%rowtype;
begin
  if old.status='completed'
     or new.status<>'completed'
     or new.mode<>'tournament'
     or new.tournament_id is null then
    return new;
  end if;

  select * into v_tournament
  from public.quiz_tournaments t
  where t.tournament_id=new.tournament_id;
  if not found then
    return new;
  end if;
  if v_tournament.ends_at is not null
     and coalesce(new.completed_at,clock_timestamp())>v_tournament.ends_at then
    update public.quiz_tournament_entries
    set score=0,
        completed_at=coalesce(new.completed_at,clock_timestamp())
    where tournament_id=new.tournament_id
      and user_id=new.user_id
      and session_id=new.session_id
      and completed_at is null;
  else
    update public.quiz_tournament_entries
    set score=new.score,
        completed_at=coalesce(new.completed_at,clock_timestamp())
    where tournament_id=new.tournament_id
      and user_id=new.user_id
      and session_id=new.session_id
      and completed_at is null;
  end if;

  return new;
end;
$$;

revoke all on function maydan_private.apply_tournament_quiz_result()
  from public,anon,authenticated;
drop trigger if exists on_maydan_tournament_quiz_completed on public.quiz_sessions;
create trigger on_maydan_tournament_quiz_completed
after update of status on public.quiz_sessions
for each row
when (old.status is distinct from new.status)
execute function maydan_private.apply_tournament_quiz_result();

revoke all on function public.admin_create_quiz_tournament(text,text,text,smallint,timestamptz,timestamptz,integer,char)
  from public,anon;
revoke all on function public.list_quiz_tournaments(integer) from public;
revoke all on function public.join_quiz_tournament(uuid) from public,anon;
revoke all on function public.start_quiz_tournament(uuid) from public,anon;
revoke all on function public.get_quiz_tournament_leaderboard(uuid,integer) from public;
grant execute on function public.admin_create_quiz_tournament(text,text,text,smallint,timestamptz,timestamptz,integer,char)
  to authenticated;
grant execute on function public.list_quiz_tournaments(integer)
  to anon,authenticated;
grant execute on function public.join_quiz_tournament(uuid)
  to authenticated;
grant execute on function public.start_quiz_tournament(uuid)
  to authenticated;
grant execute on function public.get_quiz_tournament_leaderboard(uuid,integer)
  to anon,authenticated;

-- Tournament membership and scores are written only by SECURITY DEFINER RPCs.
revoke insert,update,delete on public.quiz_tournament_entries
  from public,anon,authenticated;
grant select on public.quiz_tournament_entries to authenticated;

-- The client never writes scores, sessions, answers or room membership directly.
-- SECURITY DEFINER RPCs are the only mutation path for these records.
revoke insert,update,delete on public.quiz_player_stats,
  public.quiz_sessions,
  public.quiz_answers,
  public.quiz_rooms,
  public.quiz_room_members,
  public.quiz_room_answers,
  public.quiz_daily_entries,
  public.quiz_tournament_entries
  from public,anon,authenticated;

-- Profile edits are limited to safe, user-owned descriptive columns.
revoke update on public.quiz_player_profiles from public,anon,authenticated;
grant update (username,display_name,country_code,avatar_key,is_public)
  on public.quiz_player_profiles to authenticated;

