-- MIND ORBIT social RPCs, synchronization, player identity and privacy-safe discovery.
alter table public.profiles
  add column if not exists friend_code text not null
  default upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 10));

create unique index if not exists profiles_friend_code_uidx
  on public.profiles (friend_code);

create table if not exists public.weekly_challenges (
  weekly_challenge_id uuid primary key default gen_random_uuid(),
  week_start date not null unique,
  title_ar text not null,
  title_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  target_value integer not null check (target_value > 0),
  reward_xp integer not null default 0 check (reward_xp >= 0),
  reward_coins integer not null default 0 check (reward_coins >= 0),
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.player_devices (
  device_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  platform text not null check (platform in ('android','ios','web')),
  device_label text,
  last_seen_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  unique (user_id, device_id)
);
create index if not exists player_devices_user_idx
  on public.player_devices (user_id, last_seen_at desc);

create table if not exists public.account_links (
  account_link_id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  local_guest_id text not null,
  link_status text not null default 'linked'
    check (link_status in ('pending','linked','conflict','revoked')),
  linked_at timestamptz not null default now(),
  unique (local_guest_id),
  unique (user_id, local_guest_id),
  check (length(trim(local_guest_id)) between 8 and 128)
);

create table if not exists public.notification_preferences (
  user_id uuid primary key references auth.users(id) on delete cascade,
  in_app_enabled boolean not null default true,
  friend_requests_enabled boolean not null default true,
  challenge_updates_enabled boolean not null default true,
  achievement_updates_enabled boolean not null default true,
  updated_at timestamptz not null default now()
);

create table if not exists public.user_reports (
  report_id uuid primary key default gen_random_uuid(),
  reporter_user_id uuid not null references auth.users(id) on delete cascade,
  reported_user_id uuid references auth.users(id) on delete set null,
  report_type text not null,
  report_reason text not null,
  report_payload jsonb not null default '{}'::jsonb,
  status text not null default 'open'
    check (status in ('open','reviewing','resolved','dismissed')),
  created_at timestamptz not null default now(),
  check (reported_user_id is null or reported_user_id <> reporter_user_id)
);

create table if not exists public.challenge_events (
  event_id uuid primary key default gen_random_uuid(),
  challenge_id uuid not null references public.friend_challenges(challenge_id) on delete cascade,
  actor_user_id uuid not null references auth.users(id) on delete cascade,
  event_type text not null,
  event_payload jsonb not null default '{}'::jsonb,
  idempotency_key uuid not null,
  created_at timestamptz not null default now(),
  unique (actor_user_id, idempotency_key)
);
create index if not exists challenge_events_challenge_created_idx
  on public.challenge_events (challenge_id, created_at);

create table if not exists public.achievement_reward_claims (
  user_id uuid not null references auth.users(id) on delete cascade,
  achievement_id text not null references public.achievement_catalog(achievement_id) on delete restrict,
  claim_id uuid not null default gen_random_uuid(),
  claimed_at timestamptz not null default now(),
  primary key (user_id, achievement_id),
  unique (claim_id)
);

alter table public.weekly_challenges enable row level security;
alter table public.player_devices enable row level security;
alter table public.account_links enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.user_reports enable row level security;
alter table public.challenge_events enable row level security;
alter table public.achievement_reward_claims enable row level security;

create policy weekly_challenges_read on public.weekly_challenges
  for select to anon, authenticated using (is_active);
create policy player_devices_self_read on public.player_devices
  for select to authenticated using ((select auth.uid()) = user_id);
create policy player_devices_self_insert on public.player_devices
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy player_devices_self_update on public.player_devices
  for update to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy account_links_self_read on public.account_links
  for select to authenticated using ((select auth.uid()) = user_id);
create policy notification_preferences_self_all on public.notification_preferences
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy user_reports_self_insert on public.user_reports
  for insert to authenticated with check ((select auth.uid()) = reporter_user_id);
create policy user_reports_self_read on public.user_reports
  for select to authenticated using ((select auth.uid()) = reporter_user_id);
create policy challenge_events_participant_read on public.challenge_events
  for select to authenticated using (
    exists (
      select 1 from public.challenge_participants cp
      where cp.challenge_id = challenge_events.challenge_id
        and cp.user_id = (select auth.uid())
    )
  );
create policy achievement_reward_claims_self_read on public.achievement_reward_claims
  for select to authenticated using ((select auth.uid()) = user_id);

grant select on public.weekly_challenges to anon, authenticated;
grant select, insert, update on public.player_devices to authenticated;
grant select on public.account_links to authenticated;
grant select, insert, update on public.notification_preferences to authenticated;
grant select, insert on public.user_reports to authenticated;
grant select on public.challenge_events, public.achievement_reward_claims to authenticated;

create or replace function public.search_players(
  p_query text,
  p_limit integer default 20
)
returns table (
  user_id uuid,
  username text,
  friend_code text,
  display_name text,
  player_level integer,
  selected_companion_id text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_query text := lower(trim(coalesce(p_query, '')));
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if length(v_query) < 3 then
    raise exception 'search_query_too_short' using errcode = '22023';
  end if;

  return query
  select p.id, p.username, p.friend_code, p.display_name,
         p.player_level, p.selected_companion_id
  from public.profiles p
  left join public.user_settings us on us.user_id = p.id
  where p.id <> v_uid
    and coalesce((us.privacy_settings ->> 'discoverable')::boolean, true)
    and (
      lower(p.username) like v_query || '%'
      or upper(p.friend_code) = upper(trim(p_query))
    )
    and not exists (
      select 1 from public.blocked_users b
      where (b.blocker_user_id = v_uid and b.blocked_user_id = p.id)
         or (b.blocker_user_id = p.id and b.blocked_user_id = v_uid)
    )
  order by
    case when upper(p.friend_code) = upper(trim(p_query)) then 0 else 1 end,
    lower(p.username)
  limit greatest(1, least(coalesce(p_limit, 20), 50));
end;
$$;
revoke all on function public.search_players(text,integer) from public, anon;
grant execute on function public.search_players(text,integer) to authenticated;

create or replace function public.create_friend_request(p_friend_code text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_target uuid;
  v_request_id uuid := gen_random_uuid();
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_friend_code is null or length(trim(p_friend_code)) < 3 then
    raise exception 'invalid_friend_code' using errcode = '22023';
  end if;

  select id into v_target
  from public.profiles
  where upper(friend_code) = upper(trim(p_friend_code))
     or lower(username) = lower(trim(p_friend_code))
  limit 1;
  if v_target is null then
    raise exception 'player_not_found' using errcode = 'P0002';
  end if;
  if v_target = v_uid then
    raise exception 'cannot_add_self' using errcode = '22023';
  end if;
  if exists (
    select 1 from public.blocked_users
    where (blocker_user_id = v_uid and blocked_user_id = v_target)
       or (blocker_user_id = v_target and blocked_user_id = v_uid)
  ) then
    raise exception 'friendship_not_allowed' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.friendships
    where user_low = least(v_uid, v_target)
      and user_high = greatest(v_uid, v_target)
  ) then
    raise exception 'already_friends' using errcode = '23505';
  end if;

  insert into public.friend_requests(request_id, from_user_id, to_user_id, status)
  values (v_request_id, v_uid, v_target, 'pending');
  return v_request_id;
end;
$$;
revoke all on function public.create_friend_request(text) from public, anon;
grant execute on function public.create_friend_request(text) to authenticated;

create or replace function public.respond_friend_request(
  p_request_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_request public.friend_requests%rowtype;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  select * into v_request
  from public.friend_requests
  where request_id = p_request_id
  for update;
  if not found or v_request.to_user_id <> v_uid then
    raise exception 'friend_request_not_found' using errcode = '42501';
  end if;
  if v_request.status <> 'pending' then
    return jsonb_build_object('success', false, 'status', v_request.status);
  end if;
  if exists (
    select 1 from public.blocked_users
    where (blocker_user_id = v_uid and blocked_user_id = v_request.from_user_id)
       or (blocker_user_id = v_request.from_user_id and blocked_user_id = v_uid)
  ) then
    update public.friend_requests set status = 'blocked', updated_at = now()
    where request_id = p_request_id;
    return jsonb_build_object('success', false, 'status', 'blocked');
  end if;

  if p_accept then
    insert into public.friendships(user_low, user_high)
    values (least(v_uid, v_request.from_user_id), greatest(v_uid, v_request.from_user_id))
    on conflict do nothing;
    update public.friend_requests set status = 'accepted', updated_at = now()
    where request_id = p_request_id;
    return jsonb_build_object('success', true, 'status', 'accepted');
  end if;

  update public.friend_requests set status = 'rejected', updated_at = now()
  where request_id = p_request_id;
  return jsonb_build_object('success', true, 'status', 'rejected');
end;
$$;
revoke all on function public.respond_friend_request(uuid,boolean) from public, anon;
grant execute on function public.respond_friend_request(uuid,boolean) to authenticated;

create or replace function public.remove_friend(p_friend_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_deleted integer;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_friend_user_id is null or p_friend_user_id = v_uid then
    raise exception 'invalid_friend_user_id' using errcode = '22023';
  end if;
  delete from public.friendships
  where user_low = least(v_uid, p_friend_user_id)
    and user_high = greatest(v_uid, p_friend_user_id);
  get diagnostics v_deleted = row_count;
  return v_deleted > 0;
end;
$$;
revoke all on function public.remove_friend(uuid) from public, anon;
grant execute on function public.remove_friend(uuid) to authenticated;

create or replace function public.block_user(p_blocked_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_blocked_user_id is null or p_blocked_user_id = v_uid then
    raise exception 'invalid_block_target' using errcode = '22023';
  end if;
  insert into public.blocked_users(blocker_user_id, blocked_user_id)
  values (v_uid, p_blocked_user_id)
  on conflict do nothing;
  delete from public.friendships
  where user_low = least(v_uid, p_blocked_user_id)
    and user_high = greatest(v_uid, p_blocked_user_id);
  update public.friend_requests
  set status = 'blocked', updated_at = now()
  where status = 'pending'
    and ((from_user_id = v_uid and to_user_id = p_blocked_user_id)
      or (from_user_id = p_blocked_user_id and to_user_id = v_uid));
  return true;
end;
$$;
revoke all on function public.block_user(uuid) from public, anon;
grant execute on function public.block_user(uuid) to authenticated;

create or replace function public.create_friend_challenge(
  p_friend_user_id uuid,
  p_game_id text,
  p_stage_id text,
  p_competition_type text,
  p_ends_at timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_challenge_id uuid := gen_random_uuid();
  v_stage public.game_stage_catalog%rowtype;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_friend_user_id is null or p_friend_user_id = v_uid then
    raise exception 'invalid_challenge_friend' using errcode = '22023';
  end if;
  if p_competition_type not in ('first_correct','fewest_errors','fewest_moves','score') then
    raise exception 'invalid_competition_type' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.friendships
    where user_low = least(v_uid, p_friend_user_id)
      and user_high = greatest(v_uid, p_friend_user_id)
  ) then
    raise exception 'friendship_required' using errcode = '42501';
  end if;
  if exists (
    select 1 from public.blocked_users
    where (blocker_user_id = v_uid and blocked_user_id = p_friend_user_id)
       or (blocker_user_id = p_friend_user_id and blocked_user_id = v_uid)
  ) then
    raise exception 'challenge_not_allowed' using errcode = '42501';
  end if;

  select * into v_stage from public.game_stage_catalog
  where stage_id = p_stage_id
    and game_id = p_game_id
    and validation_status = 'published';
  if not found then
    raise exception 'stage_not_available' using errcode = 'P0002';
  end if;
  if p_ends_at is not null and p_ends_at <= now() then
    raise exception 'invalid_challenge_end_time' using errcode = '22023';
  end if;

  insert into public.friend_challenges(
    challenge_id, creator_user_id, game_id, stage_id, content_version,
    competition_type, status, starts_at, ends_at
  ) values (
    v_challenge_id, v_uid, p_game_id, p_stage_id, v_stage.content_version,
    p_competition_type, 'pending', now(), p_ends_at
  );
  insert into public.challenge_participants(challenge_id, user_id, accepted_at, joined_at)
  values
    (v_challenge_id, v_uid, now(), now()),
    (v_challenge_id, p_friend_user_id, null, null);
  return v_challenge_id;
end;
$$;
revoke all on function public.create_friend_challenge(uuid,text,text,text,timestamptz) from public, anon;
grant execute on function public.create_friend_challenge(uuid,text,text,text,timestamptz) to authenticated;

create or replace function public.respond_friend_challenge(
  p_challenge_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_challenge public.friend_challenges%rowtype;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  select * into v_challenge from public.friend_challenges
  where challenge_id = p_challenge_id
  for update;
  if not found or v_challenge.creator_user_id = v_uid then
    raise exception 'challenge_invitation_not_found' using errcode = '42501';
  end if;
  if not exists (
    select 1 from public.challenge_participants
    where challenge_id = p_challenge_id and user_id = v_uid
  ) then
    raise exception 'not_a_challenge_participant' using errcode = '42501';
  end if;
  if v_challenge.status <> 'pending' then
    return jsonb_build_object('success', false, 'status', v_challenge.status);
  end if;

  if p_accept then
    update public.challenge_participants
    set accepted_at = now(), joined_at = now()
    where challenge_id = p_challenge_id and user_id = v_uid;
    update public.friend_challenges set status = 'accepted'
    where challenge_id = p_challenge_id;
    return jsonb_build_object('success', true, 'status', 'accepted');
  end if;

  update public.friend_challenges set status = 'cancelled'
  where challenge_id = p_challenge_id;
  return jsonb_build_object('success', true, 'status', 'cancelled');
end;
$$;
revoke all on function public.respond_friend_challenge(uuid,boolean) from public, anon;
grant execute on function public.respond_friend_challenge(uuid,boolean) to authenticated;

create or replace function public.sync_game_session(
  p_operation_id uuid,
  p_session_id uuid,
  p_game_id text,
  p_stage_id text,
  p_session_state text,
  p_snapshot jsonb,
  p_elapsed_seconds integer default 0,
  p_move_count integer default 0,
  p_error_count integer default 0,
  p_hint_count integer default 0,
  p_content_version integer default 1
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_existing public.game_sessions%rowtype;
  v_rows integer;
  v_receipt public.sync_receipts%rowtype;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_operation_id is null or p_session_id is null or p_snapshot is null
     or p_session_state not in ('created','in_progress','paused','completed','abandoned','pending_sync','synced')
     or coalesce(p_elapsed_seconds,0) < 0 or coalesce(p_move_count,0) < 0
     or coalesce(p_error_count,0) < 0 or coalesce(p_hint_count,0) < 0
     or coalesce(p_content_version,0) < 1 then
    raise exception 'invalid_sync_payload' using errcode = '22023';
  end if;

  select * into v_receipt from public.sync_receipts
  where user_id = v_uid and operation_id = p_operation_id;
  if found then
    return jsonb_build_object('success', true, 'already_processed', true,
      'response', v_receipt.response_payload);
  end if;

  select * into v_existing from public.game_sessions
  where session_id = p_session_id
  for update;
  if found and v_existing.user_id <> v_uid then
    raise exception 'session_owner_mismatch' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.game_stage_catalog
    where stage_id = p_stage_id and game_id = p_game_id
      and content_version = p_content_version
      and validation_status = 'published'
  ) then
    raise exception 'stage_not_published_for_version' using errcode = 'P0002';
  end if;

  insert into public.game_sessions(
    session_id, user_id, game_id, stage_id, session_state, snapshot,
    elapsed_seconds, move_count, error_count, hint_count, content_version, updated_at
  ) values (
    p_session_id, v_uid, p_game_id, p_stage_id, p_session_state, p_snapshot,
    p_elapsed_seconds, p_move_count, p_error_count, p_hint_count, p_content_version, now()
  )
  on conflict (session_id) do update
  set session_state = case
        when public.game_sessions.session_state = 'completed' then 'completed'
        else excluded.session_state end,
      snapshot = case
        when public.game_sessions.session_state = 'completed' then public.game_sessions.snapshot
        else excluded.snapshot end,
      elapsed_seconds = greatest(public.game_sessions.elapsed_seconds, excluded.elapsed_seconds),
      move_count = greatest(public.game_sessions.move_count, excluded.move_count),
      error_count = greatest(public.game_sessions.error_count, excluded.error_count),
      hint_count = greatest(public.game_sessions.hint_count, excluded.hint_count),
      updated_at = now()
  where public.game_sessions.user_id = excluded.user_id;
  get diagnostics v_rows = row_count;
  if v_rows = 0 then
    raise exception 'session_not_synced' using errcode = '42501';
  end if;

  insert into public.sync_receipts(
    user_id, operation_id, entity_type, entity_id, response_payload
  ) values (
    v_uid, p_operation_id, 'game_session', p_session_id::text,
    jsonb_build_object('success', true, 'session_id', p_session_id)
  );

  return jsonb_build_object('success', true, 'already_processed', false,
    'session_id', p_session_id);
end;
$$;
revoke all on function public.sync_game_session(uuid,uuid,text,text,text,jsonb,integer,integer,integer,integer,integer)
  from public, anon;
grant execute on function public.sync_game_session(uuid,uuid,text,text,text,jsonb,integer,integer,integer,integer,integer)
  to authenticated;

create or replace function public.get_leaderboard(
  p_limit integer default 50,
  p_game_id text default null
)
returns table (
  rank bigint,
  user_id uuid,
  username text,
  display_name text,
  player_level integer,
  experience bigint,
  stages_completed bigint,
  verified_wins integer
)
language sql
security definer
set search_path = ''
as $$
  select
    row_number() over (order by p.experience desc, s.verified_wins desc, p.id) as rank,
    p.id as user_id,
    p.username,
    p.display_name,
    p.player_level,
    p.experience,
    coalesce(sum(gp.completed_stages),0)::bigint as stages_completed,
    coalesce(s.verified_wins,0) as verified_wins
  from public.profiles p
  left join public.user_settings us on us.user_id = p.id
  left join public.player_statistics s on s.user_id = p.id
  left join public.user_game_progress gp
    on gp.user_id = p.id and (p_game_id is null or gp.game_id = p_game_id)
  where coalesce((us.privacy_settings ->> 'leaderboard_visible')::boolean, true)
    and not exists (
      select 1 from public.blocked_users b
      where (b.blocker_user_id = auth.uid() and b.blocked_user_id = p.id)
         or (b.blocker_user_id = p.id and b.blocked_user_id = auth.uid())
    )
  group by p.id, p.username, p.display_name, p.player_level,
           p.experience, s.verified_wins
  order by p.experience desc, s.verified_wins desc, p.id
  limit greatest(1, least(coalesce(p_limit,50),100));
$$;
revoke all on function public.get_leaderboard(integer,text) from public, anon;
grant execute on function public.get_leaderboard(integer,text) to authenticated;

create or replace function public.equip_companion(p_companion_id text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if not exists (
    select 1 from public.player_companions
    where user_id = v_uid and companion_id = p_companion_id
  ) then
    raise exception 'companion_not_owned' using errcode = '42501';
  end if;
  insert into public.companion_customizations(user_id, active_companion_id)
  values (v_uid, p_companion_id)
  on conflict (user_id) do update
    set active_companion_id = excluded.active_companion_id, updated_at = now();
  update public.profiles set selected_companion_id = p_companion_id, updated_at = now()
  where id = v_uid;
  return true;
end;
$$;
revoke all on function public.equip_companion(text) from public, anon;
grant execute on function public.equip_companion(text) to authenticated;

create or replace function public.claim_achievement(p_achievement_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_achievement public.achievement_catalog%rowtype;
  v_wallet bigint;
  v_claim_id uuid := gen_random_uuid();
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  select * into v_achievement from public.achievement_catalog
  where achievement_id = p_achievement_id and is_active;
  if not found then
    raise exception 'achievement_not_found' using errcode = 'P0002';
  end if;
  if not exists (
    select 1 from public.user_achievements
    where user_id = v_uid and achievement_id = p_achievement_id
      and unlocked_at is not null and progress_value >= v_achievement.target_value
  ) then
    raise exception 'achievement_not_unlocked' using errcode = 'P0001';
  end if;

  select available_balance into v_wallet from public.player_wallets
  where user_id = v_uid for update;
  if not found then
    raise exception 'wallet_not_found' using errcode = 'P0002';
  end if;

  insert into public.achievement_reward_claims(user_id, achievement_id, claim_id)
  values (v_uid, p_achievement_id, v_claim_id)
  on conflict (user_id, achievement_id) do nothing;
  if not found then
    return jsonb_build_object('success', true, 'already_claimed', true);
  end if;

  update public.player_wallets
  set available_balance = available_balance + v_achievement.reward_coins,
      updated_at = now()
  where user_id = v_uid;
  update public.profiles
  set experience = experience + v_achievement.reward_xp,
      updated_at = now()
  where id = v_uid;

  if v_achievement.reward_coins > 0 then
    insert into public.wallet_ledger(
      transaction_id,user_id,amount,transaction_type,source,reference_id,idempotency_key
    ) values (
      gen_random_uuid(),v_uid,v_achievement.reward_coins,'achievement_reward',
      'achievement',p_achievement_id,v_claim_id
    );
  end if;
  return jsonb_build_object('success',true,'already_claimed',false,
    'reward_xp',v_achievement.reward_xp,'reward_coins',v_achievement.reward_coins,
    'balance_after',v_wallet+v_achievement.reward_coins);
end;
$$;
revoke all on function public.claim_achievement(text) from public, anon;
grant execute on function public.claim_achievement(text) to authenticated;

-- Publish only durable, user-scoped event tables; repeated application is harmless.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin
      alter publication supabase_realtime add table public.friend_requests;
    exception when duplicate_object then null;
    end;
    begin
      alter publication supabase_realtime add table public.friend_challenges;
    exception when duplicate_object then null;
    end;
    begin
      alter publication supabase_realtime add table public.challenge_participants;
    exception when duplicate_object then null;
    end;
    begin
      alter publication supabase_realtime add table public.in_app_notifications;
    exception when duplicate_object then null;
    end;
  end if;
end
$$;
