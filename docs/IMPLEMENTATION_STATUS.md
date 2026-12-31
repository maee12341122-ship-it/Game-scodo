# MIND ORBIT — current implementation status

Last verified update: 2026-12-31

## Resources
- GitHub: `maee12341122-ship-it/Game-scodo`, branch `main`.
- Supabase: project `culfutvnfyouaibyphtu` (the previously selected Game scode project).
- No replacement repositories or Supabase projects were created.

## Supabase — applied and inspected
- Migrations 001–012 have been applied to the selected project.
- 44 public application tables and 2 private validation tables are present after migration 010.
- RLS is enabled on all 46 application tables.
- Public RPCs are invoker wrappers; privileged implementations are under the private schema.
- Supabase Advisor reports only the intentional INFO finding for the two private answer/validation tables, which have default-deny RLS and no API-role read policies.
- Catalog seeds include 12 games, 6 companions, 6 shop items, 6 cosmetic items, 12 achievements, 10 badges and 6 task templates.
- Four sample stages are published: 4x4 Sudoku, 5x5 Nonogram, three-pair Memory Match and one-crate Sokoban.
- A structural SQL security test passed through the connected Supabase SQL tool.

## Flutter — implemented
- Android Flutter project and Codemagic workflows for Debug APK, signed Release APK, AAB and Web.
- GoRouter routes for library, account, Sudoku, Nonogram, Memory Match and Sokoban.
- Four interactive game screens: Sudoku 4x4, Nonogram 5x5, Memory Match with timed mismatch hide, and Sokoban with directional movement/undo.
- Twelve separate engine classes exist with unit-test files; the eight remaining engines are not yet connected to complete game UIs.
- Drift local schema covers guest profiles, settings, progress, sessions, results, task events, achievements, inventory, pending purchases, sync outbox/conflicts, cached stage packs and local notifications.
- A basic authenticated game-session sync worker probes actual network reachability, coalesces pending snapshots, uses operation IDs, retries with backoff and recovers interrupted sync operations.
- Email sign-up, sign-in, password-recovery request and local guest entry UI are present.
- UTC daily/weekly task assignment and verified-result task/achievement progress triggers are defined in PostgreSQL.

## Remaining before the requested product is complete
- 6,000 unique, validated stages (currently only 4 sample stages are published).
- Complete interactive boards and rules for the other 8 games, all advanced variants and all stage-selection screens.
- Production stage generators, duplicate/uniqueness/difficulty pipeline for every game.
- Full local-to-cloud guest account merge and conflict resolution.
- Complete task progress coverage for every task type; streak and speed rules still need reliable activity/time models.
- Verified purchase/refund flows, complete shop UI, equipping every cosmetic category and full companion artwork/animation assets.
- Complete challenge submission/fair-result verification and full realtime/social/leaderboard/daily calendar UIs.
- End-to-end external email delivery, native deep-link callbacks and password recovery verification.
- Full offline/sync integration tests across all entities and device platforms.
- Android/iOS/Web device runtime verification and iOS build.
- A green latest Flutter CI run and actual Android APK/AAB build.
- Persistent Android release keystore must be configured in Codemagic before signed Release APK/AAB workflows can succeed.

Do not describe this foundation as a completed 6,000-stage production game. A published sample stage, an engine class, or a passing SQL migration is not proof of full product completion.
