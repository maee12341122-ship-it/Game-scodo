-- Repair the already-created UTC daily challenge after moving assignment
-- to active content packs. Only untouched daily definitions are replaced.
with candidates as (
  select
    s.game_id,
    s.stage_id,
    s.content_version,
    row_number() over (order by s.game_id) as rn,
    count(*) over () as candidate_count
  from public.game_stage_catalog s
  join public.game_content_versions cv
    on cv.game_id=s.game_id
   and cv.content_version=s.content_version
   and cv.is_current
  where s.validation_status='published'
    and s.stage_number=1
),
chosen as (
  select game_id,stage_id,content_version
  from candidates
  where rn = (
    mod(
      floor(extract(epoch from (
        date_trunc('day',now() at time zone 'UTC') at time zone 'UTC'
      )) / 86400)::bigint,
      candidate_count
    ) + 1
  )
)
update public.daily_challenges dc
set game_id=chosen.game_id,
    stage_id=chosen.stage_id,
    content_version=chosen.content_version
from chosen
where dc.challenge_date=(now() at time zone 'UTC')::date
  and not exists (
    select 1 from public.daily_challenge_entries e
    where e.daily_challenge_id=dc.daily_challenge_id
  );
