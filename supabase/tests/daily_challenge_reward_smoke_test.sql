-- Verified daily challenge reward smoke test.
-- Creates one isolated Auth user. The test is a single transaction: failures
-- roll back the synthetic account and all dependent records.
do $$
declare
  v_user_id uuid := gen_random_uuid();
  v_email text := 'mind-orbit-daily-test-' || gen_random_uuid()::text || '@example.invalid';
  v_daily_id uuid;
  v_stage_id text;
  v_reward_coins bigint;
  v_reward_xp integer;
  v_answer jsonb;
  v_result jsonb;
  v_duplicate jsonb;
  v_result_id uuid;
  v_entry_status text;
  v_ledger_count integer;
  v_balance_before bigint;
  v_balance_after bigint;
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values (
    v_user_id,
    'authenticated',
    'authenticated',
    v_email,
    'test-only',
    now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','MIND ORBIT DAILY QA'),
    now(),
    now()
  );

  perform set_config('request.jwt.claim.sub',v_user_id::text,true);
  perform public.ensure_player_challenges();

  select d.daily_challenge_id,
         d.stage_id,
         d.reward_coins,
         d.reward_xp,
         k.answer_payload
  into v_daily_id,v_stage_id,v_reward_coins,v_reward_xp,v_answer
  from public.daily_challenges d
  join public.game_stage_catalog s
    on s.stage_id=d.stage_id
   and s.game_id=d.game_id
   and s.content_version=d.content_version
  join private.stage_answer_keys k
    on k.stage_id=d.stage_id
   and k.content_version=d.content_version
  where d.challenge_date=(now() at time zone 'UTC')::date
  limit 1;

  if v_daily_id is null or v_stage_id is null or v_answer is null then
    raise exception 'Daily challenge or private answer key is missing';
  end if;

  v_balance_before := (
    select available_balance
    from public.player_wallets
    where user_id=v_user_id
  );

  v_result := public.complete_verified_stage(
    v_stage_id,
    v_answer,
    gen_random_uuid(),
    null,
    60,
    12,
    0,
    0
  );

  if coalesce((v_result ->> 'success')::boolean,false) is not true
     or coalesce((v_result ->> 'already_completed')::boolean,false) is true then
    raise exception 'Daily challenge stage completion failed: %',v_result;
  end if;

  select result_id into v_result_id
  from public.stage_results
  where user_id=v_user_id and stage_id=v_stage_id;

  select status into v_entry_status
  from public.daily_challenge_entries
  where daily_challenge_id=v_daily_id and user_id=v_user_id;

  if v_entry_status <> 'completed' then
    raise exception 'Daily challenge entry did not transition to completed: %',v_entry_status;
  end if;

  if not exists (
    select 1 from public.daily_challenge_entries
    where daily_challenge_id=v_daily_id
      and user_id=v_user_id
      and result_id=v_result_id
      and completed_at is not null
  ) then
    raise exception 'Daily challenge result link is missing';
  end if;

  select count(*) into v_ledger_count
  from public.wallet_ledger
  where user_id=v_user_id
    and transaction_type='challenge_reward'
    and source='daily_challenge'
    and reference_id=v_daily_id::text
    and amount=v_reward_coins;

  if v_ledger_count <> (case when v_reward_coins > 0 then 1 else 0 end) then
    raise exception 'Daily challenge reward ledger count is incorrect: %',v_ledger_count;
  end if;

  v_balance_after := (
    select available_balance
    from public.player_wallets
    where user_id=v_user_id
  );
  if v_balance_after < v_balance_before + v_reward_coins then
    raise exception 'Daily challenge coins were not added to the wallet';
  end if;

  -- Replaying the same correct result with a fresh idempotency key must not
  -- create another stage result or another daily challenge reward.
  v_duplicate := public.complete_verified_stage(
    v_stage_id,
    v_answer,
    gen_random_uuid(),
    null,
    60,
    12,
    0,
    0
  );

  if coalesce((v_duplicate ->> 'success')::boolean,false) is not true
     or coalesce((v_duplicate ->> 'already_completed')::boolean,false) is not true then
    raise exception 'Repeated daily stage completion was not idempotent: %',v_duplicate;
  end if;

  select count(*) into v_ledger_count
  from public.wallet_ledger
  where user_id=v_user_id
    and transaction_type='challenge_reward'
    and source='daily_challenge'
    and reference_id=v_daily_id::text;

  if v_ledger_count <> (case when v_reward_coins > 0 then 1 else 0 end) then
    raise exception 'Repeated completion duplicated the daily reward';
  end if;

  if (
    select available_balance
    from public.player_wallets
    where user_id=v_user_id
  ) <> v_balance_after then
    raise exception 'Wallet balance changed after duplicate completion';
  end if;

  delete from auth.users where id=v_user_id;
end;
$$;
