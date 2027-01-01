-- Content workflow: role enforcement, independent review and controlled publishing.
-- Run on a dedicated Maydan development database.
begin;

do $$
declare
  v_creator uuid := gen_random_uuid();
  v_reviewer uuid := gen_random_uuid();
  v_source uuid;
  v_question uuid;
  v_self_question uuid;
  v_code text;
  v_options jsonb := jsonb_build_array(
    jsonb_build_object('key','A','label','أ'),
    jsonb_build_object('key','B','label','ب'),
    jsonb_build_object('key','C','label','ج'),
    jsonb_build_object('key','D','label','د')
  );
  v_payload jsonb;
  v_status text;
begin
  insert into auth.users(
    id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at
  ) values
    (v_creator,'authenticated','authenticated',
      'maydan-content-author-' || replace(v_creator::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Content Author'),now(),now()),
    (v_reviewer,'authenticated','authenticated',
      'maydan-content-reviewer-' || replace(v_reviewer::text,'-','') || '@example.invalid',
      'test-only',now(),jsonb_build_object('provider','email','providers',jsonb_build_array('email')),
      jsonb_build_object('display_name','Content Reviewer'),now(),now());

  insert into public.quiz_admin_roles(user_id,role)
  values(v_creator,'content_manager'),(v_reviewer,'content_reviewer');

  insert into public.quiz_question_sources(
    source_title,source_url,publisher,accessed_at
  ) values(
    'Maydan content workflow fixture',
    'https://example.invalid/maydan-content-test',
    'Automated test',
    now()
  ) returning source_id into v_source;

  v_question := gen_random_uuid();
  v_code := 'review_' || replace(v_question::text,'-','');
  insert into public.quiz_questions(
    question_id,question_code,category_id,question_ar,options,difficulty,
    explanation_ar,source_id,source_label,content_status,created_by
  ) values(
    v_question,v_code,'culture','سؤال مراجعة مستقل؟',v_options,1,
    'شرح الاختبار',v_source,'Maydan content workflow fixture','draft',v_creator
  );
  insert into maydan_private.quiz_answer_keys(question_id,correct_option_key)
  values(v_question,'A');

  perform set_config('request.jwt.claim.sub',v_creator::text,true);
  begin
    perform public.admin_review_quiz_question(v_question,'approved','creator cannot review');
    raise exception 'Content manager unexpectedly approved a question'
      using errcode='P0001';
  exception
    when sqlstate '42501' then null;
  end;

  perform set_config('request.jwt.claim.sub',v_reviewer::text,true);
  v_payload := public.admin_review_quiz_question(v_question,'approved','independent review');
  if v_payload ->> 'content_status' <> 'approved' then
    raise exception 'Independent review did not approve question: %',v_payload;
  end if;

  v_payload := public.admin_publish_quiz_question(v_question);
  if v_payload ->> 'content_status' <> 'published' then
    raise exception 'Reviewed question did not publish: %',v_payload;
  end if;

  select content_status into v_status
  from public.quiz_questions where question_id=v_question;
  if v_status <> 'published' then
    raise exception 'Question status should be published, found %',v_status;
  end if;

  v_self_question := gen_random_uuid();
  v_code := 'self_' || replace(v_self_question::text,'-','');
  insert into public.quiz_questions(
    question_id,question_code,category_id,question_ar,options,difficulty,
    explanation_ar,source_id,source_label,content_status,created_by
  ) values(
    v_self_question,v_code,'culture','سؤال المراجع نفسه؟',v_options,1,
    'شرح الاختبار',v_source,'Maydan content workflow fixture','draft',v_reviewer
  );
  insert into maydan_private.quiz_answer_keys(question_id,correct_option_key)
  values(v_self_question,'A');

  begin
    perform public.admin_review_quiz_question(v_self_question,'approved','self approval attempt');
    raise exception 'Reviewer unexpectedly approved their own question'
      using errcode='P0001';
  exception
    when sqlstate '42501' then null;
  end;

  select content_status into v_status
  from public.quiz_questions where question_id=v_self_question;
  if v_status <> 'draft' then
    raise exception 'Self-reviewed question should remain a draft, found %',v_status;
  end if;

  raise notice 'Maydan content-review workflow test passed';
end
$$;

rollback;
