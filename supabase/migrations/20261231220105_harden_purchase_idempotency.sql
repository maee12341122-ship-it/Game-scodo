-- Bind every idempotency key to one account + one item and serialize
-- retries for that account through the wallet row lock.
create or replace function private.purchase_cosmetic(
  p_item_id text,
  p_idempotency_key uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user_id uuid := auth.uid();
  v_item public.shop_catalog%rowtype;
  v_balance bigint;
  v_existing public.purchase_history%rowtype;
  v_purchase_id uuid := gen_random_uuid();
  v_companion_id text;
begin
  if v_user_id is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  if p_idempotency_key is null
     or p_item_id is null
     or length(trim(p_item_id)) = 0 then
    raise exception 'invalid_purchase_request' using errcode = '22023';
  end if;

  -- Fast path for ordinary repeated requests.
  select * into v_existing
  from public.purchase_history
  where user_id = v_user_id
    and idempotency_key = p_idempotency_key;

  if found then
    if v_existing.item_id <> p_item_id then
      raise exception 'idempotency_key_reused_for_different_item'
        using errcode = '22023';
    end if;

    return jsonb_build_object(
      'success', true,
      'already_processed', true,
      'purchase_id', v_existing.purchase_id,
      'item_id', v_existing.item_id
    );
  end if;

  -- Serialize purchases for a single wallet. The second lookup below is
  -- essential: another request may have committed while this one waited.
  select available_balance into v_balance
  from public.player_wallets
  where user_id = v_user_id
  for update;

  if not found then
    raise exception 'wallet_not_found' using errcode = 'P0002';
  end if;

  select * into v_existing
  from public.purchase_history
  where user_id = v_user_id
    and idempotency_key = p_idempotency_key;

  if found then
    if v_existing.item_id <> p_item_id then
      raise exception 'idempotency_key_reused_for_different_item'
        using errcode = '22023';
    end if;

    return jsonb_build_object(
      'success', true,
      'already_processed', true,
      'purchase_id', v_existing.purchase_id,
      'item_id', v_existing.item_id
    );
  end if;

  select * into v_item
  from public.shop_catalog
  where item_id = p_item_id
    and is_active = true
  for share;

  if not found then
    raise exception 'item_unavailable' using errcode = 'P0002';
  end if;

  if exists (
    select 1 from public.player_inventory
    where user_id = v_user_id
      and item_id = p_item_id
  ) and not v_item.is_stackable then
    raise exception 'item_already_owned' using errcode = '23505';
  end if;

  if v_balance < v_item.coin_price then
    raise exception 'insufficient_balance' using errcode = '22003';
  end if;

  update public.player_wallets
  set available_balance = available_balance - v_item.coin_price,
      updated_at = now()
  where user_id = v_user_id;

  if v_item.coin_price > 0 then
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
      v_user_id,
      -v_item.coin_price,
      'purchase',
      'shop',
      p_item_id,
      p_idempotency_key
    );
  end if;

  insert into public.player_inventory (user_id, item_id, quantity)
  values (v_user_id, p_item_id, 1)
  on conflict (user_id, item_id)
  do update set quantity = public.player_inventory.quantity + 1
  where v_item.is_stackable;

  if v_item.category = 'companion' then
    v_companion_id := regexp_replace(p_item_id, '_companion$', '');

    if not exists (
      select 1 from public.companion_catalog
      where companion_id = v_companion_id
        and is_active
    ) then
      raise exception 'companion_catalog_item_mismatch'
        using errcode = '23503';
    end if;

    insert into public.player_companions (user_id, companion_id)
    values (v_user_id, v_companion_id)
    on conflict (user_id, companion_id) do nothing;
  end if;

  insert into public.purchase_history (
    purchase_id,
    user_id,
    item_id,
    amount_paid,
    idempotency_key,
    status
  ) values (
    v_purchase_id,
    v_user_id,
    p_item_id,
    v_item.coin_price,
    p_idempotency_key,
    'confirmed'
  );

  return jsonb_build_object(
    'success', true,
    'already_processed', false,
    'purchase_id', v_purchase_id,
    'item_id', p_item_id,
    'balance_after', v_balance - v_item.coin_price
  );
end;
$$;

revoke all on function private.purchase_cosmetic(text,uuid)
  from public, anon, authenticated;
grant execute on function private.purchase_cosmetic(text,uuid)
  to authenticated;
