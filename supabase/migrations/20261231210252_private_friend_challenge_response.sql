-- Keep the public API as a non-definer wrapper; privileged logic stays private.
create or replace function private.respond_friend_challenge(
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

revoke all on function private.respond_friend_challenge(uuid,boolean)
  from public, anon;
grant execute on function private.respond_friend_challenge(uuid,boolean)
  to authenticated;

create or replace function public.respond_friend_challenge(
  p_challenge_id uuid,
  p_accept boolean
)
returns jsonb
language sql
set search_path = ''
as $$
  select private.respond_friend_challenge(p_challenge_id,p_accept);
$$;

revoke all on function public.respond_friend_challenge(uuid,boolean)
  from public, anon;
grant execute on function public.respond_friend_challenge(uuid,boolean)
  to authenticated;
