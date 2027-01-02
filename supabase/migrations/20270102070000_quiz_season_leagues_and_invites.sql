-- Server-authoritative monthly seasons, league divisions and shareable tournament codes.
-- Season scores are credited once from completed server sessions only.

create table if not exists public.quiz_seasons (
  season_id uuid primary key default gen_random_uuid(),
  season_key text not null unique,
  title_ar text not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'active'
    check (status in ('active','completed')),
  created_at timestamptz not null default now(),
  check (ends_at > starts_at)
);

create table if not exists public.quiz_season_entries (
  season_id uuid not null references public.quiz_seasons(season_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  points bigint not null default 0 check (points >= 0),
  completed_sessions integer not null default 0 check (completed_sessions >= 0),
  last_completed_at timestamptz not null default now(),
  primary key (season_id,user_id)
);

create table if not exists public.quiz_season_session_awards (
  session_id uuid primary key references public.quiz_sessions(session_id) on delete cascade,
  season_id uuid not null references public.quiz_seasons(season_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  points_awarded integer not null check (points_awarded >= 0),
  awarded_at timestamptz not null default now()
);

create index if not exists quiz_season_entries_rank_idx
  on public.quiz_season_entries(season_id,points desc,last_completed_at asc);

-- Seed the current UTC month immediately so completed sessions count even
-- before the first player opens the leaderboard page.
insert into public.quiz_seasons(season_key,title_ar,starts_at,ends_at,status)
values(
  to_char(timezone('UTC',now()),'YYYY-MM'),
  'موسم ' || to_char(timezone('UTC',now()),'MM/YYYY'),
  date_trunc('month',timezone('UTC',now())) at time zone 'UTC',
  (date_trunc('month',timezone('UTC',now())) + interval '1 month') at time zone 'UTC',
  'active'
)
on conflict(season_key) do nothing;

alter table public.quiz_seasons enable row level security;
alter table public.quiz_season_entries enable row level security;
alter table public.quiz_season_session_awards enable row level security;
revoke all on public.quiz_seasons,public.quiz_season_entries,
  public.quiz_season_session_awards from public,anon,authenticated;

create or replace function maydan_private.award_quiz_season_session()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_season_id uuid;
  v_awarded_session uuid;
  v_points integer;
begin
  if new.status <> 'completed'
     or new.completed_at is null
     or new.mode not in ('solo','daily','challenge')
     or (tg_op='UPDATE' and old.status='completed') then
    return new;
  end if;

  select s.season_id into v_season_id
  from public.quiz_seasons s
  where s.status='active'
    and new.completed_at >= s.starts_at
    and new.completed_at < s.ends_at
  order by s.starts_at desc
  limit 1;

  if v_season_id is null then
    return new;
  end if;

  v_points := greatest(coalesce(new.score,0),0);

  insert into public.quiz_season_session_awards(
    session_id,season_id,user_id,points_awarded
  ) values (
    new.session_id,v_season_id,new.user_id,v_points
  )
  on conflict(session_id) do nothing
  returning session_id into v_awarded_session;

  if v_awarded_session is not null then
    insert into public.quiz_season_entries(
      season_id,user_id,points,completed_sessions,last_completed_at
    ) values (
      v_season_id,new.user_id,v_points,1,new.completed_at
    )
    on conflict(season_id,user_id) do update set
      points=public.quiz_season_entries.points+excluded.points,
      completed_sessions=public.quiz_season_entries.completed_sessions+1,
      last_completed_at=greatest(
        public.quiz_season_entries.last_completed_at,
        excluded.last_completed_at
      );
  end if;

  return new;
end;
$$;

revoke all on function maydan_private.award_quiz_season_session()
  from public,anon,authenticated;

drop trigger if exists quiz_season_award_after_session_completed
  on public.quiz_sessions;
create trigger quiz_season_award_after_session_completed
after insert or update of status on public.quiz_sessions
for each row
when (new.status='completed')
execute function maydan_private.award_quiz_season_session();

create or replace function public.get_current_quiz_season_secure(
  p_limit integer default 50
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $season$
declare
  v_user uuid := (select auth.uid());
  v_now timestamptz := clock_timestamp();
  v_month_start timestamptz;
  v_month_end timestamptz;
  v_key text;
  v_season public.quiz_seasons%rowtype;
  v_points bigint := 0;
  v_rank bigint;
  v_league text;
  v_next_points bigint;
  v_rows jsonb;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;

  v_month_start := date_trunc('month',v_now at time zone 'UTC') at time zone 'UTC';
  v_month_end := v_month_start + interval '1 month';
  v_key := to_char(v_month_start at time zone 'UTC','YYYY-MM');

  insert into public.quiz_seasons(season_key,title_ar,starts_at,ends_at,status)
  values(
    v_key,
    'موسم ' || to_char(v_month_start at time zone 'UTC','MM/YYYY'),
    v_month_start,
    v_month_end,
    'active'
  )
  on conflict(season_key) do nothing;

  select * into v_season
  from public.quiz_seasons
  where season_key=v_key;

  select coalesce(e.points,0) into v_points
  from public.quiz_season_entries e
  where e.season_id=v_season.season_id and e.user_id=v_user;
  v_points := coalesce(v_points,0);

  select ranked.rank_position into v_rank
  from (
    select e.user_id,
      row_number() over(
        order by e.points desc,e.last_completed_at asc,e.user_id
      ) as rank_position
    from public.quiz_season_entries e
    join public.quiz_player_profiles p on p.user_id=e.user_id
    where e.season_id=v_season.season_id
      and (p.is_public or e.user_id=v_user)
  ) ranked
  where ranked.user_id=v_user;

  v_league := case
    when v_points >= 20000 then 'diamond'
    when v_points >= 10000 then 'platinum'
    when v_points >= 5000 then 'gold'
    when v_points >= 1000 then 'silver'
    else 'bronze'
  end;
  v_next_points := case
    when v_points < 1000 then 1000
    when v_points < 5000 then 5000
    when v_points < 10000 then 10000
    when v_points < 20000 then 20000
    else 0
  end;

  select coalesce(jsonb_agg(to_jsonb(ranked) order by ranked.rank_position),'[]'::jsonb)
  into v_rows
  from (
    select
      row_number() over(
        order by e.points desc,e.last_completed_at asc,e.user_id
      ) as rank_position,
      e.user_id,
      p.username,
      p.display_name,
      e.points,
      e.completed_sessions,
      case
        when e.points >= 20000 then 'diamond'
        when e.points >= 10000 then 'platinum'
        when e.points >= 5000 then 'gold'
        when e.points >= 1000 then 'silver'
        else 'bronze'
      end as league
    from public.quiz_season_entries e
    join public.quiz_player_profiles p on p.user_id=e.user_id
    where e.season_id=v_season.season_id
      and p.is_public
    order by e.points desc,e.last_completed_at asc,e.user_id
    limit greatest(1,least(coalesce(p_limit,50),100))
  ) ranked;

  return jsonb_build_object(
    'season',jsonb_build_object(
      'id',v_season.season_id,
      'key',v_season.season_key,
      'title_ar',v_season.title_ar,
      'starts_at',v_season.starts_at,
      'ends_at',v_season.ends_at,
      'status',v_season.status
    ),
    'player',jsonb_build_object(
      'points',v_points,
      'rank_position',v_rank,
      'league',v_league,
      'next_league_points',v_next_points,
      'points_to_next',case when v_next_points=0 then 0 else greatest(v_next_points-v_points,0) end
    ),
    'leaderboard',v_rows
  );
end;
$season$;

revoke all on function public.get_current_quiz_season_secure(integer)
  from public,anon;
grant execute on function public.get_current_quiz_season_secure(integer)
  to authenticated;

-- Tournament invite codes are held in the private schema. The public
-- tournament table is readable, so never store an invite secret on that row.
create table if not exists maydan_private.quiz_tournament_invite_codes (
  tournament_id uuid primary key
    references public.quiz_tournaments(tournament_id) on delete cascade,
  invite_code text not null unique
    check (invite_code ~ '^[A-F0-9]{10}$'),
  created_at timestamptz not null default now()
);
revoke all on maydan_private.quiz_tournament_invite_codes
  from public,anon,authenticated;

insert into maydan_private.quiz_tournament_invite_codes(tournament_id,invite_code)
select t.tournament_id,
       upper(substr(replace(gen_random_uuid()::text,'-',''),1,10))
from public.quiz_tournaments t
on conflict(tournament_id) do nothing;

create or replace function maydan_private.create_quiz_tournament_invite_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into maydan_private.quiz_tournament_invite_codes(
    tournament_id,invite_code
  ) values (
    new.tournament_id,
    upper(substr(replace(gen_random_uuid()::text,'-',''),1,10))
  )
  on conflict(tournament_id) do nothing;
  return new;
end;
$$;
revoke all on function maydan_private.create_quiz_tournament_invite_code()
  from public,anon,authenticated;

drop trigger if exists quiz_tournament_invite_code_after_insert
  on public.quiz_tournaments;
create trigger quiz_tournament_invite_code_after_insert
after insert on public.quiz_tournaments
for each row execute function maydan_private.create_quiz_tournament_invite_code();

create or replace function public.get_quiz_tournament_invite_code(
  p_tournament_id uuid
)
returns text
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_code text;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  select c.invite_code into v_code
  from maydan_private.quiz_tournament_invite_codes c
  join public.quiz_tournament_entries e
    on e.tournament_id=c.tournament_id and e.user_id=v_user
  join public.quiz_tournaments t on t.tournament_id=c.tournament_id
  where t.tournament_id=p_tournament_id
    and t.status in ('registration','active');
  if v_code is null then
    raise exception 'tournament_invite_unavailable' using errcode='42501';
  end if;
  return v_code;
end;
$$;

create or replace function public.join_quiz_tournament_by_code(
  p_invite_code text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_tournament_id uuid;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_invite_code is null or length(trim(p_invite_code)) <> 10
     or trim(p_invite_code) !~ '^[A-Fa-f0-9]{10}$' then
    raise exception 'invalid_tournament_invite' using errcode='22023';
  end if;

  select t.tournament_id into v_tournament_id
  from maydan_private.quiz_tournament_invite_codes c
  join public.quiz_tournaments t on t.tournament_id=c.tournament_id
  where c.invite_code=upper(trim(p_invite_code))
    and t.status='registration'
  limit 1;
  if v_tournament_id is null then
    raise exception 'tournament_invite_unavailable' using errcode='P0002';
  end if;

  return public.join_quiz_tournament(v_tournament_id);
end;
$$;

revoke all on function public.get_quiz_tournament_invite_code(uuid)
  from public,anon;
revoke all on function public.join_quiz_tournament_by_code(text)
  from public,anon;
grant execute on function public.get_quiz_tournament_invite_code(uuid)
  to authenticated;
grant execute on function public.join_quiz_tournament_by_code(text)
  to authenticated;
