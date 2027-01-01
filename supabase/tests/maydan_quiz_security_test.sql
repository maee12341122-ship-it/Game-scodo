-- Structural security assertions for the additive Maydan quiz schema.
-- Run only after the Maydan migrations on a dedicated development database.
do $$
declare
  v_table text;
  v_expected text[] := array[
    'quiz_categories',
    'quiz_question_sources',
    'quiz_questions',
    'quiz_admin_roles',
    'quiz_question_reviews',
    'quiz_player_profiles',
    'quiz_player_stats',
    'quiz_sessions',
    'quiz_answers',
    'quiz_daily_challenges',
    'quiz_daily_entries',
    'quiz_rooms',
    'quiz_room_members',
    'quiz_room_answers',
    'quiz_tournaments',
    'quiz_tournament_entries'
  ];
begin
  foreach v_table in array v_expected loop
    if to_regclass('public.' || v_table) is null then
      raise exception 'Missing Maydan table: public.%',v_table;
    end if;
    if not (select relrowsecurity from pg_class
            where oid=to_regclass('public.' || v_table)) then
      raise exception 'RLS is not enabled on public.%',v_table;
    end if;
  end loop;

  if to_regclass('maydan_private.quiz_answer_keys') is null
     or to_regclass('maydan_private.quiz_session_questions') is null
     or to_regclass('maydan_private.quiz_room_rounds') is null then
    raise exception 'A private Maydan answer/session table is missing';
  end if;

  if has_table_privilege('anon','maydan_private.quiz_answer_keys','SELECT')
     or has_table_privilege('authenticated','maydan_private.quiz_answer_keys','SELECT')
     or has_table_privilege('anon','maydan_private.quiz_session_questions','SELECT')
     or has_table_privilege('authenticated','maydan_private.quiz_session_questions','SELECT')
     or has_table_privilege('anon','maydan_private.quiz_room_rounds','SELECT')
     or has_table_privilege('authenticated','maydan_private.quiz_room_rounds','SELECT') then
    raise exception 'An API role can directly read private quiz answers or assignments';
  end if;

  if not has_table_privilege('authenticated','public.quiz_admin_roles','SELECT') then
    raise exception 'Authenticated users cannot inspect their own assigned admin role';
  end if;

  if exists (
    select 1 from pg_publication
    where pubname='supabase_realtime' and not puballtables
  ) and (
    not exists (
      select 1 from pg_publication_tables
      where pubname='supabase_realtime'
        and schemaname='public' and tablename='quiz_rooms'
    )
    or not exists (
      select 1 from pg_publication_tables
      where pubname='supabase_realtime'
        and schemaname='public' and tablename='quiz_room_members'
    )
  ) then
    raise exception 'Quiz room tables are not published for Realtime';
  end if;

  if not exists (
    select 1 from pg_trigger t
    join pg_class c on c.oid=t.tgrelid
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='auth'
      and c.relname='users'
      and t.tgname='on_auth_user_created_maydan'
      and not t.tgisinternal
  ) then
    raise exception 'New Auth users are not automatically provisioned for Maydan';
  end if;

  if not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='maydan_private'
      and p.proname='handle_new_auth_user'
      and p.prosecdef
  ) then
    raise exception 'Maydan Auth provisioning trigger is not SECURITY DEFINER';
  end if;

  if to_regclass('maydan_private.quiz_daily_question_assignments') is null then
    raise exception 'Private fixed daily-question assignment table is missing';
  end if;
  if has_table_privilege('anon','maydan_private.quiz_daily_question_assignments','SELECT')
     or has_table_privilege('authenticated','maydan_private.quiz_daily_question_assignments','SELECT') then
    raise exception 'An API role can directly read the shared daily question assignment table';
  end if;
  if not has_function_privilege('authenticated','public.start_daily_quiz()','EXECUTE')
     or not has_function_privilege('authenticated','public.get_daily_challenge_leaderboard(date,integer)','EXECUTE')
     or not has_function_privilege('anon','public.get_daily_challenge_leaderboard(date,integer)','EXECUTE') then
    raise exception 'Daily challenge RPC grants are incomplete';
  end if;
  if has_function_privilege('anon','public.start_daily_quiz()','EXECUTE') then
    raise exception 'Anonymous users can start official daily challenge attempts';
  end if;

  if not has_function_privilege('authenticated','public.get_quiz_room_state(uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.start_quiz_room(uuid,integer)','EXECUTE')
     or not has_function_privilege('authenticated','public.submit_quiz_room_answer(uuid,text,integer,uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.expire_quiz_room_round(uuid)','EXECUTE') then
    raise exception 'Authenticated users are missing online-match RPC execute grants';
  end if;

  if has_function_privilege('anon','public.get_quiz_room_state(uuid)','EXECUTE')
     or has_function_privilege('anon','public.start_quiz_room(uuid,integer)','EXECUTE')
     or has_function_privilege('anon','public.submit_quiz_room_answer(uuid,text,integer,uuid)','EXECUTE')
     or has_function_privilege('anon','public.expire_quiz_room_round(uuid)','EXECUTE') then
    raise exception 'Anonymous users can call protected online-match RPCs';
  end if;

  if not has_table_privilege('authenticated','public.quiz_room_answers','SELECT')
     or has_table_privilege('authenticated','public.quiz_room_answers','INSERT')
     or has_table_privilege('authenticated','public.quiz_room_answers','UPDATE')
     or has_table_privilege('authenticated','public.quiz_room_members','UPDATE') then
    raise exception 'Room clients have unexpected direct-write or missing read permissions';
  end if;

  if not has_function_privilege('authenticated','public.leave_quiz_room(uuid)','EXECUTE') then
    raise exception 'Authenticated users cannot leave a waiting quiz room';
  end if;
  if has_function_privilege('anon','public.leave_quiz_room(uuid)','EXECUTE') then
    raise exception 'Anonymous users can call leave_quiz_room';
  end if;

  if not has_function_privilege('authenticated','public.admin_create_quiz_question(text,text,text,jsonb,text,smallint,text,text,text,text)','EXECUTE')
     or not has_function_privilege('authenticated','public.admin_review_quiz_question(uuid,text,text)','EXECUTE')
     or not has_function_privilege('authenticated','public.admin_publish_quiz_question(uuid)','EXECUTE') then
    raise exception 'Expected content-authoring RPC grants are missing';
  end if;
  if has_function_privilege('anon','public.admin_create_quiz_question(text,text,text,jsonb,text,smallint,text,text,text,text)','EXECUTE')
     or has_function_privilege('anon','public.admin_review_quiz_question(uuid,text,text)','EXECUTE')
     or has_function_privilege('anon','public.admin_publish_quiz_question(uuid)','EXECUTE') then
    raise exception 'Anonymous users can call content-authoring RPCs';
  end if;

  if has_table_privilege('authenticated','public.quiz_questions','INSERT')
     or has_table_privilege('authenticated','public.quiz_questions','UPDATE')
     or has_table_privilege('authenticated','public.quiz_question_sources','INSERT')
     or has_table_privilege('authenticated','public.quiz_question_reviews','INSERT') then
    raise exception 'Authenticated users can bypass content-authoring RPC validation';
  end if;

  if not has_function_privilege('authenticated','public.start_solo_quiz(text,integer,uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.create_quiz_room(text,text)','EXECUTE')
     or not has_function_privilege('authenticated','public.join_quiz_room(text)','EXECUTE') then
    raise exception 'An authenticated quiz RPC is missing its execute grant';
  end if;

  if has_function_privilege('anon','public.start_solo_quiz(text,integer,uuid)','EXECUTE')
     or has_function_privilege('anon','public.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)','EXECUTE')
     or has_function_privilege('anon','public.create_quiz_room(text,text)','EXECUTE')
     or has_function_privilege('anon','public.join_quiz_room(text)','EXECUTE') then
    raise exception 'Anonymous users can call an authenticated quiz RPC';
  end if;

  if not has_function_privilege('authenticated','public.join_quiz_tournament(uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.start_quiz_tournament(uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.admin_create_quiz_tournament(text,text,text,smallint,timestamptz,timestamptz,integer,character)','EXECUTE')
     or not has_function_privilege('anon','public.list_quiz_tournaments(integer)','EXECUTE')
     or not has_function_privilege('anon','public.get_quiz_tournament_leaderboard(uuid,integer)','EXECUTE') then
    raise exception 'Tournament RPC grants are incomplete';
  end if;
  if has_function_privilege('anon','public.join_quiz_tournament(uuid)','EXECUTE')
     or has_function_privilege('anon','public.start_quiz_tournament(uuid)','EXECUTE')
     or has_function_privilege('anon','public.admin_create_quiz_tournament(text,text,text,smallint,timestamptz,timestamptz,integer,character)','EXECUTE')
     or has_table_privilege('anon','public.quiz_tournament_entries','INSERT')
     or has_table_privilege('anon','public.quiz_tournament_entries','UPDATE')
     or has_table_privilege('authenticated','public.quiz_tournament_entries','INSERT')
     or has_table_privilege('authenticated','public.quiz_tournament_entries','UPDATE')
     or has_table_privilege('authenticated','public.quiz_tournament_entries','DELETE') then
    raise exception 'Tournament participants can bypass protected tournament RPCs';
  end if;

  if has_function_privilege('anon','maydan_private.start_solo_quiz(text,integer,uuid)','EXECUTE')
     or has_function_privilege('authenticated','maydan_private.start_solo_quiz(text,integer,uuid)','EXECUTE')
     or has_function_privilege('anon','maydan_private.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)','EXECUTE')
     or has_function_privilege('authenticated','maydan_private.submit_solo_quiz_answer(uuid,uuid,text,integer,uuid)','EXECUTE') then
    raise exception 'An API role can directly call an internal privileged quiz function';
  end if;

  if has_column_privilege('authenticated','public.quiz_player_profiles','user_id','UPDATE')
     or has_column_privilege('authenticated','public.quiz_player_profiles','updated_at','UPDATE') then
    raise exception 'Authenticated users can mutate protected profile identifiers or timestamps';
  end if;
  if not has_column_privilege('authenticated','public.quiz_player_profiles','display_name','UPDATE')
     or not has_column_privilege('authenticated','public.quiz_player_profiles','username','UPDATE') then
    raise exception 'Authenticated users are missing allowed self-profile update columns';
  end if;

  if has_table_privilege('public','public.quiz_player_stats','UPDATE')
     or has_table_privilege('anon','public.quiz_player_stats','UPDATE')
     or has_table_privilege('authenticated','public.quiz_player_stats','UPDATE') then
    raise exception 'API roles can update authoritative player statistics directly';
  end if;

  if has_table_privilege('public','public.quiz_sessions','INSERT')
     or has_table_privilege('anon','public.quiz_sessions','INSERT')
     or has_table_privilege('authenticated','public.quiz_sessions','INSERT')
     or has_table_privilege('authenticated','public.quiz_sessions','UPDATE') then
    raise exception 'API roles can forge quiz sessions directly';
  end if;

  if has_table_privilege('public','public.quiz_answers','INSERT')
     or has_table_privilege('anon','public.quiz_answers','INSERT')
     or has_table_privilege('authenticated','public.quiz_answers','INSERT')
     or has_table_privilege('authenticated','public.quiz_answers','UPDATE') then
    raise exception 'API roles can forge verified quiz answers directly';
  end if;

  if has_table_privilege('public','public.quiz_room_members','INSERT')
     or has_table_privilege('anon','public.quiz_room_members','INSERT')
     or has_table_privilege('authenticated','public.quiz_room_members','INSERT')
     or has_table_privilege('authenticated','public.quiz_room_members','UPDATE') then
    raise exception 'API roles can forge room membership directly';
  end if;

  if has_table_privilege('public','public.quiz_room_answers','INSERT')
     or has_table_privilege('anon','public.quiz_room_answers','INSERT')
     or has_table_privilege('authenticated','public.quiz_room_answers','INSERT')
     or has_table_privilege('authenticated','public.quiz_room_answers','UPDATE') then
    raise exception 'API roles can forge room answers directly';
  end if;

  if has_table_privilege('public','public.quiz_tournament_entries','INSERT')
     or has_table_privilege('anon','public.quiz_tournament_entries','INSERT')
     or has_table_privilege('authenticated','public.quiz_tournament_entries','INSERT')
     or has_table_privilege('authenticated','public.quiz_tournament_entries','UPDATE') then
    raise exception 'API roles can forge tournament entries directly';
  end if;

  if not exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='quiz_room_answers'
      and policyname='quiz_room_answers_self_read'
      and position('user_id' in lower(qual)) > 0
      and position('auth.uid' in lower(qual)) > 0
  ) then
    raise exception 'Room-answer rows are not restricted to their submitting user';
  end if;

  if exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='quiz_room_answers'
      and policyname='quiz_room_answers_member_read'
  ) then
    raise exception 'Broad room-member answer visibility remains enabled';
  end if;

  if not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname in (
        'start_solo_quiz',
        'submit_solo_quiz_answer',
        'create_quiz_room',
        'join_quiz_room'
      )
      and p.prosecdef
  ) then
    raise exception 'Expected secured RPC wrappers are missing';
  end if;

  if exists (
    select 1 from pg_policies
    where schemaname='public'
      and tablename='quiz_questions'
      and policyname='quiz_questions_admin_write'
      and (qual is null or with_check is null)
  ) then
    raise exception 'Admin content policy is missing its check expression';
  end if;
end
$$;
