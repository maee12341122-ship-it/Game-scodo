-- Transactional test for friend challenge result verification and acceptance backfill.
-- Synthetic Auth users and all dependent rows are deleted in the same DO block.
do $$
declare
  v_user_a uuid := gen_random_uuid();
  v_user_b uuid := gen_random_uuid();
  v_email_a text := 'mind-orbit-challenge-a-' || gen_random_uuid()::text || '@example.invalid';
  v_email_b text := 'mind-orbit-challenge-b-' || gen_random_uuid()::text || '@example.invalid';
  v_friend_code text;
  v_request_id uuid;
  v_challenge_id uuid;
  v_response jsonb;
  v_overview jsonb;
  v_challenge jsonb;
  v_winner uuid;
  v_result_count integer;
  v_challenge_stage_id text;
  v_answer jsonb;
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
  (
    v_user_a,'authenticated','authenticated',v_email_a,'test-only',now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Challenge QA A'),now(),now()
  ),
  (
    v_user_b,'authenticated','authenticated',v_email_b,'test-only',now(),
    jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
    jsonb_build_object('display_name','Challenge QA B'),now(),now()
  );

  select friend_code into v_friend_code
  from public.profiles where id=v_user_b;

  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  v_request_id := public.create_friend_request(v_friend_code);

  perform set_config('request.jwt.claim.sub',v_user_b::text,true);
  v_response := public.respond_friend_request(v_request_id,true);
  if v_response ->> 'status' <> 'accepted' then
    raise exception 'Friend request failed: %',v_response;
  end if;

  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  select s.stage_id, k.answer_payload
  into v_challenge_stage_id, v_answer
  from public.game_stage_catalog s
  join public.game_content_versions cv
    on cv.game_id = s.game_id
   and cv.content_version = s.content_version
   and cv.is_current
  join private.stage_answer_keys k
    on k.stage_id = s.stage_id
   and k.content_version = s.content_version
  where s.game_id = 'sudoku'
    and s.stage_number = 1
    and s.validation_status = 'published'
  limit 1;

  if v_challenge_stage_id is null or v_answer is null then
    raise exception 'No current Sudoku stage with private answer key is available';
  end if;

  v_challenge_id := public.create_friend_challenge(
    v_user_b,
    'sudoku',
    v_challenge_stage_id,
    'fewest_moves',
    now() + interval '1 day'
  );

  -- The creator solves the challenged stage before the recipient accepts.
  v_response := public.complete_verified_stage(
    v_challenge_stage_id,v_answer,gen_random_uuid(),null,45,12,0,0
  );
  if coalesce((v_response ->> 'success')::boolean,false) is not true then
    raise exception 'Creator stage verification failed: %',v_response;
  end if;
  if exists (
    select 1 from public.challenge_results
    where challenge_id=v_challenge_id
  ) then
    raise exception 'A pending invitation accepted a challenge result too early';
  end if;

  -- Acceptance must backfill the creator's already-verified stage result.
  perform set_config('request.jwt.claim.sub',v_user_b::text,true);
  v_response := public.respond_friend_challenge(v_challenge_id,true);
  if v_response ->> 'status' <> 'in_progress' then
    raise exception 'Friend challenge acceptance/backfill did not enter in_progress: %',v_response;
  end if;

  select count(*) into v_result_count
  from public.challenge_results
  where challenge_id=v_challenge_id and verified;
  if v_result_count <> 1 then
    raise exception 'Acceptance backfill created % verified results, expected 1',
      v_result_count;
  end if;

  -- The recipient solves the same stage in fewer moves.
  v_response := public.complete_verified_stage(
    v_challenge_stage_id,v_answer,gen_random_uuid(),null,30,5,0,0
  );
  if coalesce((v_response ->> 'success')::boolean,false) is not true then
    raise exception 'Recipient stage verification failed: %',v_response;
  end if;

  if not exists (
    select 1 from public.friend_challenges
    where challenge_id=v_challenge_id and status='completed'
  ) then
    raise exception 'Challenge did not complete after both players verified results';
  end if;

  select count(*) into v_result_count
  from public.challenge_results
  where challenge_id=v_challenge_id and verified;
  if v_result_count <> 2 then
    raise exception 'Challenge contains % results, expected 2',v_result_count;
  end if;

  perform set_config('request.jwt.claim.sub',v_user_a::text,true);
  v_overview := public.get_social_overview();
  select item into v_challenge
  from jsonb_array_elements(v_overview -> 'challenges') as items(item)
  where item ->> 'challenge_id' = v_challenge_id::text;

  if v_challenge is null then
    raise exception 'Challenge is missing from the participant social overview';
  end if;

  v_winner := (v_challenge ->> 'winner_user_id')::uuid;
  if v_winner <> v_user_b then
    raise exception 'Fewest-moves winner mismatch: expected %, got %',
      v_user_b,v_winner;
  end if;

  if (
    select count(*)
    from jsonb_array_elements(v_challenge -> 'participants') p
    where p -> 'result' is not null
  ) <> 2 then
    raise exception 'Social overview did not include both verified participant results';
  end if;

  delete from auth.users where id in (v_user_a,v_user_b);
end
$$;
