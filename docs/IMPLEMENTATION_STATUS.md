# MIND ORBIT — current implementation status

Last repository update: 2026-12-31

## Connected resources
- GitHub: `maee12341122-ship-it/Game-scodo`, branch `main`.
- Supabase: project `culfutvnfyouaibyphtu` (Game scode).
- The existing repository and Supabase project were reused. No paid service or replacement project was created.

## Supabase — verified state
- Migrations 001–017 have been applied successfully.
- 12 game catalog entries, 12 current content packs and 12 published starter stages (one stage per game).
- 12 private answer keys, 6 companion definitions, 6 shop entries, 6 cosmetic entries, 12 achievement definitions, 10 badges and 6 task templates.
- RLS is enabled on all 46 application tables; 50 public policies are present.
- Private answer/validation tables have default-deny RLS, with no API-role access.
- No SECURITY DEFINER functions are exposed from the public API schema. Authenticated RPC entry points are invoker wrappers over private implementations.
- Wallet and experience cannot be directly updated by client roles.
- The structural SQL security assertions passed before the latest seed migrations; they should be rerun as part of final verification.

## Flutter implementation
- Android Flutter project, GoRouter, Arabic-first Material 3 shell, local Drift storage and Codemagic workflows for Debug APK, signed Release APK, AAB and Web.
- All 12 game IDs have a dedicated demo screen and route: Sudoku, Nonogram, Memory Match, Sokoban, Futoshiki, Kakuro, Shikaku, Battleships, Skyscrapers, Rush Hour, Laser Lab and a four-triangle Tangram starter exercise.
- Each game screen saves/restores a local session. Demo-stage engine tests cover the 12 stage solutions.
- Drift schema includes guest profiles/settings, game progress/sessions, local stage results, task events, achievements, inventory, pending purchases, sync outbox/conflicts, cached stage packs and in-app notifications.
- A schema-upgrade migration now creates the v2 tables and adds the new outbox/session columns to existing v1 databases.
- The sync worker probes actual Supabase reachability, coalesces unsynced session snapshots, recovers interrupted outbox rows, and retries with capped exponential backoff.
- Completed authenticated demo stages queue an idempotent answer submission. Supabase verifies the answer against the private key, then awards baseline XP/coins once and updates verified progress. Guests retain local results and are not silently linked to a future account.
- Email/password sign-up, sign-in, password-recovery request and local guest entry screens are present.
- Database logic includes player discovery, friend requests/blocking/challenges, leaderboard RPC, daily/weekly task assignment, verified task/achievement progress, badges and shop purchase RPCs.

## Latest quality-gate status
- The latest completed analysis found no Dart analyzer issues.
- The following test run exposed two engine defects: Laser Lab loop detection and Tangram overlap detection. Both have been fixed in the newest commit, and a fresh CI run is in progress.
- Do not treat the latest CI as green until its tests, Web build and Android debug APK steps all complete successfully.

## Still not production-complete
- Only 12 starter stages are published, not the requested 6,000 validated stages.
- Production-grade generation, uniqueness proof and difficulty calibration for 500 stages per game are not complete.
- Game-specific interactive UI still needs visual polish, tutorials, level selection, full progression and broader content for each engine.
- Advanced Sudoku variants and full solver/generator coverage are incomplete.
- Guest-to-account merge and cross-device conflict resolution are not implemented.
- Task types requiring streak or speed/time evidence are not fully supported.
- Full cosmetics/companion artwork and animation assets are not yet present; catalog records alone are not artwork.
- Full shop, friend, tournament, leaderboard, daily/weekly calendar and notification screens are incomplete.
- More extensive server-side anti-cheat and authoritative multiplayer validation are needed; current completion proof checks the submitted stage answer, not a full move transcript.
- Email confirmation, custom SMTP delivery and native password-recovery deep links need end-to-end verification.
- iOS build and Android/iOS/Web device runtime tests remain.
- Release-signed APK/AAB require a permanent Android keystore and credentials in Codemagic. No signed release artifact is claimed yet.

A published demo level, an engine class, or an applied migration is not proof of the full production game.