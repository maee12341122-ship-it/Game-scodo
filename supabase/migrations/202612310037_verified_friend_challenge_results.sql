-- Verified friend-challenge result lifecycle.
-- Results come only from stage_results inserted by private.complete_verified_stage.
create or replace function private.attach_verified_result_to_friend_challenges(
  p_result_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage_result public.stage_results%rowtype;
  v_attempt record;
  v_challenge record;
  v_score bigint;
  v_participant_count integer;
  v_result_count integer;
begin
  select * into v_stage_result
  from public.stage_results
  where result_id = p_result_id and verified is true;

  if not found then
    return;
  end if;

  select a.move_count, a.error_count, a.elapsed_seconds, a.hint_count
  into v_attempt
  from public.stage_attempts a
  where a.user_id = v_stage_result.user_id
    and a.stage_id = v_stage_result.stage_id
    and a.is_correct is true
  order by a.created_at desc
  limit 1;

  if not found then
    -- Do not accept a result without the matching server-recorded correct attempt.
    return;
  end if;

  for v_challenge in
    select fc.challenge_id, fc.competition_type
    from public.friend_challenges fc
    join public.challenge_participants cp
      on cp.challenge_id = fc.challenge_id
    where fc.stage_id = v_stage_result.stage_id
      and fc.status in ('accepted', 'in_progress')
      and cp.user_id = v_stage_result.user_id
      and cp.accepted_at is not null
      and fc.starts_at <= v_stage_result.created_at
      and (fc.ends_at is null or fc.ends_at >= v_stage_result.created_at)
    for update of fc
  loop
    v_score := case v_challenge.competition_type
      when 'fewest_errors' then greatest(0, 1000000 - v_attempt.error_count)::bigint
      when 'fewest_moves' then greatest(0, 1000000 - v_attempt.move_count)::bigint
      when 'score' then v_stage_result.score
      else 1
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
        'stage_id', v_stage_result.stage_id,
        'move_count', v_attempt.move_count,
        'error_count', v_attempt.error_count,
        'elapsed_seconds', v_attempt.elapsed_seconds,
        'hint_count', v_attempt.hint_count,
        'stars', v_stage_result.stars,
        'competition_type', v_challenge.competition_type
      ),
      true,
      v_score,
      v_stage_result.created_at
    )
    on conflict (challenge_id, user_id) do nothing;

    insert into public.challenge_events (
      challenge_id,
      actor_user_id,
      event_type,
      event_payload,
      idempotency_key
    ) values (
      v_challenge.challenge_id,
      v_stage_result.user_id,
      'verified_result_recorded',
      jsonb_build_object('stage_result_id', v_stage_result.result_id),
      md5(v_challenge.challenge_id::text || ':' || v_stage_result.result_id::text)::uuid
    )
    on conflict (actor_user_id, idempotency_key) do nothing;

    select count(*) into v_participant_count
    from public.challenge_participants
    where challenge_id = v_challenge.challenge_id
      and accepted_at is not null;

    select count(*) into v_result_count
    from public.challenge_results
    where challenge_id = v_challenge.challenge_id
      and verified is true;

    update public.friend_challenges
    set status = case
      when v_participant_count >= 2 and v_result_count >= v_participant_count
        then 'completed'
      else 'in_progress'
    end
    where challenge_id = v_challenge.challenge_id
      and status in ('accepted', 'in_progress');
  end loop;
end;
$$;

revoke all on function private.attach_verified_result_to_friend_challenges(uuid)
  from public, anon, authenticated;

create or replace function private.capture_verified_friend_challenge_result()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.verified is true then
    perform private.attach_verified_result_to_friend_challenges(new.result_id);
  end if;
  return new;
end;
$$;

revoke all on function private.capture_verified_friend_challenge_result()
  from public, anon, authenticated;

drop trigger if exists after_verified_friend_challenge_result
  on public.stage_results;

create trigger after_verified_friend_challenge_result
after insert on public.stage_results
for each row
when (new.verified is true)
execute function private.capture_verified_friend_challenge_result();

-- If the creator solved the stage before the recipient accepted the invitation,
-- replay the creator's verified result as soon as both participants have joined.
create or replace function private.backfill_friend_challenge_on_acceptance()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage_id text;
  v_user_id uuid;
  v_result_id uuid;
begin
  if new.accepted_at is null then
    return new;
  end if;

  if tg_op = 'UPDATE' and old.accepted_at is not null then
    return new;
  end if;

  select stage_id into v_stage_id
  from public.friend_challenges
  where challenge_id = new.challenge_id;

  for v_user_id, v_result_id in
    select sr.user_id, sr.result_id
    from public.stage_results sr
    join public.challenge_participants cp
      on cp.challenge_id = new.challenge_id
     and cp.user_id = sr.user_id
     and cp.accepted_at is not null
    where sr.stage_id = v_stage_id
      and sr.verified is true
  loop
    perform private.attach_verified_result_to_friend_challenges(v_result_id);
  end loop;

  return new;
end;
$$;

revoke all on function private.backfill_friend_challenge_on_acceptance()
  from public, anon, authenticated;

drop trigger if exists after_friend_challenge_participant_acceptance
  on public.challenge_participants;

create trigger after_friend_challenge_participant_acceptance
after insert or update of accepted_at on public.challenge_participants
for each row
execute function private.backfill_friend_challenge_on_acceptance();

-- Return verified results and the winner to both challenge participants.
create or replace function private.get_social_overview()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  select jsonb_build_object(
    'friends',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'user_id', p.id,
          'username', p.username,
          'display_name', p.display_name,
          'friend_code', p.friend_code,
          'player_level', p.player_level,
          'selected_companion_id', p.selected_companion_id,
          'created_at', f.created_at
        ) order by lower(p.username)
      )
      from public.friendships f
      join public.profiles p
        on p.id = case
          when f.user_low = v_uid then f.user_high
          else f.user_low
        end
      where v_uid in (f.user_low, f.user_high)
        and not exists (
          select 1 from public.blocked_users b
          where (b.blocker_user_id = v_uid and b.blocked_user_id = p.id)
             or (b.blocker_user_id = p.id and b.blocked_user_id = v_uid)
        )
    ), '[]'::jsonb),

    'incoming_requests',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'request_id', fr.request_id,
          'user_id', p.id,
          'username', p.username,
          'display_name', p.display_name,
          'friend_code', p.friend_code,
          'player_level', p.player_level,
          'created_at', fr.created_at
        ) order by fr.created_at desc
      )
      from public.friend_requests fr
      join public.profiles p on p.id = fr.from_user_id
      where fr.to_user_id = v_uid and fr.status = 'pending'
        and not exists (
          select 1 from public.blocked_users b
          where b.blocker_user_id = v_uid and b.blocked_user_id = p.id
        )
    ), '[]'::jsonb),

    'outgoing_requests',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'request_id', fr.request_id,
          'user_id', p.id,
          'username', p.username,
          'display_name', p.display_name,
          'friend_code', p.friend_code,
          'player_level', p.player_level,
          'created_at', fr.created_at
        ) order by fr.created_at desc
      )
      from public.friend_requests fr
      join public.profiles p on p.id = fr.to_user_id
      where fr.from_user_id = v_uid and fr.status = 'pending'
    ), '[]'::jsonb),

    'challenges',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'challenge_id', fc.challenge_id,
          'creator_user_id', fc.creator_user_id,
          'creator_name', creator.display_name,
          'game_id', fc.game_id,
          'stage_id', fc.stage_id,
          'stage_number', gs.stage_number,
          'competition_type', fc.competition_type,
          'status', fc.status,
          'starts_at', fc.starts_at,
          'ends_at', fc.ends_at,
          'winner_user_id', (
            select cr.user_id
            from public.challenge_results cr
            where cr.challenge_id = fc.challenge_id
              and cr.verified is true
            order by
              case when fc.competition_type = 'first_correct'
                then cr.completed_at end asc,
              case when fc.competition_type in ('fewest_errors','fewest_moves','score')
                then cr.score end desc,
              cr.completed_at asc
            limit 1
          ),
          'participants', (
            select coalesce(jsonb_agg(
              jsonb_build_object(
                'user_id', cp.user_id,
                'display_name', member.display_name,
                'username', member.username,
                'accepted_at', cp.accepted_at,
                'joined_at', cp.joined_at,
                'result', (
                  select jsonb_build_object(
                    'verified', cr.verified,
                    'score', cr.score,
                    'completed_at', cr.completed_at,
                    'result_payload', cr.result_payload
                  )
                  from public.challenge_results cr
                  where cr.challenge_id = fc.challenge_id
                    and cr.user_id = cp.user_id
                    and cr.verified is true
                  limit 1
                )
              ) order by lower(member.username)
            ), '[]'::jsonb)
            from public.challenge_participants cp
            join public.profiles member on member.id = cp.user_id
            where cp.challenge_id = fc.challenge_id
          )
        ) order by fc.created_at desc
      )
      from public.friend_challenges fc
      join public.profiles creator on creator.id = fc.creator_user_id
      join public.game_stage_catalog gs on gs.stage_id = fc.stage_id
      where fc.creator_user_id = v_uid
         or exists (
           select 1 from public.challenge_participants cp
           where cp.challenge_id = fc.challenge_id and cp.user_id = v_uid
         )
    ), '[]'::jsonb),

    'daily_challenge',
    (
      select jsonb_build_object(
        'daily_challenge_id', dc.daily_challenge_id,
        'challenge_date', dc.challenge_date,
        'game_id', dc.game_id,
        'stage_id', dc.stage_id,
        'content_version', dc.content_version,
        'reward_xp', dc.reward_xp,
        'reward_coins', dc.reward_coins,
        'entry_status', dce.status
      )
      from public.daily_challenges dc
      left join public.daily_challenge_entries dce
        on dce.daily_challenge_id = dc.daily_challenge_id
       and dce.user_id = v_uid
      where dc.challenge_date = (now() at time zone 'UTC')::date
      limit 1
    ),

    'weekly_challenge',
    (
      select jsonb_build_object(
        'weekly_challenge_id', wc.weekly_challenge_id,
        'week_start', wc.week_start,
        'title_ar', wc.title_ar,
        'title_en', wc.title_en,
        'description_ar', wc.description_ar,
        'description_en', wc.description_en,
        'target_value', wc.target_value,
        'reward_xp', wc.reward_xp,
        'reward_coins', wc.reward_coins
      )
      from public.weekly_challenges wc
      where wc.is_active
        and wc.week_start = date_trunc('week', now() at time zone 'UTC')::date
      limit 1
    )
  ) into v_result;

  return coalesce(v_result, '{}'::jsonb);
end;
$$;

revoke all on function private.get_social_overview() from public, anon;
grant execute on function private.get_social_overview() to authenticated;

-- Mark the challenge accepted before the participant UPDATE fires the
-- acceptance-backfill trigger.
create or replace function public.respond_friend_challenge(
  p_challenge_id uuid,
  p_accept boolean
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_challenge public.friend_challenges%rowtype;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  select * into v_challenge
  from public.friend_challenges
  where challenge_id = p_challenge_id
  for update;

  if not found or v_challenge.creator_user_id = v_uid then
    raise exception 'challenge_invitation_not_found' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.challenge_participants
    where challenge_id = p_challenge_id and user_id = v_uid
  ) then
    raise exception 'not_a_challenge_participant' using errcode = '42501';
  end if;

  if v_challenge.status <> 'pending' then
    return jsonb_build_object('success', false, 'status', v_challenge.status);
  end if;

  if p_accept then
    update public.friend_challenges
    set status = 'accepted'
    where challenge_id = p_challenge_id;

    update public.challenge_participants
    set accepted_at = now(), joined_at = now()
    where challenge_id = p_challenge_id and user_id = v_uid;

    return jsonb_build_object('success', true, 'status', 'accepted');
  end if;

  update public.friend_challenges
  set status = 'cancelled'
  where challenge_id = p_challenge_id;

  return jsonb_build_object('success', true, 'status', 'cancelled');
end;
$$;

revoke all on function public.respond_friend_challenge(uuid,boolean)
  from public, anon;
grant execute on function public.respond_friend_challenge(uuid,boolean)
  to authenticated;
