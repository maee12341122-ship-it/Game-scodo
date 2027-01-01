-- Regression test for server-enforced sequential stage unlocking.
-- Uses one synthetic Auth user and removes it before the test completes.
do $$
declare
  v_user_id uuid := gen_random_uuid();
  v_email text := 'stage-unlock-test-' || gen_random_uuid()::text || '@example.invalid';
  v_stage_one_id text;
  v_stage_two_id text;
  v_answer_one jsonb;
  v_answer_two jsonb;
  v_result jsonb;
  v_message text;
  v_balance_before bigint;
  v_balance_after bigint;
  v_current_stage integer;
  v_completed_stages integer;
begin
  insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) values (
    v_user_id,
    'authenticated',
    'authenticated',
    v_email,
    'test-only',
    now(),
    jsonb_build_object('provider', 'email', 'providers', jsonb_build_array('email')),
    jsonb_build_object('display_name', 'Stage Unlock Regression Test'),
    now(),
    now()
  );

  perform set_config('request.jwt.claim.sub', v_user_id::text, true);

  select s.stage_id
  into v_stage_one_id
  from public.game_stage_catalog s
  join public.game_catalog g
    on g.game_id = s.game_id
   and g.content_version = s.content_version
  where s.game_id = 'sudoku'
    and s.stage_number = 1
    and s.validation_status = 'published'
  order by s.created_at desc
  limit 1;

  select s.stage_id
  into v_stage_two_id
  from public.game_stage_catalog s
  join public.game_catalog g
    on g.game_id = s.game_id
   and g.content_version = s.content_version
  where s.game_id = 'sudoku'
    and s.stage_number = 2
    and s.validation_status = 'published'
  order by s.created_at desc
  limit 1;

  select k.answer_payload
  into v_answer_one
  from private.stage_answer_keys k
  join public.game_stage_catalog s
    on s.stage_id = k.stage_id
   and s.content_version = k.content_version
  where k.stage_id = v_stage_one_id
    and s.validation_status = 'published';

  select k.answer_payload
  into v_answer_two
  from private.stage_answer_keys k
  join public.game_stage_catalog s
    on s.stage_id = k.stage_id
   and s.content_version = k.content_version
  where k.stage_id = v_stage_two_id
    and s.validation_status = 'published';

  if v_stage_one_id is null or v_stage_two_id is null
     or v_answer_one is null or v_answer_two is null then
    raise exception 'Published Sudoku stages one and two with answer keys are required';
  end if;

  select available_balance
  into v_balance_before
  from public.player_wallets
  where user_id = v_user_id;

  -- Stage two must be rejected before stage one has been verified.
  begin
    perform public.complete_verified_stage(
      v_stage_two_id, v_answer_two, gen_random_uuid(), null, 10, 4, 0, 0
    );
    raise exception 'Expected stage_locked for stage two before stage one';
  exception
    when insufficient_privilege then
      get stacked diagnostics v_message = message_text;
      if v_message <> 'stage_locked' then
        raise;
      end if;
  end;

  select available_balance
  into v_balance_after
  from public.player_wallets
  where user_id = v_user_id;

  if v_balance_after <> v_balance_before
     or exists (
       select 1 from public.stage_results
       where user_id = v_user_id
     )
     or exists (
       select 1 from public.user_game_progress
       where user_id = v_user_id and game_id = 'sudoku'
     ) then
    raise exception 'A locked-stage attempt changed rewards or progression';
  end if;

  -- Stage one is the initial unlock and should complete normally.
  v_result := public.complete_verified_stage(
    v_stage_one_id, v_answer_one, gen_random_uuid(), null, 30, 12, 0, 0
  );

  if coalesce((v_result ->> 'success')::boolean, false) is not true
     or coalesce((v_result ->> 'reward_granted')::boolean, false) is not true then
    raise exception 'Stage one should be completable: %', v_result;
  end if;

  select current_stage_number, completed_stages
  into v_current_stage, v_completed_stages
  from public.user_game_progress
  where user_id = v_user_id and game_id = 'sudoku';

  if v_current_stage <> 2 or v_completed_stages <> 1 then
    raise exception 'Stage one did not unlock stage two (current %, completed %)',
      v_current_stage, v_completed_stages;
  end if;

  -- Once stage one is verified, stage two becomes eligible.
  v_result := public.complete_verified_stage(
    v_stage_two_id, v_answer_two, gen_random_uuid(), null, 35, 14, 0, 0
  );

  if coalesce((v_result ->> 'success')::boolean, false) is not true
     or coalesce((v_result ->> 'reward_granted')::boolean, false) is not true then
    raise exception 'Stage two should unlock after stage one: %', v_result;
  end if;

  select current_stage_number, completed_stages
  into v_current_stage, v_completed_stages
  from public.user_game_progress
  where user_id = v_user_id and game_id = 'sudoku';

  if v_current_stage <> 3 or v_completed_stages <> 2 then
    raise exception 'Stage two did not unlock stage three (current %, completed %)',
      v_current_stage, v_completed_stages;
  end if;

  -- Replaying a completed stage must remain idempotent.
  select available_balance
  into v_balance_before
  from public.player_wallets
  where user_id = v_user_id;

  v_result := public.complete_verified_stage(
    v_stage_two_id, v_answer_two, gen_random_uuid(), null, 35, 14, 0, 0
  );

  select available_balance
  into v_balance_after
  from public.player_wallets
  where user_id = v_user_id;

  if coalesce((v_result ->> 'already_completed')::boolean, false) is not true
     or v_balance_after <> v_balance_before then
    raise exception 'A repeated completion granted a duplicate reward: %', v_result;
  end if;

  delete from auth.users where id = v_user_id;
end;
$$;
