-- A fixed shared daily challenge per UTC date, with one server-owned attempt per user.
create table if not exists maydan_private.quiz_daily_question_assignments (
  challenge_date date not null
    references public.quiz_daily_challenges(challenge_date) on delete cascade,
  position smallint not null check (position between 1 and 20),
  question_id uuid not null
    references public.quiz_questions(question_id) on delete restrict,
  primary key (challenge_date,position),
  unique (challenge_date,question_id)
);

alter table maydan_private.quiz_daily_question_assignments enable row level security;
revoke all on maydan_private.quiz_daily_question_assignments from public,anon,authenticated;

create or replace function public.start_daily_quiz()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_date date := (timezone('UTC',clock_timestamp()))::date;
  v_challenge public.quiz_daily_challenges%rowtype;
  v_entry public.quiz_daily_entries%rowtype;
  v_session public.quiz_sessions%rowtype;
  v_idempotency_key uuid;
  v_assigned integer;
  v_questions jsonb;
  v_answers jsonb;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;

  insert into public.quiz_daily_challenges(
    challenge_date,category_id,question_count,reward_xp,is_published
  ) values (
    v_date,'mixed',5,50,true
  )
  on conflict(challenge_date) do nothing;

  select * into v_challenge
  from public.quiz_daily_challenges c
  where c.challenge_date=v_date
  for update;

  if not found or not v_challenge.is_published then
    raise exception 'daily_challenge_unavailable' using errcode='P0002';
  end if;

  select count(*) into v_assigned
  from maydan_private.quiz_daily_question_assignments a
  where a.challenge_date=v_date;

  if v_assigned=0 then
    with eligible_questions as materialized (
      select
        q.question_id,
        q.category_id,
        row_number() over(
          partition by q.category_id
          order by random()
        ) as category_position
      from public.quiz_questions q
      join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
      where q.content_status='published'
        and (
          v_challenge.category_id='mixed'
          or q.category_id=v_challenge.category_id
        )
    ),
    chosen as materialized (
      select eq.question_id
      from eligible_questions eq
      order by eq.category_position,random()
      limit v_challenge.question_count
    ),
    numbered as (
      select
        question_id,
        row_number() over(order by random())::smallint as position
      from chosen
    )
    insert into maydan_private.quiz_daily_question_assignments(
      challenge_date,position,question_id
    )
    select v_date,n.position,n.question_id
    from numbered n;

    get diagnostics v_assigned = row_count;
  end if;

  if v_assigned <> v_challenge.question_count then
    raise exception 'daily_challenge_question_pack_incomplete'
      using errcode='55000';
  end if;

  insert into public.quiz_daily_entries(challenge_date,user_id)
  values(v_date,v_user)
  on conflict(challenge_date,user_id) do nothing;

  select * into v_entry
  from public.quiz_daily_entries e
  where e.challenge_date=v_date and e.user_id=v_user
  for update;

  if v_entry.session_id is null then
    v_idempotency_key := md5(
      'maydan-daily:' || v_user::text || ':' || v_date::text
    )::uuid;

    insert into public.quiz_sessions(
      user_id,category_id,mode,status,question_count,idempotency_key
    ) values (
      v_user,
      v_challenge.category_id,
      'daily',
      'in_progress',
      v_challenge.question_count,
      v_idempotency_key
    )
    on conflict(user_id,idempotency_key) do nothing;

    select * into v_session
    from public.quiz_sessions s
    where s.user_id=v_user
      and s.idempotency_key=v_idempotency_key;

    if not found then
      raise exception 'daily_session_create_failed' using errcode='40001';
    end if;

    insert into maydan_private.quiz_session_questions(
      session_id,question_id,position,activated_at
    )
    select
      v_session.session_id,
      a.question_id,
      a.position,
      case when a.position=1 then clock_timestamp() else null end
    from maydan_private.quiz_daily_question_assignments a
    where a.challenge_date=v_date
    on conflict(session_id,question_id) do nothing;

    update public.quiz_daily_entries
    set session_id=v_session.session_id
    where challenge_date=v_date and user_id=v_user;
  else
    select * into v_session
    from public.quiz_sessions s
    where s.session_id=v_entry.session_id
      and s.user_id=v_user;
    if not found then
      raise exception 'daily_session_not_found' using errcode='P0002';
    end if;
  end if;

  if v_session.status='in_progress' then
    update maydan_private.quiz_session_questions
    set activated_at=coalesce(activated_at,clock_timestamp())
    where session_id=v_session.session_id
      and position=v_session.current_question_number
      and not is_answered;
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
  where sq.session_id=v_session.session_id;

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
  where a.session_id=v_session.session_id
    and a.user_id=v_user;

  return jsonb_build_object(
    'session_id',v_session.session_id,
    'challenge_date',v_date,
    'question_count',jsonb_array_length(v_questions),
    'questions',v_questions,
    'answers',v_answers,
    'current_question_number',v_session.current_question_number,
    'score',v_session.score,
    'correct_count',v_session.correct_count,
    'session_status',v_session.status,
    'is_completed',v_session.status='completed',
    'reward_xp',v_challenge.reward_xp
  );
end;
$$;

create or replace function public.get_daily_challenge_leaderboard(
  p_challenge_date date default null,
  p_limit integer default 50
)
returns table(
  rank_position bigint,
  username text,
  display_name text,
  country_code char(2),
  score integer,
  correct_count smallint,
  completed_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    row_number() over(
      order by e.score desc,e.correct_count desc,e.completed_at asc,p.username
    ) as rank_position,
    p.username,
    p.display_name,
    p.country_code,
    e.score,
    e.correct_count,
    e.completed_at
  from public.quiz_daily_entries e
  join public.quiz_player_profiles p on p.user_id=e.user_id
  where e.challenge_date=coalesce(
      p_challenge_date,
      (timezone('UTC',now()))::date
    )
    and e.completed_at is not null
    and p.is_public
  order by e.score desc,e.correct_count desc,e.completed_at asc,p.username
  limit greatest(1,least(coalesce(p_limit,50),100));
$$;

create or replace function maydan_private.apply_daily_quiz_reward()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_reward integer;
begin
  if old.status='completed'
     or new.status<>'completed'
     or new.mode<>'daily' then
    return new;
  end if;

  select c.reward_xp into v_reward
  from public.quiz_daily_entries e
  join public.quiz_daily_challenges c
    on c.challenge_date=e.challenge_date
  where e.session_id=new.session_id
    and e.user_id=new.user_id;

  if not found then
    return new;
  end if;

  update public.quiz_daily_entries
  set score=new.score+v_reward,
      correct_count=new.correct_count,
      completed_at=coalesce(new.completed_at,now())
  where session_id=new.session_id
    and user_id=new.user_id
    and completed_at is null;

  if found and v_reward>0 then
    insert into public.quiz_player_stats(user_id,total_xp)
    values(new.user_id,v_reward)
    on conflict(user_id) do update
    set total_xp=public.quiz_player_stats.total_xp+excluded.total_xp,
        updated_at=now();
  end if;

  return new;
end;
$$;

revoke all on function maydan_private.apply_daily_quiz_reward()
  from public,anon,authenticated;
drop trigger if exists on_maydan_daily_quiz_completed on public.quiz_sessions;
create trigger on_maydan_daily_quiz_completed
after update of status on public.quiz_sessions
for each row
when (old.status is distinct from new.status)
execute function maydan_private.apply_daily_quiz_reward();

revoke all on function public.start_daily_quiz() from public,anon;
grant execute on function public.start_daily_quiz() to authenticated;
revoke all on function public.get_daily_challenge_leaderboard(date,integer)
  from public;
grant execute on function public.get_daily_challenge_leaderboard(date,integer)
  to anon,authenticated;
