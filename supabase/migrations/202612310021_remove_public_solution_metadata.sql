-- Public rating metadata may describe validation quality, but must never
-- disclose a canonical answer, solved board, placement list or winning path.
update public.game_stage_catalog
set rating_metadata = coalesce(rating_metadata, '{}'::jsonb)
  - array[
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
    ]::text[]
where rating_metadata ?| array[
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

alter table public.game_stage_catalog
  drop constraint if exists game_stage_catalog_no_public_solutions;

alter table public.game_stage_catalog
  add constraint game_stage_catalog_no_public_solutions
  check (
    not (coalesce(rating_metadata, '{}'::jsonb) ?| array[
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
    ]::text[])
  );
