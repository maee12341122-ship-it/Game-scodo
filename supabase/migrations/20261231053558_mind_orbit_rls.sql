-- Enable RLS on every application table in public. The target public schema was verified empty.
do $$
declare v_table record;
begin
  for v_table in select tablename from pg_catalog.pg_tables where schemaname = 'public'
  loop
    execute format('alter table public.%I enable row level security', v_table.tablename);
  end loop;
end
$$;

create policy game_catalog_read on public.game_catalog for select to anon, authenticated using (is_enabled);
create policy game_content_versions_read on public.game_content_versions for select to anon, authenticated using (true);
create policy game_stage_catalog_read on public.game_stage_catalog for select to anon, authenticated using (validation_status = 'published');
create policy task_templates_read on public.task_templates for select to anon, authenticated using (is_active);
create policy achievement_catalog_read on public.achievement_catalog for select to anon, authenticated using (is_active);
create policy companion_catalog_read on public.companion_catalog for select to anon, authenticated using (is_active);
create policy cosmetics_catalog_read on public.cosmetics_catalog for select to anon, authenticated using (is_active);
create policy shop_catalog_read on public.shop_catalog for select to anon, authenticated using (is_active);
create policy daily_challenges_read on public.daily_challenges for select to anon, authenticated using (true);

create policy profiles_select_self on public.profiles
  for select to authenticated using ((select auth.uid()) = id);
create policy profiles_update_self on public.profiles
  for update to authenticated using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);
create policy user_settings_all_self on public.user_settings
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

create policy user_game_progress_select_self on public.user_game_progress
  for select to authenticated using ((select auth.uid()) = user_id);
create policy user_game_progress_insert_self on public.user_game_progress
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy user_game_progress_update_self on public.user_game_progress
  for update to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy game_sessions_all_self on public.game_sessions
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy stage_attempts_select_self on public.stage_attempts
  for select to authenticated using ((select auth.uid()) = user_id);
create policy stage_attempts_insert_self on public.stage_attempts
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy stage_results_select_self on public.stage_results
  for select to authenticated using ((select auth.uid()) = user_id);

create policy player_wallets_select_self on public.player_wallets
  for select to authenticated using ((select auth.uid()) = user_id);
create policy wallet_ledger_select_self on public.wallet_ledger
  for select to authenticated using ((select auth.uid()) = user_id);
create policy user_tasks_select_self on public.user_tasks
  for select to authenticated using ((select auth.uid()) = user_id);
create policy task_progress_events_select_self on public.task_progress_events
  for select to authenticated using ((select auth.uid()) = user_id);
create policy task_progress_events_insert_self on public.task_progress_events
  for insert to authenticated with check ((select auth.uid()) = user_id);
create policy task_reward_claims_select_self on public.task_reward_claims
  for select to authenticated using ((select auth.uid()) = user_id);
create policy user_achievements_select_self on public.user_achievements
  for select to authenticated using ((select auth.uid()) = user_id);

create policy player_companions_select_self on public.player_companions
  for select to authenticated using ((select auth.uid()) = user_id);
create policy companion_customizations_all_self on public.companion_customizations
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy player_inventory_select_self on public.player_inventory
  for select to authenticated using ((select auth.uid()) = user_id);
create policy purchase_history_select_self on public.purchase_history
  for select to authenticated using ((select auth.uid()) = user_id);

create policy friend_requests_select_participant on public.friend_requests
  for select to authenticated using (
    (select auth.uid()) = from_user_id or (select auth.uid()) = to_user_id
  );
create policy friend_requests_insert_sender on public.friend_requests
  for insert to authenticated with check (
    (select auth.uid()) = from_user_id and from_user_id <> to_user_id
  );
create policy friendships_select_member on public.friendships
  for select to authenticated using (
    (select auth.uid()) = user_low or (select auth.uid()) = user_high
  );
create policy blocked_users_all_blocker on public.blocked_users
  for all to authenticated using ((select auth.uid()) = blocker_user_id)
  with check ((select auth.uid()) = blocker_user_id);

create policy friend_challenges_select_member on public.friend_challenges
  for select to authenticated using (
    (select auth.uid()) = creator_user_id or exists (
      select 1 from public.challenge_participants cp
      where cp.challenge_id = friend_challenges.challenge_id
        and cp.user_id = (select auth.uid())
    )
  );
create policy friend_challenges_insert_creator on public.friend_challenges
  for insert to authenticated with check ((select auth.uid()) = creator_user_id);
create policy challenge_participants_select_self on public.challenge_participants
  for select to authenticated using ((select auth.uid()) = user_id);
create policy challenge_results_select_self on public.challenge_results
  for select to authenticated using ((select auth.uid()) = user_id);
create policy daily_challenge_entries_all_self on public.daily_challenge_entries
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy in_app_notifications_all_self on public.in_app_notifications
  for all to authenticated using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);
create policy sync_receipts_select_self on public.sync_receipts
  for select to authenticated using ((select auth.uid()) = user_id);
create policy player_statistics_select_self on public.player_statistics
  for select to authenticated using ((select auth.uid()) = user_id);

grant select on public.game_catalog, public.game_content_versions,
  public.game_stage_catalog, public.task_templates, public.achievement_catalog,
  public.companion_catalog, public.cosmetics_catalog, public.shop_catalog,
  public.daily_challenges to anon, authenticated;

-- XP and level must never be writable by a normal client.
revoke update on public.profiles from authenticated;
grant select on public.profiles to authenticated;
grant update (username, display_name, avatar_path, selected_companion_id)
  on public.profiles to authenticated;

grant select, insert, update on public.user_settings, public.user_game_progress,
  public.game_sessions to authenticated;
grant select, insert on public.stage_attempts, public.task_progress_events,
  public.friend_requests, public.friend_challenges to authenticated;
grant select on public.stage_results, public.player_wallets, public.wallet_ledger,
  public.user_tasks, public.task_reward_claims, public.user_achievements,
  public.player_companions, public.player_inventory, public.purchase_history,
  public.friendships, public.challenge_participants, public.challenge_results,
  public.sync_receipts, public.player_statistics to authenticated;
grant select, insert, delete on public.blocked_users to authenticated;
grant select, update on public.companion_customizations,
  public.daily_challenge_entries, public.in_app_notifications to authenticated;

revoke all on all tables in schema private from public, anon, authenticated;
alter default privileges in schema private revoke all on tables from public, anon, authenticated;
