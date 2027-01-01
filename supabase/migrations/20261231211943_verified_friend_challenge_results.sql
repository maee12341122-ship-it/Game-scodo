-- Server-verified friend challenge lifecycle.
create or replace function private.create_friend_challenge(
  p_friend_user_id uuid,
  p_game_id text,
  p_stage_id text,
  p_competition_type text,
  p_ends_at timestamptz default null
) returns uuid
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_challenge_id uuid := gen_random_uuid();
  v_requested public.game_stage_catalog%rowtype;
  v_stage public.game_stage_catalog%rowtype;
  v_version integer;
begin
  if v_uid is null then raise exception 'authentication_required' using errcode='28000'; end if;
  if p_friend_user_id is null or p_friend_user_id=v_uid then
    raise exception 'invalid_challenge_friend' using errcode='22023';
  end if;
  if p_competition_type not in ('first_correct','fewest_errors','fewest_moves','score') then
    raise exception 'invalid_competition_type' using errcode='22023';
  end if;
  if not exists (
    select 1 from public.friendships
    where user_low=least(v_uid,p_friend_user_id)
      and user_high=greatest(v_uid,p_friend_user_id)
  ) then raise exception 'friendship_required' using errcode='42501'; end if;
  if exists (
    select 1 from public.blocked_users
    where (blocker_user_id=v_uid and blocked_user_id=p_friend_user_id)
       or (blocker_user_id=p_friend_user_id and blocked_user_id=v_uid)
  ) then raise exception 'challenge_not_allowed' using errcode='42501'; end if;
  select * into v_requested from public.game_stage_catalog
  where stage_id=p_stage_id and game_id=p_game_id and validation_status='published';
  if not found then raise exception 'stage_not_available' using errcode='P0002'; end if;
  if p_ends_at is not null and p_ends_at<=now() then
    raise exception 'invalid_challenge_end_time' using errcode='22023';
  end if;
  select content_version into v_version from public.game_content_versions
  where game_id=p_game_id and is_current order by content_version desc limit 1;
  if v_version is null then raise exception 'current_game_content_missing' using errcode='P0002'; end if;

  -- p_stage_id selects the game; the database picks a current stage neither
  -- participant has completed, so both can submit a fresh verified result.
  select s.* into v_stage
  from public.game_stage_catalog s
  where s.game_id=p_game_id and s.content_version=v_version
    and s.validation_status='published' and s.stage_id like '%.generated.%'
    and not exists (
      select 1 from public.stage_results sr
      where sr.stage_id=s.stage_id
        and sr.user_id in (v_uid,p_friend_user_id)
        and sr.verified is true
    )
    and not exists (
      select 1 from public.friend_challenges fc
      join public.challenge_participants cp on cp.challenge_id=fc.challenge_id
      where fc.stage_id=s.stage_id
        and fc.status in ('pending','accepted','in_progress')
        and cp.user_id in (v_uid,p_friend_user_id)
    )
  order by random()
  limit 1
  for update of s skip locked;
  if not found then
    raise exception 'no_shared_uncompleted_stage_available' using errcode='P0002';
  end if;

  insert into public.friend_challenges(
    challenge_id,creator_user_id,game_id,stage_id,content_version,
    competition_type,status,starts_at,ends_at
  ) values (
    v_challenge_id,v_uid,p_game_id,v_stage.stage_id,v_stage.content_version,
    p_competition_type,'pending',now(),p_ends_at
  );
  insert into public.challenge_participants(challenge_id,user_id,accepted_at,joined_at)
  values (v_challenge_id,v_uid,now(),now()),(v_challenge_id,p_friend_user_id,null,null);
  insert into public.challenge_events(
    challenge_id,actor_user_id,event_type,event_payload,idempotency_key
  ) values (
    v_challenge_id,v_uid,'challenge_created',
    jsonb_build_object('game_id',p_game_id,'stage_id',v_stage.stage_id,
      'stage_number',v_stage.stage_number,'competition_type',p_competition_type),
    md5(v_challenge_id::text||':created:'||v_uid::text)::uuid
  ) on conflict (actor_user_id,idempotency_key) do nothing;
  return v_challenge_id;
end;
$$;
revoke all on function private.create_friend_challenge(uuid,text,text,text,timestamptz)
  from public,anon;
grant execute on function private.create_friend_challenge(uuid,text,text,text,timestamptz)
  to authenticated;

create or replace function private.process_friend_challenge_stage_result()
returns trigger language plpgsql security definer set search_path=''
as $$
declare
  v_challenge public.friend_challenges%rowtype;
  v_attempt public.stage_attempts%rowtype;
  v_score bigint;
  v_inserted integer;
  v_expected integer;
  v_recorded integer;
begin
  if new.verified is not true then return new; end if;
  select * into v_attempt from public.stage_attempts a
  where a.user_id=new.user_id and a.stage_id=new.stage_id
    and a.is_correct is true
    and a.session_id is not distinct from new.session_id
  order by a.created_at desc limit 1;
  if not found then return new; end if;

  for v_challenge in
    select fc.* from public.friend_challenges fc
    join public.challenge_participants cp on cp.challenge_id=fc.challenge_id
    where fc.stage_id=new.stage_id
      and fc.content_version=(
        select s.content_version from public.game_stage_catalog s
        where s.stage_id=new.stage_id and s.validation_status='published'
      )
      and cp.user_id=new.user_id and cp.accepted_at is not null
      and fc.status in ('accepted','in_progress')
    for update of fc
  loop
    if v_challenge.ends_at is not null and v_challenge.ends_at<=now() then
      update public.friend_challenges set status='expired'
      where challenge_id=v_challenge.challenge_id;
      continue;
    end if;

    v_score := case v_challenge.competition_type
      when 'first_correct' then 0
      when 'fewest_errors' then 1000000000::bigint-v_attempt.error_count
      when 'fewest_moves' then 1000000000::bigint-v_attempt.move_count
      else greatest(0::bigint,
        1000000000::bigint
        -(v_attempt.error_count::bigint*1000000)
        -(v_attempt.hint_count::bigint*10000)
        -(v_attempt.move_count::bigint*100)
        -v_attempt.elapsed_seconds::bigint)
    end;

    insert into public.challenge_results(
      result_id,challenge_id,user_id,result_payload,verified,score,completed_at
    ) values (
      gen_random_uuid(),v_challenge.challenge_id,new.user_id,
      jsonb_build_object(
        'source_stage_result_id',new.result_id,
        'source_attempt_id',v_attempt.attempt_id,
        'move_count',v_attempt.move_count,
        'error_count',v_attempt.error_count,
        'hint_count',v_attempt.hint_count,
        'elapsed_seconds',v_attempt.elapsed_seconds,
        'competition_type',v_challenge.competition_type,
        'metric_score',v_score
      ),
      true,v_score,new.created_at
    ) on conflict (challenge_id,user_id) do nothing;
    get diagnostics v_inserted=row_count;
    if v_inserted=0 then continue; end if;

    insert into public.challenge_events(
      challenge_id,actor_user_id,event_type,event_payload,idempotency_key
    ) values (
      v_challenge.challenge_id,new.user_id,'verified_result_submitted',
      jsonb_build_object('stage_result_id',new.result_id,'score',v_score),
      md5(v_challenge.challenge_id::text||':result:'||new.user_id::text)::uuid
    ) on conflict (actor_user_id,idempotency_key) do nothing;

    if v_challenge.competition_type='first_correct' then
      update public.friend_challenges set status='completed'
      where challenge_id=v_challenge.challenge_id;
    else
      select count(*) into v_expected from public.challenge_participants cp
      where cp.challenge_id=v_challenge.challenge_id and cp.accepted_at is not null;
      select count(*) into v_recorded from public.challenge_results cr
      where cr.challenge_id=v_challenge.challenge_id and cr.verified is true;
      if v_expected>0 and v_recorded>=v_expected then
        update public.friend_challenges set status='completed'
        where challenge_id=v_challenge.challenge_id;
      else
        update public.friend_challenges set status='in_progress'
        where challenge_id=v_challenge.challenge_id and status='accepted';
      end if;
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function private.process_friend_challenge_stage_result()
  from public,anon,authenticated;
drop trigger if exists after_verified_friend_challenge_result on public.stage_results;
create trigger after_verified_friend_challenge_result
after insert on public.stage_results
for each row when (new.verified is true)
execute function private.process_friend_challenge_stage_result();
