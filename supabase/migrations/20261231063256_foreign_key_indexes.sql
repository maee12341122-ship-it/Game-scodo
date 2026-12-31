-- Index foreign-key columns used for joins and parent-row updates/deletes.
create index if not exists achievement_reward_claims_achievement_idx
  on public.achievement_reward_claims (achievement_id);

create index if not exists user_badges_badge_idx
  on public.user_badges (badge_id);

create index if not exists user_reports_reported_user_idx
  on public.user_reports (reported_user_id)
  where reported_user_id is not null;

create index if not exists user_reports_reporter_user_idx
  on public.user_reports (reporter_user_id);
