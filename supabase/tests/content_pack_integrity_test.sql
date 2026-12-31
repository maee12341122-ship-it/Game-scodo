-- MIND ORBIT content-pack integrity test.
-- Run after migrations 001–036. Raises an exception on any broken pack.
do $$
declare
  v_games integer;
  v_bad_versions integer;
  v_bad_counts integer;
  v_bad_stage_numbers integer;
  v_missing_answers integer;
  v_missing_hashes integer;
  v_public_solution_metadata integer;
  v_total_generated integer;
begin
  select count(*) into v_games
  from public.game_catalog;

  if v_games <> 12 then
    raise exception 'Expected 12 games, found %', v_games;
  end if;

  select count(*) into v_bad_versions
  from public.game_catalog g
  left join public.game_content_versions cv
    on cv.game_id = g.game_id and cv.is_current
  where cv.game_id is null
     or g.content_version <> cv.content_version
     or cv.stage_count <> 500;

  if v_bad_versions <> 0 then
    raise exception 'Current content-version metadata mismatch for % games',
      v_bad_versions;
  end if;

  select count(*) into v_bad_counts
  from (
    select g.game_id, cv.content_version, cv.stage_count,
           count(s.stage_id) as actual_count
    from public.game_catalog g
    join public.game_content_versions cv
      on cv.game_id = g.game_id and cv.is_current
    left join public.game_stage_catalog s
      on s.game_id = g.game_id
     and s.content_version = cv.content_version
     and s.validation_status = 'published'
    group by g.game_id, cv.content_version, cv.stage_count
    having count(s.stage_id) <> cv.stage_count
  ) broken;

  if v_bad_counts <> 0 then
    raise exception 'Published stage-count mismatch in % game packs',
      v_bad_counts;
  end if;

  select count(*) into v_bad_stage_numbers
  from (
    select g.game_id, cv.content_version,
           count(distinct s.stage_number) as distinct_numbers,
           min(s.stage_number) as first_number,
           max(s.stage_number) as last_number
    from public.game_catalog g
    join public.game_content_versions cv
      on cv.game_id = g.game_id and cv.is_current
    join public.game_stage_catalog s
      on s.game_id = g.game_id
     and s.content_version = cv.content_version
     and s.validation_status = 'published'
    group by g.game_id, cv.content_version
    having count(distinct s.stage_number) <> 500
       or min(s.stage_number) <> 1
       or max(s.stage_number) <> 500
  ) broken;

  if v_bad_stage_numbers <> 0 then
    raise exception 'Stage number coverage is broken in % game packs',
      v_bad_stage_numbers;
  end if;

  select count(*) into v_missing_answers
  from public.game_stage_catalog s
  left join private.stage_answer_keys k
    on k.stage_id = s.stage_id
   and k.content_version = s.content_version
  where s.validation_status = 'published'
    and k.stage_id is null;

  if v_missing_answers <> 0 then
    raise exception 'Found % published stages without private answer keys',
      v_missing_answers;
  end if;

  select count(*) into v_missing_hashes
  from public.game_stage_catalog s
  join private.stage_answer_keys k
    on k.stage_id = s.stage_id
   and k.content_version = s.content_version
  where s.validation_status = 'published'
    and (k.answer_hash is null or length(k.answer_hash) = 0);

  if v_missing_hashes <> 0 then
    raise exception 'Found % published stages without answer hashes',
      v_missing_hashes;
  end if;

  select count(*) into v_public_solution_metadata
  from public.game_stage_catalog s
  where s.validation_status = 'published'
    and coalesce(s.rating_metadata, '{}'::jsonb) ?| array[
      'solution',
      'placements',
      'rectangles',
      'solutionMoves',
      'solutionPushes',
      'answer',
      'answerKey',
      'correctAnswer',
      'winningMoves',
      'targetLayout',
      'solvedBoard',
      'solutionBoard',
      'solutionPath',
      'correctPath'
    ]::text[];

  if v_public_solution_metadata <> 0 then
    raise exception 'Found % public stage rows containing solution metadata',
      v_public_solution_metadata;
  end if;

  select count(*) into v_total_generated
  from public.game_stage_catalog s
  join public.game_content_versions cv
    on cv.game_id = s.game_id
   and cv.content_version = s.content_version
   and cv.is_current
  where s.validation_status = 'published';

  if v_total_generated <> 6000 then
    raise exception 'Expected 6000 generated stages, found %',
      v_total_generated;
  end if;
end
$$;
