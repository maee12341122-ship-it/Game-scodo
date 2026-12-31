# MIND ORBIT — verified implementation status

Last verified: 2026-12-31

## Connected resources
- GitHub: `maee12341122-ship-it/Game-scodo`, branch `main`.
- Supabase: existing project `culfutvnfyouaibyphtu` (Game scode).
- The existing project and repository are reused. No paid service, replacement project, Node.js server or Edge Function was created.

## Supabase state
- Migrations `202612310001` through `202612310022` are applied.
- 44 public application tables and 2 private validation tables are present; RLS is enabled on all 46.
- 50 public RLS policies are present.
- 12 game catalog entries, 12 current content packs, 12 published starter stages and 12 private answer keys are present — one starter stage per game.
- Companion/shop/cosmetic, achievement, badge and task-template catalogs are seeded.
- Private solution/validation tables have default-deny RLS and no API-role read access.
- Authenticated clients can use the verified completion RPC; anonymous clients cannot. Client roles cannot read private answers or directly update XP, level, wallet or inventory.
- The game screens submit the current saved board/session state to the verification queue; they no longer attach a fixed solution literal in the screen code. Memory Match, Sokoban, Rush Hour and Laser Lab have matching private state payloads in migration 022.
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
- Authentication supports email/password sign-up, sign-in, password-recovery request, Android recovery deep link and a new-password form, plus local guest play. The required redirect URLs still need to be allow-listed in Supabase.
- Player profile displays account statistics, wallet, tasks, achievements and badges, with account sign-out. The shop uses protected purchase/equip RPCs.
- In-app notification center displays local/cloud notifications, marks items read, and updates per-user notification preferences. It does not depend on Firebase Messaging.
- Social screens provide player search, friend requests, block/remove, friend challenges, challenge summaries and leaderboard data.
- Daily challenge assignment and verified completion/reward are connected to Supabase. A dedicated SQL smoke test verifies its status transition, result link and one-time wallet bonus.
- GitHub Actions pins JDK 17 and passes public Supabase configuration to Android and Web builds. Codemagic also passes the selected public client configuration.

## Build verification
- A CI run on commit `660630e` passed Flutter dependency resolution, Drift generation, formatting, analysis, tests and Web release build, then entered Android debug APK assembly. That run did not complete the artifact-upload confirmation.
- Android Gradle was migrated to AGP 9.3.1 / Gradle 9.5.0. The previous AAPT failure caused by legacy `Theme.Material.*.NoTitleBar` resources has been addressed by using a base Android theme with `windowNoTitle=true`; a fresh CI run is validating the fix.
- The latest CI run after the Android theme fix and state-payload changes is queued/in progress. Flutter analyze and the Dart test suite passed on the preceding run, and Web build was reached; do not call the latest run green until its Android debug APK build and artifact upload complete.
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
- Server completion checks the submitted final state against a private answer key, not a signed/verifiable move transcript. The current stage content is demo-level and does not provide full anti-cheat for competitive multiplayer.
- Email confirmation, SMTP delivery and native password-recovery deep links need end-to-end verification.
- The repository currently has no iOS project folder; iOS build, Universal Links and iOS device tests remain unimplemented. Device-level Android/Web tests are also still required.
- Signed Release APK/AAB requires a permanent Android keystore uploaded to Codemagic under `mind-orbit-release-key`. No signing key is committed to GitHub.

A starter screen, engine class, migration, green analysis run or Web build is not proof that the requested 6,000-stage production game is complete.
