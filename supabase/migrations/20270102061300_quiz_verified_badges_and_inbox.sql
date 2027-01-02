-- Maydan: server-verified badge and in-app notification system.
-- Only completed server sessions and server-maintained aggregates can award badges.

begin;

create table if not exists public.quiz_badge_catalog (
  badge_code text primary key,
  title_ar text not null,
  description_ar text not null,
  tier text not null check (tier in ('bronze','silver','gold','diamond')),
  icon_key text not null,
  is_active boolean not null default true,
  sort_order smallint not null default 0,
  created_at timestamptz not null default now(),
  check (length(trim(badge_code)) between 3 and 64),
  check (length(trim(title_ar)) between 2 and 80),
  check (length(trim(description_ar)) between 5 and 240)
);

create table if not exists public.quiz_player_badges (
  user_id uuid not null references auth.users(id) on delete cascade,
  badge_code text not null references public.quiz_badge_catalog(badge_code) on delete restrict,
  unlocked_at timestamptz not null default now(),
  evidence jsonb not null default '{}'::jsonb,
  primary key (user_id, badge_code),
  check (jsonb_typeof(evidence) = 'object')
);

create table if not exists public.quiz_in_app_notifications (
  notification_id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  notification_type text not null,
  event_key text not null,
  title_ar text not null,
  body_ar text not null,
  payload jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  unique (user_id, event_key),
  check (jsonb_typeof(payload) = 'object')
);

create index if not exists quiz_player_badges_user_unlocked_idx
  on public.quiz_player_badges(user_id, unlocked_at desc);

create index if not exists quiz_notifications_user_created_idx
  on public.quiz_in_app_notifications(user_id, created_at desc);

alter table public.quiz_badge_catalog enable row level security;
alter table public.quiz_player_badges enable row level security;
alter table public.quiz_in_app_notifications enable row level security;

drop policy if exists quiz_badge_catalog_active_read on public.quiz_badge_catalog;
create policy quiz_badge_catalog_active_read
  on public.quiz_badge_catalog for select to anon, authenticated
  using (is_active);

drop policy if exists quiz_player_badges_own_read on public.quiz_player_badges;
create policy quiz_player_badges_own_read
  on public.quiz_player_badges for select to authenticated
  using ((select auth.uid()) = user_id);

drop policy if exists quiz_notifications_own_read on public.quiz_in_app_notifications;
create policy quiz_notifications_own_read
  on public.quiz_in_app_notifications for select to authenticated
  using ((select auth.uid()) = user_id);

revoke all on public.quiz_badge_catalog from public, anon, authenticated;
revoke all on public.quiz_player_badges from public, anon, authenticated;
revoke all on public.quiz_in_app_notifications from public, anon, authenticated;
grant select on public.quiz_badge_catalog to anon, authenticated;
grant select on public.quiz_player_badges to authenticated;
grant select on public.quiz_in_app_notifications to authenticated;

insert into public.quiz_badge_catalog
  (badge_code,title_ar,description_ar,tier,icon_key,sort_order)
values
  ('first_quiz','أول جولة','أكمل أول مسابقة متحققة على الخادم.','bronze','flag',10),
  ('five_quizzes','لاعب نشيط','أكمل خمس مسابقات متحققة.','bronze','stars',20),
  ('twenty_quizzes','بطل الميدان','أكمل عشرين مسابقة متحققة.','silver','trophy',30),
  ('perfect_quiz','إجابة كاملة','أكمل جولة بإجابات صحيحة لجميع أسئلتها.','silver','target',40),
  ('category_explorer','مستكشف الميادين','أكمل مسابقات في خمسة تصنيفات مختلفة.','silver','compass',50),
  ('daily_regular','مواظب المعرفة','أكمل تحديات اليوم في خمسة أيام مختلفة.','silver','calendar',60),
  ('hundred_correct','مئة إجابة صحيحة','اجمع مئة إجابة صحيحة في جولات مكتملة.','gold','check-circle',70),
  ('team_victory','بطل الفريق','حقق أول فوز فريق معتمد.','gold','users',90),
  ('tournament_champion','بطل البطولة','أنه بطولة ميدان في المركز الأول.','diamond','crown',100),
  ('xp_1000','جامع الخبرة','اجمع ألف نقطة خبرة من جولات الخادم.','gold','bolt',110)
on conflict (badge_code) do update set
  title_ar=excluded.title_ar,
  description_ar=excluded.description_ar,
  tier=excluded.tier,
  icon_key=excluded.icon_key,
  sort_order=excluded.sort_order;

create or replace function private.evaluate_quiz_badges(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_completed integer := 0;
  v_perfect integer := 0;
  v_categories integer := 0;
  v_daily_days integer := 0;
  v_correct integer := 0;
  v_xp bigint := 0;
  v_team_wins integer := 0;
  v_tournament_winner boolean := false;
begin
  if p_user_id is null then
    return;
  end if;

  select
    count(*)::integer,
    count(*) filter (
      where question_count > 0 and correct_count = question_count
    )::integer,
    count(distinct category_id) filter (
      where category_id is not null and category_id <> 'mixed'
    )::integer
  into v_completed,v_perfect,v_categories
  from public.quiz_sessions
  where user_id=p_user_id
    and status='completed'
    and completed_at is not null;

  select coalesce(sum(correct_count),0)::integer
  into v_correct
  from public.quiz_sessions
  where user_id=p_user_id
    and status='completed'
    and completed_at is not null;

  select coalesce(total_xp,0),coalesce(team_wins,0)
  into v_xp,v_team_wins
  from public.quiz_player_stats
  where user_id=p_user_id;

  select count(distinct challenge_date)::integer
  into v_daily_days
  from public.quiz_daily_entries
  where user_id=p_user_id and completed_at is not null;

  select exists (
    select 1
    from public.quiz_tournament_entries
    where user_id=p_user_id
      and rank_position=1
      and completed_at is not null
  ) into v_tournament_winner;

  insert into public.quiz_player_badges(user_id,badge_code,evidence)
  select p_user_id,eligible.badge_code,eligible.evidence
  from (values
    ('first_quiz', v_completed >= 1, jsonb_build_object('completed_quizzes',v_completed)),
    ('five_quizzes', v_completed >= 5, jsonb_build_object('completed_quizzes',v_completed)),
    ('twenty_quizzes', v_completed >= 20, jsonb_build_object('completed_quizzes',v_completed)),
    ('perfect_quiz', v_perfect >= 1, jsonb_build_object('perfect_quizzes',v_perfect)),
    ('category_explorer', v_categories >= 5, jsonb_build_object('distinct_categories',v_categories)),
    ('daily_regular', v_daily_days >= 5, jsonb_build_object('daily_days',v_daily_days)),
    ('hundred_correct', v_correct >= 100, jsonb_build_object('correct_answers',v_correct)),
    ('team_victory', v_team_wins >= 1, jsonb_build_object('team_wins',v_team_wins)),
    ('tournament_champion', v_tournament_winner, jsonb_build_object('rank_position',1)),
    ('xp_1000', v_xp >= 1000, jsonb_build_object('total_xp',v_xp))
  ) as eligible(badge_code,is_eligible,evidence)
  where eligible.is_eligible
    and exists (
      select 1 from public.quiz_badge_catalog c
      where c.badge_code=eligible.badge_code and c.is_active
    )
  on conflict (user_id,badge_code) do nothing;
end;
$$;

revoke all on function private.evaluate_quiz_badges(uuid)
  from public,anon,authenticated;

create or replace function private.evaluate_quiz_badges_from_session()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status <> 'completed' or new.completed_at is null then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if old.status is not distinct from new.status then
      return new;
    end if;
  end if;
  perform private.evaluate_quiz_badges(new.user_id);
  return new;
end;
$$;

create or replace function private.evaluate_quiz_badges_from_player_stats()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.evaluate_quiz_badges(new.user_id);
  return new;
end;
$$;

create or replace function private.evaluate_quiz_badges_from_daily_entry()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.evaluate_quiz_badges(new.user_id);
  return new;
end;
$$;

create or replace function private.evaluate_quiz_badges_from_tournament_entry()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.evaluate_quiz_badges(new.user_id);
  return new;
end;
$$;

create or replace function private.notify_quiz_badge_awarded()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_badge public.quiz_badge_catalog%rowtype;
begin
  select * into v_badge
  from public.quiz_badge_catalog
  where badge_code=new.badge_code and is_active;

  if not found then
    return new;
  end if;

  insert into public.quiz_in_app_notifications(
    user_id,notification_type,event_key,title_ar,body_ar,payload
  ) values (
    new.user_id,
    'badge_unlocked',
    'badge:' || new.badge_code,
    'شارة جديدة: ' || v_badge.title_ar,
    v_badge.description_ar,
    jsonb_build_object(
      'badge_code',new.badge_code,
      'tier',v_badge.tier
    )
  )
  on conflict(user_id,event_key) do nothing;
  return new;
end;
$$;

revoke all on function private.evaluate_quiz_badges_from_session()
  from public,anon,authenticated;
revoke all on function private.evaluate_quiz_badges_from_player_stats()
  from public,anon,authenticated;
revoke all on function private.evaluate_quiz_badges_from_daily_entry()
  from public,anon,authenticated;
revoke all on function private.evaluate_quiz_badges_from_tournament_entry()
  from public,anon,authenticated;
revoke all on function private.notify_quiz_badge_awarded()
  from public,anon,authenticated;

drop trigger if exists quiz_badges_after_session_completed on public.quiz_sessions;
create trigger quiz_badges_after_session_completed
  after insert or update of status on public.quiz_sessions
  for each row execute function private.evaluate_quiz_badges_from_session();

drop trigger if exists quiz_badges_after_player_stats_changed on public.quiz_player_stats;
create trigger quiz_badges_after_player_stats_changed
  after insert or update of total_xp,correct_answers,team_wins
  on public.quiz_player_stats
  for each row execute function private.evaluate_quiz_badges_from_player_stats();

drop trigger if exists quiz_badges_after_daily_entry_changed on public.quiz_daily_entries;
create trigger quiz_badges_after_daily_entry_changed
  after insert or update of completed_at on public.quiz_daily_entries
  for each row execute function private.evaluate_quiz_badges_from_daily_entry();

drop trigger if exists quiz_badges_after_tournament_entry_changed on public.quiz_tournament_entries;
create trigger quiz_badges_after_tournament_entry_changed
  after insert or update of rank_position,completed_at on public.quiz_tournament_entries
  for each row execute function private.evaluate_quiz_badges_from_tournament_entry();

drop trigger if exists quiz_badge_notification_after_award on public.quiz_player_badges;
create trigger quiz_badge_notification_after_award
  after insert on public.quiz_player_badges
  for each row execute function private.notify_quiz_badge_awarded();

create or replace function private.award_maydan_team_win()
returns trigger
language plpgsql
security definer
set search_path = ''
as $team$
declare
  v_team_one_score bigint := 0;
  v_team_two_score bigint := 0;
  v_team_one_members integer := 0;
  v_team_two_members integer := 0;
  v_winner smallint;
  v_member record;
begin
  if new.status <> 'completed' or new.mode <> 'teams' then
    return new;
  end if;
  if old.status is not distinct from new.status then
    return new;
  end if;

  select
    count(*) filter (where m.team_number=1)::integer,
    count(*) filter (where m.team_number=2)::integer,
    coalesce(sum(m.score) filter (where m.team_number=1),0),
    coalesce(sum(m.score) filter (where m.team_number=2),0)
  into
    v_team_one_members,v_team_two_members,
    v_team_one_score,v_team_two_score
  from public.quiz_room_members m
  where m.room_id=new.room_id;

  -- No official win for incomplete teams or ties.
  if v_team_one_members=0 or v_team_two_members=0
     or v_team_one_score=v_team_two_score then
    return new;
  end if;

  v_winner := case when v_team_one_score > v_team_two_score then 1 else 2 end;

  for v_member in
    select m.user_id
    from public.quiz_room_members m
    where m.room_id=new.room_id
      and m.team_number=v_winner
  loop
    insert into public.quiz_player_stats(user_id,team_wins)
    values(v_member.user_id,1)
    on conflict(user_id) do update
      set team_wins=public.quiz_player_stats.team_wins+1,
          updated_at=now();
  end loop;

  return new;
end;
$team$;

revoke all on function private.award_maydan_team_win()
  from public,anon,authenticated;

drop trigger if exists quiz_badges_after_team_room_completed on public.quiz_rooms;
create trigger quiz_badges_after_team_room_completed
  after update of status on public.quiz_rooms
  for each row execute function private.award_maydan_team_win();

create or replace function public.mark_quiz_notification_read(p_notification_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := (select auth.uid());
  v_changed integer;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_notification_id is null then
    raise exception 'notification_id_required' using errcode='22023';
  end if;
  update public.quiz_in_app_notifications
  set read_at=coalesce(read_at,now())
  where notification_id=p_notification_id and user_id=v_user_id;
  get diagnostics v_changed = row_count;
  return v_changed=1;
end;
$$;

revoke all on function public.mark_quiz_notification_read(uuid)
  from public,anon;
grant execute on function public.mark_quiz_notification_read(uuid)
  to authenticated;

commit;
