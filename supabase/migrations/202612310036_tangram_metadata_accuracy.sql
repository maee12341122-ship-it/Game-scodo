-- Clarify that Tangram publishes one verified canonical placement, not a
-- proof that no other mathematically valid arrangement exists.
update public.game_stage_catalog
set rating_metadata = (coalesce(rating_metadata, '{}'::jsonb) - 'solutionCount')
  || jsonb_build_object('canonicalPlacementVerified', true)
where game_id='tangram'
  and content_version=2
  and validation_status='published';
