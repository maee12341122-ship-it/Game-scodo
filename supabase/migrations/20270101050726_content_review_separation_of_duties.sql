-- Require a reviewer different from the question author and publish only after
-- the latest review decision is an approval.
create or replace function public.admin_review_quiz_question(
  p_question_id uuid,
  p_decision text,
  p_notes text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_creator uuid;
  v_next_status text;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if not exists (
    select 1 from public.quiz_admin_roles r
    where r.user_id=v_user and r.role in ('super_admin','content_reviewer')
  ) then
    raise exception 'content_reviewer_role_required' using errcode='42501';
  end if;
  if p_decision is null
     or p_decision not in ('approved','rejected','needs_changes') then
    raise exception 'invalid_review_decision' using errcode='22023';
  end if;

  select q.created_by into v_creator
  from public.quiz_questions q
  where q.question_id=p_question_id
    and q.content_status in ('draft','review','approved')
  for update;

  if not found then
    raise exception 'question_not_reviewable' using errcode='P0002';
  end if;
  if v_creator is not null and v_creator=v_user then
    raise exception 'self_review_not_allowed' using errcode='42501';
  end if;

  v_next_status := case p_decision
    when 'approved' then 'approved'
    when 'rejected' then 'archived'
    else 'review'
  end;

  insert into public.quiz_question_reviews(
    question_id,reviewer_id,decision,notes
  ) values (
    p_question_id,v_user,p_decision,left(coalesce(p_notes,''),2000)
  );

  update public.quiz_questions
  set content_status=v_next_status,
      reviewed_by=v_user,
      reviewed_at=now(),
      updated_at=now()
  where question_id=p_question_id;

  return jsonb_build_object(
    'question_id',p_question_id,
    'content_status',v_next_status,
    'decision',p_decision
  );
end;
$$;

create or replace function public.admin_publish_quiz_question(
  p_question_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if not exists (
    select 1 from public.quiz_admin_roles r
    where r.user_id=v_user and r.role in ('super_admin','content_reviewer')
  ) then
    raise exception 'content_reviewer_role_required' using errcode='42501';
  end if;
  if not exists (
    select 1
    from public.quiz_questions q
    join maydan_private.quiz_answer_keys k on k.question_id=q.question_id
    join public.quiz_question_reviews r on r.question_id=q.question_id
    where q.question_id=p_question_id
      and q.content_status='approved'
      and q.source_id is not null
      and r.decision='approved'
      and r.reviewer_id is distinct from q.created_by
      and r.review_id = (
        select latest.review_id
        from public.quiz_question_reviews latest
        where latest.question_id=q.question_id
        order by latest.reviewed_at desc,latest.review_id desc
        limit 1
      )
  ) then
    raise exception 'question_not_approved_or_incomplete'
      using errcode='55000';
  end if;

  update public.quiz_questions
  set content_status='published',
      published_at=now(),
      updated_at=now()
  where question_id=p_question_id;

  return jsonb_build_object(
    'question_id',p_question_id,
    'content_status','published'
  );
end;
$$;

revoke all on function public.admin_review_quiz_question(uuid,text,text)
  from public,anon;
revoke all on function public.admin_publish_quiz_question(uuid)
  from public,anon;
grant execute on function public.admin_review_quiz_question(uuid,text,text)
  to authenticated;
grant execute on function public.admin_publish_quiz_question(uuid)
  to authenticated;
