# Supabase project

Target project ref: `culfutvnfyouaibyphtu` (Game scode).

The target was inspected before schema setup:
- Project status: ACTIVE_HEALTHY.
- No application tables in `public` or `private`.
- No recorded database migrations.
- Existing Supabase-managed extensions were not changed.

SQL migrations in `migrations/` are the source of truth. Apply them in order; do not run remote reset or drop schemas. The private schema contains answer references and is not exposed through the Data API.

## SQL verification
Run these scripts in the Supabase SQL editor after the migrations:
1. `tests/rls_policy_catalog_test.sql` — RLS, role grants, private answer access, and no answer-bearing public rating metadata.
2. `tests/business_workflow_smoke_test.sql` — signup bootstrap, verified completion, duplicate reward prevention, task/achievement claims, purchase/equip, friend and challenge RPCs.
3. `tests/daily_challenge_reward_smoke_test.sql` — current daily challenge result, completion state, reward ledger and duplicate-completion idempotency.

Each business workflow script uses a synthetic Auth user and deletes that user on successful completion. A SQL exception aborts the script transaction, rolling back the generated records. The daily challenge catalog row itself may remain as the shared daily challenge.

No Edge Functions, Node.js server, Firebase, or separate backend are used. The client must use the publishable key only.
