-- Transactional business-flow smoke test.
-- Creates isolated synthetic Auth users, exercises protected RPCs, then removes
-- only those two synthetic users. If an assertion fails, the DO block rolls back.
do $$
declare
  v_user_a uuid := gen_random_uuid();
  v_user_b uuid := gen_random_uuid();
  v_email_a text := 'mind-orbit-test-' || gen_random_uuid()::text || '@example.invalid';
  v_email_b text := 'mind-orbit-test-' || gen_random_uuid()::text || '@example.invalid';
  v_friend_code text;
  v_friend_request uuid;
  v_challenge uuid;
  v_challenge_stage_id text;
  v_challenge_answer jsonb;
  v_challenge_results integer;
  v_challenge_score_a bigint;
  v_challenge_score_b bigint;
  v_social_overview jsonb;
  v_challenge_winner uuid;
  v_task_id uuid;
  v_daily_challenge_id uuid;
  v_daily_stage_id text;
  v_daily_reward_coins integer;
  v_daily_answer jsonb;
  v_daily_result jsonb;
  v_daily_balance_before bigint;
  v_daily_balance_after bigint;
  v_daily_ledger_count integer;
  v_balance_before bigint;
  v_balance_after bigint;
  v_stage_result jsonb;
  v_duplicate_result jsonb;
  v_task_claim jsonb;
  v_task_claim_duplicate jsonb;
  v_achievement_claim jsonb;
  v_achievement_duplicate jsonb;
  v_purchase jsonb;
  v_purchase_key uuid;
  v_equipped jsonb;
  v_count integer;
  v_notification_count integer;
  v_answer jsonb := jsonb_build_array(
    jsonb_build_array(1,2,3,4),
    jsonb_build_array(3,4,1,2),
    jsonb_build_array(2,1,4,3),
    jsonb_build_array(4,3,2,1)
  );
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
  (
    v_user_a,'authenticated','authenticated',v_email_a,'test-only',now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','MIND ORBIT QA A'),now(),now()
  ),
  (
    v_user_b,'authenticated','authenticated',v_email_b,'test-only',now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','MIND ORBIT QA B'),now(),now()
  );

  -- The Auth trigger must create the essential account records and starter avatar.
  if not exists (select 1 from public.profiles where id=v_user_a)
     or not exists (select 1 from public.player_wallets where user_id=v_user_a)
     or not exists (select 1 from public.user_settings where user_id=v_user_a)
     or not exists (select 1 from public.player_statistics where user_id=v_user_a)
     or not exists (select 1 from public.player_companions where user_id=v_user_a) then
    raise exception 'Auth bootstrap did not create the complete starter profile';
  end if;

  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  v_stage_result := public.ensure_player_challenges();
  if coalesce((v_stage_result ->> 'success')::boolean,false) is not true then
    raise exception 'Daily/weekly task assignment failed: %',v_stage_result;
  end if;
  if (select count(*) from public.user_tasks
      where user_id=v_user_a and status='assigned') < 6 then
    raise exception 'Daily and weekly task templates were not assigned';
  end if;
  select d.daily_challenge_id,d.stage_id,d.reward_coins
  into v_daily_challenge_id,v_daily_stage_id,v_daily_reward_coins
  from public.daily_challenges d
  where d.challenge_date=(now() at time zone 'UTC')::date;
  if v_daily_challenge_id is null or v_daily_stage_id is null then
    raise exception 'Daily challenge definition was not created';
  end if;
  select k.answer_payload into v_daily_answer
  from private.stage_answer_keys k
  join public.game_stage_catalog s
    on s.stage_id=k.stage_id and s.content_version=k.content_version
  where k.stage_id=v_daily_stage_id
    and s.validation_status='published';
  if v_daily_answer is null then
    raise exception 'Daily challenge private answer key is missing';
  end if;

  v_balance_before := (select available_balance from public.player_wallets where user_id=v_user_a);
  v_stage_result := public.complete_verified_stage(
    'sudoku.classic.4x4.demo',
    v_answer,
    gen_random_uuid(),
    null,
    65,14,0,0
  );
  if coalesce((v_stage_result ->> 'success')::boolean,false) is not true
     or coalesce((v_stage_result ->> 'reward_granted')::boolean,false) is not true then
    raise exception 'Verified stage completion failed: %',v_stage_result;
  end if;
  v_balance_after := (select available_balance from public.player_wallets where user_id=v_user_a);
  if v_balance_after <> v_balance_before + 2
      + (case when v_daily_stage_id='sudoku.classic.4x4.demo'
              then v_daily_reward_coins else 0 end) then
    raise exception 'Stage/daily reward was not applied exactly once';
  end if;

  -- If today's selected stage was the Sudoku stage just completed above,
  -- its trigger should already have completed the daily challenge. Otherwise
  -- complete the selected daily stage now using its private answer payload.
  if v_daily_stage_id <> 'sudoku.classic.4x4.demo' then
    v_daily_balance_before := (select available_balance
      from public.player_wallets where user_id=v_user_a);
    v_daily_result := public.complete_verified_stage(
      v_daily_stage_id,
      v_daily_answer,
      gen_random_uuid(),
      null,
      70,18,0,0
    );
    if coalesce((v_daily_result ->> 'success')::boolean,false) is not true then
      raise exception 'Daily challenge stage did not verify: %',v_daily_result;
    end if;
  end if;

  if not exists (
    select 1 from public.daily_challenge_entries
    where daily_challenge_id=v_daily_challenge_id
      and user_id=v_user_a
      and status='completed'
      and result_id is not null
      and completed_at is not null
  ) then
    raise exception 'Verified daily stage did not complete its challenge entry';
  end if;
  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id=v_user_a
    and notification_type='daily_challenge_completed'
    and payload ->> 'daily_challenge_id'=v_daily_challenge_id::text;
  if v_notification_count <> 1 then
    raise exception 'Daily challenge notification was not delivered';
  end if;

  select count(*) into v_daily_ledger_count
  from public.wallet_ledger
  where user_id=v_user_a
    and transaction_type='challenge_reward'
    and source='daily_challenge'
    and reference_id=v_daily_challenge_id::text;
  if v_daily_ledger_count <> 1 then
    raise exception 'Daily challenge reward ledger count was %, expected one',v_daily_ledger_count;
  end if;

  v_daily_balance_after := (select available_balance
    from public.player_wallets where user_id=v_user_a);
  v_daily_result := public.complete_verified_stage(
    v_daily_stage_id,
    v_daily_answer,
    gen_random_uuid(),
    null,
    70,18,0,0
  );
  if coalesce((v_daily_result ->> 'already_completed')::boolean,false) is not true
     or (select available_balance from public.player_wallets where user_id=v_user_a)
        <> v_daily_balance_after then
    raise exception 'Repeated daily challenge stage duplicated wallet rewards';
  end if;

  v_balance_after := (select available_balance
    from public.player_wallets where user_id=v_user_a);
  v_duplicate_result := public.complete_verified_stage(
    'sudoku.classic.4x4.demo',
    v_answer,
    gen_random_uuid(),
    null,
    65,14,0,0
  );
  if coalesce((v_duplicate_result ->> 'already_completed')::boolean,false) is not true
     or (select available_balance from public.player_wallets where user_id=v_user_a) <> v_balance_after then
    raise exception 'Repeated stage completion duplicated rewards: %',v_duplicate_result;
  end if;

  select user_task_id into v_task_id
  from public.user_tasks
  where user_id=v_user_a and task_template_id='daily_play_sudoku'
    and status='completed';
  if v_task_id is null then
    raise exception 'Verified stage did not complete the matching daily task';
  end if;

  v_task_claim := public.claim_task_reward(v_task_id,gen_random_uuid());
  if coalesce((v_task_claim ->> 'success')::boolean,false) is not true
     or coalesce((v_task_claim ->> 'already_processed')::boolean,false) is true then
    raise exception 'Task reward claim failed: %',v_task_claim;
  end if;
  v_balance_after := (select available_balance from public.player_wallets where user_id=v_user_a);
  v_task_claim_duplicate := public.claim_task_reward(v_task_id,gen_random_uuid());
  if coalesce((v_task_claim_duplicate ->> 'already_processed')::boolean,false) is not true
     or (select available_balance from public.player_wallets where user_id=v_user_a) <> v_balance_after then
    raise exception 'Task reward was claimed more than once';
  end if;

  v_achievement_claim := public.claim_achievement('first_victory');
  if coalesce((v_achievement_claim ->> 'success')::boolean,false) is not true
     or coalesce((v_achievement_claim ->> 'already_claimed')::boolean,false) is true then
    raise exception 'Achievement reward claim failed: %',v_achievement_claim;
  end if;
  v_balance_after := (select available_balance from public.player_wallets where user_id=v_user_a);
  v_achievement_duplicate := public.claim_achievement('first_victory');
  if coalesce((v_achievement_duplicate ->> 'already_claimed')::boolean,false) is not true
     or (select available_balance from public.player_wallets where user_id=v_user_a) <> v_balance_after then
    raise exception 'Achievement reward was claimed more than once';
  end if;
  if not exists (
    select 1 from public.user_badges
    where user_id=v_user_a and badge_id='first_victory'
  ) then
    raise exception 'Verified achievement did not award its mapped badge';
  end if;
  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id=v_user_a
    and notification_type='achievement_unlocked'
    and payload ->> 'achievement_id'='first_victory';
  if v_notification_count <> 1 then
    raise exception 'Achievement notification was not delivered';
  end if;

  -- Set a synthetic starting balance as test fixture, then exercise purchase
  -- and equip transactions. This update is performed by the privileged SQL test,
  -- not through the client API, and disappears when the synthetic user is deleted.
  update public.player_wallets set available_balance=1000 where user_id=v_user_a;
  v_purchase_key := gen_random_uuid();
  v_purchase := public.purchase_cosmetic('sakin_companion',v_purchase_key);
  if coalesce((v_purchase ->> 'success')::boolean,false) is not true
     or coalesce((v_purchase ->> 'already_processed')::boolean,false) is true then
    raise exception 'Companion purchase failed: %',v_purchase;
  end if;

  v_balance_after := (
    select available_balance from public.player_wallets where user_id=v_user_a
  );
  v_purchase := public.purchase_cosmetic('sakin_companion',v_purchase_key);
  if coalesce((v_purchase ->> 'success')::boolean,false) is not true
     or coalesce((v_purchase ->> 'already_processed')::boolean,false) is not true
     or (
       select available_balance from public.player_wallets where user_id=v_user_a
     ) <> v_balance_after then
    raise exception 'Repeated purchase duplicated the debit: %',v_purchase;
  end if;

  begin
    perform public.purchase_cosmetic('orbit_blue_hat',v_purchase_key);
    raise exception 'Reusing a purchase idempotency key for another item was accepted';
  exception
    when sqlstate '22023' then
      null;
  end;

  if (
    select available_balance from public.player_wallets where user_id=v_user_a
  ) <> v_balance_after
     or exists (
       select 1 from public.player_inventory
       where user_id=v_user_a and item_id='orbit_blue_hat'
     ) then
    raise exception 'Mismatched idempotency key changed wallet or inventory';
  end if;
  if not exists (
    select 1 from public.player_inventory
    where user_id=v_user_a and item_id='sakin_companion'
  ) or not exists (
    select 1 from public.player_companions
    where user_id=v_user_a and companion_id='sakin'
  ) then
    raise exception 'Companion ownership was not granted atomically';
  end if;
  if public.equip_companion('sakin') is not true then
    raise exception 'Owned companion could not be equipped';
  end if;

  v_purchase := public.purchase_cosmetic('orbit_blue_hat',gen_random_uuid());
  if coalesce((v_purchase ->> 'success')::boolean,false) is not true then
    raise exception 'Cosmetic purchase failed: %',v_purchase;
  end if;
  v_equipped := public.equip_cosmetic('orbit_blue_hat');
  if coalesce((v_equipped ->> 'success')::boolean,false) is not true then
    raise exception 'Owned cosmetic could not be equipped: %',v_equipped;
  end if;
  v_equipped := public.update_companion_preferences(true,1.25,0.75,0.65);
  if coalesce((v_equipped ->> 'success')::boolean,false) is not true then
    raise exception 'Companion preferences could not be saved';
  end if;

  select friend_code into v_friend_code
  from public.profiles where id=v_user_b;
  v_friend_request := public.create_friend_request(v_friend_code);
  if v_friend_request is null then
    raise exception 'Friend request was not created';
  end if;
  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id=v_user_b
    and notification_type='friend_request'
    and payload ->> 'request_id'=v_friend_request::text;
  if v_notification_count <> 1 then
    raise exception 'Friend request notification was not delivered exactly once';
  end if;

  perform set_config('request.jwt.claim.sub',v_user_b::text,true);
  v_equipped := public.respond_friend_request(v_friend_request,true);
  if coalesce((v_equipped ->> 'status')='accepted',false) is not true then
    raise exception 'Friend request could not be accepted: %',v_equipped;
  end if;
  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id=v_user_a
    and notification_type='friend_request_accepted'
    and payload ->> 'request_id'=v_friend_request::text;
  if v_notification_count <> 1 then
    raise exception 'Friend request acceptance notification was not delivered';
  end if;

  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  if not exists (
    select 1 from public.friendships
    where user_low=least(v_user_a,v_user_b)
      and user_high=greatest(v_user_a,v_user_b)
  ) then
    raise exception 'Friendship relation was not created';
  end if;

  select s.stage_id into v_challenge_stage_id
  from public.game_stage_catalog s
  join public.game_content_versions cv
    on cv.game_id=s.game_id
   and cv.content_version=s.content_version
   and cv.is_current
  where s.game_id='sudoku'
    and s.validation_status='published'
    and not exists (
      select 1 from public.stage_results sr
      where sr.stage_id=s.stage_id
        and sr.user_id in (v_user_a,v_user_b)
        and sr.verified is true
    )
    and not exists (
      select 1 from public.friend_challenges fc
      join public.challenge_participants cp
        on cp.challenge_id=fc.challenge_id
      where fc.stage_id=s.stage_id
        and fc.status in ('pending','accepted','in_progress')
        and cp.user_id in (v_user_a,v_user_b)
    )
  order by s.stage_number
  limit 1;

  if v_challenge_stage_id is null then
    raise exception 'No uncompleted current Sudoku stage is available for the friend challenge';
  end if;

  v_challenge := public.create_friend_challenge(
    v_user_b,'sudoku',v_challenge_stage_id,'fewest_moves',now()+interval '1 day'
  );
  if (select stage_id from public.friend_challenges where challenge_id=v_challenge)
      is distinct from v_challenge_stage_id then
    raise exception 'Friend challenge RPC changed the selected stage';
  end if;
  perform set_config('request.jwt.claim.sub',v_user_b::text,true);
  select answer_payload into v_challenge_answer
  from private.stage_answer_keys k
  join public.game_stage_catalog s
    on s.stage_id=k.stage_id and s.content_version=k.content_version
  where k.stage_id=v_challenge_stage_id
    and s.validation_status='published';
  if v_challenge_stage_id is null or v_challenge_answer is null then
    raise exception 'Friend challenge did not select a published stage with a private answer';
  end if;
  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id=v_user_b
    and notification_type='friend_challenge_invitation'
    and payload ->> 'challenge_id'=v_challenge::text;
  if v_notification_count <> 1 then
    raise exception 'Friend challenge invitation notification was not delivered';
  end if;

  perform set_config('request.jwt.claim.sub',v_user_b::text,true);
  v_equipped := public.respond_friend_challenge(v_challenge,true);
  if coalesce((v_equipped ->> 'status') in ('accepted','in_progress'),false) is not true then
    raise exception 'Friend challenge was not accepted or started: %',v_equipped;
  end if;
  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id=v_user_a
    and notification_type='friend_challenge_accepted'
    and payload ->> 'challenge_id'=v_challenge::text;
  if v_notification_count <> 1 then
    raise exception 'Challenge acceptance notification was not delivered';
  end if;

  -- The invitee finishes first. The trigger must register the verified result
  -- without closing a fewest-moves challenge until its other participant acts.
  v_stage_result := public.complete_verified_stage(
    v_challenge_stage_id,v_challenge_answer,gen_random_uuid(),null,90,32,2,0
  );
  if coalesce((v_stage_result ->> 'success')::boolean,false) is not true then
    raise exception 'Friend challenge invitee stage completion failed: %',v_stage_result;
  end if;
  select count(*) into v_challenge_results
  from public.challenge_results
  where challenge_id=v_challenge and verified is true;
  if v_challenge_results <> 1
     or (select status from public.friend_challenges where challenge_id=v_challenge) <> 'in_progress' then
    raise exception 'The first verified challenge result was not recorded as in progress';
  end if;

  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  v_stage_result := public.complete_verified_stage(
    v_challenge_stage_id,v_challenge_answer,gen_random_uuid(),null,55,18,1,0
  );
  if coalesce((v_stage_result ->> 'success')::boolean,false) is not true then
    raise exception 'Friend challenge creator stage completion failed: %',v_stage_result;
  end if;

  select count(*) into v_challenge_results
  from public.challenge_results
  where challenge_id=v_challenge and verified is true;
  select score into v_challenge_score_a
  from public.challenge_results
  where challenge_id=v_challenge and user_id=v_user_a and verified is true;
  select score into v_challenge_score_b
  from public.challenge_results
  where challenge_id=v_challenge and user_id=v_user_b and verified is true;
  if v_challenge_results <> 2
     or (select status from public.friend_challenges where challenge_id=v_challenge) <> 'completed' then
    raise exception 'Friend challenge did not close after both verified results';
  end if;
  if v_challenge_score_a <= v_challenge_score_b then
    raise exception 'Fewest-moves scoring did not rank the lower move count first';
  end if;

  v_social_overview := public.get_social_overview();
  select (challenge ->> 'winner_user_id')::uuid into v_challenge_winner
  from jsonb_array_elements(v_social_overview -> 'challenges') challenge
  where challenge ->> 'challenge_id' = v_challenge::text;
  if v_challenge_winner is distinct from v_user_a then
    raise exception 'Social overview did not expose the verified challenge winner';
  end if;
  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id in (v_user_a,v_user_b)
    and notification_type='friend_challenge_completed'
    and payload ->> 'challenge_id'=v_challenge::text;
  if v_notification_count <> 2 then
    raise exception 'Friend challenge completion notifications were not delivered to both players';
  end if;

  -- A first-correct challenge must close as soon as the first accepted
  -- participant submits a server-verified answer.
  select s.stage_id into v_challenge_stage_id
  from public.game_stage_catalog s
  join public.game_content_versions cv
    on cv.game_id = s.game_id
   and cv.content_version = s.content_version
   and cv.is_current
  where s.game_id = 'sudoku'
    and s.stage_number > (
      select stage_number
      from public.game_stage_catalog
      where stage_id = v_challenge_stage_id
    )
    and s.validation_status = 'published'
    and not exists (
      select 1 from public.stage_results sr
      where sr.stage_id = s.stage_id
        and sr.user_id in (v_user_a, v_user_b)
        and sr.verified is true
    )
    and not exists (
      select 1
      from public.friend_challenges fc
      join public.challenge_participants cp
        on cp.challenge_id = fc.challenge_id
      where fc.stage_id = s.stage_id
        and fc.status in ('pending', 'accepted', 'in_progress')
        and cp.user_id in (v_user_a, v_user_b)
    )
  order by s.stage_number
  limit 1;

  if v_challenge_stage_id is null then
    raise exception 'No second uncompleted Sudoku stage exists for first-correct challenge';
  end if;

  select k.answer_payload into v_challenge_answer
  from private.stage_answer_keys k
  join public.game_stage_catalog s
    on s.stage_id = k.stage_id
   and s.content_version = k.content_version
  where k.stage_id = v_challenge_stage_id
    and s.validation_status = 'published';

  v_challenge := public.create_friend_challenge(
    v_user_b,
    'sudoku',
    v_challenge_stage_id,
    'first_correct',
    now() + interval '1 day'
  );

  perform set_config('request.jwt.claim.sub', v_user_b::text, true);
  v_equipped := public.respond_friend_challenge(v_challenge, true);
  if coalesce(v_equipped ->> 'status', '') not in ('accepted', 'in_progress') then
    raise exception 'First-correct invitation was not accepted: %', v_equipped;
  end if;

  perform set_config('request.jwt.claim.sub', v_user_a::text, true);
  v_stage_result := public.complete_verified_stage(
    v_challenge_stage_id,
    v_challenge_answer,
    gen_random_uuid(),
    null,
    30,
    7,
    0,
    0
  );
  if coalesce((v_stage_result ->> 'success')::boolean, false) is not true then
    raise exception 'First-correct result was not verified: %', v_stage_result;
  end if;

  if (select status from public.friend_challenges where challenge_id = v_challenge)
       <> 'completed' then
    raise exception 'First-correct challenge did not close at the first verified result';
  end if;
  if (select count(*) from public.challenge_results
      where challenge_id = v_challenge and verified is true) <> 1 then
    raise exception 'First-correct challenge should contain exactly one result';
  end if;

  v_social_overview := public.get_social_overview();
  select (challenge ->> 'winner_user_id')::uuid into v_challenge_winner
  from jsonb_array_elements(v_social_overview -> 'challenges') challenge
  where challenge ->> 'challenge_id' = v_challenge::text;
  if v_challenge_winner is distinct from v_user_a then
    raise exception 'First-correct winner was not the first verified participant';
  end if;

  select count(*) into v_notification_count
  from public.in_app_notifications
  where user_id in (v_user_a, v_user_b)
    and notification_type = 'friend_challenge_completed'
    and payload ->> 'challenge_id' = v_challenge::text;
  if v_notification_count <> 2 then
    raise exception 'First-correct completion notifications were not sent to both participants';
  end if;

  perform public.block_user(v_user_b);
  if exists (
    select 1 from public.friendships
    where user_low=least(v_user_a,v_user_b)
      and user_high=greatest(v_user_a,v_user_b)
  ) then
    raise exception 'Blocking a user did not remove the friendship';
  end if;
  select count(*) into v_count
  from public.search_players(v_friend_code,10);
  if v_count <> 0 then
    raise exception 'Blocked player was still discoverable';
  end if;

  if (select count(*) from public.get_leaderboard(50,null)) < 1 then
    raise exception 'Leaderboard RPC returned no players';
  end if;

  -- Clean up only these generated QA accounts; all dependent QA records cascade.
  delete from auth.users where id in (v_user_a,v_user_b);
end;
$$;
