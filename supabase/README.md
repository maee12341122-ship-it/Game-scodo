# Supabase project

Target project ref: `culfutvnfyouaibyphtu` (Game scode).

This repository is connected to the existing Supabase Free project. The project is already initialized and contains the production-development schema and puzzle content. Do not create another project, run a remote reset, drop schemas, or delete existing player data.

## Migration ledger

- 50 migrations are recorded in the connected project.
- The 50 files in `migrations/` use the exact 14-digit versions from the remote migration ledger.
- The first-correct challenge migration appears twice in the remote ledger (two distinct recorded versions). Both recorded versions are represented in the repository so local and remote migration histories remain aligned. Do not remove either file.
- New migration files must use a unique 14-digit UTC timestamp prefix, for example `20270102091500_feature_name.sql`.
- Never rename or edit a migration after it has been applied. Add a new migration for changes.
- Apply only unapplied migrations. Never use `db reset` against the connected project.

The private schema contains stage answer keys and challenge-validation payloads. API roles have no direct read access. Server-side verification is performed by restricted functions in the private schema and public invoker wrappers where an RPC is required.

## Verified project state

- 46 application tables across `public` and `private`, with RLS enabled on all.
- 50 public RLS policies and explicit deny-all policies on the two private answer/validation tables.
- 12 games with 6,012 published stages and 6,012 private answer-key rows.
- Security Advisor returned no security findings at the latest check.
- In-app event notifications are written by database triggers and respect per-user notification preferences.
- Store purchases use a server-enforced idempotency key bound to a single item and account; retries are serialized by locking the player's wallet row.

## SQL verification

Run these scripts in the Supabase SQL editor when validating a schema or logic change:

1. `tests/rls_policy_catalog_test.sql` — RLS, role grants, private answer access, private function privileges, and no answer-bearing public metadata.
2. `tests/business_workflow_smoke_test.sql` — signup bootstrap, verified completion, duplicate reward prevention, task/achievement claims, idempotent purchases, friend requests, friend challenges, and notification delivery.
3. `tests/content_pack_integrity_test.sql` — published stage/answer-key consistency and absence of solution-bearing public metadata.
4. `tests/daily_challenge_reward_smoke_test.sql` — current daily challenge result, completion state, reward ledger and duplicate-completion idempotency.

Each business workflow script uses synthetic Auth users and deletes them on successful completion. A SQL exception aborts the script transaction and rolls back the generated records. The daily challenge catalog row itself may remain as the shared daily challenge.

No Edge Functions, Node.js server, Firebase, or separate backend are used. The client must use the publishable key only.
