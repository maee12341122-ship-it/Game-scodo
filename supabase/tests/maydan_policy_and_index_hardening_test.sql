-- Regression checks for Maydan's policy consolidation and foreign-key indexes.
do $$
declare
  v_policy_count integer;
  v_index_name text;
  v_expected_indexes text[] := array[
    'quiz_daily_question_assignments_question_idx',
    'quiz_room_rounds_question_idx',
    'quiz_session_questions_question_idx',
    'quiz_admin_roles_granted_by_idx',
    'quiz_answers_question_idx',
    'quiz_daily_challenges_category_idx',
    'quiz_daily_entries_session_idx',
    'quiz_daily_entries_user_idx',
    'quiz_question_reviews_reviewer_idx',
    'quiz_questions_created_by_idx',
    'quiz_questions_reviewed_by_idx',
    'quiz_questions_source_idx',
    'quiz_rooms_host_user_idx',
    'quiz_sessions_category_idx',
    'quiz_tournament_entries_user_idx',
    'quiz_tournaments_category_idx'
  ];
begin
  if exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='quiz_categories'
      and policyname='quiz_categories_admin_all'
  ) or exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='quiz_questions'
      and policyname='quiz_questions_admin_write'
  ) or exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='quiz_tournaments'
      and policyname='quiz_tournaments_admin_write'
  ) then
    raise exception 'Legacy overlapping admin FOR ALL policies remain';
  end if;

  if not exists (
    select 1 from pg_policies where schemaname='public'
      and tablename='quiz_categories' and policyname='quiz_categories_read'
  ) or not exists (
    select 1 from pg_policies where schemaname='public'
      and tablename='quiz_questions' and policyname='quiz_questions_read'
  ) or not exists (
    select 1 from pg_policies where schemaname='public'
      and tablename='quiz_tournaments' and policyname='quiz_tournaments_read'
  ) then
    raise exception 'A consolidated public/admin SELECT policy is missing';
  end if;

  select count(*) into v_policy_count
  from (
    select tablename, roles, cmd
    from pg_policies
    where schemaname='public'
      and tablename in ('quiz_categories','quiz_questions','quiz_tournaments')
      and cmd='SELECT'
    group by tablename, roles, cmd
    having count(*) > 1
  ) overlapping;
  if v_policy_count > 0 then
    raise exception 'Overlapping permissive SELECT policies remain on Maydan catalog tables';
  end if;

  foreach v_index_name in array v_expected_indexes loop
    if not exists (
      select 1 from pg_indexes
      where schemaname in ('public','maydan_private')
        and indexname=v_index_name
    ) then
      raise exception 'Missing expected Maydan foreign-key index: %',v_index_name;
    end if;
  end loop;

  if has_schema_privilege('anon','maydan_legacy_archive','USAGE')
     or has_schema_privilege('authenticated','maydan_legacy_archive','USAGE') then
    raise exception 'The legacy archive schema is exposed to API roles';
  end if;

  if to_regclass('maydan_legacy_archive.game_stage_catalog') is not null
     and (
       has_table_privilege('anon','maydan_legacy_archive.game_stage_catalog','SELECT')
       or has_table_privilege('authenticated','maydan_legacy_archive.game_stage_catalog','SELECT')
     ) then
    raise exception 'API roles can read archived puzzle content directly';
  end if;

  if exists (
    select 1 from pg_publication_tables
    where pubname='supabase_realtime'
      and schemaname='maydan_legacy_archive'
  ) then
    raise exception 'Archived puzzle tables remain in the Realtime publication';
  end if;
end
$$;
