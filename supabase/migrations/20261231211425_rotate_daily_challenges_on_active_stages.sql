-- Daily challenge assignment must use a stage from the active content pack.
-- Rotate deterministically across all 12 games using the UTC day number.
create or replace function private.ensure_player_challenges()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_day_start timestamptz :=
    date_trunc('day', now() at time zone 'UTC') at time zone 'UTC';
  v_day_end timestamptz :=
    (date_trunc('day', now() at time zone 'UTC') + interval '1 day')
      at time zone 'UTC';
  v_week_start timestamptz :=
    date_trunc('week', now() at time zone 'UTC') at time zone 'UTC';
  v_week_end timestamptz :=
    (date_trunc('week', now() at time zone 'UTC') + interval '7 days')
      at time zone 'UTC';
  v_daily_id uuid;
  v_daily_created integer := 0;
  v_task_rows integer := 0;
  v_weekly_tasks integer := 0;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  -- Correct today's assignment only when nobody has entered it yet.
  -- This repairs a prior demo-stage assignment without changing player progress.
  with candidates as (
    select
      s.game_id,
      s.stage_id,
      s.content_version,
      row_number() over (order by s.game_id) as rn,
      count(*) over () as candidate_count
    from public.game_stage_catalog s
    join public.game_content_versions cv
      on cv.game_id = s.game_id
     and cv.content_version = s.content_version
     and cv.is_current
    where s.validation_status = 'published'
      and s.stage_number = 1
  ),
  chosen as (
    select game_id,stage_id,content_version
    from candidates
    where rn = (
      mod(
        floor(extract(epoch from v_day_start) / 86400)::bigint,
        candidate_count
      ) + 1
    )
  )
  update public.daily_challenges dc
  set game_id = chosen.game_id,
      stage_id = chosen.stage_id,
      content_version = chosen.content_version
  from chosen
  where dc.challenge_date = (v_day_start at time zone 'UTC')::date
    and not exists (
      select 1
      from public.daily_challenge_entries e
      where e.daily_challenge_id = dc.daily_challenge_id
    );

  with candidates as (
    select
      s.game_id,
      s.stage_id,
      s.content_version,
      row_number() over (order by s.game_id) as rn,
      count(*) over () as candidate_count
    from public.game_stage_catalog s
    join public.game_content_versions cv
      on cv.game_id = s.game_id
     and cv.content_version = s.content_version
     and cv.is_current
    where s.validation_status = 'published'
      and s.stage_number = 1
  )
  insert into public.daily_challenges (
    daily_challenge_id,
    challenge_date,
    game_id,
    stage_id,
    content_version,
    reward_xp,
    reward_coins
  )
  select
    gen_random_uuid(),
    (v_day_start at time zone 'UTC')::date,
    c.game_id,
    c.stage_id,
    c.content_version,
    20,
    10
  from candidates c
  where c.rn = (
    mod(
      floor(extract(epoch from v_day_start) / 86400)::bigint,
      c.candidate_count
    ) + 1
  )
  on conflict (challenge_date) do nothing;
  get diagnostics v_daily_created = row_count;

  select daily_challenge_id into v_daily_id
  from public.daily_challenges
  where challenge_date = (v_day_start at time zone 'UTC')::date;

  if v_daily_id is not null then
    insert into public.daily_challenge_entries(daily_challenge_id,user_id,status)
    values (v_daily_id,v_uid,'started')
    on conflict (daily_challenge_id,user_id) do nothing;
  end if;

  insert into public.weekly_challenges (
    weekly_challenge_id,week_start,title_ar,title_en,
    description_ar,description_en,target_value,
    reward_xp,reward_coins,is_active
  ) values (
    gen_random_uuid(),(v_week_start at time zone 'UTC')::date,
    'تحدي الأسبوع','Weekly Challenge',
    'أكمل 25 مرحلة مؤكدة هذا الأسبوع',
    'Complete 25 verified stages this week',
    25,100,50,true
  )
  on conflict (week_start) do nothing;

  insert into public.user_tasks(
    user_task_id,user_id,task_template_id,current_value,target_value,
    status,start_at,end_at
  )
  select
    gen_random_uuid(),v_uid,t.task_template_id,0,t.target_value,
    'assigned',
    case when t.cadence='daily' then v_day_start else v_week_start end,
    case when t.cadence='daily' then v_day_end else v_week_end end
  from public.task_templates t
  where t.is_active and t.cadence in ('daily','weekly')
  on conflict (user_id,task_template_id,start_at) do nothing;
  get diagnostics v_task_rows = row_count;

  select count(*) into v_weekly_tasks
  from public.user_tasks
  where user_id=v_uid
    and start_at=v_week_start
    and end_at=v_week_end;

  return jsonb_build_object(
    'success',true,
    'daily_challenge_id',v_daily_id,
    'daily_challenge_created',v_daily_created > 0,
    'task_rows_inserted',v_task_rows,
    'weekly_task_count',v_weekly_tasks,
    'reset_timezone','UTC'
  );
end;
$$;

revoke all on function private.ensure_player_challenges()
  from public,anon;
grant execute on function private.ensure_player_challenges()
  to authenticated;
