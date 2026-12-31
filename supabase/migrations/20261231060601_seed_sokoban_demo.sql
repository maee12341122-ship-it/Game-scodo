-- Publish a small Sokoban training level with a known two-push-free solution trace.
insert into public.game_content_versions(
  game_id,content_version,pack_hash,stage_count,released_at,is_current
) values (
  'sokoban',1,md5('mind-orbit:sokoban:v1:single-crate-demo'),1,now(),true
)
on conflict (game_id,content_version) do update
set stage_count=greatest(public.game_content_versions.stage_count,excluded.stage_count),
    released_at=coalesce(public.game_content_versions.released_at,excluded.released_at),
    is_current=true;

insert into public.game_stage_catalog(
  stage_id,game_id,stage_number,game_variant,difficulty,puzzle_payload,
  rules,seed,content_version,content_hash,validation_status,rating_metadata,published_at
) values (
  'sokoban.classic.demo','sokoban',1,'classic_single_crate','beginner',
  jsonb_build_object(
    'width',5,'height',5,
    'playerStart',jsonb_build_array(1,1),
    'walls',jsonb_build_array(
      jsonb_build_array(0,0),jsonb_build_array(1,0),jsonb_build_array(2,0),jsonb_build_array(3,0),jsonb_build_array(4,0),
      jsonb_build_array(0,4),jsonb_build_array(1,4),jsonb_build_array(2,4),jsonb_build_array(3,4),jsonb_build_array(4,4),
      jsonb_build_array(0,1),jsonb_build_array(0,2),jsonb_build_array(0,3),
      jsonb_build_array(4,1),jsonb_build_array(4,2),jsonb_build_array(4,3)
    ),
    'crates',jsonb_build_array(jsonb_build_array(2,2)),
    'goals',jsonb_build_array(jsonb_build_array(3,2))
  ),
  jsonb_build_object('engine','sokoban.classic.v1','pushOnly',true,'undoEnabled',true),
  2026123113,1,md5('sokoban.classic.demo:v1:one-crate'),
  'published',
  jsonb_build_object(
    'solutionMoves',jsonb_build_array('down','right'),
    'solutionPushes',1,
    'validator','SokobanEngine.isComplete'
  ),
  now()
)
on conflict (stage_id) do nothing;

insert into private.stage_answer_keys(stage_id,content_version,answer_payload,answer_hash)
values (
  'sokoban.classic.demo',
  1,
  jsonb_build_object(
    'solutionMoves',jsonb_build_array('down','right'),
    'finalPlayer',jsonb_build_array(2,2),
    'finalCrates',jsonb_build_array(jsonb_build_array(3,2))
  ),
  md5('sokoban-demo-down-right-one-push')
)
on conflict (stage_id,content_version) do nothing;
