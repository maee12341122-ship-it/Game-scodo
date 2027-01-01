-- Publish the validated 4x4 Sudoku sample used by the first playable screen.
-- The same stable stage id is used in the local game session repository.
insert into public.game_content_versions (
  game_id, content_version, pack_hash, stage_count, released_at, is_current
) values (
  'sudoku', 1, md5('mind-orbit:sudoku:content-v1:sample-4x4'),
  1, now(), true
)
on conflict (game_id, content_version) do update
set stage_count = greatest(public.game_content_versions.stage_count, excluded.stage_count),
    released_at = coalesce(public.game_content_versions.released_at, excluded.released_at),
    is_current = true;

insert into public.game_stage_catalog (
  stage_id, game_id, stage_number, game_variant, difficulty,
  puzzle_payload, rules, seed, content_version, content_hash,
  validation_status, rating_metadata, published_at
) values (
  'sudoku.classic.4x4.demo',
  'sudoku',
  1,
  'classic_4x4',
  'beginner',
  jsonb_build_object(
    'size', 4,
    'boxRows', 2,
    'boxColumns', 2,
    'givens', jsonb_build_array(
      jsonb_build_array(1,0,0,4),
      jsonb_build_array(0,4,1,0),
      jsonb_build_array(2,0,4,0),
      jsonb_build_array(0,3,0,1)
    )
  ),
  jsonb_build_object(
    'diagonal', false,
    'symbols', 'numeric',
    'engine', 'sudoku.classic.v1'
  ),
  2026123101,
  1,
  md5('sudoku.classic.4x4.demo:v1:verified-sample'),
  'published',
  jsonb_build_object(
    'solver', 'SudokuEngine.countSolutions',
    'expectedSolutionCount', 1,
    'difficultyEvidence', '4x4 beginner sample'
  ),
  now()
)
on conflict (stage_id) do nothing;

insert into private.stage_answer_keys (
  stage_id, content_version, answer_payload, answer_hash
) values (
  'sudoku.classic.4x4.demo',
  1,
  jsonb_build_array(
    jsonb_build_array(1,2,3,4),
    jsonb_build_array(3,4,1,2),
    jsonb_build_array(2,1,4,3),
    jsonb_build_array(4,3,2,1)
  ),
  md5('1234|3412|2143|4321')
)
on conflict (stage_id, content_version) do nothing;
