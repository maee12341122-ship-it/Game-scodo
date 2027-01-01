-- Admin authoring and review workflow for Maydan's question bank.
grant select on public.quiz_admin_roles to authenticated;

-- Content is written through validated privileged RPCs, not direct table edits.
revoke insert, update, delete on public.quiz_questions from authenticated;
revoke insert, update, delete on public.quiz_question_sources from authenticated;
revoke insert, update, delete on public.quiz_question_reviews from authenticated;

create or replace function public.admin_create_quiz_question(
  p_question_code text,
  p_category_id text,
  p_question_ar text,
  p_options jsonb,
  p_correct_option_key text,
  p_difficulty smallint,
  p_explanation_ar text,
  p_source_title text,
  p_source_url text,
  p_publisher text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := (select auth.uid());
  v_source_id uuid;
  v_question_id uuid;
  v_key_count integer;
  v_valid_count integer;
begin
  if v_user is null then
    raise exception 'authentication_required' using errcode='28000';
  end if;
  if not exists (
    select 1 from public.quiz_admin_roles r
    where r.user_id=v_user and r.role in ('super_admin','content_manager')
  ) then
    raise exception 'content_manager_role_required' using errcode='42501';
  end if;
  if length(trim(coalesce(p_question_code,''))) not between 3 and 80
     or length(trim(coalesce(p_question_ar,''))) not between 8 and 500
     or length(trim(coalesce(p_source_title,''))) not between 3 and 160
     or coalesce(p_source_url,'') !~ '^https://'
     or p_difficulty not between 1 and 4 then
    raise exception 'invalid_question_metadata' using errcode='22023';
  end if;
  if not exists (
    select 1 from public.quiz_categories c
    where c.category_id=p_category_id and c.is_active
  ) then
    raise exception 'category_unavailable' using errcode='P0002';
  end if;
  if p_options is null or jsonb_typeof(p_options) <> 'array' then
    raise exception 'options_must_be_json_array' using errcode='22023';
  end if;
  if jsonb_array_length(p_options) <> 4 then
    raise exception 'exactly_four_options_required' using errcode='22023';
  end if;

  select count(distinct item ->> 'key'),
         count(*) filter (
           where nullif(trim(item ->> 'key'),'') is not null
             and nullif(trim(item ->> 'label'),'') is not null
         )
  into v_key_count,v_valid_count
  from jsonb_array_elements(p_options) item;

  if v_key_count <> 4 or v_valid_count <> 4 then
    raise exception 'options_need_unique_keys_and_nonempty_labels'
      using errcode='22023';
  end if;
  if not exists (
    select 1 from jsonb_array_elements(p_options) item
    where item ->> 'key'=p_correct_option_key
  ) then
    raise exception 'correct_option_must_exist' using errcode='22023';
  end if;

  insert into public.quiz_question_sources(
    source_title,source_url,publisher,accessed_at
  ) values (
    trim(p_source_title),trim(p_source_url),nullif(trim(p_publisher),''),now()
  ) returning source_id into v_source_id;

  insert into public.quiz_questions(
    question_code,category_id,question_ar,options,difficulty,
    explanation_ar,source_id,source_label,content_status,
    created_by,content_version
  ) values (
    trim(p_question_code),p_category_id,trim(p_question_ar),p_options,p_difficulty,
    coalesce(trim(p_explanation_ar),''),v_source_id,trim(p_source_title),
    'draft',v_user,1
  ) returning question_id into v_question_id;

  insert into maydan_private.quiz_answer_keys(
    question_id,correct_option_key,explanation_ar
  ) values (
    v_question_id,p_correct_option_key,coalesce(trim(p_explanation_ar),'')
  );

  return jsonb_build_object(
    'question_id',v_question_id,
    'content_status','draft',
    'requires_review',true
  );
end;
$$;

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
  if p_decision is null or p_decision not in ('approved','rejected','needs_changes') then
    raise exception 'invalid_review_decision' using errcode='22023';
  end if;
  if not exists (
    select 1 from public.quiz_questions q
    where q.question_id=p_question_id and q.content_status in ('draft','review','approved')
  ) then
    raise exception 'question_not_reviewable' using errcode='P0002';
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
  ) then
    raise exception 'question_not_approved_or_incomplete' using errcode='55000';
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

revoke all on function public.admin_create_quiz_question(text,text,text,jsonb,text,smallint,text,text,text,text)
  from public,anon;
revoke all on function public.admin_review_quiz_question(uuid,text,text)
  from public,anon;
revoke all on function public.admin_publish_quiz_question(uuid)
  from public,anon;

grant execute on function public.admin_create_quiz_question(text,text,text,jsonb,text,smallint,text,text,text,text)
  to authenticated;
grant execute on function public.admin_review_quiz_question(uuid,text,text)
  to authenticated;
grant execute on function public.admin_publish_quiz_question(uuid)
  to authenticated;
