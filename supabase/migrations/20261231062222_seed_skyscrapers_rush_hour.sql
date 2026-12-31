-- First published Skyscrapers and Rush Hour stages.
insert into public.game_content_versions(
  game_id,content_version,pack_hash,stage_count,released_at,is_current
) values
('skyscrapers',1,md5('mind-orbit:skyscrapers:v1:4x4-visibility'),1,now(),true),
('rush_hour',1,md5('mind-orbit:rush_hour:v1:two-move-escape'),1,now(),true)
on conflict (game_id,content_version) do update
set stage_count=greatest(public.game_content_versions.stage_count,excluded.stage_count),
    released_at=coalesce(public.game_content_versions.released_at,excluded.released_at),
    is_current=true;

insert into public.game_stage_catalog(
  stage_id,game_id,stage_number,game_variant,difficulty,puzzle_payload,
  rules,seed,content_version,content_hash,validation_status,rating_metadata,published_at
) values
(
  'skyscrapers.standard.4x4.demo','skyscrapers',1,'standard_4x4','beginner',
  jsonb_build_object(
    'size',4,
    'givens',jsonb_build_array(
      jsonb_build_array(1,2,0,4),
      jsonb_build_array(3,0,1,2),
      jsonb_build_array(2,1,4,0),
      jsonb_build_array(0,3,2,1)
    ),
    'top',jsonb_build_array(3,2,2,1),
    'bottom',jsonb_build_array(1,2,2,3),
    'left',jsonb_build_array(4,2,2,1),
    'right',jsonb_build_array(1,2,2,4)
  ),
  jsonb_build_object('engine','skyscrapers.standard.v1','latinRows',true,'latinColumns',true),
  2026123118,1,md5('skyscrapers.standard.4x4.demo:v1:1234-3412-2143-4321'),
  'published',
  jsonb_build_object('solutionCount',1,'solution','1234|3412|2143|4321'),
  now()
),
(
  'rush_hour.easy.4x4.demo','rush_hour',1,'classic_4x4','beginner',
  jsonb_build_object(
    'size',4,'exitRow',1,'targetVehicleId','red',
    'vehicles',jsonb_build_array(
      jsonb_build_object('id','red','length',2,'axis','horizontal','row',1,'column',0),
      jsonb_build_object('id','blue','length',2,'axis','vertical','row',0,'column',2)
    )
  ),
  jsonb_build_object('engine','rush_hour.classic.v1','targetExit','right'),
  2026123119,1,md5('rush_hour.easy.4x4.demo:v1:blue-down-2-red-right-2'),
  'published',
  jsonb_build_object(
    'minimumMoves',2,
    'solution',jsonb_build_array(
      jsonb_build_object('vehicleId','blue','distance',2),
      jsonb_build_object('vehicleId','red','distance',2)
    )
  ),
  now()
)
on conflict (stage_id) do nothing;

insert into private.stage_answer_keys(stage_id,content_version,answer_payload,answer_hash)
values
(
  'skyscrapers.standard.4x4.demo',1,
  jsonb_build_array(
    jsonb_build_array(1,2,3,4),
    jsonb_build_array(3,4,1,2),
    jsonb_build_array(2,1,4,3),
    jsonb_build_array(4,3,2,1)
  ),
  md5('1234|3412|2143|4321')
),
(
  'rush_hour.easy.4x4.demo',1,
  jsonb_build_object(
    'minimumMoves',2,
    'moves',jsonb_build_array(
      jsonb_build_object('vehicleId','blue','distance',2),
      jsonb_build_object('vehicleId','red','distance',2)
    )
  ),
  md5('blue:down:2|red:right:2')
)
on conflict (stage_id,content_version) do nothing;
