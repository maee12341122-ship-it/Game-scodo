# MIND ORBIT — verified implementation status

Last verified: 2026-12-31

## Connected resources
- GitHub: `maee12341122-ship-it/Game-scodo`, branch `main`.
- Supabase: existing project `culfutvnfyouaibyphtu` (Game scode).
- The existing project and repository are reused. No paid service, replacement project, Node.js server or Edge Function was created.

## Supabase state
- Migrations `202612310001` through `202612310021` are applied.
- 44 public application tables and 2 private validation tables are present; RLS is enabled on all 46.
- 50 public RLS policies are present.
- 12 game catalog entries, 12 current content packs, 12 published starter stages and 12 private answer keys are present — one starter stage per game.
- Companion/shop/cosmetic, achievement, badge and task-template catalogs are seeded.
- Private solution/validation tables have default-deny RLS and no API-role read access.
- Authenticated clients can use the verified completion RPC; anonymous clients cannot. Client roles cannot read private answers or directly update XP, level, wallet or inventory.
- Public `rating_metadata` has been stripped of solution, placement and winning-path keys. A check constraint blocks those keys from future public stage records. Verification found 0 of 12 published rows with a solution-bearing metadata key.
- Daily challenge rewards are issued by a private database trigger only when a matching stage result is verified. The entry status and wallet/XP changes commit atomically and are idempotent.
- Migration 018 added missing foreign-key indexes. Remaining performance-advisor findings are unused-index notices while the project has no real workload.

## Flutter implementation
- Arabic-first Material 3 shell, GoRouter, Drift local storage, Android Gradle project and Codemagic workflows for Debug APK, signed Release APK, AAB and Web.
- Twelve games have a dedicated starter screen and route: Sudoku, Nonogram, Memory Match, Sokoban, Futoshiki, Kakuro, Shikaku, Battleships, Skyscrapers, Rush Hour, Laser Lab and a four-triangle Tangram exercise.
- Engine-specific tests cover rules, movement and snapshots. An integration test checks all 12 starter solutions.
- Each game saves and restores its local session. Stable local result IDs prevent duplicate local progress when a guest restarts the same stage.
- Guest completion updates device-local game progress only. Authenticated completion is queued once, checked against the private answer key, and then awards baseline XP/coins through Supabase.
- Drift v2 upgrades earlier local databases. Tests cover guest progress de-duplication and authenticated completion queue behaviour.
- Authentication supports email/password sign-up, sign-in, password-recovery request and local guest play.
- Player profile displays account statistics, wallet, tasks, achievements and badges. The shop uses protected purchase/equip RPCs.
- Social screens provide player search, friend requests, block/remove, friend challenges, challenge summaries and leaderboard data.
- Daily challenge assignment and verified completion/reward are connected to Supabase.
- GitHub Actions pins JDK 17 and passes public Supabase configuration to Android and Web builds. Codemagic also passes the selected public client configuration.

## Build verification
- A CI run on commit `660630e` passed Flutter dependency resolution, Drift generation, formatting, analysis, tests and Web release build, then entered Android debug APK assembly. That run did not complete the artifact-upload confirmation.
- Android Gradle was subsequently migrated to AGP 9.3.1 / Gradle 9.5.0 with the modern application DSL and built-in Kotlin. Its CI run is still being validated.
- The latest CI run after the daily challenge UI and public-metadata security changes is queued/in progress. Do not call it green until tests, Web, Android APK assembly and artifact upload complete.
- No signed Release APK/AAB has been produced through Codemagic yet.

## Not production-complete
- Only 12 starter stages are published, not the requested 6,000 validated stages.
- Production generation, uniqueness proof and difficulty calibration for 500 stages per game are not complete.
- Full stage selection/progression, large content packs and deeper game-specific UI remain incomplete. Advanced Sudoku variants and full generator coverage are not complete.
- Social flows still lack complete challenge result submission, tournament management and polished real-time updates. The weekly calendar and notification center need further work.
- Tangram currently contains a four-triangle teaching exercise, not the classic seven-piece set.
- Full companion/cartoon artwork, animation, cosmetics imagery and a draggable companion overlay are not present.
- Guest-to-account merge, cross-device conflict resolution and offline sync for every entity are not implemented.
- Streak/time-based tasks need reliable server activity evidence.
- Store operations use the in-game coin wallet; Google Play/App Store billing, refund reconciliation and real-money purchases are not implemented.
- Server completion checks the submitted demo answer, not a signed move transcript. It is not full anti-cheat for competitive multiplayer.
- Email confirmation, SMTP delivery and native password-recovery deep links need end-to-end verification.
- iOS build and device-level Android/iOS/Web runtime testing remain.
- Signed Release APK/AAB requires a permanent Android keystore uploaded to Codemagic under `mind-orbit-release-key`. No signing key is committed to GitHub.

A starter screen, engine class, migration, green analysis run or Web build is not proof that the requested 6,000-stage production game is complete.
