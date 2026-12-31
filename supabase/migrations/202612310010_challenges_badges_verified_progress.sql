-- Complete missing catalog, badge, challenge assignment and verified progress processing.
create table if not exists public.badge_catalog (
  badge_id text primary key,
  title_ar text not null,
  title_en text not null,
  description_ar text not null default '',
  description_en text not null default '',
  icon_path text not null,
  tier text not null check (tier in ('bronze','silver','gold','diamond','legendary')),
  is_active boolean not null default true
);

create table if not exists public.user_badges (
  user_id uuid not null references auth.users(id) on delete cascade,
  badge_id text not null references public.badge_catalog(badge_id) on delete restrict,
  earned_at timestamptz not null default now(),
  primary key (user_id,badge_id)
);

alter table public.badge_catalog enable row level security;
alter table public.user_badges enable row level security;

create policy badge_catalog_read on public.badge_catalog
  for select to anon, authenticated using (is_active);
create policy user_badges_self_read on public.user_badges
  for select to authenticated using ((select auth.uid()) = user_id);
drop policy if exists weekly_challenges_read on public.weekly_challenges;
create policy weekly_challenges_read on public.weekly_challenges
  for select to authenticated using (is_active);

grant select on public.badge_catalog to anon, authenticated;
grant select on public.user_badges, public.weekly_challenges to authenticated;

insert into public.cosmetics_catalog
  (cosmetic_id,name_ar,name_en,category,rarity,asset_path,coin_price,is_active)
values
('orbit_hat_blue','قبعة المدار الزرقاء','Orbit Blue Hat','hat','uncommon','assets/cosmetics/orbit_hat_blue',80,true),
('star_glasses','نظارات النجوم','Star Glasses','glasses','rare','assets/cosmetics/star_glasses',140,true),
('aurora_effect','تأثير الشفق','Aurora Effect','effect','epic','assets/cosmetics/aurora_effect',300,true),
('deep_space_background','خلفية الفضاء العميق','Deep Space Background','background','rare','assets/cosmetics/deep_space_background',180,true),
('nouri_sky_outfit','زي نوري السماوي','Nouri Sky Outfit','outfit','uncommon','assets/cosmetics/nouri_sky_outfit',100,true),
('orbit_animation_wave','حركة تحية المدار','Orbit Wave Animation','animation','rare','assets/cosmetics/orbit_animation_wave',220,true)
on conflict (cosmetic_id) do nothing;

insert into public.badge_catalog
  (badge_id,title_ar,title_en,description_ar,description_en,icon_path,tier)
values
('first_victory','أول انتصار','First Victory','أكمل أول مرحلة مؤكدة','Complete the first verified stage','assets/badges/first_victory','bronze'),
('sudoku_master','خبير السودوكو','Sudoku Master','أكمل 50 مرحلة سودوكو','Complete 50 Sudoku stages','assets/badges/sudoku_master','gold'),
('number_genius','عبقري الأرقام','Number Genius','أكمل 100 لغز رقمي','Complete 100 number puzzles','assets/badges/number_genius','gold'),
('logic_detective','المحقق المنطقي','Logic Detective','جرّب خمس ألعاب','Play five games','assets/badges/logic_detective','silver'),
('puzzle_explorer','مستكشف الألغاز','Puzzle Explorer','أكمل مراحل في جميع الألعاب','Play all core games','assets/badges/puzzle_explorer','gold'),
('perfect_solver','الحل المثالي','Perfect Solver','احصل على ثلاث نجوم','Earn three stars','assets/badges/perfect_solver','silver'),
('no_mistakes','بلا أخطاء','No Mistakes','أكمل عشر مراحل دون أخطاء','Complete ten error-free stages','assets/badges/no_mistakes','gold'),
('puzzle_collector','جامع الألغاز','Puzzle Collector','اجمع 100 نجمة','Collect 100 stars','assets/badges/puzzle_collector','gold'),
('social_champion','بطل اجتماعي','Social Champion','أكمل خمسة تحديات موثقة','Complete five verified challenges','assets/badges/social_champion','diamond'),
('legendary_mind','العقل الأسطوري','Legendary Mind','أكمل 500 مرحلة مؤكدة','Complete 500 verified stages','assets/badges/legendary_mind','legendary')
on conflict (badge_id) do nothing;

create or replace function private.ensure_player_challenges()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_day_start timestamptz := date_trunc('day', now() at time zone 'UTC') at time zone 'UTC';
  v_day_end timestamptz := (date_trunc('day', now() at time zone 'UTC') + interval '1 day') at time zone 'UTC';
  v_week_start timestamptz := date_trunc('week', now() at time zone 'UTC') at time zone 'UTC';
  v_week_end timestamptz := (date_trunc('week', now() at time zone 'UTC') + interval '7 days') at time zone 'UTC';
  v_daily_id uuid;
  v_daily_created integer := 0;
  v_task_rows integer := 0;
  v_weekly_tasks integer := 0;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  insert into public.daily_challenges (
    daily_challenge_id, challenge_date, game_id, stage_id, content_version,
    reward_xp, reward_coins
  )
  select gen_random_uuid(), (v_day_start at time zone 'UTC')::date,
         s.game_id, s.stage_id, s.content_version, 20, 10
  from public.game_stage_catalog s
  where s.validation_status = 'published'
  order by s.game_id, s.stage_number
  limit 1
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
    weekly_challenge_id, week_start, title_ar, title_en,
    description_ar, description_en, target_value,
    reward_xp, reward_coins, is_active
  ) values (
    gen_random_uuid(), (v_week_start at time zone 'UTC')::date,
    'تحدي الأسبوع','Weekly Challenge',
    'أكمل 25 مرحلة مؤكدة هذا الأسبوع','Complete 25 verified stages this week',
    25,100,50,true
  )
  on conflict (week_start) do nothing;

  insert into public.user_tasks(
    user_task_id,user_id,task_template_id,current_value,target_value,
    status,start_at,end_at
  )
  select gen_random_uuid(),v_uid,t.task_template_id,0,t.target_value,
         'assigned',
         case when t.cadence='daily' then v_day_start else v_week_start end,
         case when t.cadence='daily' then v_day_end else v_week_end end
  from public.task_templates t
  where t.is_active and t.cadence in ('daily','weekly')
  on conflict (user_id,task_template_id,start_at) do nothing;
  get diagnostics v_task_rows = row_count;

  select count(*) into v_weekly_tasks
  from public.user_tasks
  where user_id=v_uid and start_at=v_week_start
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
revoke all on function private.ensure_player_challenges() from public,anon,authenticated;
grant execute on function private.ensure_player_challenges() to authenticated;

create or replace function public.ensure_player_challenges()
returns jsonb
language sql
security invoker
set search_path = ''
as $$ select private.ensure_player_challenges(); $$;
revoke all on function public.ensure_player_challenges() from public,anon;
grant execute on function public.ensure_player_challenges() to authenticated;

create or replace function private.process_verified_stage_progress()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_game_id text;
  v_task record;
  v_progress integer;
  v_event_id uuid;
  v_achievement record;
  v_metric bigint;
begin
  if new.verified is not true then
    return new;
  end if;

  select game_id into v_game_id
  from public.game_stage_catalog
  where stage_id=new.stage_id;

  for v_task in
    select ut.*,tt.task_type
    from public.user_tasks ut
    join public.task_templates tt on tt.task_template_id=ut.task_template_id
    where ut.user_id=new.user_id
      and ut.status in ('assigned','in_progress')
      and ut.start_at <= new.created_at
      and ut.end_at > new.created_at
  loop
    v_progress := null;
    if v_task.task_type='verified_stages' then
      select count(*)::integer into v_progress
      from public.stage_results r
      where r.user_id=new.user_id and r.verified
        and r.created_at >= v_task.start_at and r.created_at < v_task.end_at;
    elsif v_task.task_type='three_star_stages' then
      select count(*)::integer into v_progress
      from public.stage_results r
      where r.user_id=new.user_id and r.verified and r.stars=3
        and r.created_at >= v_task.start_at and r.created_at < v_task.end_at;
    elsif v_task.task_type='hard_stages' then
      select count(*)::integer into v_progress
      from public.stage_results r
      join public.game_stage_catalog s on s.stage_id=r.stage_id
      where r.user_id=new.user_id and r.verified
        and s.difficulty in ('advanced','expert')
        and r.created_at >= v_task.start_at and r.created_at < v_task.end_at;
    elsif v_task.task_type like 'game_completed:%' then
      select count(*)::integer into v_progress
      from public.stage_results r
      join public.game_stage_catalog s on s.stage_id=r.stage_id
      where r.user_id=new.user_id and r.verified
        and s.game_id=split_part(v_task.task_type,':',2)
        and r.created_at >= v_task.start_at and r.created_at < v_task.end_at;
    elsif v_task.task_type='distinct_games' then
      select count(distinct s.game_id)::integer into v_progress
      from public.stage_results r
      join public.game_stage_catalog s on s.stage_id=r.stage_id
      where r.user_id=new.user_id and r.verified
        and r.created_at >= v_task.start_at and r.created_at < v_task.end_at;
    end if;

    if v_progress is not null then
      v_event_id := md5(v_task.user_task_id::text || new.result_id::text)::uuid;
      insert into public.task_progress_events(
        event_id,user_id,user_task_id,event_type,event_payload,idempotency_key
      ) values (
        gen_random_uuid(),new.user_id,v_task.user_task_id,'verified_stage',
        jsonb_build_object('result_id',new.result_id,'game_id',v_game_id),
        v_event_id
      ) on conflict (user_id,idempotency_key) do nothing;

      update public.user_tasks
      set current_value=least(target_value,v_progress),
          status=case when v_progress >= target_value then 'completed' else 'in_progress' end
      where user_task_id=v_task.user_task_id;
    end if;
  end loop;

  for v_achievement in
    select a.* from public.achievement_catalog a where a.is_active
  loop
    v_metric := null;
    if v_achievement.condition_type='verified_stages' then
      select count(*) into v_metric from public.stage_results r
      where r.user_id=new.user_id and r.verified;
    elsif v_achievement.condition_type='game_stages:sudoku' then
      select count(*) into v_metric
      from public.stage_results r join public.game_stage_catalog s on s.stage_id=r.stage_id
      where r.user_id=new.user_id and r.verified and s.game_id='sudoku';
    elsif v_achievement.condition_type='number_stages' then
      select count(*) into v_metric
      from public.stage_results r join public.game_stage_catalog s on s.stage_id=r.stage_id
      where r.user_id=new.user_id and r.verified
        and s.game_id in ('sudoku','kakuro','futoshiki','skyscrapers');
    elsif v_achievement.condition_type='distinct_games' then
      select count(distinct s.game_id) into v_metric
      from public.stage_results r join public.game_stage_catalog s on s.stage_id=r.stage_id
      where r.user_id=new.user_id and r.verified;
    elsif v_achievement.condition_type='three_star_stages' then
      select count(*) into v_metric from public.stage_results r
      where r.user_id=new.user_id and r.verified and r.stars=3;
    elsif v_achievement.condition_type='zero_error_stages' then
      select count(*) into v_metric from public.stage_results r
      where r.user_id=new.user_id and r.verified and r.error_count=0;
    elsif v_achievement.condition_type='stars' then
      select coalesce(sum(r.stars),0) into v_metric from public.stage_results r
      where r.user_id=new.user_id and r.verified;
    elsif v_achievement.condition_type='verified_challenges' then
      select count(*) into v_metric from public.challenge_results cr
      where cr.user_id=new.user_id and cr.verified;
    end if;

    if v_metric is not null then
      insert into public.user_achievements(user_id,achievement_id,progress_value,unlocked_at)
      values (
        new.user_id,v_achievement.achievement_id,
        least(v_achievement.target_value,v_metric::integer),
        case when v_metric >= v_achievement.target_value then now() else null end
      )
      on conflict (user_id,achievement_id) do update
      set progress_value=greatest(public.user_achievements.progress_value,excluded.progress_value),
          unlocked_at=coalesce(public.user_achievements.unlocked_at,excluded.unlocked_at);
      if v_metric >= v_achievement.target_value then
        insert into public.user_badges(user_id,badge_id)
        select new.user_id,v_achievement.achievement_id
        where exists (
          select 1 from public.badge_catalog b
          where b.badge_id=v_achievement.achievement_id and b.is_active
        )
        on conflict do nothing;
      end if;
    end if;
  end loop;

  return new;
end;
$$;
revoke all on function private.process_verified_stage_progress() from public,anon,authenticated;
drop trigger if exists after_verified_stage_progress on public.stage_results;
create trigger after_verified_stage_progress
  after insert on public.stage_results
  for each row execute function private.process_verified_stage_progress();

create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare v_companion_id text;
begin
  insert into public.profiles(id,username,display_name)
  values (
    new.id,
    'player_' || substring(replace(new.id::text,'-','') from 1 for 12),
    coalesce(nullif(new.raw_user_meta_data ->> 'display_name',''),'Player')
  )
  on conflict(id) do nothing;

  insert into public.user_settings(user_id) values(new.id)
  on conflict(user_id) do nothing;
  insert into public.player_wallets(user_id) values(new.id)
  on conflict(user_id) do nothing;
  insert into public.player_statistics(user_id) values(new.id)
  on conflict(user_id) do nothing;
  insert into public.notification_preferences(user_id) values(new.id)
  on conflict(user_id) do nothing;

  insert into public.user_achievements(user_id,achievement_id)
  select new.id,a.achievement_id
  from public.achievement_catalog a
  where a.is_active
  on conflict(user_id,achievement_id) do nothing;

  select companion_id into v_companion_id
  from public.companion_catalog
  where is_starter and is_active
  order by companion_id
  limit 1;

  if v_companion_id is not null then
    insert into public.player_companions(user_id,companion_id)
    values(new.id,v_companion_id)
    on conflict(user_id,companion_id) do nothing;
    insert into public.companion_customizations(user_id,active_companion_id)
    values(new.id,v_companion_id)
    on conflict(user_id) do nothing;
    update public.profiles set selected_companion_id=v_companion_id
    where id=new.id;
  end if;
  return new;
end;
$$;
revoke all on function private.handle_new_user() from public,anon,authenticated;
