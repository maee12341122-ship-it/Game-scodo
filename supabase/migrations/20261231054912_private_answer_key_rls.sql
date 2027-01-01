-- Private answer keys and challenge validation data are server-only.
-- Enable RLS with no API-role policies. Owner-controlled server functions can
-- still read the rows; anon/authenticated cannot bypass this protection.
alter table private.stage_answer_keys enable row level security;
alter table private.challenge_validation_data enable row level security;

revoke all on table private.stage_answer_keys
  from public, anon, authenticated;
revoke all on table private.challenge_validation_data
  from public, anon, authenticated;
