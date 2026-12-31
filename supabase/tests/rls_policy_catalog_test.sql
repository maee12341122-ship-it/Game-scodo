-- Structural RLS/security assertions for MIND ORBIT. Run after migrations 001–038.
do $$
declare
  v_expected text[] := array[
    'profiles','user_settings','game_catalog','game_content_versions',
    'game_stage_catalog','user_game_progress','game_sessions','stage_attempts',
    'stage_results','player_wallets','wallet_ledger','task_templates',
    'user_tasks','task_progress_events','task_reward_claims',
    'achievement_catalog','user_achievements','companion_catalog',
    'cosmetics_catalog','player_companions','companion_customizations',
    'shop_catalog','player_inventory','purchase_history','friend_requests',
    'friendships','blocked_users','friend_challenges','challenge_participants',
    'challenge_results','daily_challenges','daily_challenge_entries',
    'in_app_notifications','sync_receipts','player_statistics',
    'weekly_challenges','player_devices','account_links',
    'notification_preferences','user_reports','challenge_events',
    'achievement_reward_claims','badge_catalog','user_badges'
  ];
  v_name text;
  v_public_definers integer;
begin
  foreach v_name in array v_expected loop
    if to_regclass('public.' || v_name) is null then
      raise exception 'Missing expected table public.%', v_name;
    end if;
    if not exists (
      select 1 from pg_class c
      where c.oid = to_regclass('public.' || v_name)
        and c.relrowsecurity
    ) then
      raise exception 'RLS is not enabled on public.%', v_name;
    end if;
  end loop;

  if to_regclass('private.stage_answer_keys') is null
     or to_regclass('private.challenge_validation_data') is null then
    raise exception 'Private answer/validation tables are missing';
  end if;
  if not (
    select relrowsecurity from pg_class
    where oid = to_regclass('private.stage_answer_keys')
  ) or not (
    select relrowsecurity from pg_class
    where oid = to_regclass('private.challenge_validation_data')
  ) then
    raise exception 'Private validation tables must have RLS enabled';
  end if;
  if has_table_privilege('anon', 'private.stage_answer_keys', 'SELECT')
     or has_table_privilege('authenticated', 'private.stage_answer_keys', 'SELECT')
     or has_table_privilege('anon', 'private.challenge_validation_data', 'SELECT')
     or has_table_privilege('authenticated', 'private.challenge_validation_data', 'SELECT') then
    raise exception 'Private solution tables are readable by API roles';
  end if;

  if has_function_privilege('anon', 'public.purchase_cosmetic(text,uuid)', 'EXECUTE')
     or has_function_privilege('anon', 'public.complete_verified_stage(text,jsonb,uuid,uuid,integer,integer,integer,integer)', 'EXECUTE')
     or has_function_privilege('anon', 'public.ensure_player_challenges()', 'EXECUTE') then
    raise exception 'Anonymous role can execute an authenticated RPC';
  end if;
  if not has_function_privilege('authenticated', 'public.purchase_cosmetic(text,uuid)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.complete_verified_stage(text,jsonb,uuid,uuid,integer,integer,integer,integer)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.ensure_player_challenges()', 'EXECUTE') then
    raise exception 'Authenticated role is missing an expected public RPC grant';
  end if;

  if has_column_privilege('authenticated', 'public.profiles', 'experience', 'UPDATE')
     or has_column_privilege('authenticated', 'public.profiles', 'player_level', 'UPDATE') then
    raise exception 'Authenticated role can directly update XP or level';
  end if;
  if has_table_privilege('authenticated', 'public.player_wallets', 'UPDATE')
     or has_table_privilege('authenticated', 'public.wallet_ledger', 'INSERT')
     or has_table_privilege('authenticated', 'public.player_inventory', 'INSERT') then
    raise exception 'Authenticated role can directly mutate wallet or inventory';
  end if;

  if has_table_privilege('authenticated', 'public.friend_requests', 'INSERT')
     or has_table_privilege('authenticated', 'public.friend_challenges', 'INSERT')
     or has_table_privilege('authenticated', 'public.blocked_users', 'INSERT')
     or has_table_privilege('authenticated', 'public.user_game_progress', 'UPDATE')
     or has_table_privilege('authenticated', 'public.companion_customizations', 'UPDATE')
     or has_column_privilege('authenticated', 'public.profiles', 'selected_companion_id', 'UPDATE')
     or has_table_privilege('authenticated', 'public.daily_challenge_entries', 'UPDATE') then
    raise exception 'Authenticated role can bypass social/progression/companion RPC validation';
  end if;

  if not has_function_privilege('authenticated', 'public.equip_companion(text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.equip_cosmetic(text)', 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.update_companion_preferences(boolean,numeric,numeric,numeric)', 'EXECUTE') then
    raise exception 'Authenticated role is missing protected companion RPC grants';
  end if;

  select count(*) into v_public_definers
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.prokind='f'
    and p.prosecdef;
  if v_public_definers <> 0 then
    raise exception 'Found % SECURITY DEFINER functions exposed in public', v_public_definers;
  end if;

  if not exists (
    select 1 from public.game_stage_catalog
    where stage_id='sudoku.classic.4x4.demo'
      and validation_status='published'
  ) then
    raise exception 'The published Sudoku sample stage is missing';
  end if;

  if exists (
    select 1
    from public.game_stage_catalog
    where validation_status='published'
      and coalesce(rating_metadata, '{}'::jsonb) ?| array[
        'solution','placements','rectangles','solutionMoves','solutionPushes',
        'answer','answerKey','correctAnswer','winningMoves','targetLayout',
        'solvedBoard','solutionBoard','solutionPath','correctPath'
      ]::text[]
  ) then
    raise exception 'A public stage rating_metadata value contains a solution key';
  end if;

  if not exists (
    select 1 from pg_constraint
    where conname='game_stage_catalog_no_public_solutions'
      and conrelid='public.game_stage_catalog'::regclass
  ) then
    raise exception 'The public stage solution-metadata prevention constraint is missing';
  end if;

  if has_function_privilege(
    'authenticated',
    'private.process_daily_challenge_completion()',
    'EXECUTE'
  ) or has_function_privilege(
    'anon',
    'private.process_daily_challenge_completion()',
    'EXECUTE'
  ) then
    raise exception 'API roles can directly execute the private daily reward trigger function';
  end if;
  if not exists (
    select 1 from private.stage_answer_keys
    where stage_id='sudoku.classic.4x4.demo' and content_version=1
  ) then
    raise exception 'The Sudoku sample answer key is missing';
  end if;

  if has_function_privilege(
    'authenticated',
    'private.attach_verified_result_to_friend_challenges(uuid)',
    'EXECUTE'
  ) or has_function_privilege(
    'anon',
    'private.attach_verified_result_to_friend_challenges(uuid)',
    'EXECUTE'
  ) or has_function_privilege(
    'authenticated',
    'private.backfill_friend_challenge_on_acceptance()',
    'EXECUTE'
  ) or has_function_privilege(
    'anon',
    'private.backfill_friend_challenge_on_acceptance()',
    'EXECUTE'
  ) or has_function_privilege(
    'authenticated',
    'private.process_friend_challenge_result()',
    'EXECUTE'
  ) or has_function_privilege(
    'anon',
    'private.process_friend_challenge_result()',
    'EXECUTE'
  ) or has_function_privilege(
    'authenticated',
    'private.backfill_friend_challenge_results(uuid)',
    'EXECUTE'
  ) or has_function_privilege(
    'anon',
    'private.backfill_friend_challenge_results(uuid)',
    'EXECUTE'
  ) or has_function_privilege(
    'authenticated',
    'private.enqueue_in_app_notification(uuid,text,text,text,text,text,jsonb,text)',
    'EXECUTE'
  ) or has_function_privilege(
    'anon',
    'private.enqueue_in_app_notification(uuid,text,text,text,text,text,jsonb,text)',
    'EXECUTE'
  ) then
    raise exception 'API roles can directly execute private friend challenge or notification functions';
  end if;

  if has_table_privilege('authenticated', 'public.challenge_results', 'INSERT')
     or has_table_privilege('authenticated', 'public.challenge_results', 'UPDATE')
     or has_table_privilege('authenticated', 'public.challenge_results', 'DELETE')
     or has_table_privilege('authenticated', 'public.challenge_events', 'INSERT') then
    raise exception 'Authenticated clients can forge or mutate challenge results/events';
  end if;

  if not exists (
    select 1 from pg_trigger
    where tgname='after_verified_friend_challenge_result'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_friend_challenge_participant_acceptance'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_friend_challenge_invitation_notification'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_friend_challenge_acceptance_notification'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_friend_challenge_completion_notification'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_friend_request_created_notification'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_friend_request_response_notification'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_daily_challenge_completed_notification'
      and not tgisinternal
  ) or not exists (
    select 1 from pg_trigger
    where tgname='after_achievement_unlocked_notification'
      and not tgisinternal
  ) then
    raise exception 'A social/daily/achievement notification or verified challenge trigger is missing';
  end if;
end
$$;
