-- Structural checks for the MIND ORBIT schema. Execute after applying migrations.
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
    'in_app_notifications','sync_receipts','player_statistics'
  ];
  v_name text;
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

  if to_regclass('private.stage_answer_keys') is null then
    raise exception 'Private answer key table is missing';
  end if;
  if has_table_privilege('anon', 'private.stage_answer_keys', 'SELECT')
     or has_table_privilege('authenticated', 'private.stage_answer_keys', 'SELECT') then
    raise exception 'Private answer key table is readable by API roles';
  end if;

  if has_function_privilege('anon', 'public.purchase_cosmetic(text,uuid)', 'EXECUTE') then
    raise exception 'Anonymous role can execute purchase_cosmetic';
  end if;
  if not has_function_privilege('authenticated', 'public.purchase_cosmetic(text,uuid)', 'EXECUTE') then
    raise exception 'Authenticated role cannot execute purchase_cosmetic';
  end if;

  if has_column_privilege('authenticated', 'public.profiles', 'experience', 'UPDATE') then
    raise exception 'Authenticated role can directly update profile XP';
  end if;
  if has_table_privilege('authenticated', 'public.player_wallets', 'UPDATE') then
    raise exception 'Authenticated role can directly update wallet balance';
  end if;
end
$$;
