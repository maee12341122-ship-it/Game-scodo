# Supabase project

Target project ref: `culfutvnfyouaibyphtu` (Game scode).

The target was inspected before schema setup:
- Project status: ACTIVE_HEALTHY.
- No application tables in `public` or `private`.
- No recorded database migrations.
- Existing Supabase-managed extensions were not changed.

SQL migrations in `migrations/` are the source of truth. Apply them in order; do not run remote reset or drop schemas. The private schema contains answer references and is not exposed through the Data API.

No Edge Functions, Node.js server, Firebase, or separate backend are used. The client must use the publishable key only.
