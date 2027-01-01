-- Publish an interactive mirror-reflection challenge and a four-triangle tangram exercise.
insert into public.game_content_versions(
  game_id,content_version,pack_hash,stage_count,released_at,is_current
) values
('laser_lab',1,md5('mind-orbit:laser-lab:v1:reflect-to-target'),1,now(),true),
('tangram',1,md5('mind-orbit:tangram:v1:four-triangle-square'),1,now(),true)
on conflict (game_id,content_version) do update
set stage_count=greatest(public.game_content_versions.stage_count,excluded.stage_count),
    released_at=coalesce(public.game_content_versions.released_at,excluded.released_at),
    is_current=true;

insert into public.game_stage_catalog(
  stage_id,game_id,stage_number,game_variant,difficulty,puzzle_payload,
  rules,seed,content_version,content_hash,validation_status,rating_metadata,published_at
) values
(
  'laser_lab.reflect.3x3.demo','laser_lab',1,'single_mirror_3x3','beginner',
  jsonb_build_object(
    'width',3,'height',3,
    'source',jsonb_build_object('row',1,'column',0),
    'direction','right',
    'target',jsonb_build_object('row',0,'column',1),
    'mirrors',jsonb_build_array(
      jsonb_build_object('row',1,'column',1,'orientation','backslash')
    ),
    'walls',jsonb_build_array()
  ),
  jsonb_build_object('engine','laser_lab.reflect.v1','mirrorRotation','slash-backslash'),
  2026123120,1,md5('laser_lab.reflect.3x3.demo:v1:rotate-to-slash'),
  'published',
  jsonb_build_object(
    'solutionCount',1,
    'solution',jsonb_build_object('row',1,'column',1,'orientation','slash')
  ),
  now()
),
(
  'tangram.square.four_triangles.demo','tangram',1,'four_triangle_square','beginner',
  jsonb_build_object(
    'target',jsonb_build_array(
      jsonb_build_array(0,0),jsonb_build_array(2,0),
      jsonb_build_array(2,2),jsonb_build_array(0,2)
    ),
    'pieces',jsonb_build_array(
      jsonb_build_object('id','triangle_a','vertices',jsonb_build_array(jsonb_build_array(0,0),jsonb_build_array(2,0),jsonb_build_array(1,1))),
      jsonb_build_object('id','triangle_b','vertices',jsonb_build_array(jsonb_build_array(0,0),jsonb_build_array(2,0),jsonb_build_array(1,1))),
      jsonb_build_object('id','triangle_c','vertices',jsonb_build_array(jsonb_build_array(0,0),jsonb_build_array(2,0),jsonb_build_array(1,1))),
      jsonb_build_object('id','triangle_d','vertices',jsonb_build_array(jsonb_build_array(0,0),jsonb_build_array(2,0),jsonb_build_array(1,1)))
    )
  ),
  jsonb_build_object('engine','tangram.geometry.v1','shapeDescription','four-triangle square starter exercise'),
  2026123121,1,md5('tangram.square.four_triangles.demo:v1:four-quadrants'),
  'published',
  jsonb_build_object(
    'solutionCount',1,
    'placements',jsonb_build_object(
      'triangle_a',jsonb_build_array(0,0,0,false),
      'triangle_b',jsonb_build_array(0,2,3,false),
      'triangle_c',jsonb_build_array(2,0,1,false),
      'triangle_d',jsonb_build_array(2,2,2,false)
    )
  ),
  now()
)
on conflict (stage_id) do nothing;

insert into private.stage_answer_keys(stage_id,content_version,answer_payload,answer_hash)
values
(
  'laser_lab.reflect.3x3.demo',1,
  jsonb_build_object('mirror',jsonb_build_object('row',1,'column',1,'orientation','slash')),
  md5('laser-mirror-1-1-slash')
),
(
  'tangram.square.four_triangles.demo',1,
  jsonb_build_object(
    'placements',jsonb_build_object(
      'triangle_a',jsonb_build_array(0,0,0,false),
      'triangle_b',jsonb_build_array(0,2,3,false),
      'triangle_c',jsonb_build_array(2,0,1,false),
      'triangle_d',jsonb_build_array(2,2,2,false)
    )
  ),
  md5('A:0,0,0|B:0,2,3|C:2,0,1|D:2,2,2')
)
on conflict (stage_id,content_version) do nothing;
