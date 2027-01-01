-- Ensure every new Auth user receives a Maydan profile and stats row.
create or replace function maydan_private.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_username text;
  v_display_name text;
begin
  v_username := 'player_' || substr(replace(new.id::text,'-',''),1,12);
  v_display_name := left(
    coalesce(
      nullif(trim(new.raw_user_meta_data ->> 'display_name'),''),
      'لاعب ميدان'
    ),
    24
  );

  insert into public.quiz_player_profiles(
    user_id,username,display_name
  ) values (
    new.id,v_username,v_display_name
  )
  on conflict(user_id) do nothing;

  insert into public.quiz_player_stats(user_id)
  values(new.id)
  on conflict(user_id) do nothing;

  return new;
end;
$$;

revoke all on function maydan_private.handle_new_auth_user()
  from public,anon,authenticated;

drop trigger if exists on_auth_user_created_maydan on auth.users;
create trigger on_auth_user_created_maydan
after insert on auth.users
for each row
execute function maydan_private.handle_new_auth_user();
