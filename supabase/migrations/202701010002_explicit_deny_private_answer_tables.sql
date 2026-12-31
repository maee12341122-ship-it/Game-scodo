-- Explicit deny-all policies make the private answer/validation boundary
-- unambiguous to operators and security advisors. These policies grant no
-- access; they preserve the existing default-deny behavior for API roles.
drop policy if exists deny_api_access_stage_answer_keys
  on private.stage_answer_keys;
create policy deny_api_access_stage_answer_keys
  on private.stage_answer_keys
  as permissive
  for all
  to public
  using (false)
  with check (false);

drop policy if exists deny_api_access_challenge_validation_data
  on private.challenge_validation_data;
create policy deny_api_access_challenge_validation_data
  on private.challenge_validation_data
  as permissive
  for all
  to public
  using (false)
  with check (false);
