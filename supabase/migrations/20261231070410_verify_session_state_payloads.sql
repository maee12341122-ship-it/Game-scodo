-- The client now submits the actual completed board/session state instead
-- of embedding a canonical answer constant in the game screen.
update private.stage_answer_keys
set answer_payload = jsonb_build_object(
      'matchedIndices', jsonb_build_array(0,1,2,3,4,5),
      'cardCount', 6
    ),
    answer_hash = md5(
      jsonb_build_object(
        'matchedIndices', jsonb_build_array(0,1,2,3,4,5),
        'cardCount', 6
      )::text
    )
where stage_id='memory_match.standard.demo' and content_version=1;

update private.stage_answer_keys
set answer_payload = jsonb_build_object(
      'finalPlayer', jsonb_build_array(2,2),
      'finalCrates', jsonb_build_array(jsonb_build_array(3,2))
    ),
    answer_hash = md5(
      jsonb_build_object(
        'finalPlayer', jsonb_build_array(2,2),
        'finalCrates', jsonb_build_array(jsonb_build_array(3,2))
      )::text
    )
where stage_id='sokoban.classic.demo' and content_version=1;

update private.stage_answer_keys
set answer_payload = jsonb_build_object(
      'finalVehicles', jsonb_build_object(
        'blue', jsonb_build_array(2,2),
        'red', jsonb_build_array(1,2)
      )
    ),
    answer_hash = md5(
      jsonb_build_object(
        'finalVehicles', jsonb_build_object(
          'blue', jsonb_build_array(2,2),
          'red', jsonb_build_array(1,2)
        )
      )::text
    )
where stage_id='rush_hour.easy.4x4.demo' and content_version=1;

update private.stage_answer_keys
set answer_payload = jsonb_build_object(
      'mirrors', jsonb_build_array(
        jsonb_build_object(
          'row',1,
          'column',1,
          'orientation','slash'
        )
      )
    ),
    answer_hash = md5(
      jsonb_build_object(
        'mirrors', jsonb_build_array(
          jsonb_build_object(
            'row',1,
            'column',1,
            'orientation','slash'
          )
        )
      )::text
    )
where stage_id='laser_lab.reflect.3x3.demo' and content_version=1;
