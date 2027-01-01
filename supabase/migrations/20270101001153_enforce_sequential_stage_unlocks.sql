-- Enforce progression on the server, not only in the stage-map UI.
-- A verified result can be inserted only when its stage is already unlocked.
-- The player's wallet row serializes concurrent reward submissions; locking the
-- progress row makes the stage-order check and result insert atomic.
create or replace function private.enforce_stage_unlock_order()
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
  if new.verified is not true then
    return new;
  end if;

  perform 1
  from public.player_wallets
  where user_id = new.user_id
  for update;

  if not found then
    raise exception 'wallet_not_found' using errcode = 'P0002';
  end if;

  select game_id, stage_number
  into v_game_id, v_stage_number
  from public.game_stage_catalog
  where stage_id = new.stage_id
    and validation_status = 'published'
  for share;

  if not found then
    raise exception 'stage_not_published' using errcode = 'P0002';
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
    raise exception 'stage_locked' using errcode = '42501';
  end if;

  return new;
end;
$$;

revoke all on function private.enforce_stage_unlock_order()
  from public, anon, authenticated;

create trigger enforce_stage_unlock_order_before_insert
before insert on public.stage_results
for each row
execute function private.enforce_stage_unlock_order();
