-- A friend challenge must be playable by both participants.
-- Enforce eligibility when participant rows are created, not only in the UI.
create or replace function private.enforce_friend_challenge_stage_unlock()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game_id text;
  v_stage_number integer;
  v_current_stage_number integer := 1;
begin
  select fc.game_id, s.stage_number
  into v_game_id, v_stage_number
  from public.friend_challenges fc
  join public.game_stage_catalog s
    on s.stage_id = fc.stage_id
   and s.game_id = fc.game_id
   and s.content_version = fc.content_version
  where fc.challenge_id = new.challenge_id
    and s.validation_status = 'published'
  for share of fc, s;

  if not found then
    raise exception 'challenge_stage_not_published' using errcode = 'P0002';
  end if;

  select current_stage_number
  into v_current_stage_number
  from public.user_game_progress
  where user_id = new.user_id
    and game_id = v_game_id
  for update;

  if not found then
    v_current_stage_number := 1;
  end if;

  if v_stage_number > v_current_stage_number then
    raise exception 'challenge_stage_locked' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function private.enforce_friend_challenge_stage_unlock()
  from public, anon, authenticated;

create trigger enforce_friend_challenge_stage_unlock_before_insert
before insert on public.challenge_participants
for each row
execute function private.enforce_friend_challenge_stage_unlock();
