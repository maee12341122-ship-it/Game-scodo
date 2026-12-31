-- Award the daily challenge only when its published stage has a verified result.
-- The entry row is the one-time claim guard; the wallet, ledger, profile XP
-- and entry status update in the same transaction as stage completion.
create or replace function private.process_daily_challenge_completion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_daily public.daily_challenges%rowtype;
  v_entry public.daily_challenge_entries%rowtype;
  v_idempotency uuid;
begin
  if new.verified is not true then
    return new;
  end if;

  select *
  into v_daily
  from public.daily_challenges d
  where d.challenge_date = (new.created_at at time zone 'UTC')::date
    and d.stage_id = new.stage_id
    and d.game_id = (
      select s.game_id
      from public.game_stage_catalog s
      where s.stage_id = new.stage_id
    )
  for update;

  if not found then
    return new;
  end if;

  insert into public.daily_challenge_entries (
    daily_challenge_id,
    user_id,
    status
  ) values (
    v_daily.daily_challenge_id,
    new.user_id,
    'started'
  )
  on conflict (daily_challenge_id, user_id) do nothing;

  select *
  into v_entry
  from public.daily_challenge_entries e
  where e.daily_challenge_id = v_daily.daily_challenge_id
    and e.user_id = new.user_id
  for update;

  if not found or v_entry.status <> 'started' then
    return new;
  end if;

  update public.daily_challenge_entries
  set result_id = new.result_id,
      status = 'completed',
      completed_at = now()
  where daily_challenge_id = v_daily.daily_challenge_id
    and user_id = new.user_id
    and status = 'started';

  if not found then
    return new;
  end if;

  if v_daily.reward_coins > 0 then
    v_idempotency := md5(
      v_daily.daily_challenge_id::text || ':' || new.user_id::text
    )::uuid;

    update public.player_wallets
    set available_balance = available_balance + v_daily.reward_coins,
        updated_at = now()
    where user_id = new.user_id;

    insert into public.wallet_ledger (
      transaction_id,
      user_id,
      amount,
      transaction_type,
      source,
      reference_id,
      idempotency_key
    ) values (
      gen_random_uuid(),
      new.user_id,
      v_daily.reward_coins,
      'challenge_reward',
      'daily_challenge',
      v_daily.daily_challenge_id::text,
      v_idempotency
    )
    on conflict (user_id, idempotency_key) do nothing;
  end if;

  if v_daily.reward_xp > 0 then
    update public.profiles
    set experience = experience + v_daily.reward_xp,
        player_level = least(
          100,
          greatest(
            1,
            floor(sqrt((experience + v_daily.reward_xp)::numeric / 100))::integer + 1
          )
        ),
        updated_at = now()
    where id = new.user_id;
  end if;

  return new;
end;
$$;

revoke all on function private.process_daily_challenge_completion()
  from public, anon, authenticated;

drop trigger if exists after_verified_daily_challenge
  on public.stage_results;

create trigger after_verified_daily_challenge
after insert on public.stage_results
for each row
when (new.verified is true)
execute function private.process_daily_challenge_completion();
