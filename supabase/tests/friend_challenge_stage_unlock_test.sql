-- Regression test: friend challenges must use a stage unlocked by both
-- participants. Synthetic users are removed at the end of the test.
do $$
declare
  v_creator uuid := gen_random_uuid();
  v_invitee uuid := gen_random_uuid();
  v_creator_email text := 'friend-stage-test-' || gen_random_uuid()::text || '@example.invalid';
  v_invitee_email text := 'friend-stage-test-' || gen_random_uuid()::text || '@example.invalid';
  v_challenge_id uuid := gen_random_uuid();
  v_stage_id text;
  v_content_version integer;
  v_message text;
begin
  insert into auth.users (
    id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at
  ) values
  (
    v_creator, 'authenticated', 'authenticated', v_creator_email, 'test-only',
    now(), jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Friend Stage Test Creator'), now(), now()
  ),
  (
    v_invitee, 'authenticated', 'authenticated', v_invitee_email, 'test-only',
    now(), jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Friend Stage Test Invitee'), now(), now()
  );

  select s.stage_id, s.content_version
  into v_stage_id, v_content_version
  from public.game_stage_catalog s
  join public.game_catalog g
    on g.game_id = s.game_id
   and g.content_version = s.content_version
  where s.game_id = 'sudoku'
    and s.stage_number = 2
    and s.validation_status = 'published'
  order by s.created_at desc
  limit 1;

  if v_stage_id is null or v_content_version is null then
    raise exception 'Current published Sudoku stage two is required';
  end if;

  -- The creator has advanced through stage one. The invitee remains at stage 1.
  insert into public.user_game_progress (
    user_id, game_id, current_stage_number
  ) values (v_creator, 'sudoku', 2);

  insert into public.friend_challenges (
    challenge_id, creator_user_id, game_id, stage_id, content_version,
    competition_type, status, starts_at
  ) values (
    v_challenge_id, v_creator, 'sudoku', v_stage_id, v_content_version,
    'fewest_moves', 'pending', now()
  );

  -- Creator is eligible for stage two.
  insert into public.challenge_participants (
    challenge_id, user_id, accepted_at, joined_at
  ) values (v_challenge_id, v_creator, now(), now());

  -- Invitee is not eligible; the entire participant insert must be rejected.
  begin
    insert into public.challenge_participants (
      challenge_id, user_id, accepted_at, joined_at
    ) values (v_challenge_id, v_invitee, null, null);
    raise exception 'Expected challenge_stage_locked for the invitee';
  exception
    when insufficient_privilege then
      get stacked diagnostics v_message = message_text;
      if v_message <> 'challenge_stage_locked' then
        raise;
      end if;
  end;

  if exists (
    select 1
    from public.challenge_participants
    where challenge_id = v_challenge_id
      and user_id = v_invitee
  ) then
    raise exception 'An ineligible invitee was added to the challenge';
  end if;

  delete from auth.users where id in (v_creator, v_invitee);
end;
$$;
