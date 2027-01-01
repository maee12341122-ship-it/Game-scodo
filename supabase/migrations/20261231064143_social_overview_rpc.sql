-- Privacy-safe social dashboard: exposes only the caller's own relationships.
create or replace function private.get_social_overview()
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
begin
  if v_uid is null then
    raise exception 'authentication_required' using errcode = '28000';
  end if;

  select jsonb_build_object(
    'friends',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'user_id', p.id,
          'username', p.username,
          'display_name', p.display_name,
          'friend_code', p.friend_code,
          'player_level', p.player_level,
          'selected_companion_id', p.selected_companion_id,
          'created_at', f.created_at
        ) order by lower(p.username)
      )
      from public.friendships f
      join public.profiles p
        on p.id = case
          when f.user_low = v_uid then f.user_high
          else f.user_low
        end
      where v_uid in (f.user_low, f.user_high)
        and not exists (
          select 1 from public.blocked_users b
          where (b.blocker_user_id = v_uid and b.blocked_user_id = p.id)
             or (b.blocker_user_id = p.id and b.blocked_user_id = v_uid)
        )
    ), '[]'::jsonb),

    'incoming_requests',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'request_id', fr.request_id,
          'user_id', p.id,
          'username', p.username,
          'display_name', p.display_name,
          'friend_code', p.friend_code,
          'player_level', p.player_level,
          'created_at', fr.created_at
        ) order by fr.created_at desc
      )
      from public.friend_requests fr
      join public.profiles p on p.id = fr.from_user_id
      where fr.to_user_id = v_uid and fr.status = 'pending'
        and not exists (
          select 1 from public.blocked_users b
          where b.blocker_user_id = v_uid and b.blocked_user_id = p.id
        )
    ), '[]'::jsonb),

    'outgoing_requests',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'request_id', fr.request_id,
          'user_id', p.id,
          'username', p.username,
          'display_name', p.display_name,
          'friend_code', p.friend_code,
          'player_level', p.player_level,
          'created_at', fr.created_at
        ) order by fr.created_at desc
      )
      from public.friend_requests fr
      join public.profiles p on p.id = fr.to_user_id
      where fr.from_user_id = v_uid and fr.status = 'pending'
    ), '[]'::jsonb),

    'challenges',
    coalesce((
      select jsonb_agg(
        jsonb_build_object(
          'challenge_id', fc.challenge_id,
          'creator_user_id', fc.creator_user_id,
          'creator_name', creator.display_name,
          'game_id', fc.game_id,
          'stage_id', fc.stage_id,
          'competition_type', fc.competition_type,
          'status', fc.status,
          'starts_at', fc.starts_at,
          'ends_at', fc.ends_at,
          'participants', (
            select coalesce(jsonb_agg(
              jsonb_build_object(
                'user_id', cp.user_id,
                'display_name', member.display_name,
                'username', member.username,
                'accepted_at', cp.accepted_at,
                'joined_at', cp.joined_at
              ) order by lower(member.username)
            ), '[]'::jsonb)
            from public.challenge_participants cp
            join public.profiles member on member.id = cp.user_id
            where cp.challenge_id = fc.challenge_id
          )
        ) order by fc.created_at desc
      )
      from public.friend_challenges fc
      join public.profiles creator on creator.id = fc.creator_user_id
      where fc.creator_user_id = v_uid
         or exists (
           select 1 from public.challenge_participants cp
           where cp.challenge_id = fc.challenge_id and cp.user_id = v_uid
         )
    ), '[]'::jsonb),

    'daily_challenge',
    (
      select jsonb_build_object(
        'daily_challenge_id', dc.daily_challenge_id,
        'challenge_date', dc.challenge_date,
        'game_id', dc.game_id,
        'stage_id', dc.stage_id,
        'content_version', dc.content_version,
        'reward_xp', dc.reward_xp,
        'reward_coins', dc.reward_coins,
        'entry_status', dce.status
      )
      from public.daily_challenges dc
      left join public.daily_challenge_entries dce
        on dce.daily_challenge_id = dc.daily_challenge_id
       and dce.user_id = v_uid
      where dc.challenge_date = (now() at time zone 'UTC')::date
      limit 1
    ),

    'weekly_challenge',
    (
      select jsonb_build_object(
        'weekly_challenge_id', wc.weekly_challenge_id,
        'week_start', wc.week_start,
        'title_ar', wc.title_ar,
        'title_en', wc.title_en,
        'description_ar', wc.description_ar,
        'description_en', wc.description_en,
        'target_value', wc.target_value,
        'reward_xp', wc.reward_xp,
        'reward_coins', wc.reward_coins
      )
      from public.weekly_challenges wc
      where wc.is_active
        and wc.week_start = date_trunc('week', now() at time zone 'UTC')::date
      limit 1
    )
  ) into v_result;

  return coalesce(v_result, '{}'::jsonb);
end;
$$;

revoke all on function private.get_social_overview() from public, anon, authenticated;
grant execute on function private.get_social_overview() to authenticated;

create or replace function public.get_social_overview()
returns jsonb
language sql
security invoker
set search_path = ''
as $$ select private.get_social_overview(); $$;

revoke all on function public.get_social_overview() from public, anon;
grant execute on function public.get_social_overview() to authenticated;
