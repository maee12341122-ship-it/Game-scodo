-- Verified stage completion, single-stage reward idempotency and canonical progress.
create unique index stage_results_user_stage_uidx
  on public.stage_results (user_id, stage_id);

create or replace function private.complete_verified_stage(
  p_stage_id text,
  p_submitted_answer jsonb,
  p_idempotency_key uuid,
  p_session_id uuid default null,
  p_elapsed_seconds integer default 0,
  p_move_count integer default 0,
  p_error_count integer default 0,
  p_hint_count integer default 0
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_stage public.game_stage_catalog%rowtype;
  v_answer jsonb;
  v_existing public.stage_results%rowtype;
  v_balance bigint;
  v_result_id uuid := gen_random_uuid();
  v_coins bigint;
  v_xp integer;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_stage_id is null or p_idempotency_key is null or p_submitted_answer is null then
    raise exception 'invalid_stage_completion' using errcode = '22023';
  end if;
  if coalesce(p_elapsed_seconds, 0) < 0
     or coalesce(p_move_count, 0) < 0
     or coalesce(p_error_count, 0) < 0
     or coalesce(p_hint_count, 0) < 0 then
    raise exception 'invalid_stage_metrics' using errcode = '22023';
  end if;

  -- Serialize a player's reward writes. A replay with a new idempotency key
  -- still sees the already-recorded user/stage result and cannot earn twice.
  select available_balance into v_balance
  from public.player_wallets
  where user_id = v_user_id
  for update;
  if not found then
    raise exception 'wallet_not_found' using errcode = 'P0002';
  end if;

  select * into v_existing
  from public.stage_results
  where user_id = v_user_id and stage_id = p_stage_id;
  if found then
    return jsonb_build_object(
      'success', true,
      'already_completed', true,
      'result_id', v_existing.result_id,
      'stars', v_existing.stars,
      'reward_granted', v_existing.reward_granted
    );
  end if;

  select * into v_stage
  from public.game_stage_catalog
  where stage_id = p_stage_id and validation_status = 'published'
  for share;
  if not found then
    raise exception 'stage_not_published' using errcode = 'P0002';
  end if;

  select answer_payload into v_answer
  from private.stage_answer_keys
  where stage_id = p_stage_id
    and content_version = v_stage.content_version;
  if not found then
    raise exception 'verified_answer_not_available' using errcode = 'P0002';
  end if;

  if p_session_id is not null and not exists (
    select 1 from public.game_sessions
    where session_id = p_session_id
      and user_id = v_user_id
      and stage_id = p_stage_id
  ) then
    raise exception 'session_not_owned_or_stage_mismatch' using errcode = '42501';
  end if;

  if p_submitted_answer is distinct from v_answer then
    insert into public.stage_attempts (
      attempt_id, user_id, stage_id, session_id, idempotency_key,
      attempt_payload, is_correct, elapsed_seconds, move_count, error_count, hint_count
    ) values (
      gen_random_uuid(), v_user_id, p_stage_id, p_session_id, p_idempotency_key,
      p_submitted_answer, false, p_elapsed_seconds, p_move_count, p_error_count, p_hint_count
    )
    on conflict (user_id, idempotency_key) do nothing;
    return jsonb_build_object('success', false, 'error', 'answer_not_correct');
  end if;

  -- These are baseline rewards for a verified completion. Performance-based
  -- star tiers are intentionally withheld until server-verifiable move streams
  -- are implemented for each game.
  v_xp := case v_stage.difficulty
    when 'beginner' then 10
    when 'easy' then 15
    when 'medium' then 20
    when 'advanced' then 30
    when 'expert' then 40
    else 10
  end;
  v_coins := case v_stage.difficulty
    when 'beginner' then 2
    when 'easy' then 3
    when 'medium' then 5
    when 'advanced' then 8
    when 'expert' then 12
    else 2
  end;

  insert into public.stage_attempts (
    attempt_id, user_id, stage_id, session_id, idempotency_key,
    attempt_payload, is_correct, elapsed_seconds, move_count, error_count, hint_count
  ) values (
    gen_random_uuid(), v_user_id, p_stage_id, p_session_id, p_idempotency_key,
    p_submitted_answer, true, p_elapsed_seconds, p_move_count, p_error_count, p_hint_count
  )
  on conflict (user_id, idempotency_key) do nothing;

  insert into public.stage_results (
    result_id, user_id, stage_id, session_id, stars, score,
    elapsed_seconds, error_count, hint_count, verified, reward_granted
  ) values (
    v_result_id, v_user_id, p_stage_id, p_session_id, 1, v_xp,
    p_elapsed_seconds, p_error_count, p_hint_count, true, true
  );

  update public.player_wallets
  set available_balance = available_balance + v_coins,
      updated_at = now()
  where user_id = v_user_id;

  insert into public.wallet_ledger (
    transaction_id, user_id, amount, transaction_type, source, reference_id, idempotency_key
  ) values (
    gen_random_uuid(), v_user_id, v_coins, 'stage_reward', 'verified_stage',
    p_stage_id, p_idempotency_key
  );

  update public.profiles
  set experience = experience + v_xp,
      player_level = least(100, greatest(1, floor(sqrt((experience + v_xp)::numeric / 100))::integer + 1)),
      updated_at = now()
  where id = v_user_id;

  insert into public.user_game_progress (
    user_id, game_id, current_stage_number, completed_stages, total_stars,
    best_score, last_played_at, updated_at
  ) values (
    v_user_id, v_stage.game_id, v_stage.stage_number + 1, 1, 1,
    v_xp, now(), now()
  )
  on conflict (user_id, game_id) do update
  set current_stage_number = greatest(
        public.user_game_progress.current_stage_number,
        excluded.current_stage_number
      ),
      completed_stages = public.user_game_progress.completed_stages + 1,
      total_stars = public.user_game_progress.total_stars + 1,
      best_score = greatest(public.user_game_progress.best_score, excluded.best_score),
      last_played_at = now(),
      updated_at = now();

  update public.player_statistics
  set stages_completed = stages_completed + 1,
      total_play_seconds = total_play_seconds + p_elapsed_seconds,
      updated_at = now()
  where user_id = v_user_id;

  if p_session_id is not null then
    update public.game_sessions
    set session_state = 'completed',
        elapsed_seconds = p_elapsed_seconds,
        move_count = p_move_count,
        error_count = p_error_count,
        hint_count = p_hint_count,
        completed_at = now(),
        updated_at = now()
    where session_id = p_session_id and user_id = v_user_id;
  end if;

  return jsonb_build_object(
    'success', true,
    'already_completed', false,
    'result_id', v_result_id,
    'stars', 1,
    'reward_granted', true,
    'xp', v_xp,
    'coins', v_coins,
    'balance_after', v_balance + v_coins
  );
end;
$$;

create or replace function public.complete_verified_stage(
  p_stage_id text,
  p_submitted_answer jsonb,
  p_idempotency_key uuid,
  p_session_id uuid default null,
  p_elapsed_seconds integer default 0,
  p_move_count integer default 0,
  p_error_count integer default 0,
  p_hint_count integer default 0
)
returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select private.complete_verified_stage(
    p_stage_id, p_submitted_answer, p_idempotency_key, p_session_id,
    p_elapsed_seconds, p_move_count, p_error_count, p_hint_count
  );
$$;

revoke all on function private.complete_verified_stage(text,jsonb,uuid,uuid,integer,integer,integer,integer)
  from public, anon;
grant execute on function private.complete_verified_stage(text,jsonb,uuid,uuid,integer,integer,integer,integer)
  to authenticated;
revoke all on function public.complete_verified_stage(text,jsonb,uuid,uuid,integer,integer,integer,integer)
  from public, anon;
grant execute on function public.complete_verified_stage(text,jsonb,uuid,uuid,integer,integer,integer,integer)
  to authenticated;
