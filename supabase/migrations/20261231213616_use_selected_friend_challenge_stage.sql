-- Honour the exact stage selected in the friend challenge UI.
create or replace function private.create_friend_challenge(
  p_friend_user_id uuid,
  p_game_id text,
  p_stage_id text,
  p_competition_type text,
  p_ends_at timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_challenge_id uuid := gen_random_uuid();
  v_stage public.game_stage_catalog%rowtype;
  v_version integer;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_friend_user_id is null or p_friend_user_id = v_uid then
    raise exception 'invalid_challenge_friend' using errcode = '22023';
  end if;
  if p_competition_type not in (
    'first_correct',
    'fewest_errors',
    'fewest_moves',
    'score'
  ) then
    raise exception 'invalid_competition_type' using errcode = '22023';
  end if;
  if not exists (
    select 1
    from public.friendships
    where user_low = least(v_uid, p_friend_user_id)
      and user_high = greatest(v_uid, p_friend_user_id)
  ) then
    raise exception 'friendship_required' using errcode = '42501';
  end if;
  if exists (
    select 1
    from public.blocked_users
    where (blocker_user_id = v_uid and blocked_user_id = p_friend_user_id)
       or (blocker_user_id = p_friend_user_id and blocked_user_id = v_uid)
  ) then
    raise exception 'challenge_not_allowed' using errcode = '42501';
  end if;

  select content_version into v_version
  from public.game_content_versions
  where game_id = p_game_id and is_current
  order by content_version desc
  limit 1;
  if v_version is null then
    raise exception 'current_game_content_missing' using errcode = 'P0002';
  end if;

  select * into v_stage
  from public.game_stage_catalog
  where stage_id = p_stage_id
    and game_id = p_game_id
    and content_version = v_version
    and validation_status = 'published'
  for share;
  if not found then
    raise exception 'selected_stage_not_current_or_published'
      using errcode = 'P0002';
  end if;

  if exists (
    select 1
    from public.stage_results sr
    where sr.stage_id = p_stage_id
      and sr.user_id in (v_uid, p_friend_user_id)
      and sr.verified is true
  ) then
    raise exception 'selected_stage_already_completed_by_participant'
      using errcode = '22023';
  end if;

  if exists (
    select 1
    from public.friend_challenges fc
    join public.challenge_participants cp
      on cp.challenge_id = fc.challenge_id
    where fc.stage_id = p_stage_id
      and fc.status in ('pending', 'accepted', 'in_progress')
      and cp.user_id in (v_uid, p_friend_user_id)
  ) then
    raise exception 'selected_stage_already_in_active_challenge'
      using errcode = '22023';
  end if;

  if p_ends_at is not null and p_ends_at <= now() then
    raise exception 'invalid_challenge_end_time' using errcode = '22023';
  end if;

  insert into public.friend_challenges (
    challenge_id,
    creator_user_id,
    game_id,
    stage_id,
    content_version,
    competition_type,
    status,
    starts_at,
    ends_at
  ) values (
    v_challenge_id,
    v_uid,
    p_game_id,
    p_stage_id,
    v_stage.content_version,
    p_competition_type,
    'pending',
    now(),
    p_ends_at
  );

  insert into public.challenge_participants (
    challenge_id,
    user_id,
    accepted_at,
    joined_at
  ) values
    (v_challenge_id, v_uid, now(), now()),
    (v_challenge_id, p_friend_user_id, null, null);

  insert into public.challenge_events (
    challenge_id,
    actor_user_id,
    event_type,
    event_payload,
    idempotency_key
  ) values (
    v_challenge_id,
    v_uid,
    'challenge_created',
    jsonb_build_object(
      'game_id', p_game_id,
      'stage_id', p_stage_id,
      'stage_number', v_stage.stage_number,
      'content_version', v_stage.content_version,
      'competition_type', p_competition_type
    ),
    md5(v_challenge_id::text || ':created:' || v_uid::text)::uuid
  )
  on conflict (actor_user_id, idempotency_key) do nothing;

  return v_challenge_id;
end;
$$;

revoke all on function private.create_friend_challenge(
  uuid, text, text, text, timestamptz
) from public, anon;

grant execute on function private.create_friend_challenge(
  uuid, text, text, text, timestamptz
) to authenticated;
