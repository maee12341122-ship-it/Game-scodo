-- Publish the first solver-checked Nonogram and deterministic Memory Match demo stages.
insert into public.game_content_versions (
  game_id,content_version,pack_hash,stage_count,released_at,is_current
) values
(
  'nonogram',1,md5('mind-orbit:nonogram:v1:5x5-single-solution'),1,now(),true
),
(
  'memory_match',1,md5('mind-orbit:memory_match:v1:three-pairs'),1,now(),true
)
on conflict (game_id,content_version) do update
set stage_count=greatest(public.game_content_versions.stage_count,excluded.stage_count),
    released_at=coalesce(public.game_content_versions.released_at,excluded.released_at),
    is_current=true;

insert into public.game_stage_catalog (
  stage_id,game_id,stage_number,game_variant,difficulty,
  puzzle_payload,rules,seed,content_version,content_hash,
  validation_status,rating_metadata,published_at
) values (
  'nonogram.standard.demo',
  'nonogram',
  1,
  'standard_5x5',
  'beginner',
  jsonb_build_object(
    'width',5,
    'height',5,
    'rowClues',jsonb_build_array(
      jsonb_build_array(3),
      jsonb_build_array(5),
      jsonb_build_array(5),
      jsonb_build_array(3),
      jsonb_build_array(1)
    ),
    'columnClues',jsonb_build_array(
      jsonb_build_array(2),
      jsonb_build_array(4),
      jsonb_build_array(5),
      jsonb_build_array(4),
      jsonb_build_array(2)
    )
  ),
  jsonb_build_object('engine','nonogram.standard.v1','cellStates',jsonb_build_array(-1,0,1)),
  2026123111,
  1,
  md5('nonogram.standard.demo:v1:heart-like-5x5'),
  'published',
  jsonb_build_object(
    'solver','exhaustive_row_pattern_enumeration',
    'solutionCount',1,
    'difficultyEvidence','5x5 with unique row/column run solution'
  ),
  now()
),
(
  'memory_match.standard.demo',
  'memory_match',
  1,
  'standard_three_pairs',
  'beginner',
  jsonb_build_object(
    'cards',jsonb_build_array('orbit','moon','star','orbit','moon','star'),
    'pairCount',3,
    'matchingRule','exact_identity'
  ),
  jsonb_build_object('engine','memory_match.standard.v1','mismatchHideMs',850),
  2026123112,
  1,
  md5('memory_match.standard.demo:v1:three-exact-pairs'),
  'published',
  jsonb_build_object(
    'validator','each card identity occurs exactly twice',
    'pairCount',3
  ),
  now()
)
on conflict (stage_id) do nothing;

insert into private.stage_answer_keys(stage_id,content_version,answer_payload,answer_hash)
values
(
  'nonogram.standard.demo',
  1,
  jsonb_build_array(
    jsonb_build_array(false,true,true,true,false),
    jsonb_build_array(true,true,true,true,true),
    jsonb_build_array(true,true,true,true,true),
    jsonb_build_array(false,true,true,true,false),
    jsonb_build_array(false,false,true,false,false)
  ),
  md5('01110|11111|11111|01110|00100')
),
(
  'memory_match.standard.demo',
  1,
  jsonb_build_object(
    'pairs',jsonb_build_array('orbit','moon','star'),
    'cardCount',6,
    'identityMultiplicity',2
  ),
  md5('memory-match-three-pairs-v1')
)
on conflict (stage_id,content_version) do nothing;
