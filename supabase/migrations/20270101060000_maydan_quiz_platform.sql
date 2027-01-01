-- Maydan quiz platform: additive schema for Arabic solo, team and online competitions.
-- The legacy puzzle schema is intentionally not used by the new application.
create schema if not exists maydan_private;
revoke all on schema maydan_private from public, anon, authenticated;

create table if not exists public.quiz_categories (
  category_id text primary key,
  title_ar text not null,
  title_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  icon_key text not null,
  accent_color text not null check (accent_color ~ '^#[0-9A-Fa-f]{6}$'),
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

insert into public.quiz_categories
  (category_id,title_ar,title_en,description_ar,description_en,icon_key,accent_color,sort_order)
values
 ('sports','رياضة','Sports','الملاعب والبطولات والرياضات','Games, tournaments and athletes','sports_soccer','#FF7559',10),
 ('culture','ثقافة عامة','General Culture','معلومات توسّع أفقك','Knowledge across arts and culture','auto_stories','#6178E8',20),
 ('history','تاريخ','History','حكايات صنعت العالم','Events, eras and civilizations','account_balance','#B7834F',30),
 ('geography','جغرافيا','Geography','اكتشف العالم','Countries, maps and places','public','#35BFA5',40),
 ('science','علوم','Science','من الذرة إلى الفضاء','From atoms to space','science','#9475D5',50),
 ('technology','تقنية','Technology','عالم يتغيّر بسرعة','Computing and emerging technology','memory','#438DAB',60),
 ('arab_world','العالم العربي','Arab World','بلادنا وثقافتنا','The Arab region, heritage and people','flag','#D9799C',70),
 ('islamic','معرفة إسلامية','Islamic Knowledge','معلومات موثّقة','Reviewed Islamic knowledge','mosque','#6C9A65',80),
 ('mixed','تحدي اليوم','Daily Mix','أسئلة من كل الميادين','A mix across all quiz categories','bolt','#17223B',90)
on conflict (category_id) do update set
 title_ar=excluded.title_ar,
 title_en=excluded.title_en,
 description_ar=excluded.description_ar,
 description_en=excluded.description_en,
 icon_key=excluded.icon_key,
 accent_color=excluded.accent_color,
 sort_order=excluded.sort_order,
 is_active=true,
 updated_at=now();

create table public.quiz_question_sources (
  source_id uuid primary key default gen_random_uuid(),
  source_title text not null,
  source_url text not null,
  publisher text,
  accessed_at timestamptz,
  created_at timestamptz not null default now(),
  constraint quiz_question_sources_https check (source_url ~ '^https://')
);

create table public.quiz_questions (
  question_id uuid primary key default gen_random_uuid(),
  question_code text not null unique,
  category_id text not null references public.quiz_categories(category_id) on delete restrict,
  question_ar text not null,
  question_en text,
  options jsonb not null,
  difficulty smallint not null default 1 check (difficulty between 1 and 4),
  explanation_ar text not null default '',
  explanation_en text not null default '',
  source_id uuid references public.quiz_question_sources(source_id) on delete set null,
  source_label text not null,
  country_code char(2),
  language_code text not null default 'ar' check (language_code in ('ar','en','both')),
  content_status text not null default 'draft'
    check (content_status in ('draft','review','approved','published','archived')),
  content_version integer not null default 1 check (content_version > 0),
  created_by uuid references auth.users(id) on delete set null,
  reviewed_by uuid references auth.users(id) on delete set null,
  reviewed_at timestamptz,
  published_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (jsonb_typeof(options) = 'array' and jsonb_array_length(options) between 2 and 4),
  check (char_length(trim(question_ar)) between 8 and 500)
);

create index quiz_questions_category_status_idx
  on public.quiz_questions(category_id, content_status, difficulty);
create index quiz_questions_published_idx
  on public.quiz_questions(category_id, difficulty, question_id)
  where content_status='published';

create table maydan_private.quiz_answer_keys (
  question_id uuid primary key references public.quiz_questions(question_id) on delete cascade,
  correct_option_key text not null,
  explanation_ar text not null default '',
  explanation_en text not null default '',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table maydan_private.quiz_answer_keys enable row level security;
revoke all on maydan_private.quiz_answer_keys from public, anon, authenticated;

create table public.quiz_admin_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null check (role in ('super_admin','content_manager','content_reviewer','tournament_manager','support_agent')),
  granted_by uuid references auth.users(id) on delete set null,
  granted_at timestamptz not null default now()
);

create table public.quiz_question_reviews (
  review_id uuid primary key default gen_random_uuid(),
  question_id uuid not null references public.quiz_questions(question_id) on delete cascade,
  reviewer_id uuid not null references auth.users(id) on delete restrict,
  decision text not null check (decision in ('approved','rejected','needs_changes')),
  notes text not null default '',
  reviewed_at timestamptz not null default now()
);
create index quiz_question_reviews_question_idx
  on public.quiz_question_reviews(question_id, reviewed_at desc);

create table public.quiz_player_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  username text not null unique,
  display_name text not null default 'لاعب ميدان',
  country_code char(2),
  avatar_key text not null default 'player-default',
  is_public boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (char_length(username) between 3 and 24),
  check (country_code is null or country_code ~ '^[A-Z]{2}$')
);
create unique index quiz_player_username_lower_uidx
  on public.quiz_player_profiles(lower(username));

create table public.quiz_player_stats (
  user_id uuid primary key references auth.users(id) on delete cascade,
  total_xp bigint not null default 0 check (total_xp >= 0),
  total_quizzes integer not null default 0 check (total_quizzes >= 0),
  total_answers integer not null default 0 check (total_answers >= 0),
  correct_answers integer not null default 0 check (correct_answers >= 0),
  solo_wins integer not null default 0 check (solo_wins >= 0),
  team_wins integer not null default 0 check (team_wins >= 0),
  updated_at timestamptz not null default now(),
  check (correct_answers <= total_answers)
);
create index quiz_player_stats_leaderboard_idx
  on public.quiz_player_stats(total_xp desc, correct_answers desc, total_quizzes desc);

create table public.quiz_sessions (
  session_id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  category_id text references public.quiz_categories(category_id) on delete restrict,
  mode text not null default 'solo' check (mode in ('solo','daily','challenge')),
  status text not null default 'in_progress'
    check (status in ('in_progress','completed','abandoned','expired')),
  question_count smallint not null check (question_count between 1 and 20),
  current_question_number smallint not null default 1,
  score integer not null default 0 check (score >= 0),
  correct_count smallint not null default 0 check (correct_count >= 0),
  idempotency_key uuid not null,
  started_at timestamptz not null default now(),
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id,idempotency_key),
  check (current_question_number between 1 and question_count + 1)
);
create index quiz_sessions_user_created_idx
  on public.quiz_sessions(user_id,created_at desc);

create table maydan_private.quiz_session_questions (
  session_id uuid not null references public.quiz_sessions(session_id) on delete cascade,
  question_id uuid not null references public.quiz_questions(question_id) on delete restrict,
  position smallint not null check (position between 1 and 20),
  is_answered boolean not null default false,
  activated_at timestamptz not null default now(),
  primary key (session_id,question_id),
  unique (session_id,position)
);
alter table maydan_private.quiz_session_questions enable row level security;
revoke all on maydan_private.quiz_session_questions from public, anon, authenticated;

create table public.quiz_answers (
  answer_id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.quiz_sessions(session_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  question_id uuid not null references public.quiz_questions(question_id) on delete restrict,
  selected_option_key text not null,
  correct_option_key text not null,
  is_correct boolean not null,
  points_earned integer not null default 0 check (points_earned >= 0),
  elapsed_ms integer not null default 0 check (elapsed_ms between 0 and 120000),
  idempotency_key uuid not null,
  answered_at timestamptz not null default now(),
  unique (session_id,question_id),
  unique (user_id,idempotency_key)
);
create index quiz_answers_user_answered_idx
  on public.quiz_answers(user_id,answered_at desc);

create table public.quiz_daily_challenges (
  challenge_date date primary key,
  category_id text not null references public.quiz_categories(category_id) on delete restrict,
  question_count smallint not null default 5 check (question_count between 1 and 20),
  reward_xp integer not null default 50 check (reward_xp >= 0),
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

create table public.quiz_daily_entries (
  challenge_date date not null references public.quiz_daily_challenges(challenge_date) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid references public.quiz_sessions(session_id) on delete set null,
  score integer not null default 0 check (score >= 0),
  correct_count smallint not null default 0 check (correct_count >= 0),
  completed_at timestamptz,
  primary key (challenge_date,user_id)
);

create table public.quiz_rooms (
  room_id uuid primary key default gen_random_uuid(),
  room_code char(6) not null unique,
  host_user_id uuid not null references auth.users(id) on delete cascade,
  title text not null default 'تحدّي الأصدقاء',
  mode text not null check (mode in ('duel','teams')),
  status text not null default 'waiting'
    check (status in ('waiting','in_progress','completed','cancelled','expired')),
  max_players smallint not null default 4 check (max_players between 2 and 12),
  settings jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  started_at timestamptz,
  completed_at timestamptz
);
create index quiz_rooms_status_created_idx on public.quiz_rooms(status,created_at desc);

create table public.quiz_room_members (
  room_id uuid not null references public.quiz_rooms(room_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null,
  team_number smallint not null default 1 check (team_number between 1 and 2),
  score integer not null default 0 check (score >= 0),
  is_host boolean not null default false,
  joined_at timestamptz not null default now(),
  primary key (room_id,user_id)
);
create index quiz_room_members_user_idx on public.quiz_room_members(user_id,joined_at desc);

create table maydan_private.quiz_room_rounds (
  room_id uuid not null references public.quiz_rooms(room_id) on delete cascade,
  round_number smallint not null check (round_number between 1 and 100),
  question_id uuid not null references public.quiz_questions(question_id) on delete restrict,
  points integer not null default 100 check (points between 50 and 1000),
  status text not null default 'pending' check (status in ('pending','active','completed')),
  activated_at timestamptz not null default now(),
  primary key (room_id,round_number)
);
alter table maydan_private.quiz_room_rounds enable row level security;
revoke all on maydan_private.quiz_room_rounds from public, anon, authenticated;

create table public.quiz_room_answers (
  answer_id uuid primary key default gen_random_uuid(),
  room_id uuid not null,
  round_number smallint not null,
  user_id uuid not null references auth.users(id) on delete cascade,
  selected_option_key text not null,
  is_correct boolean not null,
  points_earned integer not null default 0 check (points_earned >= 0),
  elapsed_ms integer not null default 0 check (elapsed_ms between 0 and 120000),
  idempotency_key uuid not null,
  answered_at timestamptz not null default now(),
  foreign key (room_id,round_number)
    references maydan_private.quiz_room_rounds(room_id,round_number) on delete cascade,
  unique (room_id,round_number,user_id),
  unique (user_id,idempotency_key)
);

create table public.quiz_tournaments (
  tournament_id uuid primary key default gen_random_uuid(),
  title_ar text not null,
  title_en text,
  description_ar text not null default '',
  country_code char(2),
  category_id text references public.quiz_categories(category_id) on delete restrict,
  status text not null default 'draft' check (status in ('draft','registration','active','completed','cancelled')),
  starts_at timestamptz,
  ends_at timestamptz,
  max_players integer not null default 256 check (max_players between 2 and 100000),
  created_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at)
);
create table public.quiz_tournament_entries (
  tournament_id uuid not null references public.quiz_tournaments(tournament_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  score bigint not null default 0 check (score >= 0),
  rank_position integer,
  joined_at timestamptz not null default now(),
  primary key (tournament_id,user_id)
);
create index quiz_tournament_entries_rank_idx
  on public.quiz_tournament_entries(tournament_id,score desc,joined_at);

create or replace function maydan_private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.quiz_admin_roles r
    where r.user_id = (select auth.uid())
      and r.role in ('super_admin','content_manager','content_reviewer','tournament_manager')
  );
$$;

create or replace function maydan_private.is_room_member(p_room_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.quiz_room_members m
    where m.room_id = p_room_id
      and m.user_id = (select auth.uid())
  );
$$;

create or replace function maydan_private.create_quiz_player_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
  v_username text;
begin
  v_name := coalesce(
    nullif(trim(new.raw_user_meta_data ->> 'display_name'),''),
    'لاعب ميدان'
  );
  v_username := 'player_' || substr(replace(new.id::text,'-',''),1,12);

  insert into public.quiz_player_profiles(user_id,username,display_name)
  values(new.id,v_username,left(v_name,24))
  on conflict(user_id) do nothing;

  insert into public.quiz_player_stats(user_id)
  values(new.id)
  on conflict(user_id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created_maydan on auth.users;
create trigger on_auth_user_created_maydan
after insert on auth.users
for each row execute function maydan_private.create_quiz_player_profile();

alter table public.quiz_categories enable row level security;
alter table public.quiz_question_sources enable row level security;
alter table public.quiz_questions enable row level security;
alter table public.quiz_admin_roles enable row level security;
alter table public.quiz_question_reviews enable row level security;
alter table public.quiz_player_profiles enable row level security;
alter table public.quiz_player_stats enable row level security;
alter table public.quiz_sessions enable row level security;
alter table public.quiz_answers enable row level security;
alter table public.quiz_daily_challenges enable row level security;
alter table public.quiz_daily_entries enable row level security;
alter table public.quiz_rooms enable row level security;
alter table public.quiz_room_members enable row level security;
alter table public.quiz_room_answers enable row level security;
alter table public.quiz_tournaments enable row level security;
alter table public.quiz_tournament_entries enable row level security;

create policy quiz_categories_public_read on public.quiz_categories
for select to anon,authenticated using (is_active);
create policy quiz_categories_admin_all on public.quiz_categories
for all to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());

create policy quiz_questions_published_read on public.quiz_questions
for select to anon,authenticated
using (content_status='published' or maydan_private.is_admin());
create policy quiz_questions_admin_write on public.quiz_questions
for all to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());

create policy quiz_sources_admin_all on public.quiz_question_sources
for all to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());
create policy quiz_reviews_admin_all on public.quiz_question_reviews
for all to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());
create policy quiz_admin_roles_super_admin_read on public.quiz_admin_roles
for select to authenticated
using (user_id=(select auth.uid()) or maydan_private.is_admin());

create policy quiz_profile_public_read on public.quiz_player_profiles
for select to anon,authenticated
using (is_public or user_id=(select auth.uid()));
create policy quiz_profile_self_update on public.quiz_player_profiles
for update to authenticated
using (user_id=(select auth.uid()))
with check (user_id=(select auth.uid()));

create policy quiz_stats_self_read on public.quiz_player_stats
for select to authenticated using (user_id=(select auth.uid()));
create policy quiz_sessions_self_read on public.quiz_sessions
for select to authenticated using (user_id=(select auth.uid()));
create policy quiz_answers_self_read on public.quiz_answers
for select to authenticated using (user_id=(select auth.uid()));

create policy quiz_daily_challenges_read on public.quiz_daily_challenges
for select to anon,authenticated using (is_published);
create policy quiz_daily_entries_self_read on public.quiz_daily_entries
for select to authenticated using (user_id=(select auth.uid()));

create policy quiz_rooms_member_read on public.quiz_rooms
for select to authenticated using (maydan_private.is_room_member(room_id));
create policy quiz_room_members_member_read on public.quiz_room_members
for select to authenticated using (maydan_private.is_room_member(room_id));
create policy quiz_room_answers_member_read on public.quiz_room_answers
for select to authenticated using (maydan_private.is_room_member(room_id));

create policy quiz_tournaments_public_read on public.quiz_tournaments
for select to anon,authenticated using (status in ('registration','active','completed'));
create policy quiz_tournaments_admin_write on public.quiz_tournaments
for all to authenticated
using (maydan_private.is_admin())
with check (maydan_private.is_admin());
create policy quiz_tournament_entries_self_read on public.quiz_tournament_entries
for select to authenticated using (user_id=(select auth.uid()));

grant select on public.quiz_categories,public.quiz_questions,public.quiz_daily_challenges,
  public.quiz_tournaments,public.quiz_player_profiles to anon,authenticated;
grant select,update on public.quiz_player_profiles to authenticated;
grant select on public.quiz_sessions,public.quiz_answers,public.quiz_player_stats,
  public.quiz_daily_entries,public.quiz_rooms,public.quiz_room_members,
  public.quiz_room_answers,public.quiz_tournament_entries to authenticated;
grant select,insert,update,delete on public.quiz_categories,public.quiz_questions,
  public.quiz_question_sources,public.quiz_question_reviews,public.quiz_tournaments
  to authenticated;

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
    v_session_id := v_session.session_id;
  else
    select count(*) into v_available
    from public.quiz_questions q
    where (p_category_id='mixed' or q.category_id=p_category_id)
      and q.content_status='published';

    if v_available < p_question_count then
      raise exception 'not_enough_published_questions' using errcode='P0002';
    end if;

    insert into public.quiz_sessions(
      user_id,category_id,mode,status,question_count,idempotency_key
    ) values(
      v_user_id,p_category_id,'solo','in_progress',p_question_count,p_idempotency_key
    ) returning session_id into v_session_id;

    with picked_questions as materialized (
      select q.question_id
      from public.quiz_questions q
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

create or replace function public.start_solo_quiz(
  p_category_id text,
  p_question_count integer default 5,
  p_idempotency_key uuid default gen_random_uuid()
)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select maydan_private.start_solo_quiz(p_category_id,p_question_count,p_idempotency_key);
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
    return jsonb_build_object(
      'is_correct',v_existing.is_correct,
      'correct_option_key',v_existing.correct_option_key,
      'points_earned',v_existing.points_earned,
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
      return jsonb_build_object(
        'is_correct',v_existing.is_correct,
        'correct_option_key',v_existing.correct_option_key,
        'points_earned',v_existing.points_earned,
        'idempotent_replay',true
      );
    end if;
    raise exception 'question_not_current' using errcode='42501';
  end if;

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

  v_correct := p_option_key=v_correct_key;
  v_points := case when v_correct then 100 else 0 end;

  insert into public.quiz_answers(
    session_id,user_id,question_id,selected_option_key,correct_option_key,
    is_correct,points_earned,elapsed_ms,idempotency_key
  ) values (
    p_session_id,v_user_id,p_question_id,p_option_key,v_correct_key,
    v_correct,v_points,p_elapsed_ms,p_idempotency_key
  );

  update maydan_private.quiz_session_questions
  set is_answered=true
  where session_id=p_session_id and question_id=p_question_id;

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
    'idempotent_replay',false
  );
end;
$$;

create or replace function public.submit_solo_quiz_answer(
  p_session_id uuid,
  p_question_id uuid,
  p_option_key text,
  p_elapsed_ms integer,
  p_idempotency_key uuid
)
returns jsonb
language sql
security definer
set search_path = ''
as $$
  select maydan_private.submit_solo_quiz_answer(
    p_session_id,p_question_id,p_option_key,p_elapsed_ms,p_idempotency_key
  );
$$;

create or replace function public.get_quiz_leaderboard(
  p_limit integer default 50,
  p_country_code char(2) default null
)
returns table(
  rank_position bigint,
  user_id uuid,
  username text,
  display_name text,
  country_code char(2),
  total_xp bigint,
  total_quizzes integer
)
language sql
stable
security definer
set search_path = ''
as $$
  select
    row_number() over(order by s.total_xp desc,s.correct_answers desc,s.total_quizzes desc,p.username) as rank_position,
    p.user_id,p.username,p.display_name,p.country_code,s.total_xp,s.total_quizzes
  from public.quiz_player_stats s
  join public.quiz_player_profiles p on p.user_id=s.user_id
  where p.is_public
    and (p_country_code is null or p.country_code=p_country_code)
  order by s.total_xp desc,s.correct_answers desc,s.total_quizzes desc,p.username
  limit greatest(1,least(coalesce(p_limit,50),100));
$$;

create or replace function public.create_quiz_room(
  p_mode text default 'teams',
  p_title text default 'تحدّي الأصدقاء'
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room uuid;
  v_code text;
  v_name text;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if p_mode not in ('teams','duel') then
    raise exception 'invalid_room_mode' using errcode='22023';
  end if;

  loop
    v_code := upper(substr(replace(gen_random_uuid()::text,'-',''),1,6));
    exit when not exists (select 1 from public.quiz_rooms r where r.room_code=v_code);
  end loop;

  select display_name into v_name
  from public.quiz_player_profiles where user_id=v_user;

  insert into public.quiz_rooms(room_code,host_user_id,title,mode)
  values(v_code,v_user,left(coalesce(nullif(trim(p_title),''),'تحدّي الأصدقاء'),60),p_mode)
  returning room_id into v_room;

  insert into public.quiz_room_members(room_id,user_id,display_name,team_number,is_host)
  values(v_room,v_user,coalesce(v_name,'لاعب ميدان'),1,true);

  return jsonb_build_object('room_id',v_room,'room_code',v_code,'mode',p_mode);
end;
$$;

create or replace function public.join_quiz_room(p_room_code text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_room public.quiz_rooms%rowtype;
  v_name text;
  v_members integer;
  v_team integer;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;

  select * into v_room
  from public.quiz_rooms r
  where r.room_code=upper(trim(p_room_code))
  for update;
  if not found or v_room.status <> 'waiting' then
    raise exception 'room_unavailable' using errcode='P0002';
  end if;

  if exists (
    select 1 from public.quiz_room_members m
    where m.room_id=v_room.room_id and m.user_id=v_user
  ) then
    return jsonb_build_object('room_id',v_room.room_id,'room_code',v_room.room_code,'already_joined',true);
  end if;

  select count(*) into v_members
  from public.quiz_room_members m where m.room_id=v_room.room_id;
  if v_members >= v_room.max_players then
    raise exception 'room_full' using errcode='P0002';
  end if;

  select display_name into v_name
  from public.quiz_player_profiles where user_id=v_user;

  if v_room.mode='teams' then
    select case when count(*) filter(where team_number=1) <= count(*) filter(where team_number=2)
      then 1 else 2 end
    into v_team
    from public.quiz_room_members
    where room_id=v_room.room_id;
  else
    v_team := v_members + 1;
  end if;

  insert into public.quiz_room_members(room_id,user_id,display_name,team_number)
  values(v_room.room_id,v_user,coalesce(v_name,'لاعب ميدان'),v_team);

  return jsonb_build_object(
    'room_id',v_room.room_id,
    'room_code',v_room.room_code,
    'team_number',v_team,
    'already_joined',false
  );
end;
$$;

revoke all on function maydan_private.is_admin() from public,anon,authenticated;
revoke all on function maydan_private.is_room_member(uuid) from public,anon,authenticated;
revoke all on function maydan_private.create_quiz_player_profile() from public,anon,authenticated;
revoke all on function maydan_private.start_solo_quiz(text,integer,uuid) from public,anon,authenticated;
revoke all on function maydan_private.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid) from public,anon,authenticated;

revoke all on function public.start_solo_quiz(text,integer,uuid) from public,anon;
revoke all on function public.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid) from public,anon;
revoke all on function public.create_quiz_room(text,text) from public,anon;
revoke all on function public.join_quiz_room(text) from public,anon;
grant execute on function public.start_solo_quiz(text,integer,uuid) to authenticated;
grant execute on function public.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid) to authenticated;
grant execute on function public.create_quiz_room(text,text) to authenticated;
grant execute on function public.join_quiz_room(text) to authenticated;
revoke all on function public.get_quiz_leaderboard(integer,char) from public;
grant execute on function public.get_quiz_leaderboard(integer,char) to anon,authenticated;

grant usage on schema maydan_private to postgres;
revoke all on all tables in schema maydan_private from public,anon,authenticated;
alter default privileges in schema maydan_private
  revoke all on tables from public,anon,authenticated;
