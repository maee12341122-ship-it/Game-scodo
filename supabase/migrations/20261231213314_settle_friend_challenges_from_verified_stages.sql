-- Persist move count with verified stage results and automatically settle
-- accepted friend challenges from server-verified stage completion only.

alter table public.stage_results
  add column if not exists move_count integer not null default 0
  check (move_count >= 0);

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
    elapsed_seconds, move_count, error_count, hint_count, verified, reward_granted
  ) values (
    v_result_id, v_user_id, p_stage_id, p_session_id, 1, v_xp,
    p_elapsed_seconds, p_move_count, p_error_count, p_hint_count, true, true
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

create or replace function private.process_friend_challenge_result()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_challenge public.friend_challenges%rowtype;
  v_score bigint;
  v_expected integer;
  v_submitted integer;
  v_winner uuid;
begin
  if new.verified is not true then
    return new;
  end if;

  for v_challenge in
    select fc.*
    from public.friend_challenges fc
    join public.challenge_participants cp
      on cp.challenge_id = fc.challenge_id
     and cp.user_id = new.user_id
     and cp.accepted_at is not null
    where fc.stage_id = new.stage_id
      and fc.status in ('accepted', 'in_progress')
      and (fc.ends_at is null or fc.ends_at > now())
    for update of fc
  loop
    v_score := case v_challenge.competition_type
      when 'fewest_errors' then -new.error_count::bigint
      when 'fewest_moves' then -new.move_count::bigint
      when 'score' then greatest(
        0::bigint,
        100000::bigint
          - (new.error_count::bigint * 1000)
          - (new.move_count::bigint * 10)
          - new.elapsed_seconds::bigint
      )
      else 0::bigint
    end;

    insert into public.challenge_results (
      result_id, challenge_id, user_id, result_payload, verified, score, completed_at
    ) values (
      gen_random_uuid(),
      v_challenge.challenge_id,
      new.user_id,
      jsonb_build_object(
        'stage_result_id', new.result_id,
        'move_count', new.move_count,
        'error_count', new.error_count,
        'elapsed_seconds', new.elapsed_seconds,
        'stars', new.stars
      ),
      true,
      v_score,
      new.created_at
    )
    on conflict (challenge_id, user_id) do nothing;

    if found then
      insert into public.challenge_events (
        challenge_id, actor_user_id, event_type, event_payload, idempotency_key
      ) values (
        v_challenge.challenge_id,
        new.user_id,
        'verified_result_submitted',
        jsonb_build_object(
          'stage_result_id', new.result_id,
          'move_count', new.move_count,
          'error_count', new.error_count,
          'elapsed_seconds', new.elapsed_seconds,
          'score', v_score
        ),
        md5(v_challenge.challenge_id::text || ':result:' || new.user_id::text)::uuid
      )
      on conflict (actor_user_id, idempotency_key) do nothing;
    end if;

    select count(*)::integer into v_expected
    from public.challenge_participants cp
    where cp.challenge_id = v_challenge.challenge_id
      and cp.accepted_at is not null;

    select count(*)::integer into v_submitted
    from public.challenge_results cr
    where cr.challenge_id = v_challenge.challenge_id
      and cr.verified is true;

    if v_expected > 0 and v_submitted >= v_expected then
      update public.friend_challenges
      set status = 'completed'
      where challenge_id = v_challenge.challenge_id
        and status in ('accepted', 'in_progress');

      select cr.user_id into v_winner
      from public.challenge_results cr
      where cr.challenge_id = v_challenge.challenge_id
        and cr.verified is true
      order by
        case when v_challenge.competition_type = 'first_correct'
          then cr.completed_at end asc,
        case when v_challenge.competition_type in ('fewest_errors', 'fewest_moves', 'score')
          then cr.score end desc,
        cr.completed_at asc,
        cr.user_id asc
      limit 1;

      insert into public.challenge_events (
        challenge_id, actor_user_id, event_type, event_payload, idempotency_key
      ) values (
        v_challenge.challenge_id,
        new.user_id,
        'challenge_completed',
        jsonb_build_object(
          'winner_user_id', v_winner,
          'participant_count', v_expected
        ),
        md5(v_challenge.challenge_id::text || ':completed')::uuid
      )
      on conflict (actor_user_id, idempotency_key) do nothing;
    else
      update public.friend_challenges
      set status = 'in_progress'
      where challenge_id = v_challenge.challenge_id
        and status = 'accepted';
    end if;
  end loop;

  return new;
end;
$$;

revoke all on function private.process_friend_challenge_result()
  from public, anon, authenticated;

drop trigger if exists after_verified_friend_challenge_result
  on public.stage_results;

create trigger after_verified_friend_challenge_result
after insert on public.stage_results
for each row
when (new.verified is true)
execute function private.process_friend_challenge_result();

