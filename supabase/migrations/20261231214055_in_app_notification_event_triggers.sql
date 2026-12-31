-- In-app notification delivery for key player events.
-- All notification writes are performed by private trigger functions; API roles
-- cannot forge notifications by calling these functions directly.

create unique index if not exists in_app_notifications_event_dedupe_idx
  on public.in_app_notifications (
    user_id,
    notification_type,
    (payload ->> 'event_id')
  )
  where payload ? 'event_id';

create or replace function private.enqueue_in_app_notification(
  p_user_id uuid,
  p_notification_type text,
  p_title_ar text,
  p_title_en text,
  p_body_ar text,
  p_body_en text,
  p_payload jsonb,
  p_preference_key text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_allowed boolean;
begin
  if p_user_id is null then
    return;
  end if;

  select
    coalesce(np.in_app_enabled, true)
    and case p_preference_key
      when 'friend_requests' then coalesce(np.friend_requests_enabled, true)
      when 'challenge_updates' then coalesce(np.challenge_updates_enabled, true)
      when 'achievement_updates' then coalesce(np.achievement_updates_enabled, true)
      else true
    end
  into v_allowed
  from public.notification_preferences np
  where np.user_id = p_user_id;

  if not found then
    v_allowed := true;
  end if;

  if coalesce(v_allowed, true) is not true then
    return;
  end if;

  insert into public.in_app_notifications (
    notification_id,
    user_id,
    notification_type,
    title_ar,
    title_en,
    body_ar,
    body_en,
    payload,
    created_at
  ) values (
    gen_random_uuid(),
    p_user_id,
    p_notification_type,
    coalesce(p_title_ar, ''),
    coalesce(p_title_en, ''),
    coalesce(p_body_ar, ''),
    coalesce(p_body_en, ''),
    coalesce(p_payload, '{}'::jsonb),
    now()
  )
  on conflict do nothing;
end;
$$;

revoke all on function private.enqueue_in_app_notification(
  uuid,text,text,text,text,text,jsonb,text
) from public, anon, authenticated;

create or replace function private.notify_friend_request_created()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_sender_name text;
begin
  select coalesce(p.display_name, p.username, 'Player')
  into v_sender_name
  from public.profiles p
  where p.id = new.from_user_id;

  perform private.enqueue_in_app_notification(
    new.to_user_id,
    'friend_request',
    'طلب صداقة جديد',
    'New friend request',
    'أرسل لك ' || coalesce(v_sender_name, 'لاعب') || ' طلب صداقة.',
    coalesce(v_sender_name, 'A player') || ' sent you a friend request.',
    jsonb_build_object(
      'event_id', new.request_id::text,
      'request_id', new.request_id,
      'from_user_id', new.from_user_id
    ),
    'friend_requests'
  );
  return new;
end;
$$;

create or replace function private.notify_friend_request_response()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_recipient_name text;
  v_accepted boolean;
begin
  if old.status is distinct from new.status
     and old.status = 'pending'
     and new.status in ('accepted', 'declined', 'rejected') then
    v_accepted := new.status = 'accepted';
    select coalesce(p.display_name, p.username, 'Player')
    into v_recipient_name
    from public.profiles p
    where p.id = new.to_user_id;

    perform private.enqueue_in_app_notification(
      new.from_user_id,
      case when v_accepted then 'friend_request_accepted'
           else 'friend_request_declined' end,
      case when v_accepted then 'تم قبول طلب الصداقة'
           else 'لم يتم قبول طلب الصداقة' end,
      case when v_accepted then 'Friend request accepted'
           else 'Friend request declined' end,
      coalesce(v_recipient_name, 'اللاعب') ||
        case when v_accepted then ' قبل طلب صداقتك.' else ' رفض طلب صداقتك.' end,
      coalesce(v_recipient_name, 'The player') ||
        case when v_accepted then ' accepted your friend request.'
             else ' declined your friend request.' end,
      jsonb_build_object(
        'event_id', new.request_id::text || ':' || new.status,
        'request_id', new.request_id,
        'other_user_id', new.to_user_id,
        'status', new.status
      ),
      'friend_requests'
    );
  end if;
  return new;
end;
$$;

create or replace function private.notify_friend_challenge_invitation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_challenge public.friend_challenges%rowtype;
  v_creator_name text;
begin
  if new.accepted_at is not null then
    return new;
  end if;

  select * into v_challenge
  from public.friend_challenges fc
  where fc.challenge_id = new.challenge_id;

  if not found then
    return new;
  end if;

  select coalesce(p.display_name, p.username, 'Player')
  into v_creator_name
  from public.profiles p
  where p.id = v_challenge.creator_user_id;

  perform private.enqueue_in_app_notification(
    new.user_id,
    'friend_challenge_invitation',
    'دعوة تحدٍ جديدة',
    'New friend challenge',
    'دعاك ' || coalesce(v_creator_name, 'صديق') ||
      ' إلى تحدٍ في لعبة ' || v_challenge.game_id || '.',
    coalesce(v_creator_name, 'A friend') ||
      ' invited you to a ' || v_challenge.game_id || ' challenge.',
    jsonb_build_object(
      'event_id', v_challenge.challenge_id::text || ':invite:' || new.user_id::text,
      'challenge_id', v_challenge.challenge_id,
      'game_id', v_challenge.game_id,
      'stage_id', v_challenge.stage_id
    ),
    'challenge_updates'
  );
  return new;
end;
$$;

create or replace function private.notify_friend_challenge_acceptance()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_challenge public.friend_challenges%rowtype;
  v_member_name text;
begin
  if old.accepted_at is not null or new.accepted_at is null then
    return new;
  end if;

  select * into v_challenge
  from public.friend_challenges fc
  where fc.challenge_id = new.challenge_id;

  if not found then
    return new;
  end if;

  select coalesce(p.display_name, p.username, 'Player')
  into v_member_name
  from public.profiles p
  where p.id = new.user_id;

  perform private.enqueue_in_app_notification(
    v_challenge.creator_user_id,
    'friend_challenge_accepted',
    'تم قبول تحديك',
    'Your challenge was accepted',
    coalesce(v_member_name, 'صديق') || ' قبل دعوة التحدي.',
    coalesce(v_member_name, 'Your friend') || ' accepted the challenge.',
    jsonb_build_object(
      'event_id', v_challenge.challenge_id::text || ':accepted:' || new.user_id::text,
      'challenge_id', v_challenge.challenge_id,
      'accepted_user_id', new.user_id
    ),
    'challenge_updates'
  );
  return new;
end;
$$;

create or replace function private.notify_friend_challenge_completed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_winner_id uuid;
  v_winner_name text;
  v_member record;
begin
  if old.status = 'completed' or new.status <> 'completed' then
    return new;
  end if;

  select cr.user_id into v_winner_id
  from public.challenge_results cr
  where cr.challenge_id = new.challenge_id
    and cr.verified is true
  order by cr.score desc, cr.completed_at asc
  limit 1;

  select coalesce(p.display_name, p.username, 'Player')
  into v_winner_name
  from public.profiles p
  where p.id = v_winner_id;

  for v_member in
    select cp.user_id
    from public.challenge_participants cp
    where cp.challenge_id = new.challenge_id
  loop
    perform private.enqueue_in_app_notification(
      v_member.user_id,
      'friend_challenge_completed',
      'انتهى تحدي الأصدقاء',
      'Friend challenge completed',
      case
        when v_winner_id is null then 'اكتمل التحدي.'
        when v_winner_id = v_member.user_id then 'فزت بالتحدي! أحسنت.'
        else 'فاز ' || coalesce(v_winner_name, 'صديقك') || ' بالتحدي.'
      end,
      case
        when v_winner_id is null then 'The challenge has finished.'
        when v_winner_id = v_member.user_id then 'You won the challenge. Well done!'
        else coalesce(v_winner_name, 'Your friend') || ' won the challenge.'
      end,
      jsonb_build_object(
        'event_id', new.challenge_id::text || ':completed',
        'challenge_id', new.challenge_id,
        'winner_user_id', v_winner_id,
        'status', new.status
      ),
      'challenge_updates'
    );
  end loop;
  return new;
end;
$$;

create or replace function private.notify_achievement_unlocked()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_title_ar text;
  v_title_en text;
begin
  if old.unlocked_at is not null or new.unlocked_at is null then
    return new;
  end if;

  select coalesce(a.title_ar, 'إنجاز جديد'),
         coalesce(a.title_en, 'New achievement')
  into v_title_ar, v_title_en
  from public.achievement_catalog a
  where a.achievement_id = new.achievement_id;

  perform private.enqueue_in_app_notification(
    new.user_id,
    'achievement_unlocked',
    coalesce(v_title_ar, 'إنجاز جديد'),
    coalesce(v_title_en, 'New achievement'),
    'فتحت إنجازاً جديداً. افتح ملفك لاستلام المكافأة.',
    'You unlocked a new achievement. Open your profile to claim its reward.',
    jsonb_build_object(
      'event_id', new.achievement_id,
      'achievement_id', new.achievement_id
    ),
    'achievement_updates'
  );
  return new;
end;
$$;

create or replace function private.notify_daily_challenge_completed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_daily public.daily_challenges%rowtype;
begin
  if old.status = 'completed' or new.status <> 'completed' then
    return new;
  end if;

  select * into v_daily
  from public.daily_challenges d
  where d.daily_challenge_id = new.daily_challenge_id;

  if not found then
    return new;
  end if;

  perform private.enqueue_in_app_notification(
    new.user_id,
    'daily_challenge_completed',
    'أكملت تحدي اليوم',
    'Daily challenge completed',
    'أكملت تحدي اليوم وربحت ' ||
      v_daily.reward_xp::text || ' XP و' ||
      v_daily.reward_coins::text || ' عملة.',
    'You completed today’s challenge and earned ' ||
      v_daily.reward_xp::text || ' XP and ' ||
      v_daily.reward_coins::text || ' coins.',
    jsonb_build_object(
      'event_id', new.daily_challenge_id::text,
      'daily_challenge_id', new.daily_challenge_id,
      'result_id', new.result_id
    ),
    'challenge_updates'
  );
  return new;
end;
$$;

create or replace function private.notify_task_reward_claimed()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_template public.task_templates%rowtype;
begin
  if old.status = 'claimed' or new.status <> 'claimed' then
    return new;
  end if;

  select * into v_template
  from public.task_templates t
  where t.task_template_id = new.task_template_id;

  perform private.enqueue_in_app_notification(
    new.user_id,
    'task_reward_claimed',
    'تم استلام مكافأة المهمة',
    'Task reward claimed',
    'استلمت مكافأة المهمة: ' ||
      coalesce(v_template.title_ar, new.task_template_id) || '.',
    'You claimed the reward for: ' ||
      coalesce(v_template.title_en, new.task_template_id) || '.',
    jsonb_build_object(
      'event_id', new.user_task_id::text,
      'user_task_id', new.user_task_id,
      'task_template_id', new.task_template_id
    ),
    'achievement_updates'
  );
  return new;
end;
$$;

revoke all on function private.notify_friend_request_created() from public, anon, authenticated;
revoke all on function private.notify_friend_request_response() from public, anon, authenticated;
revoke all on function private.notify_friend_challenge_invitation() from public, anon, authenticated;
revoke all on function private.notify_friend_challenge_acceptance() from public, anon, authenticated;
revoke all on function private.notify_friend_challenge_completed() from public, anon, authenticated;
revoke all on function private.notify_achievement_unlocked() from public, anon, authenticated;
revoke all on function private.notify_daily_challenge_completed() from public, anon, authenticated;
revoke all on function private.notify_task_reward_claimed() from public, anon, authenticated;

drop trigger if exists after_friend_request_created_notification on public.friend_requests;
create trigger after_friend_request_created_notification
after insert on public.friend_requests
for each row execute function private.notify_friend_request_created();

drop trigger if exists after_friend_request_response_notification on public.friend_requests;
create trigger after_friend_request_response_notification
after update on public.friend_requests
for each row execute function private.notify_friend_request_response();

drop trigger if exists after_friend_challenge_invitation_notification on public.challenge_participants;
create trigger after_friend_challenge_invitation_notification
after insert on public.challenge_participants
for each row execute function private.notify_friend_challenge_invitation();

drop trigger if exists after_friend_challenge_acceptance_notification on public.challenge_participants;
create trigger after_friend_challenge_acceptance_notification
after update on public.challenge_participants
for each row execute function private.notify_friend_challenge_acceptance();

drop trigger if exists after_friend_challenge_completion_notification on public.friend_challenges;
create trigger after_friend_challenge_completion_notification
after update on public.friend_challenges
for each row execute function private.notify_friend_challenge_completed();

drop trigger if exists after_achievement_unlocked_notification on public.user_achievements;
create trigger after_achievement_unlocked_notification
after update on public.user_achievements
for each row execute function private.notify_achievement_unlocked();

drop trigger if exists after_daily_challenge_completed_notification on public.daily_challenge_entries;
create trigger after_daily_challenge_completed_notification
after update on public.daily_challenge_entries
for each row execute function private.notify_daily_challenge_completed();

drop trigger if exists after_task_reward_claimed_notification on public.user_tasks;
create trigger after_task_reward_claimed_notification
after update on public.user_tasks
for each row execute function private.notify_task_reward_claimed();
