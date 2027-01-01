-- Keep public RPC endpoints as SECURITY INVOKER wrappers.
-- Move the narrowly validated privileged implementations into the non-exposed
-- private schema. Their EXECUTE ACL is limited to authenticated callers.
alter function public.search_players(text,integer) set schema private;
alter function public.create_friend_request(text) set schema private;
alter function public.respond_friend_request(uuid,boolean) set schema private;
alter function public.remove_friend(uuid) set schema private;
alter function public.block_user(uuid) set schema private;
alter function public.create_friend_challenge(uuid,text,text,text,timestamptz) set schema private;
alter function public.respond_friend_challenge(uuid,boolean) set schema private;
alter function public.sync_game_session(uuid,uuid,text,text,text,jsonb,integer,integer,integer,integer,integer) set schema private;
alter function public.get_leaderboard(integer,text) set schema private;
alter function public.equip_companion(text) set schema private;
alter function public.claim_achievement(text) set schema private;

revoke all on function private.search_players(text,integer) from public, anon;
revoke all on function private.create_friend_request(text) from public, anon;
revoke all on function private.respond_friend_request(uuid,boolean) from public, anon;
revoke all on function private.remove_friend(uuid) from public, anon;
revoke all on function private.block_user(uuid) from public, anon;
revoke all on function private.create_friend_challenge(uuid,text,text,text,timestamptz) from public, anon;
revoke all on function private.respond_friend_challenge(uuid,boolean) from public, anon;
revoke all on function private.sync_game_session(uuid,uuid,text,text,text,jsonb,integer,integer,integer,integer,integer) from public, anon;
revoke all on function private.get_leaderboard(integer,text) from public, anon;
revoke all on function private.equip_companion(text) from public, anon;
revoke all on function private.claim_achievement(text) from public, anon;

grant execute on function private.search_players(text,integer) to authenticated;
grant execute on function private.create_friend_request(text) to authenticated;
grant execute on function private.respond_friend_request(uuid,boolean) to authenticated;
grant execute on function private.remove_friend(uuid) to authenticated;
grant execute on function private.block_user(uuid) to authenticated;
grant execute on function private.create_friend_challenge(uuid,text,text,text,timestamptz) to authenticated;
grant execute on function private.respond_friend_challenge(uuid,boolean) to authenticated;
grant execute on function private.sync_game_session(uuid,uuid,text,text,text,jsonb,integer,integer,integer,integer,integer) to authenticated;
grant execute on function private.get_leaderboard(integer,text) to authenticated;
grant execute on function private.equip_companion(text) to authenticated;
grant execute on function private.claim_achievement(text) to authenticated;

create function public.search_players(
  p_query text,
  p_limit integer default 20
)
returns table (
  user_id uuid,
  username text,
  friend_code text,
  display_name text,
  player_level integer,
  selected_companion_id text
)
language sql
security invoker
set search_path = ''
as $$ select * from private.search_players(p_query,p_limit); $$;

create function public.create_friend_request(p_friend_code text)
returns uuid language sql security invoker set search_path = ''
as $$ select private.create_friend_request(p_friend_code); $$;

create function public.respond_friend_request(p_request_id uuid,p_accept boolean)
returns jsonb language sql security invoker set search_path = ''
as $$ select private.respond_friend_request(p_request_id,p_accept); $$;

create function public.remove_friend(p_friend_user_id uuid)
returns boolean language sql security invoker set search_path = ''
as $$ select private.remove_friend(p_friend_user_id); $$;

create function public.block_user(p_blocked_user_id uuid)
returns boolean language sql security invoker set search_path = ''
as $$ select private.block_user(p_blocked_user_id); $$;

create function public.create_friend_challenge(
  p_friend_user_id uuid,
  p_game_id text,
  p_stage_id text,
  p_competition_type text,
  p_ends_at timestamptz default null
)
returns uuid language sql security invoker set search_path = ''
as $$
  select private.create_friend_challenge(
    p_friend_user_id,p_game_id,p_stage_id,p_competition_type,p_ends_at
  );
$$;

create function public.respond_friend_challenge(p_challenge_id uuid,p_accept boolean)
returns jsonb language sql security invoker set search_path = ''
as $$ select private.respond_friend_challenge(p_challenge_id,p_accept); $$;

create function public.sync_game_session(
  p_operation_id uuid,
  p_session_id uuid,
  p_game_id text,
  p_stage_id text,
  p_session_state text,
  p_snapshot jsonb,
  p_elapsed_seconds integer default 0,
  p_move_count integer default 0,
  p_error_count integer default 0,
  p_hint_count integer default 0,
  p_content_version integer default 1
)
returns jsonb language sql security invoker set search_path = ''
as $$
  select private.sync_game_session(
    p_operation_id,p_session_id,p_game_id,p_stage_id,p_session_state,p_snapshot,
    p_elapsed_seconds,p_move_count,p_error_count,p_hint_count,p_content_version
  );
$$;

create function public.get_leaderboard(
  p_limit integer default 50,
  p_game_id text default null
)
returns table (
  rank bigint,
  user_id uuid,
  username text,
  display_name text,
  player_level integer,
  experience bigint,
  stages_completed bigint,
  verified_wins integer
)
language sql
security invoker
set search_path = ''
as $$ select * from private.get_leaderboard(p_limit,p_game_id); $$;

create function public.equip_companion(p_companion_id text)
returns boolean language sql security invoker set search_path = ''
as $$ select private.equip_companion(p_companion_id); $$;

create function public.claim_achievement(p_achievement_id text)
returns jsonb language sql security invoker set search_path = ''
as $$ select private.claim_achievement(p_achievement_id); $$;

revoke all on function public.search_players(text,integer) from public, anon;
revoke all on function public.create_friend_request(text) from public, anon;
revoke all on function public.respond_friend_request(uuid,boolean) from public, anon;
revoke all on function public.remove_friend(uuid) from public, anon;
revoke all on function public.block_user(uuid) from public, anon;
revoke all on function public.create_friend_challenge(uuid,text,text,text,timestamptz) from public, anon;
revoke all on function public.respond_friend_challenge(uuid,boolean) from public, anon;
revoke all on function public.sync_game_session(uuid,uuid,text,text,text,jsonb,integer,integer,integer,integer,integer) from public, anon;
revoke all on function public.get_leaderboard(integer,text) from public, anon;
revoke all on function public.equip_companion(text) from public, anon;
revoke all on function public.claim_achievement(text) from public, anon;

grant execute on function public.search_players(text,integer) to authenticated;
grant execute on function public.create_friend_request(text) to authenticated;
grant execute on function public.respond_friend_request(uuid,boolean) to authenticated;
grant execute on function public.remove_friend(uuid) to authenticated;
grant execute on function public.block_user(uuid) to authenticated;
grant execute on function public.create_friend_challenge(uuid,text,text,text,timestamptz) to authenticated;
grant execute on function public.respond_friend_challenge(uuid,boolean) to authenticated;
grant execute on function public.sync_game_session(uuid,uuid,text,text,text,jsonb,integer,integer,integer,integer,integer) to authenticated;
grant execute on function public.get_leaderboard(integer,text) to authenticated;
grant execute on function public.equip_companion(text) to authenticated;
grant execute on function public.claim_achievement(text) to authenticated;
