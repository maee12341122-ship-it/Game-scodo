# MIND ORBIT — implementation status

Last repository verification: 2026-12-31

## Connected resources
- GitHub repository: `maee12341122-ship-it/Game-scodo`, branch `main`.
- Supabase project: `culfutvnfyouaibyphtu` (the existing Game scode project).
- The existing repository and Supabase project are reused. No replacement project or paid service was created.

## Supabase
- Migrations `202612310001` through `202612310018` are applied.
- 44 public application tables and 2 private validation tables are present; RLS is enabled on all 46.
- There are 50 public RLS policies. Private stage-answer and challenge-validation tables have default-deny RLS and no API-role read access.
- 12 game catalog entries, 12 current content packs, 12 published starter stages and 12 private stage-answer keys are present — one starter stage for each game.
- The catalog also contains companion/shop/cosmetic, achievement, badge and task-template records.
- Privilege checks confirmed: authenticated clients can call the verified-stage RPC, anonymous users cannot; authenticated clients cannot read private answer keys or directly update the wallet; no SECURITY DEFINER functions are exposed from the public API schema.
- Migration 018 added the missing foreign-key indexes. The performance advisor no longer reports unindexed foreign keys; remaining unused-index notices are informational while tables have no workload.

## Flutter application
- Arabic-first Material 3 app shell, GoRouter, local Drift storage, Android project, and Codemagic workflows for Debug APK, signed Release APK, AAB and Web.
- All 12 games have a route and a playable starter screen: Sudoku, Nonogram, Memory Match, Sokoban, Futoshiki, Kakuro, Shikaku, Battleships, Skyscrapers, Rush Hour, Laser Lab and a four-triangle Tangram exercise.
- The 12 starter solutions have an engine integration test. Engine-specific tests cover validation, movement and snapshots.
- Each game stores/restores a local session. Stable local result IDs prevent the same owner/stage from incrementing guest progress twice after restarting the stage.
- Guest completion updates device-local game progress only. Authenticated completion queues one idempotent server-verification operation; Supabase checks the submission against the private answer key before granting baseline XP/coins and updating cloud progress.
- The Drift v2 upgrade path preserves v1 installations. A new local-session test suite covers guest progress de-duplication and authenticated completion queue behavior.
- Authentication UI supports email/password sign-up, sign-in, password-recovery request and local guest play.
- Player dashboard shows profile, wallet, statistics, tasks, achievements and badges. Basic shop and equipment screens use protected purchase/equip RPCs.
- Social screen supports player search, incoming/outgoing friend requests, blocking/removal, friend challenges, daily/weekly challenge summaries and leaderboard data.
- GitHub Actions pins JDK 17 and passes the public Supabase project URL/publishable key to Android and Web builds. Codemagic workflows pass the same public client configuration.

## Latest build verification
- A previous run passed analyzer, tests and Web build, then reached Android debug APK assembly after JDK 17 was pinned; artifact upload had not yet been confirmed on that run.
- The latest quality run for the current changes is in progress. Do not call CI green or claim an APK exists until its Android build and artifact upload steps complete.
- No signed Release APK/AAB has been built through Codemagic in this work.

## Not production-complete
- Only 12 starter stages are published, not the requested 6,000 validated stages.
- Production stage generation, uniqueness proof and difficulty calibration for 500 stages per game are not complete.
- Game selection/progression still needs full level maps, stage packs and content for every game. Advanced Sudoku variants and full solver/generator coverage are incomplete.
- The player/shop/social screens are foundation screens; polished tournament flows, full challenge scoring, richer realtime interactions and the full daily/weekly calendar still need work.
- The Tangram sample is a four-triangle teaching exercise, not the complete seven-piece classic Tangram set.
- Full companion/cartoon artwork, animations, cosmetic image assets and a draggable companion overlay are not complete; catalog rows are not artwork.
- Guest-to-account merge, cross-device conflict resolution and all-entity offline sync are not implemented.
- Task types requiring trustworthy streak and speed/time evidence still need reliable server activity models.
- Purchase/refund reconciliation and platform billing integrations are not implemented; current shop purchases use the in-game coin wallet only.
- Server completion checking verifies the submitted demo answer, not a signed/verifiable move transcript. It is not full anti-cheat for multiplayer or public competitive play.
- Email confirmation, custom SMTP delivery and native password-recovery deep links need end-to-end verification.
- iOS build and Android/iOS/Web device runtime testing remain.
- Signed Release APK/AAB require a permanent Android keystore uploaded to Codemagic with reference name `mind-orbit-release-key`. No signing key is stored in GitHub.

A published demo stage, an engine class, a passing migration or a green analysis run is not proof that the requested 6,000-stage production game is complete.
