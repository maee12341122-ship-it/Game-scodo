-- Cover foreign-key lookups with indexes. Existing indexes are kept, not dropped.
create index if not exists challenge_validation_data_stage_idx
  on private.challenge_validation_data (stage_id);
create index if not exists blocked_users_blocked_user_idx
  on public.blocked_users (blocked_user_id);
create index if not exists challenge_results_user_idx
  on public.challenge_results (user_id);
create index if not exists companion_customizations_active_companion_idx
  on public.companion_customizations (active_companion_id)
  where active_companion_id is not null;
create index if not exists daily_challenge_entries_result_idx
  on public.daily_challenge_entries (result_id)
  where result_id is not null;
create index if not exists daily_challenge_entries_user_idx
  on public.daily_challenge_entries (user_id);
create index if not exists daily_challenges_game_idx
  on public.daily_challenges (game_id);
create index if not exists daily_challenges_stage_idx
  on public.daily_challenges (stage_id);
create index if not exists friend_challenges_creator_idx
  on public.friend_challenges (creator_user_id, created_at desc);
create index if not exists friend_challenges_game_idx
  on public.friend_challenges (game_id);
create index if not exists friend_challenges_stage_idx
  on public.friend_challenges (stage_id);
create index if not exists friend_requests_from_user_idx
  on public.friend_requests (from_user_id, created_at desc);
create index if not exists friend_requests_to_user_idx
  on public.friend_requests (to_user_id, created_at desc);
create index if not exists friendships_user_high_idx
  on public.friendships (user_high);
create index if not exists game_sessions_game_idx
  on public.game_sessions (game_id);
create index if not exists game_sessions_stage_idx
  on public.game_sessions (stage_id);
create index if not exists player_companions_companion_idx
  on public.player_companions (companion_id);
create index if not exists player_inventory_item_idx
  on public.player_inventory (item_id);
create index if not exists purchase_history_item_idx
  on public.purchase_history (item_id);
create index if not exists stage_attempts_session_idx
  on public.stage_attempts (session_id)
  where session_id is not null;
create index if not exists stage_attempts_stage_idx
  on public.stage_attempts (stage_id);
create index if not exists stage_results_session_idx
  on public.stage_results (session_id)
  where session_id is not null;
create index if not exists task_progress_events_user_task_idx
  on public.task_progress_events (user_task_id)
  where user_task_id is not null;
create index if not exists task_reward_claims_user_task_idx
  on public.task_reward_claims (user_task_id);
create index if not exists user_achievements_achievement_idx
  on public.user_achievements (achievement_id);
create index if not exists user_game_progress_game_idx
  on public.user_game_progress (game_id);
create index if not exists user_tasks_template_idx
  on public.user_tasks (task_template_id);
