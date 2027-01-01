-- First-correct challenges close at the first server-verified result.
-- Move/error/score competitions still wait for every accepted participant.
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

    if v_expected > 0 and (
    (v_challenge.competition_type = 'first_correct' and v_submitted > 0)
    or v_submitted >= v_expected
  ) then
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

create or replace function private.backfill_friend_challenge_results(
  p_challenge_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_challenge public.friend_challenges%rowtype;
  v_stage_result public.stage_results%rowtype;
  v_score bigint;
  v_expected integer;
  v_submitted integer;
  v_winner uuid;
begin
  select * into v_challenge
  from public.friend_challenges
  where challenge_id = p_challenge_id
  for update;

  if not found or v_challenge.status not in ('accepted', 'in_progress') then
    return;
  end if;

  for v_stage_result in
    select sr.*
    from public.stage_results sr
    join public.challenge_participants cp
      on cp.challenge_id = v_challenge.challenge_id
     and cp.user_id = sr.user_id
     and cp.accepted_at is not null
    where sr.stage_id = v_challenge.stage_id
      and sr.verified is true
    order by sr.created_at, sr.user_id
  loop
    v_score := case v_challenge.competition_type
      when 'fewest_errors' then -v_stage_result.error_count::bigint
      when 'fewest_moves' then -v_stage_result.move_count::bigint
      when 'score' then greatest(
        0::bigint,
        100000::bigint
          - (v_stage_result.error_count::bigint * 1000)
          - (v_stage_result.move_count::bigint * 10)
          - v_stage_result.elapsed_seconds::bigint
      )
      else 0::bigint
    end;

    insert into public.challenge_results (
      result_id,
      challenge_id,
      user_id,
      result_payload,
      verified,
      score,
      completed_at
    ) values (
      gen_random_uuid(),
      v_challenge.challenge_id,
      v_stage_result.user_id,
      jsonb_build_object(
        'stage_result_id', v_stage_result.result_id,
        'move_count', v_stage_result.move_count,
        'error_count', v_stage_result.error_count,
        'elapsed_seconds', v_stage_result.elapsed_seconds,
        'stars', v_stage_result.stars
      ),
      true,
      v_score,
      v_stage_result.created_at
    )
    on conflict (challenge_id, user_id) do nothing;

    if found then
      insert into public.challenge_events (
        challenge_id,
        actor_user_id,
        event_type,
        event_payload,
        idempotency_key
      ) values (
        v_challenge.challenge_id,
        v_stage_result.user_id,
        'verified_result_submitted',
        jsonb_build_object(
          'stage_result_id', v_stage_result.result_id,
          'move_count', v_stage_result.move_count,
          'error_count', v_stage_result.error_count,
          'elapsed_seconds', v_stage_result.elapsed_seconds,
          'score', v_score,
          'backfilled_on_acceptance', true
        ),
        md5(
          v_challenge.challenge_id::text
          || ':result:'
          || v_stage_result.user_id::text
        )::uuid
      )
      on conflict (actor_user_id, idempotency_key) do nothing;
    end if;
  end loop;

  select count(*)::integer into v_expected
  from public.challenge_participants cp
  where cp.challenge_id = v_challenge.challenge_id
    and cp.accepted_at is not null;

  select count(*)::integer into v_submitted
  from public.challenge_results cr
  where cr.challenge_id = v_challenge.challenge_id
    and cr.verified is true;

  if v_expected > 0 and (
    (v_challenge.competition_type = 'first_correct' and v_submitted > 0)
    or v_submitted >= v_expected
  ) then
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
      challenge_id,
      actor_user_id,
      event_type,
      event_payload,
      idempotency_key
    ) values (
      v_challenge.challenge_id,
      v_challenge.creator_user_id,
      'challenge_completed',
      jsonb_build_object(
        'winner_user_id', v_winner,
        'participant_count', v_expected,
        'backfilled_on_acceptance', true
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
end;
$$;


revoke all on function private.backfill_friend_challenge_results(uuid)
  from public, anon, authenticated;
