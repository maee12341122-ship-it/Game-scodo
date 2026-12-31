-- Avoid referencing OLD on INSERT in the participant acceptance trigger.
create or replace function private.backfill_friend_challenge_on_acceptance()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_stage_id text;
  v_result_id uuid;
begin
  if new.accepted_at is null then
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if old.accepted_at is not null then
      return new;
    end if;
  end if;

  select stage_id into v_stage_id
  from public.friend_challenges
  where challenge_id = new.challenge_id;

  for v_result_id in
    select sr.result_id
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
