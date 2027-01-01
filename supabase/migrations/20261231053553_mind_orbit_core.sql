-- MIND ORBIT core schema. Additive only; no existing schemas or data are dropped.
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username text not null,
  display_name text not null default 'Player',
  avatar_path text,
  selected_companion_id text,
  player_level integer not null default 1 check (player_level between 1 and 100),
  experience bigint not null default 0 check (experience >= 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint profiles_username_length check (char_length(username) between 3 and 24)
);
create unique index profiles_username_lower_uidx on public.profiles (lower(username));

create table public.user_settings (
  user_id uuid primary key references auth.users(id) on delete cascade,
  language_code text not null default 'ar' check (language_code in ('ar','en')),
  theme_mode text not null default 'system' check (theme_mode in ('system','light','dark')),
  sound_enabled boolean not null default true,
  music_enabled boolean not null default true,
  vibration_enabled boolean not null default true,
  companion_visible boolean not null default true,
  privacy_settings jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

create table public.game_catalog (
  game_id text primary key,
  title_ar text not null,
  title_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  category text not null,
  icon_key text not null,
  stage_target integer not null default 500 check (stage_target > 0),
  is_enabled boolean not null default true,
  display_order integer not null default 0,
  content_version integer not null default 1 check (content_version > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.game_content_versions (
  game_id text not null references public.game_catalog(game_id) on delete restrict,
  content_version integer not null check (content_version > 0),
  pack_hash text not null,
  stage_count integer not null default 0 check (stage_count >= 0),
  released_at timestamptz,
  is_current boolean not null default false,
  primary key (game_id, content_version)
);

create table public.game_stage_catalog (
  stage_id text primary key,
  game_id text not null references public.game_catalog(game_id) on delete restrict,
  stage_number integer not null check (stage_number > 0),
  game_variant text not null,
  difficulty text not null check (difficulty in ('beginner','easy','medium','advanced','expert')),
  puzzle_payload jsonb not null,
  rules jsonb not null default '{}'::jsonb,
  seed bigint,
  content_version integer not null default 1 check (content_version > 0),
  content_hash text not null,
  validation_status text not null default 'draft' check (validation_status in ('draft','validated','published','retired')),
  rating_metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  published_at timestamptz,
  unique (game_id, stage_number, content_version),
  check (jsonb_typeof(puzzle_payload) = 'object')
);
create index game_stage_catalog_game_difficulty_idx
  on public.game_stage_catalog (game_id, difficulty, stage_number)
  where validation_status = 'published';

create table private.stage_answer_keys (
  stage_id text not null references public.game_stage_catalog(stage_id) on delete cascade,
  content_version integer not null,
  answer_payload jsonb not null,
  answer_hash text not null,
  created_at timestamptz not null default now(),
  primary key (stage_id, content_version)
);
create table private.challenge_validation_data (
  challenge_id uuid primary key,
  stage_id text not null references public.game_stage_catalog(stage_id) on delete restrict,
  validator_version integer not null,
  answer_payload jsonb not null,
  created_at timestamptz not null default now()
);

create table public.user_game_progress (
  user_id uuid not null references auth.users(id) on delete cascade,
  game_id text not null references public.game_catalog(game_id) on delete restrict,
  current_stage_number integer not null default 1 check (current_stage_number > 0),
  completed_stages integer not null default 0 check (completed_stages >= 0),
  total_stars integer not null default 0 check (total_stars >= 0),
  best_score bigint not null default 0 check (best_score >= 0),
  last_played_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (user_id, game_id)
);

create table public.game_sessions (
  session_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  game_id text not null references public.game_catalog(game_id) on delete restrict,
  stage_id text not null references public.game_stage_catalog(stage_id) on delete restrict,
  session_state text not null check (session_state in ('created','in_progress','paused','completed','abandoned','pending_sync','synced')),
  snapshot jsonb not null default '{}'::jsonb,
  elapsed_seconds integer not null default 0 check (elapsed_seconds >= 0),
  move_count integer not null default 0 check (move_count >= 0),
  error_count integer not null default 0 check (error_count >= 0),
  hint_count integer not null default 0 check (hint_count >= 0),
  content_version integer not null,
  started_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  completed_at timestamptz
);
create index game_sessions_user_state_idx on public.game_sessions (user_id, session_state, updated_at desc);

create table public.stage_attempts (
  attempt_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  stage_id text not null references public.game_stage_catalog(stage_id) on delete restrict,
  session_id uuid references public.game_sessions(session_id) on delete set null,
  idempotency_key uuid not null,
  attempt_payload jsonb not null default '{}'::jsonb,
  is_correct boolean not null default false,
  elapsed_seconds integer not null default 0 check (elapsed_seconds >= 0),
  move_count integer not null default 0 check (move_count >= 0),
  error_count integer not null default 0 check (error_count >= 0),
  hint_count integer not null default 0 check (hint_count >= 0),
  created_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);
create index stage_attempts_user_stage_idx on public.stage_attempts (user_id, stage_id, created_at desc);

create table public.stage_results (
  result_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  stage_id text not null references public.game_stage_catalog(stage_id) on delete restrict,
  session_id uuid references public.game_sessions(session_id) on delete set null,
  stars smallint not null check (stars between 0 and 3),
  score bigint not null default 0 check (score >= 0),
  elapsed_seconds integer not null default 0 check (elapsed_seconds >= 0),
  error_count integer not null default 0 check (error_count >= 0),
  hint_count integer not null default 0 check (hint_count >= 0),
  verified boolean not null default false,
  reward_granted boolean not null default false,
  created_at timestamptz not null default now()
);
create index stage_results_user_created_idx on public.stage_results (user_id, created_at desc);
create index stage_results_verified_idx on public.stage_results (stage_id, verified) where verified = true;

create table public.player_wallets (
  user_id uuid primary key references auth.users(id) on delete cascade,
  available_balance bigint not null default 0 check (available_balance >= 0),
  reserved_balance bigint not null default 0 check (reserved_balance >= 0),
  updated_at timestamptz not null default now()
);
create table public.wallet_ledger (
  transaction_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  amount bigint not null check (amount <> 0),
  transaction_type text not null check (transaction_type in ('stage_reward','task_reward','achievement_reward','challenge_reward','purchase','refund','adjustment')),
  source text not null,
  reference_id text,
  idempotency_key uuid not null,
  created_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);
create index wallet_ledger_user_created_idx on public.wallet_ledger (user_id, created_at desc);

create table public.task_templates (
  task_template_id text primary key,
  title_ar text not null,
  title_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  cadence text not null check (cadence in ('daily','weekly','one_time')),
  task_type text not null,
  target_value integer not null check (target_value > 0),
  reward_xp integer not null default 0 check (reward_xp >= 0),
  reward_coins integer not null default 0 check (reward_coins >= 0),
  is_active boolean not null default true
);
create table public.user_tasks (
  user_task_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  task_template_id text not null references public.task_templates(task_template_id) on delete restrict,
  current_value integer not null default 0 check (current_value >= 0),
  target_value integer not null check (target_value > 0),
  status text not null default 'assigned' check (status in ('assigned','in_progress','completed','claimed','expired')),
  start_at timestamptz not null,
  end_at timestamptz not null,
  claimed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, task_template_id, start_at),
  check (end_at > start_at)
);
create index user_tasks_user_status_idx on public.user_tasks (user_id, status, end_at);

create table public.task_progress_events (
  event_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  user_task_id uuid references public.user_tasks(user_task_id) on delete cascade,
  event_type text not null,
  event_payload jsonb not null default '{}'::jsonb,
  idempotency_key uuid not null,
  created_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);
create table public.task_reward_claims (
  claim_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  user_task_id uuid not null references public.user_tasks(user_task_id) on delete restrict,
  idempotency_key uuid not null,
  reward_xp integer not null check (reward_xp >= 0),
  reward_coins integer not null check (reward_coins >= 0),
  claimed_at timestamptz not null default now(),
  unique (user_id, user_task_id),
  unique (user_id, idempotency_key)
);

create table public.achievement_catalog (
  achievement_id text primary key,
  title_ar text not null,
  title_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  condition_type text not null,
  target_value integer not null check (target_value > 0),
  tier text not null check (tier in ('bronze','silver','gold','diamond','legendary')),
  reward_xp integer not null default 0 check (reward_xp >= 0),
  reward_coins integer not null default 0 check (reward_coins >= 0),
  is_hidden boolean not null default false,
  is_active boolean not null default true
);
create table public.user_achievements (
  user_id uuid not null references auth.users(id) on delete cascade,
  achievement_id text not null references public.achievement_catalog(achievement_id) on delete restrict,
  progress_value integer not null default 0 check (progress_value >= 0),
  unlocked_at timestamptz,
  created_at timestamptz not null default now(),
  primary key (user_id, achievement_id)
);

create table public.companion_catalog (
  companion_id text primary key,
  name_ar text not null,
  name_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  asset_path text not null,
  animation_manifest jsonb not null default '{}'::jsonb,
  rarity text not null default 'common' check (rarity in ('common','uncommon','rare','epic','legendary')),
  coin_price bigint not null default 0 check (coin_price >= 0),
  is_starter boolean not null default false,
  is_active boolean not null default true
);
create table public.cosmetics_catalog (
  cosmetic_id text primary key,
  name_ar text not null,
  name_en text not null,
  category text not null check (category in ('outfit','hat','glasses','accessory','skin','background','effect','animation')),
  rarity text not null default 'common' check (rarity in ('common','uncommon','rare','epic','legendary')),
  asset_path text not null,
  coin_price bigint not null default 0 check (coin_price >= 0),
  is_active boolean not null default true
);
create table public.player_companions (
  user_id uuid not null references auth.users(id) on delete cascade,
  companion_id text not null references public.companion_catalog(companion_id) on delete restrict,
  acquired_at timestamptz not null default now(),
  primary key (user_id, companion_id)
);
create table public.companion_customizations (
  user_id uuid primary key references auth.users(id) on delete cascade,
  active_companion_id text references public.companion_catalog(companion_id) on delete set null,
  equipped_cosmetics jsonb not null default '[]'::jsonb,
  display_scale numeric(4,2) not null default 1.0 check (display_scale between 0.5 and 2.0),
  position_x numeric(5,4) not null default 0.9 check (position_x between 0 and 1),
  position_y numeric(5,4) not null default 0.8 check (position_y between 0 and 1),
  visible boolean not null default true,
  updated_at timestamptz not null default now()
);

create table public.shop_catalog (
  item_id text primary key,
  title_ar text not null,
  title_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  category text not null check (category in ('companion','outfit','hat','glasses','accessory','skin','background','effect','animation')),
  rarity text not null default 'common' check (rarity in ('common','uncommon','rare','epic','legendary')),
  coin_price bigint not null check (coin_price >= 0),
  asset_path text not null,
  is_stackable boolean not null default false,
  is_active boolean not null default true,
  release_version integer not null default 1 check (release_version > 0)
);
create table public.player_inventory (
  user_id uuid not null references auth.users(id) on delete cascade,
  item_id text not null references public.shop_catalog(item_id) on delete restrict,
  quantity integer not null default 1 check (quantity > 0),
  acquired_at timestamptz not null default now(),
  primary key (user_id, item_id)
);
create table public.purchase_history (
  purchase_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  item_id text not null references public.shop_catalog(item_id) on delete restrict,
  amount_paid bigint not null check (amount_paid >= 0),
  idempotency_key uuid not null,
  status text not null check (status in ('confirmed','refunded')),
  created_at timestamptz not null default now(),
  unique (user_id, idempotency_key)
);
create index purchase_history_user_created_idx on public.purchase_history (user_id, created_at desc);

create table public.friend_requests (
  request_id uuid primary key,
  from_user_id uuid not null references auth.users(id) on delete cascade,
  to_user_id uuid not null references auth.users(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','rejected','cancelled','blocked')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (from_user_id <> to_user_id)
);
create unique index friend_requests_pending_pair_uidx
  on public.friend_requests (least(from_user_id, to_user_id), greatest(from_user_id, to_user_id))
  where status = 'pending';
create table public.friendships (
  user_low uuid not null references auth.users(id) on delete cascade,
  user_high uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_low, user_high),
  check (user_low < user_high)
);
create table public.blocked_users (
  blocker_user_id uuid not null references auth.users(id) on delete cascade,
  blocked_user_id uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_user_id, blocked_user_id),
  check (blocker_user_id <> blocked_user_id)
);

create table public.friend_challenges (
  challenge_id uuid primary key,
  creator_user_id uuid not null references auth.users(id) on delete cascade,
  game_id text not null references public.game_catalog(game_id) on delete restrict,
  stage_id text not null references public.game_stage_catalog(stage_id) on delete restrict,
  content_version integer not null,
  competition_type text not null check (competition_type in ('first_correct','fewest_errors','fewest_moves','score')),
  status text not null default 'pending' check (status in ('pending','accepted','in_progress','completed','cancelled','expired')),
  starts_at timestamptz,
  ends_at timestamptz,
  created_at timestamptz not null default now(),
  check (ends_at is null or starts_at is null or ends_at > starts_at)
);
create table public.challenge_participants (
  challenge_id uuid not null references public.friend_challenges(challenge_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  accepted_at timestamptz,
  joined_at timestamptz,
  primary key (challenge_id, user_id)
);
create table public.challenge_results (
  result_id uuid primary key,
  challenge_id uuid not null references public.friend_challenges(challenge_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  result_payload jsonb not null default '{}'::jsonb,
  verified boolean not null default false,
  score bigint not null default 0,
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  unique (challenge_id, user_id)
);

create table public.daily_challenges (
  daily_challenge_id uuid primary key,
  challenge_date date not null unique,
  game_id text not null references public.game_catalog(game_id) on delete restrict,
  stage_id text not null references public.game_stage_catalog(stage_id) on delete restrict,
  content_version integer not null,
  reward_xp integer not null default 0 check (reward_xp >= 0),
  reward_coins integer not null default 0 check (reward_coins >= 0),
  created_at timestamptz not null default now()
);
create table public.daily_challenge_entries (
  daily_challenge_id uuid not null references public.daily_challenges(daily_challenge_id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  result_id uuid references public.stage_results(result_id) on delete set null,
  status text not null default 'started' check (status in ('started','completed','claimed')),
  created_at timestamptz not null default now(),
  completed_at timestamptz,
  primary key (daily_challenge_id, user_id)
);

create table public.in_app_notifications (
  notification_id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  notification_type text not null,
  title_ar text not null,
  title_en text not null,
  body_ar text not null default '',
  body_en text not null default '',
  payload jsonb not null default '{}'::jsonb,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index in_app_notifications_user_created_idx on public.in_app_notifications (user_id, created_at desc);
create table public.sync_receipts (
  user_id uuid not null references auth.users(id) on delete cascade,
  operation_id uuid not null,
  entity_type text not null,
  entity_id text not null,
  accepted_at timestamptz not null default now(),
  response_payload jsonb not null default '{}'::jsonb,
  primary key (user_id, operation_id)
);
create table public.player_statistics (
  user_id uuid primary key references auth.users(id) on delete cascade,
  games_played integer not null default 0 check (games_played >= 0),
  stages_completed integer not null default 0 check (stages_completed >= 0),
  verified_wins integer not null default 0 check (verified_wins >= 0),
  total_play_seconds bigint not null default 0 check (total_play_seconds >= 0),
  updated_at timestamptz not null default now()
);

create index profiles_level_idx on public.profiles (player_level desc, experience desc);
create index friend_challenges_status_idx on public.friend_challenges (status, created_at desc);
create index challenge_participants_user_idx on public.challenge_participants (user_id, challenge_id);
create index user_achievements_unlocked_idx on public.user_achievements (user_id, unlocked_at desc);
