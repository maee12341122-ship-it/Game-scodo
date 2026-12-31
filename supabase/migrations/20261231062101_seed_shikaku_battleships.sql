-- Publish the first Shikaku and Battleships touch-board stages.
insert into public.game_content_versions(
  game_id,content_version,pack_hash,stage_count,released_at,is_current
) values
('shikaku',1,md5('mind-orbit:shikaku:v1:two-rectangles-3x2'),1,now(),true),
('battleships',1,md5('mind-orbit:battleships:v1:single-ship-4x4'),1,now(),true)
on conflict (game_id,content_version) do update
set stage_count=greatest(public.game_content_versions.stage_count,excluded.stage_count),
    released_at=coalesce(public.game_content_versions.released_at,excluded.released_at),
    is_current=true;

insert into public.game_stage_catalog(
  stage_id,game_id,stage_number,game_variant,difficulty,puzzle_payload,
  rules,seed,content_version,content_hash,validation_status,rating_metadata,published_at
) values
(
  'shikaku.rectangles.3x2.demo','shikaku',1,'rectangle_partition_3x2','beginner',
  jsonb_build_object(
    'width',3,'height',2,
    'clues',jsonb_build_array(
      jsonb_build_object('row',0,'column',1,'area',3),
      jsonb_build_object('row',1,'column',1,'area',3)
    )
  ),
  jsonb_build_object('engine','shikaku.rectangle.v1','rectanglesMustNotOverlap',true),
  2026123116,1,md5('shikaku.rectangles.3x2.demo:v1:two-horizontal-rectangles'),
  'published',
  jsonb_build_object('solutionCount',1,'rectangles',jsonb_build_array(
    jsonb_build_array(0,0,1,3),jsonb_build_array(1,0,1,3)
  )),
  now()
),
(
  'battleships.fleet.4x4.demo','battleships',1,'single_ship_4x4','beginner',
  jsonb_build_object(
    'width',4,'height',4,
    'fleet',jsonb_build_array(2),
    'rowCounts',jsonb_build_array(2,0,0,0),
    'columnCounts',jsonb_build_array(1,1,0,0)
  ),
  jsonb_build_object('engine','battleships.fleet.v1','shipsMayNotTouch',true),
  2026123117,1,md5('battleships.fleet.4x4.demo:v1:ship-at-row0-col0'),
  'published',
  jsonb_build_object('solutionCount',1,'placements',jsonb_build_array(
    jsonb_build_object('shipIndex',0,'row',0,'column',0,'horizontal',true)
  )),
  now()
)
on conflict (stage_id) do nothing;

insert into private.stage_answer_keys(stage_id,content_version,answer_payload,answer_hash)
values
(
  'shikaku.rectangles.3x2.demo',1,
  jsonb_build_array(
    jsonb_build_object('top',0,'left',0,'height',1,'width',3),
    jsonb_build_object('top',1,'left',0,'height',1,'width',3)
  ),
  md5('0,0,1,3|1,0,1,3')
),
(
  'battleships.fleet.4x4.demo',1,
  jsonb_build_array(jsonb_build_object('shipIndex',0,'row',0,'column',0,'horizontal',true)),
  md5('0,0,0,horizontal')
)
on conflict (stage_id,content_version) do nothing;
