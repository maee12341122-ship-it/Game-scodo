-- Close direct-write paths that could bypass business validation.
drop policy if exists friend_requests_insert_sender on public.friend_requests;
drop policy if exists friend_challenges_insert_creator on public.friend_challenges;
drop policy if exists blocked_users_all_blocker on public.blocked_users;
drop policy if exists user_game_progress_insert_self on public.user_game_progress;
drop policy if exists user_game_progress_update_self on public.user_game_progress;
drop policy if exists daily_challenge_entries_all_self on public.daily_challenge_entries;
drop policy if exists companion_customizations_all_self on public.companion_customizations;

create policy blocked_users_select_blocker on public.blocked_users
  for select to authenticated using ((select auth.uid()) = blocker_user_id);
create policy daily_challenge_entries_select_self on public.daily_challenge_entries
  for select to authenticated using ((select auth.uid()) = user_id);
create policy companion_customizations_select_self on public.companion_customizations
  for select to authenticated using ((select auth.uid()) = user_id);

revoke insert,update,delete on public.friend_requests from authenticated;
revoke insert,update,delete on public.friend_challenges from authenticated;
revoke insert,update,delete on public.blocked_users from authenticated;
revoke insert,update,delete on public.user_game_progress from authenticated;
revoke insert,update,delete on public.daily_challenge_entries from authenticated;
revoke insert,update,delete on public.companion_customizations from authenticated;

grant select on public.friend_requests,public.friend_challenges,public.blocked_users,
  public.user_game_progress,public.daily_challenge_entries,public.companion_customizations
  to authenticated;

revoke update (selected_companion_id) on public.profiles from authenticated;

insert into public.shop_catalog(
  item_id,title_ar,title_en,description_ar,description_en,
  category,rarity,coin_price,asset_path,is_active
)
values
('sakin_companion','ساكن','Sakin','رفيق هادئ ومتزن','A calm and steady companion','companion','uncommon',120,'assets/characters/sakin',true),
('rahal_companion','رحّال','Rahal','مغامر يعشق التحديات','An explorer who loves challenges','companion','rare',250,'assets/characters/rahal',true),
('orbit_bot_companion','أوربت بوت','Orbit Bot','روبوت مساعد صغير','A compact helper robot','companion','epic',500,'assets/characters/orbit_bot',true),
('zill_companion','ظِل','Zill','رفيق غامض من عالم الألغاز','A mysterious puzzle companion','companion','legendary',900,'assets/characters/zill',true)
on conflict (item_id) do nothing;

create or replace function private.update_companion_preferences(
  p_visible boolean,
  p_display_scale numeric,
  p_position_x numeric,
  p_position_y numeric
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  if p_visible is null
     or p_display_scale is null or p_display_scale < 0.5 or p_display_scale > 2
     or p_position_x is null or p_position_x < 0 or p_position_x > 1
     or p_position_y is null or p_position_y < 0 or p_position_y > 1 then
    raise exception 'invalid_companion_preferences' using errcode = '22023';
  end if;

  insert into public.companion_customizations(
    user_id,active_companion_id,equipped_cosmetics,display_scale,
    position_x,position_y,visible,updated_at
  ) values (
    v_uid,null,'[]'::jsonb,p_display_scale,p_position_x,p_position_y,p_visible,now()
  )
  on conflict (user_id) do update set
    display_scale=excluded.display_scale,
    position_x=excluded.position_x,
    position_y=excluded.position_y,
    visible=excluded.visible,
    updated_at=now();

  return jsonb_build_object(
    'success',true,'visible',p_visible,'display_scale',p_display_scale,
    'position_x',p_position_x,'position_y',p_position_y
  );
end;
$$;
revoke all on function private.update_companion_preferences(boolean,numeric,numeric,numeric)
  from public,anon,authenticated;
grant execute on function private.update_companion_preferences(boolean,numeric,numeric,numeric)
  to authenticated;

create or replace function public.update_companion_preferences(
  p_visible boolean,
  p_display_scale numeric,
  p_position_x numeric,
  p_position_y numeric
)
returns jsonb
language sql
security invoker
set search_path = ''
as $$
  select private.update_companion_preferences(
    p_visible,p_display_scale,p_position_x,p_position_y
  );
$$;
revoke all on function public.update_companion_preferences(boolean,numeric,numeric,numeric)
  from public,anon;
grant execute on function public.update_companion_preferences(boolean,numeric,numeric,numeric)
  to authenticated;

create or replace function private.equip_cosmetic(p_item_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_item public.shop_catalog%rowtype;
  v_owned boolean;
  v_current jsonb;
  v_remaining jsonb;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;
  select * into v_item
  from public.shop_catalog
  where item_id=p_item_id and is_active
  for share;
  if not found or v_item.category='companion' then
    raise exception 'cosmetic_unavailable' using errcode = 'P0002';
  end if;

  select true into v_owned
  from public.player_inventory
  where user_id=v_uid and item_id=p_item_id and quantity>0;
  if not coalesce(v_owned,false) then
    raise exception 'cosmetic_not_owned' using errcode = '42501';
  end if;

  select equipped_cosmetics into v_current
  from public.companion_customizations
  where user_id=v_uid
  for update;
  v_current := coalesce(v_current,'[]'::jsonb);

  select coalesce(jsonb_agg(to_jsonb(old_item)), '[]'::jsonb)
  into v_remaining
  from jsonb_array_elements_text(v_current) as e(old_item)
  join public.shop_catalog previous_item on previous_item.item_id=e.old_item
  where previous_item.category <> v_item.category;

  v_remaining := v_remaining || jsonb_build_array(p_item_id);
  insert into public.companion_customizations(user_id,equipped_cosmetics)
  values(v_uid,v_remaining)
  on conflict(user_id) do update set
    equipped_cosmetics=excluded.equipped_cosmetics,
    updated_at=now();

  return jsonb_build_object(
    'success',true,'item_id',p_item_id,
    'equipped_cosmetics',v_remaining
  );
end;
$$;
revoke all on function private.equip_cosmetic(text) from public,anon,authenticated;
grant execute on function private.equip_cosmetic(text) to authenticated;

create or replace function public.equip_cosmetic(p_item_id text)
returns jsonb
language sql
security invoker
set search_path = ''
as $$ select private.equip_cosmetic(p_item_id); $$;
revoke all on function public.equip_cosmetic(text) from public,anon;
grant execute on function public.equip_cosmetic(text) to authenticated;
