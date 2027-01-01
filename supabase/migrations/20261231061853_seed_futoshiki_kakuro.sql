-- First playable Futoshiki and Kakuro demo stages.
insert into public.game_content_versions(
  game_id,content_version,pack_hash,stage_count,released_at,is_current
) values
('futoshiki',1,md5('mind-orbit:futoshiki:v1:4x4'),1,now(),true),
('kakuro',1,md5('mind-orbit:kakuro:v1:2x2-cross-sums'),1,now(),true)
on conflict (game_id,content_version) do update
set stage_count=greatest(public.game_content_versions.stage_count,excluded.stage_count),
    released_at=coalesce(public.game_content_versions.released_at,excluded.released_at),
    is_current=true;

insert into public.game_stage_catalog(
  stage_id,game_id,stage_number,game_variant,difficulty,puzzle_payload,
  rules,seed,content_version,content_hash,validation_status,rating_metadata,published_at
) values
(
  'futoshiki.classic.4x4.demo','futoshiki',1,'classic_4x4','beginner',
  jsonb_build_object(
    'size',4,
    'givens',jsonb_build_array(
      jsonb_build_array(1,0,3,4),
      jsonb_build_array(3,4,0,2),
      jsonb_build_array(2,1,4,0),
      jsonb_build_array(4,3,2,1)
    ),
    'inequalities',jsonb_build_array(
      jsonb_build_object('smaller',jsonb_build_array(0,1),'larger',jsonb_build_array(0,2)),
      jsonb_build_object('smaller',jsonb_build_array(1,2),'larger',jsonb_build_array(1,3)),
      jsonb_build_object('smaller',jsonb_build_array(2,1),'larger',jsonb_build_array(2,2))
    )
  ),
  jsonb_build_object('engine','futoshiki.classic.v1','latinRows',true,'latinColumns',true),
  2026123114,1,md5('futoshiki.classic.4x4.demo:v1:latin-solution-1'),
  'published',
  jsonb_build_object('solutionCount',1,'solution','1234|3412|2143|4321'),
  now()
),
(
  'kakuro.basic.2x2.demo','kakuro',1,'basic_2x2','beginner',
  jsonb_build_object(
    'width',2,'height',2,
    'runs',jsonb_build_array(
      jsonb_build_object('direction','across','target',3,'cells',jsonb_build_array(jsonb_build_array(0,0),jsonb_build_array(0,1))),
      jsonb_build_object('direction','across','target',4,'cells',jsonb_build_array(jsonb_build_array(1,0),jsonb_build_array(1,1))),
      jsonb_build_object('direction','down','target',4,'cells',jsonb_build_array(jsonb_build_array(0,0),jsonb_build_array(1,0))),
      jsonb_build_object('direction','down','target',3,'cells',jsonb_build_array(jsonb_build_array(0,1),jsonb_build_array(1,1)))
    )
  ),
  jsonb_build_object('engine','kakuro.standard.v1','uniqueDigitsPerRun',true),
  2026123115,1,md5('kakuro.basic.2x2.demo:v1:unique-cross-sums'),
  'published',
  jsonb_build_object('solutionCount',1,'solution','12|31'),
  now()
)
on conflict (stage_id) do nothing;

insert into private.stage_answer_keys(stage_id,content_version,answer_payload,answer_hash)
values
(
  'futoshiki.classic.4x4.demo',1,
  jsonb_build_array(
    jsonb_build_array(1,2,3,4),
    jsonb_build_array(3,4,1,2),
    jsonb_build_array(2,1,4,3),
    jsonb_build_array(4,3,2,1)
  ),
  md5('1234|3412|2143|4321')
),
(
  'kakuro.basic.2x2.demo',1,
  jsonb_build_array(
    jsonb_build_array(1,2),
    jsonb_build_array(3,1)
  ),
  md5('12|31')
)
on conflict (stage_id,content_version) do nothing;
